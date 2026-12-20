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
			slot, ai._apply_aim_error(world, option["direction"], 0.65), skill_name,
			String(option.get("target_label", "敌群")), String(option.get("purpose", "干扰")),
			float(option["score"]),
			"礼花气球·%s(%.2f)" % [String(option.get("purpose", "干扰")), float(option["score"])],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)))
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
		# 估计自然爆炸点，预测不准的风险由下面的折扣承担。
		var predicted_end := self_state.position + direction * travel
		var value := 0.0
		var hit_count := 0
		var purpose := "干扰"
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			if other.position.distance_to(predicted_end) > balloon.max_radius + other.body_radius:
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, balloon.max_damage, false, ai.heavy_punch_ball_range)
			value += maxf(float(advantage["value"]), 0.25) * (1.0 if hit_count == 0 else 0.7)
			if hit_count == 0:
				purpose = String(advantage["purpose"])
			hit_count += 1
		if hit_count <= 0:
			continue
		# 气球飞行缓慢，预计爆炸位置只能粗糙估计，风险折扣后仍要高于统一收益线。
		var score := value * 0.72
		if score < AiController.SKILL_MIN_ADVANTAGE or score <= best_value:
			continue
		best = {
			"direction": direction,
			"score": score,
			"purpose": purpose,
			"target_label": "气球预计爆点",
			"floor": AiController.SKILL_MIN_ADVANTAGE,
		}
		best_value = score
	if best.is_empty():
		return {"reason_code": "low_value", "reason_text": "气球预计爆点收益不足"}
	return best
