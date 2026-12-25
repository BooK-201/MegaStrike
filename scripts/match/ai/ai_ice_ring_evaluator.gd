extends AiSkillEvaluator

## 寒冰环：预测投掷飞行时间后的敌人位置，寻找落地脉冲能覆盖最多有效敌人的落点。
## 落地脉冲带一次轻攻击与一次冰冻，后续脉冲无控制效果；灼伤中的敌人会抵消冰冻，因此不计入覆盖。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "寒冰环"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无寒冰环栏位"
	for slot in range(self_state.skills.size()):
		var ring := self_state.skills[slot] as IceRingSkill
		if ring == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_ice_ring_option(world, self_state, ring)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "环内没有值得冰冻的有效敌人"))
			continue
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		var target_label := String(option["target_label"])
		ai._offer_skill(
			slot, option["direction"], skill_name,
			target_label, purpose, value,
			"寒冰环·%s·%s(%.2f)" % [purpose, target_label, value],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
			false, false, option.get("actual_ball_contact") as ActualBallContact)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


func _choose_ice_ring_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, ring: IceRingSkill
) -> Dictionary:
	var cast_range := maxf(ring.cast_range, 0.0)
	var hit_radius := maxf(ring.ring_radius, 0.0)
	if cast_range <= 0.0 or hit_radius <= 0.0:
		return {"reason_code": "no_range", "reason_text": "寒冰环没有有效范围"}
	var best := {}
	var best_value := -INF
	for anchor in world.units:
		if anchor.team == ai.team or anchor.unit == ai.unit or anchor.invulnerable:
			continue
		var lead := minf(cast_range / maxf(ring.throw_speed, 1.0), 0.8)
		lead *= clampf(1.0 - ai.prediction_error, 0.0, 1.0)
		var anchor_predicted := anchor.position + anchor.velocity * lead
		var offset := (anchor_predicted - self_state.position).limit_length(cast_range)
		if offset.length() <= 0.5:
			continue
		# 按最终施放方向（含瞄准误差）确定落点；敌人覆盖、球路收益与风险都按同一落点结算。
		var aim_offset := ai._apply_aim_error(world, offset, 0.85).limit_length(cast_range)
		var landing := self_state.position + aim_offset
		var value := 0.0
		var hit_count := 0
		var purpose := "范围冰冻"
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable or other.burning:
				continue
			var predicted := other.position + other.velocity * lead
			if predicted.distance_to(landing) > hit_radius + other.body_radius:
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, ring.get_damage(self_state.unit), false, ai.heavy_punch_ball_range)
			var target_value := 0.28 + float(advantage["value"]) * 0.6
			target_value += 0.08 if not other.frozen else 0.03
			value += target_value * (1.0 if hit_count == 0 else 0.65)
			hit_count += 1
		if hit_count <= 0:
			continue
		if hit_count >= 2:
			value += 0.18
			purpose = "范围压制"
		var field_width := maxf(world.field_bounds.size.x, 1.0)
		if landing.distance_to(ai._own_goal_position(world)) <= field_width * 0.34:
			value += 0.18
			purpose = "保护球门"
		var ball_contact := _landing_ball_contact(world, self_state, ring, landing)
		if ball_contact != null:
			var route := ai._evaluate_ball_skill_route(
				world, ball_contact.point, ball_contact.out_direction)
			if not String(route.get("purpose", "")).is_empty():
				value += float(route["value"]) * 0.65
				ball_contact.value_counted = true
				ball_contact.purpose = String(route["purpose"])
			var risk := world.assess_own_goal_risk(
				ball_contact, ai._own_goal_position(world), ai.team)
			if bool(risk.get("hard", false)):
				continue
		var floor := maxf(AiController.SKILL_MIN_ADVANTAGE, 0.0)
		if value < floor or value <= best_value:
			continue
		best = {
			"direction": aim_offset,
			"score": value,
			"purpose": purpose,
			"target_label": "落点",
			"floor": floor,
			"actual_ball_contact": ball_contact,
		}
		best_value = value
	if best.is_empty():
		return {"reason_code": "low_value", "reason_text": "寒冰环覆盖收益不足"}
	return best


## 落地脉冲对球的实际接触：按投掷飞行时间预测球位置，球在环内时沿“环心→球”径向击出。
## 飞行时间只按直线距离估算，球路仍可能受墙体与二次碰撞影响，因此置信度随飞行时间下降。
func _landing_ball_contact(
	world: WorldView, self_state: WorldView.UnitSnapshot,
	ring: IceRingSkill, landing: Vector2
) -> ActualBallContact:
	if world.ball_attack_protected or ring.get_ball_kick_speed(self_state.unit) <= 0.0:
		return null
	var flight_time := landing.distance_to(self_state.position) / maxf(ring.throw_speed, 1.0)
	var ball_point := world.predict_ball_position(flight_time, 1.0)
	if landing.distance_to(ball_point) > ring.ring_radius + world.ball_radius:
		return null
	var out_direction := ball_point - landing
	if out_direction.is_zero_approx() and self_state.unit != null:
		out_direction = self_state.unit.facing
	var confidence := clampf(0.68 - flight_time * 0.25, 0.4, 0.68)
	return ActualBallContact.make(
		true, confidence, ball_point, out_direction.normalized(),
		ring.get_ball_kick_speed(self_state.unit), ActualBallContact.Kind.INCIDENTAL,
		ActualBallContact.Source.APPROXIMATION)
