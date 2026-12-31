extends AiSkillEvaluator

## 牵引光束（D-245，偏移词条）：只做球路偏移，不评估对敌伤害。
## 评估时朝预判球位置给一个引导候选（按住开始）；引导期间 handle_charge 每帧把瞄准更新到
## 预判球方向，达到最长持续时间由本评估器请求松开。光束被墙截断、穿过屏障，因此几何预检
## 用仅墙的步行直线（TerrainMap.has_clear_line(for_ball=false)），不用含屏障的球路线。
## 牵引加速度的实际方向是“球→施法者”，球路收益按该方向评估；光束瞄准方向仍是“施法者→球”。

const SKILL_NAME := "牵引光束"


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无牵引光束栏位"
	for slot in range(self_state.skills.size()):
		var beam := self_state.skills[slot] as TractorBeamSkill
		if beam == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_option(world, self_state, beam, 0.0)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "光束范围内没有可偏移的球"))
			continue
		# release=false：该候选用于按下并开始引导，松开由 handle_charge 在最长时长时请求。
		ai._offer_skill(
			slot, option["direction"], SKILL_NAME, "球",
			String(option["purpose"]), float(option["score"]),
			"牵引光束·%s(%.2f)" % [String(option["purpose"]), float(option["score"])],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
			true, false, null, [])
		return
	if not has_slot:
		ai._clear_skill_decision(SKILL_NAME)
		return
	ai._report_skill_decision(world, SKILL_NAME, false, "", 0.0, 0.0, reason_code, reason_text)


## 接管正在进行的牵引光束引导：每帧更新瞄准，达到最长持续时间立即请求松开。
func handle_charge(world: WorldView, self_state: WorldView.UnitSnapshot) -> bool:
	for slot in range(self_state.skills.size()):
		var beam := self_state.skills[slot] as TractorBeamSkill
		if beam == null:
			continue
		if slot >= self_state.skill_charging.size() or not self_state.skill_charging[slot]:
			continue
		var elapsed := 0.0
		if slot < self_state.skill_charge_elapsed.size():
			elapsed = float(self_state.skill_charge_elapsed[slot])
		var duration_limit := maxf(beam.max_duration, beam.min_duration)
		var option := _choose_option(world, self_state, beam, elapsed)
		if elapsed + 0.0001 >= duration_limit:
			var score := maxf(float(option.get("score", 0.6)), 0.6)
			ai._request_charge_release(
				world, slot, SKILL_NAME, "球",
				String(option.get("purpose", "球路牵引")), score,
				"牵引光束·结束(%.2f)" % score, null)
		else:
			if option.has("direction"):
				ai.intent.charge_aim_direction = option["direction"]
			ai._report_skill_decision(
				world, SKILL_NAME, false, "", elapsed, 0.0, "charging", "引导中")
		return true
	return false


## 选择光束应瞄准的预判球位置并评估牵引方向的球路收益；候选数恒为 1，复杂度 O(1)。
func _choose_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, beam: TractorBeamSkill, elapsed: float
) -> Dictionary:
	var reach := beam.get_max_reach()
	var half_width := maxf(beam.beam_width, 0.0) * 0.5
	if reach <= 0.0 or half_width <= 0.0:
		return {"reason_code": "no_range", "reason_text": "牵引光束没有有效范围"}
	if world.ball_attack_protected:
		return {"reason_code": "protected", "reason_text": "球被包裹保护，无法偏移"}

	var duration_limit := maxf(beam.max_duration, beam.min_duration)
	var remaining := clampf(duration_limit - maxf(elapsed, 0.0), 0.0, duration_limit)
	var predicted_ball := world.predict_ball_position(remaining, 1.0)
	var offset := predicted_ball - self_state.position
	var distance := offset.length()
	if offset.is_zero_approx() or distance > reach + world.ball_radius:
		return {"reason_code": "no_ball", "reason_text": "光束范围内没有球"}
	var direction := offset / distance

	# 光束矩形几何与运行时一致：球心到光束线段的距离不超过半宽加球半径。
	if not _point_in_beam(self_state.position, direction, predicted_ball, world.ball_radius, reach, half_width):
		return {"reason_code": "no_ball", "reason_text": "球不在光束宽度内"}

	# 仅墙直线预检：屏障不阻挡光束，故不用 world.has_ball_line（含屏障）。
	if world.terrain != null:
		var line_target := world.clamp_to_field(predicted_ball, 4.0)
		if not world.terrain.has_clear_line(self_state.position, line_target, false):
			return {"reason_code": "blocked", "reason_text": "光束被墙截断，球不在可达段"}

	# 实际拉力方向是球指向施法者（与光束瞄准方向相反），按该方向评估球路收益。
	var pull_direction := -direction
	var route := ai._evaluate_ball_skill_route(world, predicted_ball, pull_direction)
	var purpose := String(route.get("purpose", ""))
	var value := float(route.get("value", 0.0))
	if purpose.is_empty() or value <= 0.0:
		return {"reason_code": "no_value", "reason_text": "牵引没有明确球路收益"}
	return {
		"direction": direction,
		"score": value,
		"purpose": purpose,
		"floor": AiController.SKILL_MIN_ADVANTAGE,
	}


## 目标圆是否接触从施放者中心向前延伸的光束矩形（与激光同一几何口径）。
func _point_in_beam(
	origin: Vector2, direction: Vector2, target_position: Vector2,
	target_radius: float, reach: float, half_width: float
) -> bool:
	var offset := target_position - origin
	var forward := offset.dot(direction)
	if forward + target_radius < 0.0 or forward - target_radius > reach:
		return false
	return absf(offset.dot(direction.orthogonal())) - target_radius <= half_width


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is TractorBeamSkill:
			return true
	return false
