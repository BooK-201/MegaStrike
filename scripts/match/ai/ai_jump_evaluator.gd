extends AiSkillEvaluator

## 由 AiController 拆出的独立技能决策器；参数、状态与日志仍由控制器统一持有。
## 尝试用跳跃越过阻挡：比较当前绕墙步行成本与跳跃落点到目标的剩余步行成本，
## 只有确实节省且超过现有收益门槛时才使用；短绕路不会仅因直线被挡就起跳。
## 提交的 direction 是相对施放者的落点向量，而不是只有方向的单位向量。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "跳跃"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无跳跃栏位"
	for slot in range(self_state.skills.size()):
		var jump := self_state.skills[slot] as JumpSkill
		if jump == null:
			continue
		has_slot = true
		var jump_name := jump.name if not jump.name.is_empty() else "跳跃"
		skill_name = jump_name
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_jump_option(world, self_state, jump)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_jump"))
			reason_text = String(option.get("reason_text", "跳跃收益不足"))
			continue
		var value: float = option["score"]
		var purpose := String(option.get("purpose", "机动占位"))
		ai._offer_skill(
			slot, option["direction"], jump_name, "越墙", purpose, value,
			"%s·%s(%.2f)" % [jump_name, purpose, value])
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择一次越墙跳跃：返回朝目标的方向或失败原因。
func _choose_jump_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, jump: JumpSkill
) -> Dictionary:
	if world.terrain == null:
		return {"reason_code": "no_terrain", "reason_text": "没有地形数据"}
	var target := ai.target_position
	var offset := target - self_state.position
	var current_distance := offset.length()
	var min_gain := maxf(ai.jump_min_gain, 0.0)
	var radius := self_state.body_radius
	if current_distance <= min_gain:
		return {"reason_code": "near_target", "reason_text": "离目标已经很近"}
	var current_walk := world.get_walk_cost(self_state.position, target, radius)
	if bool(current_walk.get("ok", false)) and bool(current_walk.get("direct", false)):
		return {"reason_code": "path_clear", "reason_text": "步行路线可达"}
	if (
		not bool(current_walk.get("ok", false))
		and String(current_walk.get("reason", "")) == "budget_exhausted"
	):
		return {"reason_code": "cost_budget", "reason_text": "绕行成本查询预算耗尽"}
	var cast_range := maxf(jump.cast_range, 0.0)
	if cast_range <= 0.0:
		return {"reason_code": "no_distance", "reason_text": "跳跃射程为零"}
	var desired_offset := offset.limit_length(cast_range)
	var desired_distance := desired_offset.length()
	if desired_distance <= 0.001:
		return {"reason_code": "no_landing", "reason_text": "找不到可站立落点"}
	var direction := desired_offset / desired_distance
	var landing := world.terrain.find_jump_landing(
		self_state.position, direction, desired_distance, radius, cast_range)
	if landing.distance_to(self_state.position) <= 0.001:
		return {"reason_code": "no_landing", "reason_text": "找不到可站立落点"}
	var landing_walk := world.get_walk_cost(landing, target, radius)
	if not bool(landing_walk.get("ok", false)):
		if String(landing_walk.get("reason", "")) == "budget_exhausted":
			return {"reason_code": "cost_budget", "reason_text": "绕行成本查询预算耗尽"}
		return {"reason_code": "landing_unreachable", "reason_text": "落点仍无法走到目标"}
	var gain := INF
	if bool(current_walk.get("ok", false)):
		gain = (
			float(current_walk.get("path_length", INF))
			- float(landing_walk.get("path_length", INF)))
	if gain < min_gain:
		return {"reason_code": "low_gain", "reason_text": "跳跃收益不足"}
	var advantage := ai._evaluate_positional_advantage(world, self_state, target, gain)
	return {
		"direction": landing - self_state.position,
		"score": float(advantage["value"]),
		"purpose": String(advantage["purpose"]),
	}
