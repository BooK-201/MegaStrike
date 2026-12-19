extends AiSkillEvaluator

## 爆裂飞弹的 AI 评估：分别比较击球路线收益与爆炸范围打人收益，取达到收益线的最优者。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "爆裂飞弹"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无爆裂飞弹栏位"
	for slot in range(self_state.skills.size()):
		var burst := self_state.skills[slot] as BurstMissileSkill
		if burst == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := ai._choose_projectile_target(
			world, self_state, burst.projectile_speed, burst.max_distance,
			SkillBurstMissile.RADIUS, burst.damage, ai.missile_enemy_ball_range,
			burst.cooldown, burst.explosion_radius, 1, "爆裂飞弹|%d" % slot)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有合适目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		var target_label := String(option["target_label"])
		var action_text := "爆裂飞弹·%s·%s(%.2f·命中%d%%)" % [
			purpose, target_label, value, roundi(float(option.get("hit_probability", 1.0)) * 100.0)]
		ai._offer_skill(
			slot, ai._apply_aim_error(world, option["direction"], 1.0), skill_name,
			target_label, purpose, value, action_text, float(option["floor"]),
			String(option["target_kind"]) == "ball")
		ai._annotate_last_offer(option)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)
