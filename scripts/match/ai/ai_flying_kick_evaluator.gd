extends AiSkillEvaluator

## 飞踢的 AI 评估：在冲刺距离内分别评估“击球路线收益”与撞到敌人的收益，取达到收益线的最优目标。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "飞踢"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无飞踢栏位"
	for slot in range(self_state.skills.size()):
		var kick := self_state.skills[slot] as FlyingKickSkill
		if kick == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_flying_kick_option(world, self_state, kick)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有合适目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "冲刺"))
		var target_label := String(option.get("target_label", "目标"))
		var contributions: Array = []
		var raw_contributions: Variant = option.get("contributions", [])
		if raw_contributions is Array:
			for entry in raw_contributions:
				if entry is Dictionary:
					contributions.append({
						"purpose": String(entry.get("purpose", "")),
						"value": float(entry.get("value", 0.0)),
					})
		# 冲刺命中与球路共用叠加瞄准误差后的最终方向；撞人方案附带击球时一并计入球路收益。
		var heading: Vector2 = ai._apply_aim_error(world, option["direction"], 1.0)
		var ball_contact := ai._line_ball_contact(
			world, self_state.position, heading, kick.get_dash_distance(),
			self_state.body_radius + kick.hit_radius_padding,
			kick.get_ball_kick_speed(self_state.unit),
			0.0, 1.0,
			(ActualBallContact.Kind.PRIMARY if bool(option.get("ball_contact", false))
				else ActualBallContact.Kind.INCIDENTAL),
			bool(option.get("ball_contact", false)))
		if ball_contact != null and not bool(option.get("ball_contact", false)):
			var route := ai._evaluate_ball_skill_route(world, ball_contact.point, heading)
			if not String(route["purpose"]).is_empty():
				var route_value := float(route["value"]) * 0.65
				value += route_value
				contributions.append({
					"purpose": String(route["purpose"]), "value": route_value})
				ball_contact.value_counted = true
				ball_contact.purpose = String(route["purpose"])
		elif ball_contact != null:
			# 撞球是主目的时，候选 purpose 就是球路目的，直接带进接触描述。
			ball_contact.purpose = purpose
		var action_text := "飞踢·%s·%s(%.2f)" % [purpose, target_label, value]
		ai._offer_skill(
			slot, heading, skill_name, target_label, purpose, value,
			action_text, float(option["floor"]), bool(option.get("ball_contact", false)),
			false, ball_contact, contributions)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 飞踢同时带近战与位移词条，冲撞期间由技能硬门槛禁止释放，不参与冲撞中的近战评估。
func has_melee_skill(_self_state: WorldView.UnitSnapshot) -> bool:
	return false


## 选择飞踢目标：球或敌方角色需在冲刺距离内且直线可通；不要求敌人贴着球，也不在收益不足时冲锋。
func _choose_flying_kick_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, kick: FlyingKickSkill
) -> Dictionary:
	var dash := kick.get_dash_distance()
	if dash <= 0.0:
		return {"reason_code": "no_range", "reason_text": "飞踢距离为零"}
	var min_distance := maxf(self_state.attack_radius, 0.0)
	# 命中区域是沿瞄准方向、长度为 dash 的矩形，半宽为施放者体型加 hit_radius_padding；
	# 瞄准目标中心时，沿瞄准线可到达的目标中心距离为 dash 加目标体型半径（D-129）。
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var best := {}
	var best_weighted := -INF
	var saw_target := false

	var ball_offset := world.ball_position - self_state.position
	var ball_distance := ball_offset.length()
	if ball_distance > min_distance and ball_distance <= dash + world.ball_radius:
		if _can_fly_kick_line(world, self_state.position, world.ball_position):
			var ball_direction := ball_offset / ball_distance
			var route := ai._evaluate_ball_skill_route(world, world.ball_position, ball_direction)
			var route_value := float(route["value"])
			if not String(route["purpose"]).is_empty():
				saw_target = true
				if route_value >= ball_floor:
					var route_contributions: Array = [{
						"purpose": String(route["purpose"]), "value": route_value}]
					var route_weighted := ai.get_personality_weighted_value(
						String(route["purpose"]), "飞踢", route_value, route_contributions)
					if route_weighted > best_weighted:
						best = {
							"direction": ball_direction,
							"score": route_value,
							"purpose": String(route["purpose"]),
							"target_label": "球",
							"floor": ball_floor,
							"ball_contact": true,
							"contributions": route_contributions,
						}
						best_weighted = route_weighted
		else:
			saw_target = true

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var offset := other.position - self_state.position
		var distance := offset.length()
		if distance <= min_distance or distance > dash + other.body_radius:
			continue
		if not _can_fly_kick_line(world, self_state.position, other.position):
			continue
		saw_target = true
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, kick.get_damage(self_state.unit), true, ai.missile_enemy_ball_range)
		var value := float(advantage["value"])
		if value < AiController.SKILL_MIN_ADVANTAGE:
			continue
		var advantage_contributions: Array = [{
			"purpose": String(advantage["purpose"]), "value": value}]
		var advantage_weighted := ai.get_personality_weighted_value(
			String(advantage["purpose"]), "飞踢", value, advantage_contributions)
		if advantage_weighted <= best_weighted:
			continue
		best = {
			"direction": offset / distance,
			"score": value,
			"purpose": String(advantage["purpose"]),
			"target_label": "敌",
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"ball_contact": false,
			"contributions": advantage_contributions,
		}
		best_weighted = advantage_weighted

	if best.is_empty():
		if saw_target:
			return {"reason_code": "low_value", "reason_text": "飞踢目标收益不足"}
		return {"reason_code": "no_target", "reason_text": "没有可飞踢目标"}
	return best
