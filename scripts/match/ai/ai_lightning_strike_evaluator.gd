extends AiSkillEvaluator

## 闪电冲击：复用通用直线弹道的少量目标迭代、墙体阻挡、命中概率与球路评估。
## 直接命中敌人/炮台或球后，对命中点周围追加一次独立连锁伤害的范围扫描；不为每个候选模拟所有连锁方向。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "闪电冲击"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无闪电冲击栏位"
	for slot in range(self_state.skills.size()):
		var strike := self_state.skills[slot] as LightningStrikeSkill
		if strike == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := ai._choose_projectile_target(
			world, self_state, strike.projectile_speed, strike.max_distance,
			maxf(strike.projectile_width, 2.0) * 0.5, strike.get_damage(self_state.unit),
			ai.heavy_punch_ball_range, strike.cooldown, 0.0, 1,
			"闪电冲击|%d" % slot, strike.get_ball_kick_speed(self_state.unit), false)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有可命中的闪电目标"))
			continue
		_add_chain_value(world, self_state, strike, option)
		var heading: Vector2 = option["direction"]
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "突击压制"))
		var target_label := String(option.get("target_label", "敌"))
		ai._offer_skill(
			slot, heading, skill_name, target_label, purpose, value,
			"闪电·%s·%s(%.2f·命中%d%%)" % [
				purpose, target_label, value,
				roundi(float(option.get("hit_probability", 1.0)) * 100.0)],
			float(option["floor"]), String(option.get("target_kind")) == "ball", false,
			option.get("actual_ball_contact") as ActualBallContact)
		ai._annotate_last_offer(option)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 为通用弹道候选补上直接命中点周围的轻攻击连锁与球路收益。
## 直接命中敌人或球时都结算连锁；连锁伤害读取独立的 get_chain_damage()，与投射物直接伤害分开。
## 通用结果携带 hit_point / travel_time 时才能精确结算；直接命中的球不重复计入连锁球路。
func _add_chain_value(
	world: WorldView, self_state: WorldView.UnitSnapshot,
	strike: LightningStrikeSkill, option: Dictionary
) -> void:
	var target_kind := String(option.get("target_kind", ""))
	if (target_kind != "enemy" and target_kind != "ball") or not option.has("hit_point"):
		return
	var center: Vector2 = option["hit_point"]
	var primary: WorldView.UnitSnapshot = option.get("primary_snapshot")
	var travel_time := maxf(float(option.get("travel_time", 0.0)), 0.0)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var probability := clampf(float(option.get("hit_probability", 1.0)), 0.0, 1.0)
	var chain_damage := strike.get_chain_damage(self_state.unit)
	var chain_value := 0.0
	var chain_count := 0

	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if primary != null and other.unit == primary.unit:
			continue
		var predicted := other.position + other.velocity * travel_time * velocity_scale
		if predicted.distance_to(center) > strike.chain_radius + other.body_radius:
			continue
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, chain_damage, false, ai.heavy_punch_ball_range)
		chain_value += float(advantage["value"]) * 0.45
		chain_count += 1

	var contact: ActualBallContact = option.get("actual_ball_contact") as ActualBallContact
	if target_kind == "enemy" and not world.ball_attack_protected:
		var ball_at := world.predict_ball_position(travel_time, velocity_scale)
		if ball_at.distance_to(center) <= strike.chain_radius + world.ball_radius:
			var out_direction := (ball_at - center).normalized()
			if out_direction.is_zero_approx():
				out_direction = option["direction"]
			var route := ai._evaluate_ball_skill_route(world, ball_at, out_direction)
			if not String(route["purpose"]).is_empty():
				chain_value += float(route["value"]) * 0.6
				contact = ActualBallContact.make(
					true, probability * 0.8, ball_at, out_direction,
					strike.get_chain_ball_kick_speed(self_state.unit),
					ActualBallContact.Kind.INCIDENTAL,
					ActualBallContact.Source.APPROXIMATION, true)
				contact.purpose = String(route["purpose"])
				option["actual_ball_contact"] = contact

	if chain_count <= 0 and (target_kind == "ball" or contact == null):
		return
	option["score"] = float(option.get("score", 0.0)) + chain_value * probability
	option["gross_score"] = float(option.get("gross_score", 0.0)) + chain_value
	if chain_count > 0:
		option["target_label"] = "%s+链%d" % [String(option.get("target_label", "敌")), chain_count]
