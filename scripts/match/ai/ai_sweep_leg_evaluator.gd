extends AiSkillEvaluator

## 扫堂腿的 AI 评估：360 度圆形范围不需要搜索瞄准方向。
## 敌人与球的实际击退方向都按施放点到目标的径向方向预估，瞄准方向只用于表现。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "扫堂腿"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无扫堂腿栏位"
	for slot in range(self_state.skills.size()):
		var sweep := self_state.skills[slot] as SweepLegSkill
		if sweep == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_sweep_leg_option(world, self_state, sweep)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "身边没有可攻击目标"))
			continue
		var heading: Vector2 = option["direction"]
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "范围压制"))
		var target_label := String(option.get("target_label", "目标"))
		var action_text := "扫堂腿·%s·%s(%.2f)" % [purpose, target_label, value]
		ai._offer_skill(
			slot, heading, skill_name, target_label, purpose, value, action_text,
			float(option["floor"]), bool(option.get("ball_contact", false)), false,
			option.get("actual_ball_contact") as ActualBallContact,
			option.get("contributions", []))
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 扫堂腿带近战词条，冲撞期间仍可评估并正常释放。
func has_melee_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is SweepLegSkill:
			return true
	return false


## 分别评估以敌人为主和以球为主的一次圆形命中，只提交收益最高的方案。
func _choose_sweep_leg_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, sweep: SweepLegSkill
) -> Dictionary:
	var reach := sweep.get_attack_radius(self_state.body_radius)
	if reach <= 0.0:
		return {"reason_code": "no_range", "reason_text": "扫堂腿没有有效范围"}
	var lead := maxf(sweep.windup_time, 0.0) * clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var predicted_ball := world.predict_ball_position(lead, velocity_scale)
	var ball_offset := predicted_ball - self_state.position
	var ball_in_range := (
		not world.ball_attack_protected
		and ball_offset.length() <= reach + world.ball_radius
	)
	var ball_direction := _radial_direction(ball_offset, self_state)
	var ball_route := {}
	var ball_value := 0.0
	if ball_in_range:
		ball_route = ai._evaluate_ball_skill_route(world, predicted_ball, ball_direction)
		ball_value = float(ball_route["value"])

	var best := {}
	var best_weighted := -INF
	var saw_target := ball_in_range
	var strongest_enemy_value := 0.0
	var strongest_enemy_direction := Vector2.ZERO
	var strongest_enemy_label := "敌"
	var strongest_enemy_purpose := "打血量"
	var assist_enemy_value := 0.0
	var assist_contributions: Array = []

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var predicted := other.position + other.velocity * lead
		var offset := predicted - self_state.position
		if offset.length() > reach + other.body_radius:
			continue
		saw_target = true
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, sweep.get_damage(self_state.unit), true, ai.heavy_punch_ball_range)
		var enemy_value := float(advantage["value"])
		var enemy_purpose := String(advantage["purpose"])
		var enemy_direction := _radial_direction(offset, self_state)
		if enemy_value > strongest_enemy_value:
			assist_enemy_value += strongest_enemy_value * 0.6
			if strongest_enemy_value > 0.0:
				assist_contributions.append({
					"purpose": strongest_enemy_purpose,
					"value": strongest_enemy_value * 0.6})
			strongest_enemy_value = enemy_value
			strongest_enemy_direction = enemy_direction
			strongest_enemy_purpose = enemy_purpose
			var target_name := other.unit.display_name if other.unit != null else ""
			strongest_enemy_label = "敌" if target_name.is_empty() else "敌·%s" % target_name
		else:
			assist_enemy_value += enemy_value * 0.6
			assist_contributions.append({
				"purpose": enemy_purpose, "value": enemy_value * 0.6})

	if strongest_enemy_value > 0.0:
		var gross := strongest_enemy_value + ball_value
		if gross >= AiController.SKILL_MIN_ADVANTAGE:
			var contact: ActualBallContact = null
			if ball_in_range:
				contact = _make_ball_contact(
					predicted_ball, ball_direction, sweep, self_state.unit,
					ActualBallContact.Kind.INCIDENTAL,
					String(ball_route.get("purpose", "")))
			var label := strongest_enemy_label if contact == null else strongest_enemy_label + "+球"
			var contributions: Array = [{
				"purpose": strongest_enemy_purpose, "value": strongest_enemy_value}]
			if ball_in_range and not String(ball_route.get("purpose", "")).is_empty() \
					and ball_value > 0.0:
				contributions.append({
					"purpose": String(ball_route["purpose"]), "value": ball_value})
			var candidate_weighted := ai.get_personality_weighted_value(
				strongest_enemy_purpose, "扫堂腿", gross, contributions)
			if gross >= AiController.SKILL_MIN_ADVANTAGE and candidate_weighted > best_weighted:
				best = {
					"direction": strongest_enemy_direction,
					"score": gross,
					"purpose": "打血量",
					"target_label": label,
					"floor": AiController.SKILL_MIN_ADVANTAGE,
					"ball_contact": false,
					"actual_ball_contact": contact,
					"contributions": contributions,
				}
				best_weighted = candidate_weighted

	if ball_in_range and not String(ball_route.get("purpose", "")).is_empty():
		var gross := ball_value + assist_enemy_value
		var contributions: Array = [{
			"purpose": String(ball_route["purpose"]), "value": ball_value}]
		contributions.append_array(assist_contributions)
		var candidate_weighted := ai.get_personality_weighted_value(
			String(ball_route["purpose"]), "扫堂腿", gross, contributions)
		if gross >= ball_floor and candidate_weighted > best_weighted:
			var contact := _make_ball_contact(
				predicted_ball, ball_direction, sweep, self_state.unit,
				ActualBallContact.Kind.PRIMARY,
				String(ball_route["purpose"]))
			best = {
				"direction": ball_direction,
				"score": gross,
				"purpose": String(ball_route["purpose"]),
				"target_label": "球" if assist_enemy_value <= 0.0 else "球+敌",
				"floor": ball_floor,
				"ball_contact": true,
				"actual_ball_contact": contact,
				"contributions": contributions,
			}
			best_weighted = candidate_weighted

	if best.is_empty():
		if saw_target:
			return {"reason_code": "low_value", "reason_text": "扫堂腿范围内目标收益不足"}
		return {"reason_code": "no_target", "reason_text": "身边没有可攻击目标"}
	return best


## 球沿离开施放点的方向击飞；目标与中心重合时沿用角色朝向，避免零向量。
func _radial_direction(offset: Vector2, self_state: WorldView.UnitSnapshot) -> Vector2:
	if offset.length() > 0.001:
		return offset.normalized()
	if ai.unit != null and is_instance_valid(ai.unit) and not ai.unit.facing.is_zero_approx():
		return ai.unit.facing.normalized()
	return Vector2.RIGHT


func _make_ball_contact(
	predicted_ball: Vector2, kick_direction: Vector2, sweep: SweepLegSkill, caster: Unit,
	kind: ActualBallContact.Kind, purpose: String
) -> ActualBallContact:
	var contact := ActualBallContact.make(
		true, 1.0, predicted_ball, kick_direction, sweep.get_ball_kick_speed(caster),
		kind, ActualBallContact.Source.AREA_SWEEP, true)
	contact.purpose = purpose
	return contact
