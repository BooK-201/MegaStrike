extends AiSkillEvaluator

## 蝶舞：每帧最多扫描一次队内圆形范围，按可受益队友的接近球权收益求和。
## 不枚举方向、不预测多人路径，也不为每名队友重复搜索敌人；候选成本只随双方人数线性增长。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "蝶舞"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无蝶舞栏位"
	for slot in range(self_state.skills.size()):
		var dance := self_state.skills[slot] as ButterflyDanceSkill
		if dance == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_dance_value(world, self_state, dance)
		if not option.has("value"):
			reason_code = String(option.get("reason_code", "no_gain"))
			reason_text = String(option.get("reason_text", "范围内没有可受益队友"))
			continue
		var value := float(option["value"])
		var purpose := String(option["purpose"])
		var count := int(option["count"])
		ai._offer_skill(
			slot, Vector2.ZERO, skill_name, "队友%d" % count, purpose, value,
			"蝶舞·%s·队友%d(%.2f)" % [purpose, count, value])
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 一次扫描统计范围内队友；每名队友只调用一次现有占位收益评估。
func _choose_dance_value(
	world: WorldView, self_state: WorldView.UnitSnapshot, dance: ButterflyDanceSkill
) -> Dictionary:
	var radius := maxf(dance.radius, 0.0)
	var duration := maxf(dance.duration, 0.0)
	var multiplier := maxf(dance.speed_multiplier, 1.0)
	if radius <= 0.0 or duration <= 0.0 or multiplier <= 1.0:
		return {"reason_code": "no_gain", "reason_text": "蝶舞没有有效加速收益"}

	var total := 0.0
	var count := 0
	var best_purpose := "团队加速"
	for ally in world.units:
		if ally.team != ai.team or ally.stunned:
			continue
		var offset := ally.position - self_state.position
		if offset.length() > radius + ally.body_radius:
			continue
		var move_speed := maxf(ally.move_speed, 1.0)
		var target_distance := ally.position.distance_to(world.ball_position)
		var extra_distance := move_speed * (multiplier - 1.0) * duration
		var distance_gain := minf(target_distance * (1.0 - 1.0 / multiplier), extra_distance)
		if distance_gain <= 0.001:
			continue
		var advantage := ai._evaluate_positional_advantage(
			world, ally, world.ball_position, distance_gain)
		var weight := 1.0 if ally.unit == ai.unit else 0.8
		total += float(advantage["value"]) * weight
		if count == 0:
			best_purpose = String(advantage["purpose"])
		count += 1
	if count <= 0:
		return {"reason_code": "no_gain", "reason_text": "范围内队友没有有效位移收益"}
	return {"value": total, "count": count, "purpose": best_purpose}


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is ButterflyDanceSkill:
			return true
	return false
