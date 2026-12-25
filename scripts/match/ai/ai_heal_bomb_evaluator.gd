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
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
			false, false, option.get("actual_ball_contact") as ActualBallContact)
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
		# 治疗弹命中队友时的环形冲击会沿“爆心→球”径向击飞球；按预计飞行时间预测队友
		# 与球的位置后完整结算这次附带碰球，不能因为主要目的是治疗就忽略乌龙风险。
		var flight_time := offset.length() / maxf(bomb.projectile_speed, 1.0)
		var impact_center := other.position + other.velocity * flight_time
		var ball_contact := _pulse_ball_contact(
			world, self_state, bomb, impact_center, flight_time, other.velocity.length())
		value += _incidental_route_value(world, ball_contact)
		if ball_contact != null:
			var risk := world.assess_own_goal_risk(
				ball_contact, ai._own_goal_position(world), ai.team)
			if bool(risk.get("hard", false)):
				continue
		var floor := AiController.SKILL_MIN_ADVANTAGE
		if value < floor or value <= best_value:
			continue
		best = {
			"direction": offset,
			"score": value,
			"target_label": "队友·%s" % other.unit.display_name,
			"floor": floor,
			"actual_ball_contact": ball_contact,
		}
		best_value = value
	if best.is_empty():
		return {"reason_code": "no_patient", "reason_text": "队友没有明显失血"}
	return best


## 治疗弹命中队友时的环形冲击接触：按飞行时间预测球位置，球在脉冲半径内时沿“爆心→球”径向击出。
## 目标队友本身会移动、弹体也可能转向，因此只作近似；球被包住时不产生接触。
func _pulse_ball_contact(
	world: WorldView, self_state: WorldView.UnitSnapshot, bomb: HealBombSkill,
	impact_center: Vector2, flight_time: float, target_speed: float
) -> ActualBallContact:
	if world.ball_attack_protected or bomb.get_ball_kick_speed(self_state.unit) <= 0.0 or bomb.pulse_radius <= 0.0:
		return null
	var ball_point := world.predict_ball_position(maxf(flight_time, 0.0), 1.0)
	if impact_center.distance_to(ball_point) > bomb.pulse_radius + world.ball_radius:
		return null
	var out_direction := ball_point - impact_center
	if out_direction.is_zero_approx() and self_state.unit != null:
		out_direction = self_state.unit.facing
	var confidence := clampf(0.7 - target_speed / 400.0, 0.35, 0.7)
	return ActualBallContact.make(
		true, confidence, ball_point, out_direction.normalized(),
		bomb.get_ball_kick_speed(self_state.unit), ActualBallContact.Kind.INCIDENTAL,
		ActualBallContact.Source.APPROXIMATION)


## 附带着球路线若有正面收益，按置信度折价并入候选 value；软风险由控制器统一扣一次。
func _incidental_route_value(world: WorldView, contact: ActualBallContact) -> float:
	if contact == null:
		return 0.0
	var route := ai._evaluate_ball_skill_route(world, contact.point, contact.out_direction)
	if String(route.get("purpose", "")).is_empty():
		return 0.0
	contact.value_counted = true
	contact.purpose = String(route["purpose"])
	return float(route["value"]) * 0.5 * contact.confidence
