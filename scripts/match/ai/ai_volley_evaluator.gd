extends AiSkillEvaluator

## 连射的 AI 评估：按多发总伤害估算打人收益，并完整结算该方向实际附带的球路收益与风险。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "连射"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无连射栏位"
	for slot in range(self_state.skills.size()):
		var volley := self_state.skills[slot] as VolleySkill
		if volley == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var volley_damage := volley.get_damage(self_state.unit) * float(maxi(volley.shot_count, 1)) * 0.6
		var option := ai._choose_projectile_target(
			world, self_state, volley.projectile_speed, volley.max_distance,
			SkillMissile.RADIUS, volley_damage, ai.missile_enemy_ball_range,
			volley.cooldown, 0.0, maxi(volley.shot_count, 1), "连射|%d" % slot,
			volley.get_ball_kick_speed(self_state.unit))
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有合适目标"))
			continue
		var heading: Vector2 = option["direction"]
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		var target_label := String(option["target_label"])
		var action_text := "连射·%s·%s(%.2f·命中%d%%)" % [
			purpose, target_label, value, roundi(float(option.get("hit_probability", 1.0)) * 100.0)]
		ai._offer_skill(
			slot, heading, skill_name,
			target_label, purpose, value, action_text, float(option["floor"]),
			String(option["target_kind"]) == "ball", false,
			option.get("actual_ball_contact") as ActualBallContact)
		ai._annotate_last_offer(option)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)
