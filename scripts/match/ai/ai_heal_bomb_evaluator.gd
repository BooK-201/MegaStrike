extends AiSkillEvaluator

## 治疗弹：只在有队友明显失血时考虑；选择预计治疗收益最高的队友，
## 收益同时看本次可回复的生命值与目标的最大生命缺口。AI 传入指向目标的原始向量，
## 让技能沿用“离指定点最近的队友”规则，与玩家选最近鼠标队友完全一致。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "治疗弹"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无治疗弹栏位"
	for slot in range(self_state.skills.size()):
		var bomb := self_state.skills[slot] as HealBombSkill
		if bomb == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_heal_target(world, self_state, bomb)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_patient"))
			reason_text = String(option.get("reason_text", "没有明显失血的队友"))
			continue
		var value := float(option["score"])
		var target_label := String(option["target_label"])
		ai._offer_skill(
			slot, option["direction"], skill_name, target_label, "治疗支援", value,
			"治疗弹·治疗支援·%s(%.2f)" % [target_label, value],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)))
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


func _choose_heal_target(
	world: WorldView, self_state: WorldView.UnitSnapshot, bomb: HealBombSkill
) -> Dictionary:
	if bomb.heal_amount <= 0.0 or bomb.projectile_speed <= 0.0:
		return {"reason_code": "no_effect", "reason_text": "治疗弹没有有效治疗量或弹速"}
	var best := {}
	var best_value := -INF
	for other in world.units:
		if other.team != ai.team or other.unit == ai.unit or other.unit == null:
			continue
		var missing := maxf(other.max_health - other.health, 0.0)
		if missing < 5.0:
			continue
		var offset := other.position - self_state.position
		if offset.length() <= 0.1:
			continue
		var healed := minf(missing, maxf(bomb.heal_amount, 0.0))
		var value := clampf(healed / maxf(bomb.heal_amount, 1.0), 0.0, 1.0) * 1.15
		value += clampf(missing / maxf(other.max_health, 1.0), 0.0, 1.0) * 0.75
		if other.unit.display_name == (ai.unit.display_name if ai.unit != null else ""):
			value += 0.02
		var floor := AiController.SKILL_MIN_ADVANTAGE
		if value < floor or value <= best_value:
			continue
		best = {
			"direction": offset,
			"score": value,
			"target_label": "队友·%s" % other.unit.display_name,
			"floor": floor,
		}
		best_value = value
	if best.is_empty():
		return {"reason_code": "no_patient", "reason_text": "队友没有明显失血"}
	return best
