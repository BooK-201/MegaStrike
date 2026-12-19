extends AiSkillEvaluator

## 由 AiController 拆出的独立技能决策器；参数、状态与日志仍由控制器统一持有。
## 尝试用屏障挡球：球朝本方球门运动，且屏障能落在来球线路、球会在屏障存在期间到达时施放。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "屏障"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无屏障栏位"
	for slot in range(self_state.skills.size()):
		var barrier := self_state.skills[slot] as BarrierSkill
		if barrier == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_barrier_option(world, self_state, barrier)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_threat"))
			reason_text = String(option.get("reason_text", "球没有威胁"))
			continue
		var score: float = option["score"]
		var purpose := String(option.get("purpose", "保护球门"))
		ai._offer_skill(
			slot, ai._apply_aim_error(world, option["direction"], 1.0), skill_name,
			"来球线路", purpose, score, "屏障·%s(%.2f)" % [purpose, score])
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 选择一次屏障施放：返回旋转朝向或失败原因。
func _choose_barrier_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, barrier: BarrierSkill
) -> Dictionary:
	var speed := world.ball_velocity.length()
	if speed <= 0.001 or speed < maxf(ai.barrier_min_ball_speed, 0.0):
		return {"reason_code": "ball_slow", "reason_text": "球速不足"}
	if -world.ball_velocity.x * ai._attack_sign() <= 0.0:
		return {"reason_code": "not_toward_goal", "reason_text": "球未朝本方球门"}
	var own_goal := ai._own_goal_position(world)
	if world.ball_position.distance_to(own_goal) > maxf(ai.barrier_threat_distance, 0.0):
		return {"reason_code": "far_from_goal", "reason_text": "球离本方球门较远"}

	var velocity_dir := world.ball_velocity / speed
	var incoming := -velocity_dir
	var spawn_distance := maxf(barrier.spawn_distance, 0.0)
	var center := self_state.position + incoming * spawn_distance
	var relative := center - world.ball_position
	var along := relative.dot(velocity_dir)
	if along <= 0.0:
		return {"reason_code": "behind_ball", "reason_text": "屏障不在来球前方"}
	var half_length := maxf(barrier.barrier_length, 0.0) * 0.5
	var perpendicular := (relative - velocity_dir * along).length()
	if perpendicular > half_length + world.ball_radius:
		return {"reason_code": "miss_line", "reason_text": "屏障挡不到来球线路"}
	var time_to_barrier := along / speed
	if time_to_barrier > maxf(barrier.duration, 0.0):
		return {"reason_code": "too_slow", "reason_text": "球到达前屏障会消失"}
	var threat := clampf(
		1.0 - world.ball_position.distance_to(own_goal) / maxf(maxf(ai.barrier_threat_distance, 1.0), 1.0),
		0.0, 1.0)
	var time_pressure := clampf(
		1.0 - time_to_barrier / maxf(maxf(barrier.duration, 0.001), 0.001), 0.0, 1.0)
	var speed_reference := maxf(ai.barrier_min_ball_speed, 1.0) * 6.0
	var value := 1.15 + threat * 0.5 + time_pressure * 0.55
	value += clampf(speed / speed_reference, 0.0, 0.35)
	return {"direction": incoming, "score": value, "purpose": "保护球门"}
