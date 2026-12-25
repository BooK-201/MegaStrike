extends AiSkillEvaluator

## 蝙蝠群：不被墙壁与屏障阻挡的穿透直线矩形轻攻击，沿路径命中多个敌人与球并按实际伤害吸血。
## 只从敌人与球的预判位置生成少量方向；每个最终方向完整扫描一次矩形，不做逐帧推演。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "蝙蝠群"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无蝙蝠群栏位"
	for slot in range(self_state.skills.size()):
		var bat := self_state.skills[slot] as BatSwarmSkill
		if bat == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_bat_option(world, self_state, bat, slot)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有可命中的蝙蝠群路径"))
			continue
		var heading: Vector2 = option["direction"]
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "穿刺压制"))
		var target_label := String(option.get("target_label", "敌"))
		ai._offer_skill(
			slot, heading, skill_name, target_label, purpose, value,
			"蝙蝠群·%s·%s(%.2f·命中%d%%)" % [
				purpose, target_label, value,
				roundi(float(option.get("hit_probability", 1.0)) * 100.0)],
			float(option["floor"]), bool(option.get("ball_focus", false)), false,
			option.get("actual_ball_contact") as ActualBallContact)
		ai._annotate_last_offer(option)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 枚举敌人与球的预判方向，按矩形扫掠收益选最优方案；墙体不参与阻挡判断。
