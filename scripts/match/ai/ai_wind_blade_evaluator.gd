extends AiSkillEvaluator

## 风刃：按直线穿透路径评分，命中路径上多个敌人时依次折减叠加；
## 只接受不会被墙/屏障挡住且达到收益线的方向，不因为会穿过第一个敌人而停下来。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "风刃"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无风刃栏位"
	for slot in range(self_state.skills.size()):
		var blade := self_state.skills[slot] as WindBladeSkill
		if blade == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_wind_blade_option(world, self_state, blade, slot)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有可命中的风刃路径"))
			continue
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "穿刺压制"))
		var target_label := String(option.get("target_label", "敌"))
		var heading: Vector2 = option["direction"]
		ai._offer_skill(
			slot, heading, skill_name, target_label, purpose, value,
			"风刃·%s·%s(%.2f)" % [purpose, target_label, value],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
			false, false, option.get("actual_ball_contact") as ActualBallContact)
		ai._annotate_last_offer(option)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


func _choose_wind_blade_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, blade: WindBladeSkill, slot: int
) -> Dictionary:
	var speed := maxf(blade.projectile_speed, 1.0)
	var max_distance := maxf(blade.max_distance, 0.0)
	if max_distance <= 0.0:
		return {"reason_code": "no_range", "reason_text": "风刃没有有效射程"}
	var best := {}
	var best_value := -INF
	for primary in world.units:
		if primary.team == ai.team or primary.unit == ai.unit or primary.invulnerable:
			continue
		var distance := self_state.position.distance_to(primary.position)
		if distance > max_distance:
			continue
		var travel_time := distance / speed
		var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
		var predicted := primary.position + primary.velocity * travel_time * velocity_scale
		for _iteration in range(2):
			travel_time = self_state.position.distance_to(predicted) / speed
			predicted = primary.position + primary.velocity * travel_time * velocity_scale
		var offset := predicted - self_state.position
		if offset.length() <= 0.1 or offset.length() > max_distance:
			continue
		var direction := offset.normalized()
		var end := self_state.position + direction * max_distance
		if not world.has_ball_line(self_state.position, predicted):
			continue
		var gross := 0.0
		var hit_count := 0
		var purpose := "穿刺压制"
		var target_label := "敌"
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			var other_predicted := other.position + other.velocity * travel_time * velocity_scale
			var other_distance := self_state.position.distance_to(other_predicted)
			if other_distance > max_distance + other.body_radius:
				continue
			if not ai._segment_hits_circle(
				self_state.position, end, other_predicted,
				other.body_radius + blade.projectile_radius):
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, blade.get_damage(self_state.unit), true, ai.heavy_punch_ball_range)
			gross += float(advantage["value"]) * (1.0 if hit_count == 0 else 0.65)
			if hit_count == 0:
				purpose = String(advantage["purpose"])
				target_label = "敌·%s" % (other.unit.display_name if other.unit != null else "")
			hit_count += 1
		if hit_count <= 0:
			continue
		var assessment := ai._assess_projectile_shot(
			world, self_state, "风刃|%d|%d" % [slot, primary.unit.get_instance_id()],
			direction, maxf(travel_time, 0.05), offset.length(),
			primary.velocity.length(), primary.body_radius,
			blade.projectile_radius, 0.0, 1, false, blade.cooldown)
		# 射线命中、球路与实际球接触统一使用 assessment 已叠加误差的最终方向，不再二次叠加。
		var heading: Vector2 = assessment["direction"]
		var ball_contact := ai._line_ball_contact(
			world, self_state.position, heading, max_distance,
			blade.projectile_radius, blade.get_ball_kick_speed(self_state.unit), travel_time, velocity_scale,
			ActualBallContact.Kind.INCIDENTAL, false)
		if ball_contact != null:
			var route := ai._evaluate_ball_skill_route(world, ball_contact.point, heading)
			if not String(route["purpose"]).is_empty():
				gross += float(route["value"]) * 0.65
				ball_contact.value_counted = true
				ball_contact.purpose = String(route["purpose"])
				if target_label == "敌":
					target_label = "敌+球"
		var value := gross * float(assessment["probability"]) - float(assessment["cost"])
		if value <= best_value:
			continue
		best = {
			"direction": heading,
			"score": value,
			"purpose": purpose,
			"target_label": target_label,
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"hit_probability": float(assessment["probability"]),
			"gross_score": gross,
			"cooldown_cost": float(assessment["cost"]),
			"angle_error": float(assessment["angle_error"]),
			"actual_ball_contact": ball_contact,
		}
		best_value = value
	if best.is_empty():
		return {"reason_code": "low_value", "reason_text": "没有达到收益线的风刃路径"}
	return best
