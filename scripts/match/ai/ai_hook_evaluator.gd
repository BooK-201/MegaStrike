extends AiSkillEvaluator

## 钩子的 AI 评估：把球钩回身前形成射门/推进，或把敌方角色拉离球门方向并造成伤害。
## 两种用途分别按“击球路线收益”与“对敌收益”评分，不再因为目标贴近球或仅仅够得着而出手。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "钩子"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无钩子栏位"
	for slot in range(self_state.skills.size()):
		var hook := self_state.skills[slot] as HookSkill
		if hook == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_hook_option(world, self_state, hook)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有可勾目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "拉拽干扰"))
		var target_label := String(option.get("target_label", "目标"))
		var action_text := "钩子·%s·%s(%.2f)" % [purpose, target_label, value]
		ai._offer_skill(
			slot, ai._apply_aim_error(world, option["direction"], 1.0), skill_name,
			target_label, purpose, value, action_text, float(option["floor"]),
			bool(option.get("ball_contact", false)))
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择钩子目标：球（把球拉向前场并形成射门/推进）或敌方角色（拉离球门方向并伤害/干扰）。
func _choose_hook_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, hook: HookSkill
) -> Dictionary:
	var reach := hook.get_max_reach()
	if reach <= 0.0:
		return {"reason_code": "no_range", "reason_text": "钩子没有有效射程"}
	var attack_sign := ai._attack_sign()
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var best := {}
	var best_value := -INF
	var reason_code := "no_target"
	var reason_text := "没有可勾目标"
	var saw_target := false

	var ball_offset := world.ball_position - self_state.position
	var ball_distance := ball_offset.length()
	if ball_distance > 0.001 and ball_distance <= reach:
		if (self_state.position.x - world.ball_position.x) * attack_sign > 0.0:
			if world.has_ball_line(self_state.position, world.ball_position):
				var ball_direction := -ball_offset / ball_distance
				var route := ai._evaluate_ball_skill_route(world, world.ball_position, ball_direction)
				var route_value := float(route["value"])
				if not String(route["purpose"]).is_empty():
					saw_target = true
					if route_value >= ball_floor:
						best = {
							"direction": ball_offset / ball_distance,
							"score": route_value,
							"purpose": String(route["purpose"]),
							"target_label": "球",
							"floor": ball_floor,
							"ball_contact": true,
						}
						best_value = route_value
			else:
				reason_code = "blocked"
				reason_text = "线路被地形挡住"
		else:
			reason_code = "behind_ball"
			reason_text = "自己不在球的前方"

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var offset := other.position - self_state.position
		var distance := offset.length()
		if distance <= 0.001 or distance > reach:
			continue
		# 自己比目标更靠近对方球门时，把目标拉回来才会使其远离本方球门、破坏其进攻位置。
		if (self_state.position.x - other.position.x) * attack_sign <= 0.0:
			continue
		if not world.has_ball_line(self_state.position, other.position):
			continue
		saw_target = true
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, hook.damage, true, ai.missile_enemy_ball_range)
		var value := float(advantage["value"])
		if value < AiController.SKILL_MIN_ADVANTAGE or value <= best_value:
			continue
		best = {
			"direction": offset / distance,
			"score": value,
			"purpose": String(advantage["purpose"]),
			"target_label": "敌",
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"ball_contact": false,
		}
		best_value = value

	if best.is_empty():
		if saw_target:
			return {"reason_code": "low_value", "reason_text": "拉拽目标收益不足"}
		return {"reason_code": reason_code, "reason_text": reason_text}
	return best
