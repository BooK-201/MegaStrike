extends AiSkillEvaluator

## 追球冲刺（D-249，位移词条）：朝球高速冲刺并停在球身旁。评估只看这一下省下的赶路时间：
## 候选恒为一个、不枚举方向；被地形直挡、已经贴近球或不值得消耗冷却时不释放。成本 O(1)。

const SKILL_NAME := "追球冲刺"
## 至少值得冲刺的净位移门槛；过短的冲刺不消耗冷却。
const MIN_DASH_DISTANCE := 24.0


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无追球冲刺栏位"
	for slot in range(self_state.skills.size()):
		var dash := self_state.skills[slot] as BallChaseDashSkill
		if dash == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_ball_chase_option(world, self_state, dash)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_gain"))
			reason_text = String(option.get("reason_text", "不需要追球冲刺"))
			continue
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		ai._offer_skill(
			slot, option["direction"], SKILL_NAME, "球", purpose, value,
			"追球冲刺·%s(%.2f)" % [purpose, value])
		return
	if not has_slot:
		ai._clear_skill_decision(SKILL_NAME)
		return
	ai._report_skill_decision(world, SKILL_NAME, false, "", 0.0, 0.0, reason_code, reason_text)


## 按到球的距离、冲刺速度与步行速度估算节省的赶路时间，换算成位置优势。
func _choose_ball_chase_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, dash: BallChaseDashSkill
) -> Dictionary:
	if world.ball_attack_protected:
		return {"reason_code": "protected", "reason_text": "球被包裹保护"}
	var dash_speed := maxf(dash.dash_speed, 0.0)
	var move_speed := maxf(self_state.move_speed, 1.0)
	if dash_speed <= move_speed:
		return {"reason_code": "no_gain", "reason_text": "冲刺速度没有超过步行速度"}
	var offset := world.ball_position - self_state.position
	var distance := offset.length()
	if distance <= 0.001:
		return {"reason_code": "no_gain", "reason_text": "已贴近球"}
	var stop_distance := BallChaseDashSkill.get_stop_distance(
		world.ball_radius, self_state.body_radius, maxf(dash.stop_gap, 0.0))
	var dash_distance := distance - stop_distance
	if dash_distance < MIN_DASH_DISTANCE:
		return {"reason_code": "near_ball", "reason_text": "已贴近球"}
	var direction := offset / distance
	var stop_point := world.ball_position - direction * stop_distance
	if not world.has_walkable_clear_line(self_state.position, stop_point, self_state.body_radius):
		return {"reason_code": "blocked", "reason_text": "冲刺路线被地形阻挡"}
	var saved_gain := dash_distance * (1.0 - move_speed / dash_speed)
	if saved_gain <= 0.001:
		return {"reason_code": "no_gain", "reason_text": "冲刺没有节省赶路时间"}
	var advantage := ai._evaluate_positional_advantage(
		world, self_state, world.ball_position, saved_gain)
	var value := float(advantage["value"])
	if value < maxf(AiController.SKILL_MIN_ADVANTAGE, 0.0):
		return {"reason_code": "low_value", "reason_text": "追球冲刺收益不足"}
	return {
		"direction": direction,
		"score": value,
		"purpose": String(advantage["purpose"]),
	}


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is BallChaseDashSkill:
			return true
	return false
