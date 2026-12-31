extends AiSkillEvaluator

## 弹簧跳跃：只在离目标较远时用于长距离机动；按连跳后的实际落点估算接近目标的收益，
## 提交的 direction 是相对施放者的首跳位移向量（长度同时是每一跳的位移）。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "弹簧跳跃"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无弹簧跳跃栏位"
	for slot in range(self_state.skills.size()):
		var spring := self_state.skills[slot] as SpringJumpSkill
		if spring == null:
			continue
		has_slot = true
		skill_name = spring.name if not spring.name.is_empty() else skill_name
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_option(world, self_state, spring)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "low_gain"))
			reason_text = String(option.get("reason_text", "连跳接近目标收益不足"))
			continue
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "长距离机动"))
		ai._offer_skill(
			slot, option["direction"], skill_name, "连跳落点", purpose, value,
			"%s·%s(%.2f)" % [skill_name, purpose, value],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
			false, false, option.get("actual_ball_contact") as ActualBallContact)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


func _choose_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, spring: SpringJumpSkill
) -> Dictionary:
	var hop_range := maxf(spring.cast_range, 0.0)
	if hop_range <= 0.0 or spring.hop_duration <= 0.0:
		return {"reason_code": "no_range", "reason_text": "弹簧跳跃没有有效距离"}
	var target := ai.target_position
	var offset := target - self_state.position
	var current_distance := offset.length()
	# 距离近时交给普通走位或普通跳跃；远处才用连跳接近，后续两跳会在空中重新决定。
	if current_distance < hop_range * 1.15:
		return {"reason_code": "near_target", "reason_text": "离目标不够远"}
	if offset.is_zero_approx():
		return {"reason_code": "near_target", "reason_text": "没有移动方向"}
	var direction := offset / current_distance
	var step_distance := clampf(current_distance, 0.0, hop_range)
	if step_distance <= 0.0:
		return {"reason_code": "no_range", "reason_text": "没有有效单跳距离"}

	# 这里只决定第一跳的落点；后两跳由空中的逐跳决策根据当时局面再选。
	var landing := self_state.position + direction * step_distance
	if world.terrain != null:
		landing = world.terrain.find_jump_landing(
			self_state.position, direction, step_distance, self_state.body_radius, hop_range)
	var gain := current_distance - landing.distance_to(target)
	if gain <= maxf(ai.jump_min_gain, 0.0):
		return {"reason_code": "low_gain", "reason_text": "连跳接近目标收益不足"}
	var advantage := ai._evaluate_positional_advantage(world, self_state, target, gain)
	var value := float(advantage["value"]) + _landing_attack_score(
		world, self_state, spring, landing)
	var ball_contact := _landing_ball_contact(world, self_state, spring, landing)
	# 步行路线被地形挡住时提高优先级；没有地形数据时不额外加分。
	if world.terrain != null and not world.terrain.has_walkable_line(self_state.position, target):
		value += 0.12
	if value < AiController.SKILL_MIN_ADVANTAGE:
		return {"reason_code": "low_value", "reason_text": "连跳机动收益不足"}
	return {
		"direction": direction * step_distance,
		"score": value,
		"purpose": String(advantage["purpose"]),
		"floor": AiController.SKILL_MIN_ADVANTAGE,
		"actual_ball_contact": ball_contact,
	}


