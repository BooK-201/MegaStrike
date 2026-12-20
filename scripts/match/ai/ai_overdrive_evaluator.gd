extends AiSkillEvaluator

## 由 AiController 拆出的独立技能决策器；参数、状态与日志仍由控制器统一持有。
## 尝试用过载加速：热量足够、当前正在移动且目标较远时使用；效果结束后由 Unit 开始冷却。
## 不消耗热量的配置下，用于估算输出时长的上限。
const UNBOUNDED_DURATION_ESTIMATE := 10.0

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "过载加速"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无过载加速栏位"
	for slot in range(self_state.skills.size()):
		var overdrive := self_state.skills[slot] as OverdriveSkill
		if overdrive == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		if ai.intent.move_direction.is_zero_approx():
			reason_code = "standing"
			reason_text = "当前没有移动方向"
			continue
		var target_distance := self_state.position.distance_to(ai.target_position)
		if target_distance < maxf(ai.speed_boost_min_distance, 0.0):
			reason_code = "near_target"
			reason_text = "离目标较近"
			continue
		var multiplier := maxf(overdrive.speed_multiplier, 1.0)
		# 过载持续到当前热量耗尽：按现有热量与消耗速率估算可用时长，再把加速收益限制在该时长内。
		var heat := 0.0
		if slot < self_state.skill_heat.size():
			heat = maxf(self_state.skill_heat[slot], 0.0)
		var drain := maxf(overdrive.heat_drain_per_second, 0.0)
		var boost_duration := UNBOUNDED_DURATION_ESTIMATE if drain <= 0.0 else heat / drain
		var extra_distance := maxf(self_state.move_speed, 0.0) * (multiplier - 1.0) * boost_duration
		var distance_gain := minf(target_distance * (1.0 - 1.0 / multiplier), extra_distance)
		if distance_gain <= 0.001:
			reason_code = "no_gain"
			reason_text = "当前热量撑不起有效加速"
			continue
		var advantage := ai._evaluate_positional_advantage(
			world, self_state, ai.target_position, distance_gain)
		var value := float(advantage["value"])
		var purpose := String(advantage["purpose"])
		ai._offer_skill(
			slot, Vector2.ZERO, skill_name, "移动", purpose, value,
			"过载加速·%s(%.2f)" % [purpose, value])
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)
