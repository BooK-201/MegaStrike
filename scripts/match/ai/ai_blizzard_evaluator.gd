extends AiSkillEvaluator

## 暴风雪（D-251，减益词条）：以施放者为中心的持续大范围寒冷。评估只看当前已进入范围的
## 敌方角色，按控制价值估算收益并折算施放者自己被寒冷的代价；不预测敌人走进范围、不枚举方向。
## 成本随敌人数线性增长。

const SKILL_NAME := "暴风雪"
const EXTRA_ENEMY_WEIGHT := 0.65
const ENEMY_BASE_WEIGHT := 0.34
const ENEMY_ADVANTAGE_WEIGHT := 0.6
const SELF_CHILL_PENALTY := 0.2
const CHILLED_FACTOR := 0.75
const FREEZE_BONUS := 0.25


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无暴风雪栏位"
	for slot in range(self_state.skills.size()):
		var blizzard := self_state.skills[slot] as BlizzardSkill
		if blizzard == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_blizzard_option(world, self_state, blizzard)
		if not option.has("value"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "范围内没有值得寒冷的敌人"))
			continue
		var value := float(option["value"])
		var purpose := String(option["purpose"])
		var count := int(option["count"])
		ai._offer_skill(
			slot, Vector2.ZERO, SKILL_NAME, "敌×%d" % count, purpose, value,
			"暴风雪·%s·敌×%d(%.2f)" % [purpose, count, value])
		return
	if not has_slot:
		ai._clear_skill_decision(SKILL_NAME)
		return
	ai._report_skill_decision(world, SKILL_NAME, false, "", 0.0, 0.0, reason_code, reason_text)


## 扫描当前范围内未被冰冻、未灼伤的敌方角色；灼伤会抵消寒冷，因此不计入覆盖。
func _choose_blizzard_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, blizzard: BlizzardSkill
) -> Dictionary:
	var radius := maxf(blizzard.radius, 0.0)
	var duration := maxf(blizzard.duration, 0.0)
	var interval := maxf(blizzard.tick_interval, 0.05)
	var chill := maxf(blizzard.chill_per_tick, 0.0)
	if radius <= 0.0 or duration <= 0.0 or chill <= 0.0:
		return {"reason_code": "no_range", "reason_text": "暴风雪没有有效范围"}
	var total_chill := chill * (1.0 + floorf(duration / interval))
	var total := 0.0
	var count := 0
	var purpose := "范围冰冻"
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if other.frozen or other.burning:
			continue
		if other.position.distance_to(self_state.position) > radius + other.body_radius:
			continue
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, 0.0, true, ai.heavy_punch_ball_range)
		var target_value := ENEMY_BASE_WEIGHT + float(advantage["value"]) * ENEMY_ADVANTAGE_WEIGHT
		if other.chilled:
			target_value *= CHILLED_FACTOR
		elif other.chill_time_left + total_chill >= Unit.MAX_CHILL_DURATION:
			target_value += FREEZE_BONUS
		if count > 0:
			target_value *= EXTRA_ENEMY_WEIGHT
		total += target_value
		count += 1
	if count <= 0:
		return {"reason_code": "no_target", "reason_text": "范围内没有可寒冷的敌人"}
	if count >= 2:
		purpose = "范围压制"
	var value := total - SELF_CHILL_PENALTY
	if value < maxf(AiController.SKILL_MIN_ADVANTAGE, 0.0):
		return {"reason_code": "low_value", "reason_text": "暴风雪收益不足"}
	return {"value": value, "count": count, "purpose": purpose}


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is BlizzardSkill:
			return true
	return false
