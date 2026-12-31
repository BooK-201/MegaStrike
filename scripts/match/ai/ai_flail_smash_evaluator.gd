extends AiSkillEvaluator

## 摆锤击的 AI 评估：每个最终方向完整结算圆形命中区的球与敌人收益，
## 打人方向上若圆形同时覆盖球，附带击球收益与风险也计入该候选。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "摆锤击"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无摆锤击栏位"
	for slot in range(self_state.skills.size()):
		var flail := self_state.skills[slot] as FlailSmashSkill
		if flail == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_flail_smash_option(world, self_state, flail)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "摆锤范围内没有可攻击目标"))
			continue
		var heading: Vector2 = option["direction"]
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "范围压制"))
		var target_label := String(option.get("target_label", "目标"))
		var action_text := "摆锤击·%s·%s(%.2f)" % [purpose, target_label, value]
		ai._offer_skill(
			slot, heading, skill_name,
			target_label, purpose, value, action_text, float(option["floor"]),
			bool(option.get("ball_contact", false)), false,
			option.get("actual_ball_contact") as ActualBallContact,
			option.get("contributions", []))
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 摆锤击带近战词条，冲撞期间仍可评估并正常释放。
func has_melee_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is FlailSmashSkill:
			return true
	return false


## 选择摆锤击方向：圆形中心固定在自身前方 体型半径 × 体型距离倍率 处；每个方向完整结算圆形内的球与敌人。
## 候选方向先叠加一次瞄准误差，命中判定、球路判断与最终提交都用这一份方向。
func _choose_flail_smash_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, flail: FlailSmashSkill
) -> Dictionary:
	var body_radius := self_state.body_radius
	var hit_radius := flail.get_hit_radius(body_radius)
	if hit_radius <= 0.0:
		return {"reason_code": "no_range", "reason_text": "摆锤击没有有效范围"}
	var lead := maxf(flail.windup_time, 0.0) * clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var best := {}
	var best_weighted := -INF
	var saw_target := false

	var predicted_ball := world.predict_ball_position(lead, velocity_scale)
	var ball_offset := predicted_ball - self_state.position
	if ball_offset.length() > 0.001:
		var ball_direction := ball_offset.normalized()
		var ball_center := flail.get_hit_center(self_state.position, ball_direction, body_radius)
		if predicted_ball.distance_to(ball_center) <= hit_radius + world.ball_radius:
			saw_target = true
			var heading := ai._apply_aim_error(world, ball_direction, 1.0)
			var hit_center := flail.get_hit_center(self_state.position, heading, body_radius)
			if predicted_ball.distance_to(hit_center) <= hit_radius + world.ball_radius:
				var route := ai._evaluate_ball_skill_route(world, predicted_ball, heading)
				var route_value := float(route["value"])
				if not String(route["purpose"]).is_empty():
					var enemy_value := 0.0
					var enemy_contributions: Array = []
					for other in world.units:
						if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
							continue
						var predicted := other.position + other.velocity * lead
						if predicted.distance_to(hit_center) > hit_radius + other.body_radius:
							continue
						var advantage := ai._evaluate_enemy_skill_advantage(
							world, other, flail.get_damage(self_state.unit), true, ai.heavy_punch_ball_range)
						var advantage_value := float(advantage["value"]) * 0.6
						enemy_value += advantage_value
						enemy_contributions.append({
							"purpose": String(advantage["purpose"]), "value": advantage_value})
					var gross := route_value + enemy_value
					var contributions: Array = [{
						"purpose": String(route["purpose"]), "value": route_value}]
					contributions.append_array(enemy_contributions)
					var candidate_weighted := ai.get_personality_weighted_value(
						String(route["purpose"]), "摆锤击", gross, contributions)
					if gross >= ball_floor and candidate_weighted > best_weighted:
						var contact := ActualBallContact.make(
							true, 1.0, predicted_ball, heading, flail.get_ball_kick_speed(self_state.unit),
							ActualBallContact.Kind.PRIMARY,
							ActualBallContact.Source.AREA_SWEEP, true)
						contact.purpose = String(route["purpose"])
						best = {
							"direction": heading,
							"score": gross,
							"purpose": String(route["purpose"]),
							"target_label": "球" if enemy_value <= 0.0 else "球+敌",
							"floor": ball_floor,
							"ball_contact": true,
							"ball_value": route_value,
							"enemy_value": enemy_value,
							"actual_ball_contact": contact,
							"contributions": contributions,
						}
						best_weighted = candidate_weighted

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var predicted := other.position + other.velocity * lead
		var offset := predicted - self_state.position
		if offset.length() <= 0.001:
			continue
		var direction := offset.normalized()
		var center := flail.get_hit_center(self_state.position, direction, body_radius)
		if predicted.distance_to(center) > hit_radius + other.body_radius:
			continue
		saw_target = true
		var heading := ai._apply_aim_error(world, direction, 1.0)
		var hit_center := flail.get_hit_center(self_state.position, heading, body_radius)
		if predicted.distance_to(hit_center) > hit_radius + other.body_radius:
			continue
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, flail.get_damage(self_state.unit), true, ai.heavy_punch_ball_range)
		var gross := float(advantage["value"])
		var contact: ActualBallContact = null
		var ball_value := 0.0
		var contributions: Array = [{
			"purpose": String(advantage["purpose"]), "value": float(advantage["value"])}]
		if not world.ball_attack_protected \
				and predicted_ball.distance_to(hit_center) <= hit_radius + world.ball_radius:
			var route := ai._evaluate_ball_skill_route(world, predicted_ball, heading)
			ball_value = float(route["value"])
			gross += ball_value
			if not String(route["purpose"]).is_empty() and ball_value > 0.0:
				contributions.append({
					"purpose": String(route["purpose"]), "value": ball_value})
			contact = ActualBallContact.make(
				true, 1.0, predicted_ball, heading, flail.get_ball_kick_speed(self_state.unit),
				ActualBallContact.Kind.INCIDENTAL,
				ActualBallContact.Source.AREA_SWEEP, true)
			contact.purpose = String(route["purpose"])
		if gross < AiController.SKILL_MIN_ADVANTAGE:
			continue
		var candidate_weighted := ai.get_personality_weighted_value(
			String(advantage["purpose"]), "摆锤击", gross, contributions)
		if candidate_weighted <= best_weighted:
			continue
		best = {
			"direction": heading,
			"score": gross,
			"purpose": String(advantage["purpose"]),
			"target_label": "敌" if contact == null else "敌+球",
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"ball_contact": false,
			"ball_value": ball_value,
			"enemy_value": float(advantage["value"]),
			"actual_ball_contact": contact,
			"contributions": contributions,
		}
		best_weighted = candidate_weighted

	if best.is_empty():
		if saw_target:
			return {"reason_code": "low_value", "reason_text": "摆锤范围内目标收益不足"}
		return {"reason_code": "no_target", "reason_text": "摆锤范围内没有可攻击目标"}
	return best
