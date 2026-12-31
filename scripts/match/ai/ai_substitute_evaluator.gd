extends AiSkillEvaluator

## 替身术（D-254）的 AI 评估：守门员在前锋队友中、前锋在守门员队友中挑选交换对象；
## 收益由换位后的合计站位收益增量、双方已损失生命可回复量与短暂加速的赶路收益组成。
## 队友数量很少（每队三名角色），逐候选计算且不枚举方向，成本随双方人数线性增长。

const SKILL_NAME := "替身术"
## 回复与加速收益的折算权重。
const HEAL_VALUE_WEIGHT := 0.9
const SPEED_VALUE_WEIGHT := 0.2
## 加速赶路收益折算为距离收益时的参考距离，单位：像素。
const SPEED_DISTANCE_REFERENCE := 64.0


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无替身术栏位"
	for slot in range(self_state.skills.size()):
		var skill := self_state.skills[slot] as SubstituteSkill
		if skill == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_option(world, self_state, skill)
		if not option.has("value"):
			reason_code = String(option.get("reason_code", "no_gain"))
			reason_text = String(option.get("reason_text", "没有合适的交换对象"))
			continue
		var direction := (option["target_position"] as Vector2) - self_state.position
		var purpose := String(option["purpose"])
		var value := float(option["value"])
		ai._offer_skill(
			slot, direction, SKILL_NAME, String(option["target_label"]), purpose, value,
			"替身术·%s·%s(%.2f)" % [purpose, String(option["target_label"]), value],
			AiController.SKILL_MIN_ADVANTAGE, false, false, null, option["contributions"])
		return
	if not has_slot:
		ai._clear_skill_decision(SKILL_NAME)
		return
	ai._report_skill_decision(world, SKILL_NAME, false, "", 0.0, 0.0, reason_code, reason_text)


## 在职责相对的同队队友中挑选加权收益最高的一名；没有可交换对象或收益不足时不提交。
func _choose_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, skill: SubstituteSkill
) -> Dictionary:
	var wanted_role := (
		AiController.Role.FORWARD if self_state.role == AiController.Role.GOALKEEPER
		else AiController.Role.GOALKEEPER)
	var heal_ratio := maxf(skill.heal_ratio, 0.0)
	var speed_multiplier := maxf(skill.speed_multiplier, 1.0)
	var boost_duration := maxf(skill.boost_duration, 0.0)
	var self_now := float(ai._evaluate_positional_advantage(
		world, self_state, self_state.position, 0.0)["value"])

	var best := {}
	var best_weighted := -INF
	for ally in world.units:
		if ally.team != ai.team or ally.unit == self_state.unit or ally.role != wanted_role:
			continue
		if ally.health <= 0.0 or ally.invulnerable:
			continue
		var distance := self_state.position.distance_to(ally.position)
		var self_after_result := ai._evaluate_positional_advantage(
			world, self_state, ally.position, distance)
		var self_after := float(self_after_result["value"])
		var ally_now := float(ai._evaluate_positional_advantage(
			world, ally, ally.position, 0.0)["value"])
		var ally_after := float(ai._evaluate_positional_advantage(
			world, ally, self_state.position, distance)["value"])
		var positional_gain := maxf(0.0, self_after + ally_after - self_now - ally_now)

		var self_heal := _effective_heal_ratio(self_state, heal_ratio)
		var ally_heal := _effective_heal_ratio(ally, heal_ratio)
		var heal_value := (self_heal + ally_heal) * HEAL_VALUE_WEIGHT
		var speed_value := 0.0
		if speed_multiplier > 1.0 and boost_duration > 0.0:
			speed_value = (
				_speed_gain_value(self_state, world.ball_position, speed_multiplier, boost_duration)
				+ _speed_gain_value(ally, world.ball_position, speed_multiplier, boost_duration)
			) * SPEED_VALUE_WEIGHT

		var contributions: Array = []
		var positional_purpose := String(self_after_result["purpose"])
		if positional_gain > 0.001:
			contributions.append({"purpose": positional_purpose, "value": positional_gain})
		if heal_value > 0.001:
			contributions.append({"purpose": "治疗支援", "value": heal_value})
		if speed_value > 0.001:
			contributions.append({"purpose": "团队加速", "value": speed_value})
		if contributions.is_empty():
			continue
		var total := positional_gain + heal_value + speed_value
		if total < AiController.SKILL_MIN_ADVANTAGE:
			continue
		var primary_purpose := positional_purpose
		if positional_gain <= 0.001:
			primary_purpose = (
				"治疗支援" if heal_value > 0.001 else "团队加速")
		var weighted := ai.get_personality_weighted_value(
			primary_purpose, SKILL_NAME, total, contributions)
		if weighted <= best_weighted:
			continue
		best_weighted = weighted
		var label := ally.unit.display_name if ally.unit != null and not ally.unit.display_name.is_empty() else "队友"
		best = {
			"value": total,
			"purpose": primary_purpose,
			"target_label": label,
			"target_position": ally.position,
			"contributions": contributions,
		}
	if best.is_empty():
		return {"reason_code": "low_value", "reason_text": "换位、治疗或加速收益不足"}
	return best


## 该单位按技能比例最多能回复的生命占自身最大生命的比例。
func _effective_heal_ratio(snapshot: WorldView.UnitSnapshot, heal_ratio: float) -> float:
	if heal_ratio <= 0.0 or snapshot.max_health <= 0.0:
		return 0.0
	var missing := maxf(snapshot.max_health - snapshot.health, 0.0)
	return minf(missing, snapshot.max_health * heal_ratio) / snapshot.max_health


## 一次短时加速在追赶球方向上折算出的位移收益，按参考距离归一化。
func _speed_gain_value(
	snapshot: WorldView.UnitSnapshot, ball_position: Vector2,
	speed_multiplier: float, boost_duration: float
) -> float:
	var move_speed := maxf(snapshot.move_speed, 1.0)
	var target_distance := snapshot.position.distance_to(ball_position)
	var extra_distance := move_speed * (speed_multiplier - 1.0) * boost_duration
	var distance_gain := minf(target_distance * (1.0 - 1.0 / speed_multiplier), extra_distance)
	return clampf(distance_gain / SPEED_DISTANCE_REFERENCE, 0.0, 1.0)


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is SubstituteSkill:
			return true
	return false
