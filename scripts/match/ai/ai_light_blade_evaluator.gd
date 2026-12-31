extends AiSkillEvaluator

## 光之刃：按前摇后敌人与球的预测位置，评估前方矩形路径的无视地形重攻击。
## 同时覆盖多个敌人时后续收益折减；球只在球路有射门、推进或解围价值时计入。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "光之刃"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无光之刃栏位"
	for slot in range(self_state.skills.size()):
		var blade := self_state.skills[slot] as LightBladeSkill
		if blade == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_light_blade_option(world, self_state, blade)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "光之刃路径内没有值得攻击的目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		var target_label := String(option["target_label"])
		# 命中、球路与实际球接触统一使用叠加瞄准误差后的最终方向；误差只叠加这一次。
		var heading: Vector2 = ai._apply_aim_error(world, option["direction"], 1.0)
		var ball_contact := ai._line_ball_contact(
			world, self_state.position, heading,
			float(option.get("path_length", 0.0)), float(option.get("half_width", 0.0)),
			blade.get_ball_kick_speed(self_state.unit), float(option.get("lead", 0.0)),
			float(option.get("velocity_scale", 1.0)),
			(ActualBallContact.Kind.PRIMARY if bool(option.get("ball_contact", false))
				else ActualBallContact.Kind.INCIDENTAL),
			float(option.get("route_value", 0.0)) > 0.0)
		if ball_contact != null:
			# 球路目的单独记录，避免被“敌人主目的”覆盖后的 purpose 干扰诊断。
			ball_contact.purpose = String(option.get("ball_purpose", ""))
		ai._offer_skill(
			slot, heading, skill_name, target_label, purpose, value,
			"光之刃·%s·%s(%.2f)" % [purpose, target_label, value],
			float(option["floor"]), bool(option.get("ball_contact", false)), false,
			ball_contact, option.get("contributions", []))
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 光之刃带近战词条，火箭冲撞期间仍可评估并正常释放。
func has_melee_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is LightBladeSkill:
			return true
	return false


func _choose_light_blade_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, blade: LightBladeSkill
) -> Dictionary:
	var lead := maxf(blade.windup_time, 0.0) * clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var directions: Array[Vector2] = []
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var offset := other.position + other.velocity * lead - self_state.position
		if offset.length_squared() > 0.01:
			directions.append(offset.normalized())
	var ball_direction := world.predict_ball_position(lead, velocity_scale) - self_state.position
	if ball_direction.length_squared() > 0.01:
		directions.append(ball_direction.normalized())
	if directions.is_empty():
		return {"reason_code": "no_target", "reason_text": "没有可用于光之刃的方向"}

	var half_width := maxf(self_state.body_radius, 0.0) * maxf(blade.width_scale, 0.01)
	var ball_predicted := world.predict_ball_position(lead, velocity_scale)
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var best := {}
	var best_value := -INF
	for direction in directions:
		# 实际路径尽头受地图边界与落点可站立性约束；预测命中与收益使用同一长度。
		var path_length := maxf(blade.reach, 0.0)
		if blade.teleport_to_path_end:
			path_length = blade.get_path_length(ai.unit, direction)
		if path_length <= 0.5:
			continue
		var gross := 0.0
		var first_purpose := ""
		var first_target := ""
		var enemy_count := 0
		var enemy_contributions: Array = []
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			var predicted := other.position + other.velocity * lead
			if not _in_rect_path(self_state.position, direction, predicted, other.body_radius, path_length, half_width):
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, blade.get_damage(self_state.unit) + (6.0 if other.chilled else 0.0), true,
				ai.heavy_punch_ball_range)
			var advantage_value := float(advantage["value"]) * (1.0 if enemy_count == 0 else 0.64)
			gross += advantage_value
			enemy_contributions.append({
				"purpose": String(advantage["purpose"]), "value": advantage_value})
			if enemy_count == 0:
				first_purpose = String(advantage["purpose"])
				first_target = "敌·%s" % (other.unit.display_name if other.unit != null else "")
			enemy_count += 1
		var ball_hit := _in_rect_path(
			self_state.position, direction, ball_predicted, world.ball_radius, path_length, half_width)
		var route_value := 0.0
		var route_purpose := ""
		if ball_hit:
			var route := ai._evaluate_ball_skill_route(world, ball_predicted, direction)
			route_purpose = String(route["purpose"])
			if not route_purpose.is_empty():
				route_value = float(route["value"]) * (0.65 if enemy_count > 0 else 1.0)
		if enemy_count == 0 and route_purpose.is_empty():
			continue
		var floor := AiController.SKILL_MIN_ADVANTAGE if enemy_count > 0 else ball_floor
		var value := gross + route_value
		if enemy_count == 0 and value < ball_floor:
			continue
		if enemy_count > 0 and value < AiController.SKILL_MIN_ADVANTAGE:
			continue
		if value <= best_value:
			continue
		var contributions: Array = enemy_contributions.duplicate()
		if not route_purpose.is_empty() and route_value > 0.0:
			contributions.append({"purpose": route_purpose, "value": route_value})
		best = {
			"direction": direction,
			"score": value,
			"purpose": first_purpose if not first_purpose.is_empty() else route_purpose,
			"target_label": (first_target + ("+球" if ball_hit and not route_purpose.is_empty() else "")) if not first_target.is_empty() else "球",
			"floor": floor,
			"ball_contact": enemy_count == 0 and not route_purpose.is_empty(),
			"path_length": path_length,
			"half_width": half_width,
			"lead": lead,
			"velocity_scale": velocity_scale,
			"route_value": route_value,
			"ball_purpose": route_purpose,
			"contributions": contributions,
		}
		best_value = value
	if best.is_empty():
		return {"reason_code": "low_value", "reason_text": "光之刃路径收益不足"}
	return best


## 目标圆是否与从 origin 沿 direction 的矩形路径（长 reach、半宽 half_width）相交。
func _in_rect_path(
	origin: Vector2, direction: Vector2, target: Vector2, target_radius: float,
	reach: float, half_width: float
) -> bool:
	var offset := target - origin
	var forward := offset.dot(direction)
	if forward + target_radius < 0.0 or forward - target_radius > reach:
		return false
	return absf(offset.dot(direction.orthogonal())) - target_radius <= half_width
