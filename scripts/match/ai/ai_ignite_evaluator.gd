extends AiSkillEvaluator

## 点火：按射弹初速、减速与飞行时间估计命中，只对未带灼伤的敌人评估；
## 冰冻目标会抵消灼伤，因此跳过，避免把负面状态送给对手。收益包含直接伤害与持续伤害。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "点火"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无点火栏位"
	for slot in range(self_state.skills.size()):
		var ignite := self_state.skills[slot] as IgniteSkill
		if ignite == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_ignite_target(world, self_state, ignite, slot)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有值得施加灼伤的敌人"))
			continue
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "灼伤压制"))
		var target_label := String(option.get("target_label", "敌"))
		var heading: Vector2 = option["direction"]
		ai._offer_skill(
			slot, heading, skill_name, target_label, purpose, value,
			"点火·%s·%s(%.2f)" % [purpose, target_label, value],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
			false, false, option.get("actual_ball_contact") as ActualBallContact)
		ai._annotate_last_offer(option)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


func _choose_ignite_target(
	world: WorldView, self_state: WorldView.UnitSnapshot, ignite: IgniteSkill, slot: int
) -> Dictionary:
	var max_travel := ignite.get_max_travel_distance()
	if ignite.projectile_speed <= 0.0 or max_travel <= 0.0 or ignite.max_duration <= 0.0:
		return {"reason_code": "no_range", "reason_text": "点火没有有效射程"}
	var best := {}
	var best_value := -INF
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if other.frozen or other.burning:
			continue
		var initial_distance := self_state.position.distance_to(other.position)
		if initial_distance > max_travel:
			continue
		# 用技能自身的初速、减速与最长持续时间换算平均速度，避免改动减速后 AI 仍按旧估算预判。
		var average_speed := maxf(ignite.get_average_speed(), 1.0)
		var travel_time := clampf(initial_distance / average_speed, 0.05, ignite.max_duration)
		var predicted := other.position + other.velocity * travel_time * velocity_scale
		for _iteration in range(2):
			travel_time = clampf(self_state.position.distance_to(predicted) / average_speed, 0.05, ignite.max_duration)
			predicted = other.position + other.velocity * travel_time * velocity_scale
		var offset := predicted - self_state.position
		var distance := offset.length()
		if distance <= 0.1 or distance > max_travel:
			continue
		var direction := offset / distance
		if not world.has_ball_line(self_state.position, predicted):
			continue
		var gross_damage := ignite.get_damage(self_state.unit) + ignite.get_damage_over_time() * 0.7
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, gross_damage, true, ai.heavy_punch_ball_range)
		var gross := float(advantage["value"])
		if not other.frozen:
			gross += 0.22
		var assessment := ai._assess_projectile_shot(
			world, self_state, "点火|%d|%d" % [slot, other.unit.get_instance_id()],
			direction, travel_time, distance, other.velocity.length(),
			other.body_radius, ignite.projectile_radius, 0.0, 1, false, ignite.cooldown)
		# 最终方向只取 assessment 已叠加误差的结果；点火射弹沿该方向击球，附带球路收益在此结算。
		var heading: Vector2 = assessment["direction"]
		var ball_contact := ai._line_ball_contact(
			world, self_state.position, heading, max_travel,
			ignite.projectile_radius, ignite.get_ball_kick_speed(self_state.unit),
			maxf(travel_time, 0.05), velocity_scale,
			ActualBallContact.Kind.INCIDENTAL, false)
		if ball_contact != null:
			var route := ai._evaluate_ball_skill_route(world, ball_contact.point, heading)
			if not String(route["purpose"]).is_empty():
				gross += float(route["value"]) * 0.65
				ball_contact.value_counted = true
				ball_contact.purpose = String(route["purpose"])
		var value := gross * float(assessment["probability"]) - float(assessment["cost"])
		if value <= best_value:
			continue
		best = {
			"direction": heading,
			"score": value,
			"purpose": String(advantage["purpose"]),
			"target_label": "敌·%s" % (other.unit.display_name if other.unit != null else ""),
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"hit_probability": float(assessment["probability"]),
			"gross_score": gross,
			"cooldown_cost": float(assessment["cost"]),
			"angle_error": float(assessment["angle_error"]),
			"actual_ball_contact": ball_contact,
		}
		best_value = value
	if best.is_empty():
		return {"reason_code": "low_value", "reason_text": "没有达到收益线的点火目标"}
	return best
