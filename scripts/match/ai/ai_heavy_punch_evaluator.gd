extends AiSkillEvaluator

## 重拳的 AI 评估：每个最终方向完整结算矩形内的敌人与球，取达标的最优方案。
## 打人方向若矩形同时覆盖球，附带击球收益与风险也计入该候选；候选方向只叠加一次瞄准误差。
func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "重拳"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无重拳栏位"
	for slot in range(self_state.skills.size()):
		var punch := self_state.skills[slot] as HeavyPunchSkill
		if punch == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_heavy_punch_option(world, self_state, punch)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "重拳范围内没有可攻击的敌人"))
			continue
		var heading: Vector2 = option["direction"]
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "打血量"))
		var target_label := String(option.get("target_label", "敌"))
		var action_text := "重拳·%s·%s(%.2f)" % [purpose, target_label, value]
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


## 重拳带近战词条，冲撞期间仍可评估并正常释放。
func has_melee_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is HeavyPunchSkill:
			return true
	return false


## 在矩形范围内的球与敌人中择优：每个方向只叠加一次瞄准误差，命中判定、球路判断与提交共用该方向。
func _choose_heavy_punch_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, punch: HeavyPunchSkill
) -> Dictionary:
	var reach := punch.get_reach(self_state.body_radius)
	var width := punch.get_width(self_state.body_radius)
	if reach <= 0.0 or width <= 0.0:
		return {"reason_code": "no_range", "reason_text": "重拳没有有效范围"}
	var lead := maxf(punch.windup_time, 0.0) * clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var best := {}
	var best_weighted := -INF
	var saw_enemy := false
	var saw_invulnerable := false
	var predicted_ball := world.predict_ball_position(lead, velocity_scale)
	var ball_offset := predicted_ball - self_state.position
	if not world.ball_attack_protected and ball_offset.length() > 0.001 \
			and ball_offset.length() <= reach + world.ball_radius:
		var ball_direction := ball_offset.normalized()
		if _point_in_punch_rect(
			self_state.position, ball_direction, predicted_ball, world.ball_radius, reach, width):
			var heading := ai._apply_aim_error(world, ball_direction, 1.0)
			if _point_in_punch_rect(
				self_state.position, heading, predicted_ball, world.ball_radius, reach, width):
				var route := ai._evaluate_ball_skill_route(world, predicted_ball, heading)
				var route_value := float(route["value"])
				if not String(route["purpose"]).is_empty():
					var enemy_value := 0.0
					var enemy_contributions: Array = []
					for other in world.units:
						if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
							continue
						if not _point_in_punch_rect(
							self_state.position, heading, other.position + other.velocity * lead,
							other.body_radius, reach, width):
							continue
						var blast := ai._evaluate_enemy_skill_advantage(
							world, other, punch.get_damage(self_state.unit), true, ai.heavy_punch_ball_range)
						var blast_value := float(blast["value"]) * 0.6
						enemy_value += blast_value
						enemy_contributions.append({
							"purpose": String(blast["purpose"]), "value": blast_value})
					var gross := route_value + enemy_value
					var contributions: Array = [{
						"purpose": String(route["purpose"]), "value": route_value}]
					contributions.append_array(enemy_contributions)
					var candidate_weighted := ai.get_personality_weighted_value(
						String(route["purpose"]), "重拳", gross, contributions)
					if gross >= ball_floor and candidate_weighted > best_weighted:
						var contact := ActualBallContact.make(
							true, 1.0, predicted_ball, heading, punch.get_ball_kick_speed(self_state.unit),
							ActualBallContact.Kind.PRIMARY,
							ActualBallContact.Source.AREA_SWEEP, true)
						contact.purpose = String(route["purpose"])
						best = {
							"direction": heading,
							"score": gross,
							"purpose": String(route["purpose"]),
							"target_label": "球" if enemy_value <= 0.0 else "球+敌",
							"floor": ball_floor,
							"ball_contact": true,
							"ball_value": route_value,
							"enemy_value": enemy_value,
							"actual_ball_contact": contact,
							"contributions": contributions,
						}
						best_weighted = candidate_weighted

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit:
			continue
		if other.invulnerable:
			saw_invulnerable = true
			continue
		saw_enemy = true
		var predicted := other.position + other.velocity * lead
		var direction := predicted - self_state.position
		if direction.is_zero_approx():
			continue
		direction = direction.normalized()
		if not _point_in_punch_rect(
			self_state.position, direction, predicted, other.body_radius, reach, width):
			continue
		var heading := ai._apply_aim_error(world, direction, 1.0)
		if not _point_in_punch_rect(
			self_state.position, heading, predicted, other.body_radius, reach, width):
			continue
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, punch.get_damage(self_state.unit), true, ai.heavy_punch_ball_range)
		var gross := float(advantage["value"])
		var contact: ActualBallContact = null
		var ball_value := 0.0
		var contributions: Array = [{
			"purpose": String(advantage["purpose"]), "value": float(advantage["value"])}]
		if not world.ball_attack_protected and _point_in_punch_rect(
			self_state.position, heading, predicted_ball, world.ball_radius, reach, width):
			var route := ai._evaluate_ball_skill_route(world, predicted_ball, heading)
			ball_value = float(route["value"])
			gross += ball_value
			if not String(route["purpose"]).is_empty() and ball_value > 0.0:
				contributions.append({
					"purpose": String(route["purpose"]), "value": ball_value})
			contact = ActualBallContact.make(
				true, 1.0, predicted_ball, heading, punch.get_ball_kick_speed(self_state.unit),
				ActualBallContact.Kind.INCIDENTAL,
				ActualBallContact.Source.AREA_SWEEP, true)
			contact.purpose = String(route["purpose"])
		if gross < AiController.SKILL_MIN_ADVANTAGE:
			continue
		var candidate_weighted := ai.get_personality_weighted_value(
			String(advantage["purpose"]), "重拳", gross, contributions)
		if candidate_weighted <= best_weighted:
			continue
		var label := "敌" if contact == null else "敌+球"
		var target_name := other.unit.display_name if other.unit != null else ""
		if not target_name.is_empty():
			label += "·%s" % target_name
		best = {
			"direction": heading,
			"score": gross,
			"purpose": String(advantage["purpose"]),
			"target_label": label,
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"ball_contact": false,
			"ball_value": ball_value,
			"enemy_value": float(advantage["value"]),
			"actual_ball_contact": contact,
			"contributions": contributions,
		}
		best_weighted = candidate_weighted

	if best.is_empty():
		if saw_enemy:
			return {"reason_code": "low_value", "reason_text": "重拳范围内目标收益不足"}
		if saw_invulnerable:
			return {"reason_code": "target_invulnerable", "reason_text": "目标处于跳跃空中"}
		return {"reason_code": "no_target", "reason_text": "重拳范围内没有可攻击的敌人"}
	return best


## 目标圆是否落在以 origin 为起点、朝 direction 的重拳矩形内；与重拳命中判定一致。
func _point_in_punch_rect(
	origin: Vector2, direction: Vector2, target_position: Vector2,
	target_radius: float, reach: float, width: float
) -> bool:
	var offset := target_position - origin
	var forward_distance := offset.dot(direction)
	if forward_distance + target_radius < 0.0 or forward_distance - target_radius > maxf(reach, 0.0):
		return false
	return absf(offset.dot(direction.orthogonal())) - target_radius <= maxf(width, 0.0) * 0.5
