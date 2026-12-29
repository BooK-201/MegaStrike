extends AiSkillEvaluator

## 震荡附魔：即时给自己施加“下一次普通击球强化”，不占方向与站定。
## 候选只在球进入近期可击打范围时提交；收益 = 强化击球球路 + 落点震荡命中敌人的收益 + 叠层后续价值，
## 再减去球已有震荡层在自己下一次普通击球时反噬己方的风险。
## 每次评估只预测一次落点并线性扫描双方单位，不做方向枚举或球路模拟。

const SKILL_NAME := "震荡附魔"
## 预计走到可击球距离的最长提前量（秒）；决定提前多久愿意附魔。
const STRIKE_LEAD_SECONDS := 0.45
## 球路收益在总收益中的缩放：附魔只加速击球，普通击球本身也会发生。
const ROUTE_VALUE_SCALE := 0.6
## 球获得一层震荡后的后续价值（撞墙反弹或被他人击球时可能反噬对方）。
const STACK_VALUE := 0.25
## 叠层后续价值使用的通用目的键。
const STACK_PURPOSE := "球路干扰"


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无震荡附魔栏位"
	for slot in range(self_state.skills.size()):
		var enchant := self_state.skills[slot] as ShockEnchantSkill
		if enchant == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		if world.ball_attack_protected:
			reason_code = "ball_protected"
			reason_text = "球被包裹控制"
			continue
		var option := _choose_enchant_value(world, self_state, enchant)
		if not option.has("value"):
			reason_code = String(option.get("reason_code", "no_value"))
			reason_text = String(option.get("reason_text", "没有有效收益"))
			continue
		var value := float(option["value"])
		var purpose := String(option["purpose"])
		var target_label := String(option.get("target_label", "击球"))
		var contributions: Array = option.get("contributions", [])
		ai._offer_skill(
			slot, Vector2.ZERO, SKILL_NAME, target_label, purpose, value,
			"震荡附魔·%s·%s(%.2f)" % [purpose, target_label, value],
			AiController.SKILL_MIN_ADVANTAGE, false, false, null, contributions)
		return
	if not has_slot:
		ai._clear_skill_decision(SKILL_NAME)
		return
	ai._report_skill_decision(world, SKILL_NAME, false, "", 0.0, 0.0, reason_code, reason_text)


## 估算一次附魔的净收益；球不在近期可击打范围或净收益不为正时返回带原因码的空结果。
func _choose_enchant_value(
	world: WorldView, self_state: WorldView.UnitSnapshot, enchant: ShockEnchantSkill
) -> Dictionary:
	var strike_reach := maxf(self_state.attack_radius, 0.0) + maxf(world.ball_radius, 0.0)
	var ball_distance := self_state.position.distance_to(world.ball_position)
	var move_speed := maxf(self_state.move_speed, 0.0)
	if ball_distance > strike_reach + move_speed * STRIKE_LEAD_SECONDS + 0.001:
		return {"reason_code": "no_ball", "reason_text": "球不在近期击球范围"}
	var travel := 0.0
	if ball_distance > strike_reach:
		travel = (ball_distance - strike_reach) / maxf(move_speed, 1.0)
	travel = clampf(travel, 0.0, minf(world.prediction_horizon, STRIKE_LEAD_SECONDS))
	var strike_point := world.predict_ball_position(travel)
	if strike_point.distance_to(self_state.position) > strike_reach + move_speed * travel + 2.0:
		return {"reason_code": "no_ball", "reason_text": "预计够不到球"}

	var shock_radius := maxf(enchant.shock_radius, 0.0)
	var shock_damage := maxf(enchant.get_damage(self_state.unit), 0.0)
	var purpose_values := {}
	var purpose_order: Array[String] = []

	# 1) 冲击以击球落点为圆心：统计范围内敌方角色的受击收益。
	var enemy_hits := 0
	if shock_radius > 0.0:
		for other in world.units:
			if other.team == ai.team or other.invulnerable:
				continue
			if other.position.distance_to(strike_point) > shock_radius + other.body_radius:
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, shock_damage, true, shock_radius)
			var advantage_value := float(advantage["value"])
			var advantage_purpose := String(advantage["purpose"])
			if advantage_value <= 0.0001 or advantage_purpose.is_empty():
				continue
			enemy_hits += 1
			_accumulate(purpose_values, purpose_order, advantage_purpose, advantage_value)

	# 2) 强化击球的球路收益：按 AI 普通击球通常朝对方球门的方向近似。
	var attack_goal := (
		world.right_goal_position if ai.team == AiController.Team.OWN else world.left_goal_position)
	var aim := attack_goal - strike_point
	var strike_direction := aim.normalized() if not aim.is_zero_approx() else Vector2.RIGHT
	var route := ai._evaluate_ball_skill_route(world, strike_point, strike_direction)
	var route_purpose := String(route["purpose"])
	var route_value := float(route["value"]) * ROUTE_VALUE_SCALE
	if not route_purpose.is_empty() and route_value > 0.0001:
		_accumulate(purpose_values, purpose_order, route_purpose, route_value)

	# 3) 球获得一层震荡后的后续价值。
	if shock_radius > 0.0:
		_accumulate(purpose_values, purpose_order, STACK_PURPOSE, STACK_VALUE)

	# 4) 风险：球已有震荡层时，这次附魔后的普通击球会触发一层并攻击击球者（己方）队伍。
	var risk_value := 0.0
	if world.ball_shock_stacks > 0 and shock_radius > 0.0:
		for ally in world.units:
			if ally.team != ai.team or ally.invulnerable:
				continue
			if ally.position.distance_to(strike_point) > shock_radius + ally.body_radius:
				continue
			var harm := ai._evaluate_enemy_skill_advantage(
				world, ally, shock_damage, true, shock_radius)
			risk_value += float(harm["value"])

	var contributions: Array = []
	var total_value := 0.0
	var primary_purpose := ""
	var primary_value := 0.0
	for purpose in purpose_order:
		var contribution_value := float(purpose_values[purpose])
		if contribution_value <= 0.0001:
			continue
		contributions.append({"purpose": purpose, "value": contribution_value})
		total_value += contribution_value
		if contribution_value > primary_value:
			primary_value = contribution_value
			primary_purpose = purpose

	var value := total_value - risk_value
	if contributions.is_empty() or value <= 0.0001 or primary_purpose.is_empty():
		return {"reason_code": "no_value", "reason_text": "本次附魔没有有效收益"}
	var target_label := "击球强化"
	if enemy_hits > 0:
		target_label = "震荡敌%d" % enemy_hits
	return {
		"value": value,
		"purpose": primary_purpose,
		"target_label": target_label,
		"contributions": contributions,
	}


## 把同一目的的收益累加到贡献表，并保持首次出现的顺序。
func _accumulate(
	purpose_values: Dictionary, purpose_order: Array[String], purpose: String, value: float
) -> void:
	if not purpose_values.has(purpose):
		purpose_order.append(purpose)
		purpose_values[purpose] = 0.0
	purpose_values[purpose] = float(purpose_values[purpose]) + value


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is ShockEnchantSkill:
			return true
	return false
