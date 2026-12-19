extends AiSkillEvaluator

## 飞弹的 AI 评估：分别比较“击球形成射门/推进/解围”和“打人取得伤害/干扰收益”，
## 只提交达到收益线的最优方案；不因为还能碰到球就发射，也不再强制目标贴着球。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	if not has_skill(self_state):
		ai._clear_skill_decision("飞弹")
		return
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无飞弹栏位"
	for slot in range(self_state.skills.size()):
		var missile := self_state.skills[slot] as MissileSkill
		if missile == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := ai._choose_projectile_target(
			world, self_state, missile.projectile_speed, missile.max_distance,
			SkillMissile.RADIUS, missile.damage, ai.missile_enemy_ball_range,
			missile.cooldown, 0.0, 1, "飞弹|%d" % slot)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有合适目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		var target_label := String(option["target_label"])
		var action_text := "飞弹·%s·%s(%.2f·命中%d%%)" % [
			purpose, target_label, value, roundi(float(option.get("hit_probability", 1.0)) * 100.0)]
		ai._offer_skill(
			slot, ai._apply_aim_error(world, option["direction"], 1.0), "飞弹",
			target_label, purpose, value, action_text, float(option["floor"]),
			String(option["target_kind"]) == "ball")
		ai._annotate_last_offer(option)
		return
	if not has_slot:
		ai._clear_skill_decision("飞弹")
		return
	ai._report_skill_decision(world, "飞弹", false, "", 0.0, 0.0, reason_code, reason_text)


## 当前单位是否装备了至少一个飞弹栏位。
func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is MissileSkill:
			return true
	return false
