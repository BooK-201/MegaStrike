extends AiSkillEvaluator

## 礼花气球 AI：我方球门没有迫近威胁时，把气球抛向敌人所在方向；
## 用气球缓慢飞行后的预计爆点覆盖敌人，优先覆盖离球近或更密集的敌人。
## 需求明确“防守压力不大时随意使用”，因此只在低压力时提交中低优先级候选。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "礼花气球"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无礼花气球栏位"
	for slot in range(self_state.skills.size()):
		var balloon := self_state.skills[slot] as BalloonSkill
		if balloon == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		if _defense_pressure_high(world):
			reason_code = "defense_pressure"
			reason_text = "我方防守压力大，保留气球"
			continue
		var option := _choose_balloon_option(world, self_state, balloon)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "气球没有合适干扰目标"))
			continue
		ai._offer_skill(
			slot, option["direction"], skill_name,
			String(option.get("target_label", "敌群")), String(option.get("purpose", "干扰")),
			float(option["score"]),
			"礼花气球·%s(%.2f)" % [String(option.get("purpose", "干扰")), float(option["score"])],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
			false, false, option.get("actual_ball_contact") as ActualBallContact)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 己方球门压力：球已进入靠近本门的区域，或正快速冲向本门时视为高压力。
func _defense_pressure_high(world: WorldView) -> bool:
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var own_goal := ai._own_goal_position(world)
	var goal_offset := own_goal - world.ball_position
	var goal_distance := goal_offset.length()
	if goal_distance <= field_width * 0.3:
		return true
	if world.ball_velocity.length() > 80.0 and goal_distance > 0.001:
		var approaching := world.ball_velocity.dot(goal_offset / goal_distance)
		if approaching > 80.0 and goal_distance <= field_width * 0.42:
			return true
	return false


func _choose_balloon_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, balloon: BalloonSkill
) -> Dictionary:
	var travel := maxf(balloon.flight_speed, 0.0) * maxf(balloon.lifetime, 0.0)
	if travel <= 0.0 or balloon.max_radius <= 0.0:
		return {"reason_code": "no_range", "reason_text": "礼花气球没有有效射程"}
	var best := {}
	var best_value := -INF
	# 候选方向：每个敌方角色当前所在方向；用稀疏去重避免重复评估。
	for anchor in world.units:
		if anchor.team == ai.team or anchor.unit == ai.unit or anchor.invulnerable:
			continue
		var offset := anchor.position - self_state.position
		var distance := offset.length()
		if distance <= 1.0:
			continue
		var direction := offset / distance
		# 气球只在墙上反弹且可穿过屏障，完整反弹路径难以逐帧预测；按放出时的直线飞行距离
		# 估计自然爆炸点，预测不准的风险由下面的折扣承担。敌人覆盖、球路收益与风险都
		# 按叠加瞄准误差后的最终施放方向结算。
		var aim_direction := ai._apply_aim_error(world, direction, 0.65)
		var predicted_end := self_state.position + aim_direction * travel
		var value := 0.0
		var hit_count := 0
		var purpose := "干扰"
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			if other.position.distance_to(predicted_end) > balloon.max_radius + other.body_radius:
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, balloon.get_damage(self_state.unit), false, ai.heavy_punch_ball_range)
			value += maxf(float(advantage["value"]), 0.25) * (1.0 if hit_count == 0 else 0.7)
			if hit_count == 0:
				purpose = String(advantage["purpose"])
			hit_count += 1
		if hit_count <= 0:
			continue
		# 气球飞行缓慢，预计爆炸位置只能粗糙估计，风险折扣后仍要高于统一收益线。
		var score := value * 0.72
		var ball_contact := _explosion_ball_contact(
			world, self_state, balloon, aim_direction, predicted_end)
		if ball_contact != null:
			var route := ai._evaluate_ball_skill_route(
				world, ball_contact.point, ball_contact.out_direction)
			if not String(route.get("purpose", "")).is_empty():
				# 气球爆点本身就不确定，正面球路收益按置信度打折后计入，风险由控制器统一扣一次。
				score += float(route["value"]) * 0.5 * ball_contact.confidence
				ball_contact.value_counted = true
				ball_contact.purpose = String(route["purpose"])
			var risk := world.assess_own_goal_risk(
				ball_contact, ai._own_goal_position(world), ai.team)
			if bool(risk.get("hard", false)):
				continue
		if score < AiController.SKILL_MIN_ADVANTAGE or score <= best_value:
			continue
		best = {
			"direction": aim_direction,
			"score": score,
			"purpose": purpose,
			"target_label": "气球预计爆点",
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"actual_ball_contact": ball_contact,
		}
		best_value = score
	if best.is_empty():
		return {"reason_code": "low_value", "reason_text": "气球预计爆点收益不足"}
	return best


## 气球自然爆炸对球的实际接触：按气球寿命预测球位置，球在爆心半径内时沿“爆心→球”径向击出。
## 气球会被墙体反弹，实际爆点可能偏离直线估计，因此置信度低；只用于软风险与诊断，
## 不据此硬禁常规干扰方向（硬风险仍由统一判定拒绝候选）。
func _explosion_ball_contact(
	world: WorldView, self_state: WorldView.UnitSnapshot, balloon: BalloonSkill,
	aim_direction: Vector2, predicted_end: Vector2
) -> ActualBallContact:
	if world.ball_attack_protected or balloon.get_ball_kick_speed(self_state.unit) <= 0.0:
		return null
	var ball_point := world.predict_ball_position(balloon.lifetime, 1.0)
	if predicted_end.distance_to(ball_point) > balloon.max_radius + world.ball_radius:
		return null
	var out_direction := ball_point - predicted_end
	if out_direction.is_zero_approx():
		out_direction = aim_direction
		if out_direction.is_zero_approx() and self_state.unit != null:
			out_direction = self_state.unit.facing
	return ActualBallContact.make(
		true, 0.45, ball_point, out_direction.normalized(),
		balloon.get_ball_kick_speed(self_state.unit), ActualBallContact.Kind.INCIDENTAL,
		ActualBallContact.Source.APPROXIMATION)
