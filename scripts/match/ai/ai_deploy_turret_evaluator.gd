extends AiSkillEvaluator

## 由 AiController 拆出的独立技能决策器；参数、状态与日志仍由控制器统一持有。
## 尝试召唤炮台：没有达到同时存在上限、且在当前移动目标方向上有合法落点时布置。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "召唤炮台"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无召唤炮台栏位"
	for slot in range(self_state.skills.size()):
		var deploy := self_state.skills[slot] as DeployTurretSkill
		if deploy == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var direction := ai.target_position - self_state.position
		if direction.is_zero_approx():
			direction = Vector2(ai._attack_sign(), 0.0)
		var placement := deploy.find_deploy_position(ai.unit, direction)
		if placement.is_empty():
			reason_code = "no_space"
			reason_text = "召唤方向上没有可站立位置"
			continue
		var distance: float = placement["distance"]
		var placement_position: Vector2 = placement["position"]
		var field_width := maxf(world.field_bounds.size.x, 1.0)
		var ball_distance := placement_position.distance_to(world.ball_position)
		var attack_distance := placement_position.distance_to(ai._attack_goal_position(world))
		var own_distance := placement_position.distance_to(ai._own_goal_position(world))
		var value := 0.55
		value += clampf(1.0 - ball_distance / maxf(field_width * 0.25, 1.0), 0.0, 1.0) * 0.35
		value += clampf(1.0 - attack_distance / maxf(field_width * 0.5, 1.0), 0.0, 1.0) * 0.35
		var purpose := "布置火力"
		if ball_distance <= field_width * 0.25:
			purpose = "封锁球路"
		elif attack_distance <= field_width * 0.5:
			purpose = "压制防线"
		if ai.role == AiController.Role.GOALKEEPER and own_distance <= field_width * 0.35:
			value += clampf(1.0 - own_distance / maxf(field_width * 0.35, 1.0), 0.0, 1.0) * 0.3
			purpose = "保护球门"
		ai._offer_skill(
			slot, placement["direction"], skill_name, "布置", purpose, value,
			"召唤炮台·%s(%.2f)" % [purpose, value])
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)