func _choose_bat_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, bat: BatSwarmSkill, slot: int
) -> Dictionary:
	var speed := maxf(bat.projectile_speed, 1.0)
	var lifetime := maxf(bat.lifetime, 0.0)
	var travel_distance := speed * lifetime
	var half_width := maxf(bat.projectile_width, 2.0) * 0.5
	if bat.projectile_speed <= 0.0 or lifetime <= 0.0 or travel_distance <= 0.0 or half_width <= 0.0:
		return {"reason_code": "no_range", "reason_text": "蝙蝠群没有有效射程"}

	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var anchors: Array[Dictionary] = []

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var time := clampf(self_state.position.distance_to(other.position) / speed, 0.0, lifetime)
		var predicted := other.position + other.velocity * time * velocity_scale
		for _iteration in range(2):
			time = clampf(self_state.position.distance_to(predicted) / speed, 0.0, lifetime)
			predicted = other.position + other.velocity * time * velocity_scale
		var distance := self_state.position.distance_to(predicted)
		if distance <= 0.1 or distance > travel_distance + other.body_radius:
			continue
		anchors.append({
			"position": predicted,
			"enemy": other,
			"time": time,
			"distance": distance,
			"speed": other.velocity.length(),
			"radius": other.body_radius,
			"key": other.unit.get_instance_id() if other.unit != null else 0,
		})

	if not world.ball_attack_protected:
		var max_time := minf(maxf(world.prediction_horizon, 0.0), lifetime)
		if max_time > 0.0:
			var ball_time := clampf(
				self_state.position.distance_to(world.ball_position) / speed, 0.0, max_time)
			for _iteration in range(6):
				var predicted_ball := world.predict_ball_position(ball_time, velocity_scale)
				ball_time = clampf(
					self_state.position.distance_to(predicted_ball) / speed, 0.0, max_time)
			var ball_point := world.predict_ball_position(ball_time, velocity_scale)
			var ball_distance := self_state.position.distance_to(ball_point)
			if ball_distance > 0.1 and ball_distance <= travel_distance + world.ball_radius:
				anchors.append({
					"position": ball_point,
					"enemy": null,
					"time": ball_time,
					"distance": ball_distance,
					"speed": world.ball_velocity.length(),
					"radius": world.ball_radius,
					"key": 0,
				})

	if anchors.is_empty():
		return {"reason_code": "no_target", "reason_text": "蝙蝠群射程内没有可命中目标"}

	var best := {}
	var best_value := -INF
	var saw_low_value := false
	for anchor in anchors:
		var offset: Vector2 = anchor["position"] - self_state.position
		if offset.length() <= 0.1:
			continue
		var primary_enemy: WorldView.UnitSnapshot = anchor.get("enemy")
		var is_ball_anchor := primary_enemy == null
		var assessment := ai._assess_projectile_shot(
			world, self_state, "蝙蝠群|%d|%s" % [slot, str(anchor["key"])],
			offset.normalized(), maxf(float(anchor["time"]), 0.05),
			float(anchor["distance"]), float(anchor["speed"]),
			float(anchor["radius"]), half_width, 0.0, 1,
			is_ball_anchor, bat.cooldown)
		var heading: Vector2 = assessment["direction"]

		var gross := 0.0
		var enemy_count := 0
		var purpose := "穿透压制"
		var target_label := "敌"
		var first_enemy_purpose := ""
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			var along := (other.position - self_state.position).dot(heading)
			if along < -other.body_radius or along > travel_distance + other.body_radius:
				continue
			var hit_time := clampf(maxf(along, 0.0) / speed, 0.0, lifetime)
			var predicted := other.position + other.velocity * hit_time * velocity_scale
			var relative := predicted - self_state.position
			var forward := relative.dot(heading)
			var lateral := absf(relative.cross(heading))
			if forward < -other.body_radius or forward > travel_distance + other.body_radius:
				continue
			if lateral > half_width + other.body_radius:
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, bat.get_damage(self_state.unit), false, ai.heavy_punch_ball_range)
			var is_primary := other == primary_enemy or (primary_enemy == null and enemy_count == 0)
			var weight := 1.0 if is_primary else 0.65
			gross += float(advantage["value"]) * weight
			if enemy_count == 0:
				first_enemy_purpose = String(advantage["purpose"])
			if other == primary_enemy:
				purpose = String(advantage["purpose"])
				var target_name := other.unit.display_name if other.unit != null else ""
				target_label = "敌·%s" % target_name if not target_name.is_empty() else "敌"
			enemy_count += 1

		var contact: ActualBallContact = null
		var ball_has_value := false
		if not world.ball_attack_protected:
			var ball_lead := clampf(
				maxf((world.ball_position - self_state.position).dot(heading), 0.0) / speed,
				0.0, lifetime)
			contact = ai._line_ball_contact(
				world, self_state.position, heading, travel_distance, half_width,
				bat.get_ball_kick_speed(self_state.unit), ball_lead, velocity_scale,
				(ActualBallContact.Kind.PRIMARY if enemy_count <= 0
					else ActualBallContact.Kind.INCIDENTAL),
				false)
			if contact != null:
				var route := ai._evaluate_ball_skill_route(world, contact.point, heading)
				if not String(route["purpose"]).is_empty():
					var route_weight := 1.0 if enemy_count <= 0 else 0.65
					gross += float(route["value"]) * route_weight
					contact.value_counted = true
					contact.purpose = String(route["purpose"])
					ball_has_value = true

		if enemy_count <= 0 and not ball_has_value:
			if contact != null:
				saw_low_value = true
			continue

		# 吸血按预计对敌方造成的伤害比例折算为额外收益；只影响本次决策评分。
		if bat.lifesteal_ratio > 0.0 and enemy_count > 0:
			var missing_health := maxf(self_state.max_health - self_state.health, 0.0)
			if missing_health > 0.0:
				var potential_heal := (
					bat.get_damage(self_state.unit) * float(enemy_count) * bat.lifesteal_ratio)
				var healed := minf(missing_health, potential_heal)
				gross += clampf(healed / maxf(self_state.max_health, 1.0), 0.0, 1.0) * 0.8

		var ball_focus := primary_enemy == null and ball_has_value
		var floor := ball_floor if enemy_count <= 0 else AiController.SKILL_MIN_ADVANTAGE
		var value := gross * float(assessment["probability"]) - float(assessment["cost"])
		if value < floor:
			saw_low_value = true
			continue
		if value <= best_value:
			continue

		if primary_enemy == null:
			if ball_has_value and contact != null:
				purpose = String(contact.purpose)
				target_label = "球"
				if enemy_count > 0:
					target_label += "+敌%d" % enemy_count
			else:
				purpose = first_enemy_purpose
				target_label = "敌"
				if enemy_count > 1:
					target_label += "×%d" % enemy_count
		else:
			if ball_has_value:
				target_label += "+球"
			if enemy_count > 1:
				target_label += "×%d" % enemy_count

		best = {
			"direction": heading,
			"score": value,
			"purpose": purpose,
			"target_label": target_label,
			"floor": floor,
			"ball_focus": ball_focus,
			"hit_probability": float(assessment["probability"]),
			"gross_score": gross,
			"cooldown_cost": float(assessment["cost"]),
			"angle_error": float(assessment["angle_error"]),
			"actual_ball_contact": contact,
		}
		best_value = value

	if best.is_empty():
		if saw_low_value:
			return {"reason_code": "low_value", "reason_text": "可命中的蝙蝠群方案收益不足"}
		return {"reason_code": "no_target", "reason_text": "蝙蝠群射程内没有可命中目标"}
	return best
