extends AiSkillEvaluator

## 激光：只以范围内敌人和球的预测位置生成少量方向，每个最终方向完整扫描一次矩形。
## 前摇预测与瞄准误差各只结算一次；不做近战位移、多段命中或逐帧模拟。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "激光"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无激光栏位"
	for slot in range(self_state.skills.size()):
		var laser := self_state.skills[slot] as LaserSkill
		if laser == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_laser_option(world, self_state, laser)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "激光范围内没有可攻击目标"))
			continue
		var heading: Vector2 = option["direction"]
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "远程压制"))
		var target_label := String(option.get("target_label", "敌"))
		ai._offer_skill(
			slot, heading, skill_name, target_label, purpose, value,
			"激光·%s·%s(%.2f)" % [purpose, target_label, value],
			float(option["floor"]), bool(option.get("ball_contact", false)), false,
			option.get("actual_ball_contact") as ActualBallContact,
			option.get("contributions", []))
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 枚举敌人/球锚点并选择矩形总收益最高的方向；候选数不超过敌人数量加一。
func _choose_laser_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, laser: LaserSkill
) -> Dictionary:
	var reach := laser.get_max_reach()
	var half_width := maxf(laser.width, 0.0) * 0.5
	if reach <= 0.0 or half_width <= 0.0:
		return {"reason_code": "no_range", "reason_text": "激光没有有效范围"}

	var lead := maxf(laser.windup_time, 0.0) * clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var predicted_ball := world.predict_ball_position(lead, velocity_scale)
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var candidates: Array[Dictionary] = []
	for enemy in world.units:
		if enemy.team == ai.team or enemy.unit == ai.unit or enemy.invulnerable:
			continue
		var predicted := enemy.position + enemy.velocity * lead
		var offset := predicted - self_state.position
		if offset.length() <= reach + enemy.body_radius:
			candidates.append({"position": predicted, "enemy": enemy})
	if not world.ball_attack_protected \
			and predicted_ball.distance_to(self_state.position) <= reach + world.ball_radius:
		candidates.append({"position": predicted_ball, "enemy": null})

	var best := {}
	var best_value := -INF
	var saw_enemy := false
	for candidate in candidates:
		var anchor: Vector2 = candidate["position"]
		var anchor_enemy: WorldView.UnitSnapshot = candidate["enemy"]
		var offset := anchor - self_state.position
		if offset.is_zero_approx():
			continue
		var initial_direction := offset.normalized()
		if not _point_in_rect(
			self_state.position, initial_direction, anchor,
			_world_radius(anchor_enemy, world), reach, half_width
		):
			continue
		var heading := ai._apply_aim_error(world, initial_direction, 1.0)
		if not _point_in_rect(
			self_state.position, heading, anchor,
			_world_radius(anchor_enemy, world), reach, half_width
		):
			continue

		var gross := 0.0
		var enemy_count := 0
		var enemy_contributions: Array = []
		var purpose := "远程压制"
		var target_label := "敌"
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			var predicted := other.position + other.velocity * lead
			if not _point_in_rect(
				self_state.position, heading, predicted, other.body_radius, reach, half_width
			):
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, laser.get_damage(self_state.unit), true, ai.heavy_punch_ball_range)
			var weight := 1.0 if other == anchor_enemy else 0.6
			var advantage_value := float(advantage["value"]) * weight
			gross += advantage_value
			enemy_contributions.append({
				"purpose": String(advantage["purpose"]), "value": advantage_value})
			enemy_count += 1
			if other == anchor_enemy:
				purpose = String(advantage["purpose"])
				var target_name := other.unit.display_name if other.unit != null else ""
				if not target_name.is_empty():
					target_label = "敌·%s" % target_name
				saw_enemy = true

		var ball_value := 0.0
		var ball_purpose := ""
		var contact: ActualBallContact = null
		var ball_in_rect := _point_in_rect(
			self_state.position, heading, predicted_ball, world.ball_radius, reach, half_width)
		if not world.ball_attack_protected and ball_in_rect:
			var route := ai._evaluate_ball_skill_route(world, predicted_ball, heading)
			ball_value = float(route["value"])
			ball_purpose = String(route["purpose"])
			gross += ball_value
			contact = ActualBallContact.make(
				true, 1.0, predicted_ball, heading, laser.get_ball_kick_speed(self_state.unit),
				ActualBallContact.Kind.PRIMARY if anchor_enemy == null else ActualBallContact.Kind.INCIDENTAL,
				ActualBallContact.Source.AREA_SWEEP, true)
			contact.purpose = ball_purpose

		if enemy_count <= 0 and anchor_enemy != null:
			continue
		if enemy_count <= 0 and contact == null:
			continue
		var floor := ball_floor if enemy_count <= 0 else AiController.SKILL_MIN_ADVANTAGE
		if gross < floor or gross <= best_value:
			continue
		if contact != null and enemy_count > 0:
			target_label += "+球"
		elif enemy_count <= 0:
			target_label = "球"
			purpose = String(contact.purpose)
		var contributions: Array = []
		if not ball_purpose.is_empty() and ball_value > 0.0:
			contributions.append({"purpose": ball_purpose, "value": ball_value})
		contributions.append_array(enemy_contributions)
		best = {
			"direction": heading,
			"score": gross,
			"purpose": purpose,
			"target_label": target_label,
			"floor": floor,
			"ball_contact": contact != null,
			"actual_ball_contact": contact,
			"contributions": contributions,
		}
		best_value = gross

	if best.is_empty():
		if saw_enemy:
			return {"reason_code": "low_value", "reason_text": "激光范围内目标收益不足"}
		return {"reason_code": "no_target", "reason_text": "激光范围内没有可攻击目标"}
	return best


func _world_radius(enemy: WorldView.UnitSnapshot, world: WorldView) -> float:
	return enemy.body_radius if enemy != null else world.ball_radius


## 与激光实际命中一致的矩形和体型边缘容差。
func _point_in_rect(
	origin: Vector2, direction: Vector2, target_position: Vector2,
	target_radius: float, reach: float, half_width: float
) -> bool:
	var offset := target_position - origin
	var forward := offset.dot(direction)
	if forward + target_radius < 0.0 or forward - target_radius > reach:
		return false
	return absf(offset.dot(direction.orthogonal())) - target_radius <= half_width


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is LaserSkill:
			return true
	return false