## 连跳已在空中时，为下一跳重新选落点：候选方向来自当前走位目标、球与每个敌方角色。
## 综合这次落点对当前走位目标的接近收益，以及落地轻攻击能覆盖敌人、球的收益；每跳都重新决定。
func choose_chained_hop_offset(
	world: WorldView, self_state: WorldView.UnitSnapshot,
	spring: SpringJumpSkill, _hops_left: int
) -> Vector2:
	var hop_range := maxf(spring.cast_range, 0.0)
	if hop_range <= 0.0:
		return Vector2.ZERO
	var target := ai.target_position
	var candidates: Array[Vector2] = [target, world.ball_position]
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		candidates.append(other.position)
	var best_offset := Vector2.ZERO
	var best_score := -INF
	for point in candidates:
		var offset := point - self_state.position
		if offset.length() <= 0.5:
			continue
		var step := offset.limit_length(hop_range)
		var landing := self_state.position + step
		if world.terrain != null:
			landing = world.terrain.find_jump_landing(
				self_state.position, step.normalized(), step.length(),
				self_state.body_radius, hop_range)
		var gain := maxf(
			self_state.position.distance_to(target) - landing.distance_to(target), 0.0)
		var advantage := ai._evaluate_positional_advantage(world, self_state, target, gain)
		var value := maxf(float(advantage["value"]), 0.0) * 0.55
		value += _landing_attack_score(world, self_state, spring, landing)
		# 空中逐跳决策不是统一候选，无法再交给控制器的门槛前扣分：
		# 这里对落点实际可能造成的球路先做同样判定，硬风险直接跳过该落点，软风险扣分。
		var ball_contact := _landing_ball_contact(world, self_state, spring, landing)
		if ball_contact != null:
			var risk := world.assess_own_goal_risk(
				ball_contact, ai._own_goal_position(world), ai.team)
			if bool(risk.get("hard", false)):
				continue
			value -= float(risk.get("penalty", 0.0)) * ai._own_goal_risk_weight(value)
		if value > best_score:
			best_score = value
			best_offset = step
	if not best_offset.is_zero_approx():
		return best_offset
	var fallback := target - self_state.position
	if fallback.is_zero_approx():
		fallback = ai.unit.facing * hop_range
	return fallback.limit_length(hop_range)


## 估算一次落地轻攻击的收益：覆盖敌方角色按通用对敌价值计分，覆盖球按进攻方向小幅加分。
func _landing_attack_score(
	world: WorldView, self_state: WorldView.UnitSnapshot,
	spring: SpringJumpSkill, landing: Vector2
) -> float:
	var landing_radius := spring.get_landing_radius(self_state.body_radius)
	var value := 0.0
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if landing.distance_to(other.position) > landing_radius + other.body_radius:
			continue
		var enemy_advantage := ai._evaluate_enemy_skill_advantage(
			world, other, spring.get_damage(self_state.unit), false, ai.heavy_punch_ball_range)
		value += maxf(float(enemy_advantage["value"]), 0.2) * 0.45
	var ball_point := world.predict_ball_position(spring.hop_duration, 1.0)
	if not world.ball_attack_protected \
			and landing.distance_to(ball_point) <= landing_radius + world.ball_radius:
		var field_width := maxf(world.field_bounds.size.x, 1.0)
		var progress := clampf(
			(landing.x - ball_point.x) * ai._attack_sign() / field_width, -1.0, 1.0)
		value += 0.25 + maxf(progress, 0.0) * 0.25
	return value


## 落地轻攻击对球的实际接触：按滞空时间预测球的落点，球在范围内时沿“落点→球”径向击出。
## 连跳落点与时序都有误差，置信度随之下降，只用于球路风险与诊断，不单独硬禁整段连跳。
func _landing_ball_contact(
	world: WorldView, self_state: WorldView.UnitSnapshot,
	spring: SpringJumpSkill, landing: Vector2
) -> ActualBallContact:
	if world.ball_attack_protected or spring.get_ball_kick_speed(self_state.unit) <= 0.0:
		return null
	var ball_point := world.predict_ball_position(spring.hop_duration, 1.0)
	if landing.distance_to(ball_point) > spring.get_landing_radius(self_state.body_radius) + world.ball_radius:
		return null
	var out_direction := ball_point - landing
	if out_direction.is_zero_approx() and self_state.unit != null:
		out_direction = self_state.unit.facing
	out_direction = out_direction.normalized()
	var confidence := clampf(0.7 - spring.hop_duration * 0.35, 0.4, 0.7)
	var contact := ActualBallContact.make(
		true, confidence, ball_point, out_direction,
		spring.get_ball_kick_speed(self_state.unit), ActualBallContact.Kind.INCIDENTAL,
		ActualBallContact.Source.APPROXIMATION, true)
	# 只把径向出球的方向目的带进诊断；落地收益仍按 _landing_attack_score 的近似计分。
	var route := ai._evaluate_ball_skill_route(world, ball_point, out_direction)
	contact.purpose = String(route.get("purpose", ""))
	return contact
