extends AiSkillEvaluator

## 盾击的 AI 评估：用“挡球屏障 + 短突进”保护球门或抢到球路，比较挡球威胁收益与位移占到位的收益。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "盾击"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无盾击栏位"
	for slot in range(self_state.skills.size()):
		var bash := self_state.skills[slot] as ShieldBashSkill
		if bash == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_shield_bash_option(world, self_state, bash)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有可盾击接近的目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "挡球保护"))
		var action_text := "盾击·%s(%.2f)" % [purpose, value]
		ai._offer_skill(slot, option["direction"], skill_name, "球路", purpose, value, action_text)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择盾击方向：球在冲刺距离内且未被普通攻击覆盖时朝球冲刺，收益由挡球威胁/占位收益决定。
func _choose_shield_bash_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, bash: ShieldBashSkill
) -> Dictionary:
	var dash := bash.get_dash_distance()
	if dash <= 0.0:
		return {"reason_code": "no_range", "reason_text": "盾击距离为零"}
	var offset := world.ball_position - self_state.position
	var distance := offset.length()
	var attack_radius := maxf(self_state.attack_radius, 0.0)
	if distance <= attack_radius:
		return {"reason_code": "too_close", "reason_text": "球已在攻击范围"}
	if distance > dash + attack_radius:
		return {"reason_code": "too_far", "reason_text": "球超出盾击距离"}
	if not _can_fly_kick_line(world, self_state.position, world.ball_position):
		return {"reason_code": "blocked", "reason_text": "盾击路线被地形挡住"}
	var direction := offset / distance
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var own_goal := ai._own_goal_position(world)
	var danger := clampf(
		1.0 - world.ball_position.distance_to(own_goal) / maxf(field_width * 0.45, 1.0), 0.0, 1.0)
	var moving_to_own_goal := (
		world.ball_velocity.length_squared() > 1.0
		and world.ball_velocity.dot(own_goal - world.ball_position) > 0.0
	)
	var threat_value := 0.55 + danger * 0.55
	if moving_to_own_goal:
		threat_value += 0.25
	var travel := minf(dash, maxf(distance - attack_radius, 0.0))
	var positional := ai._evaluate_positional_advantage(
		world, self_state, world.ball_position, travel)
	var positional_value := float(positional["value"])
	var purpose := "挡球保护"
	var value := threat_value
	if positional_value > threat_value:
		value = positional_value
		purpose = String(positional["purpose"])
	return {"direction": direction, "score": value, "purpose": purpose}
