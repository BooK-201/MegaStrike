extends AiSkillEvaluator

## 召唤狗狗：没有达到同时存在上限时，在原地前摇后召唤一只会自行追球并踢球的狗狗。
## 球在本方半场或正与对手争抢时收益更高；已有狗狗时不重复释放。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "召唤狗狗"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无召唤狗狗栏位"
	for slot in range(self_state.skills.size()):
		var dog_skill := self_state.skills[slot] as SummonDogSkill
		if dog_skill == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		if self_state.active_dog_count >= maxi(dog_skill.max_active_dogs, 1):
			reason_code = "at_cap"
			reason_text = "狗狗数量已达上限"
			continue
		var option := _summon_value(world, self_state)
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		ai._offer_skill(
			slot, Vector2.ZERO, skill_name, "狗狗", purpose, value,
			"召唤狗狗·%s(%.2f)" % [purpose, value])
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 按球所在半场与双方到球的距离差估算召唤收益；只返回控制器已登记的目的名称。
func _summon_value(
	world: WorldView, self_state: WorldView.UnitSnapshot
) -> Dictionary:
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var ball_progress := ai._field_progress(world, world.ball_position)
	var own_distance := INF
	var enemy_distance := INF
	for other in world.units:
		if other.invulnerable:
			continue
		var distance := other.position.distance_to(world.ball_position)
		if other.team == ai.team:
			own_distance = minf(own_distance, distance)
		else:
			enemy_distance = minf(enemy_distance, distance)
	var contest := 0.0
	if own_distance < INF and enemy_distance < INF:
		contest = clampf(
			(own_distance - enemy_distance) / maxf(field_width * 0.25, 1.0), -1.0, 1.0)

	var score := 0.9
	var purpose := "布置"
	if ball_progress <= 0.05:
		score += 0.2
		purpose = "保护球门"
	if contest > 0.1:
		score += 0.2 * clampf(contest, 0.0, 1.0)
		purpose = "争抢球权"
	elif ball_progress >= 0.35:
		score += 0.15
		purpose = "压制防线"
	if world.ball_attack_protected:
		score += 0.1
	if self_state.unit != null and ai.role == AiController.Role.GOALKEEPER:
		score += 0.1
	return {"score": score, "purpose": purpose}
