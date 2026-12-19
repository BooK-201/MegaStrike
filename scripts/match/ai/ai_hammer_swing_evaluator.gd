extends AiSkillEvaluator

## 重锤挥击的 AI 评估：比较扇形内“击球路线收益”和中多个敌人的总收益，取达标的最优方案。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "重锤挥击"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无重锤挥击栏位"
	for slot in range(self_state.skills.size()):
		var swing := self_state.skills[slot] as HammerSwingSkill
		if swing == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_hammer_swing_option(world, self_state, swing)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "扇形内没有可攻击目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "范围压制"))
		var target_label := String(option.get("target_label", "目标"))
		var action_text := "重锤挥击·%s·%s(%.2f)" % [purpose, target_label, value]
		ai._offer_skill(
			slot, ai._apply_aim_error(world, option["direction"], 1.0), skill_name,
			target_label, purpose, value, action_text, float(option["floor"]),
			bool(option.get("ball_contact", false)))
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 重锤挥击带近战词条，冲撞期间仍可评估并正常释放。
func has_melee_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is HammerSwingSkill:
			return true
	return false


## 选择重锤挥击方向：分别计算球路收益与各敌人收益，取达到各自收益线的最优者。
func _choose_hammer_swing_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, swing: HammerSwingSkill
) -> Dictionary:
	var reach := maxf(swing.reach, 0.0)
	var half_angle := swing.get_half_angle()
	if reach <= 0.0 or half_angle <= 0.0:
		return {"reason_code": "no_range", "reason_text": "重锤挥击没有有效范围"}
	var lead := maxf(swing.windup_time, 0.0) * clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var best := {}
	var best_value := -INF
	var saw_target := false

	var predicted_ball := world.predict_ball_position(lead, velocity_scale)
	var ball_offset := predicted_ball - self_state.position
	if ball_offset.length() > 0.001 and ball_offset.length() <= reach + world.ball_radius:
		var ball_direction := ball_offset.normalized()
		if _point_in_fan(ball_offset, world.ball_radius, reach, ball_direction, half_angle):
			saw_target = true
			var route := ai._evaluate_ball_skill_route(world, predicted_ball, ball_direction)
			var route_value := float(route["value"])
			if not String(route["purpose"]).is_empty() and route_value >= ball_floor and route_value > best_value:
				best = {
					"direction": ball_direction,
					"score": route_value,
					"purpose": String(route["purpose"]),
					"target_label": "球",
					"floor": ball_floor,
					"ball_contact": true,
				}
				best_value = route_value

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var predicted := other.position + other.velocity * lead
		var offset := predicted - self_state.position
		if offset.length() <= 0.001:
			continue
		var direction := offset.normalized()
		if not _point_in_fan(offset, other.body_radius, reach, direction, half_angle):
			continue
		saw_target = true
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, swing.damage, true, ai.heavy_punch_ball_range)
		var value := float(advantage["value"])
		if value < AiController.SKILL_MIN_ADVANTAGE or value <= best_value:
			continue
		best = {
			"direction": direction,
			"score": value,
			"purpose": String(advantage["purpose"]),
			"target_label": "敌",
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"ball_contact": false,
		}
		best_value = value

	if best.is_empty():
		if saw_target:
			return {"reason_code": "low_value", "reason_text": "扇形内目标收益不足"}
		return {"reason_code": "no_target", "reason_text": "扇形内没有可攻击目标"}
	return best


## 目标圆是否落在以 origin 为顶点、朝 direction 的扇形内；与 SkillArea 的扇形判定一致。
func _point_in_fan(
	offset: Vector2, target_radius: float, reach: float, direction: Vector2, half_angle: float
) -> bool:
	var distance := offset.length()
	if distance - maxf(target_radius, 0.0) > reach:
		return false
	if distance <= maxf(target_radius, 0.0) + 0.001:
		return true
	if half_angle >= PI:
		return true
	var angular_margin := asin(clampf(maxf(target_radius, 0.0) / distance, 0.0, 1.0))
	return offset.dot(direction) / distance >= cos(half_angle + angular_margin)
