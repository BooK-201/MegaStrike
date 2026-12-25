extends AiSkillEvaluator

## 风弹：圆形投射物击中角色、球、墙或屏障后在命中点产生圆形轻攻击范围，
## 范围内目标沿“命中点 → 目标”方向受击或击飞。复用通用弹道与爆炸评估（球爆炸径向，
## 打人附带球路与目标周围敌人收益），并为直接命中点附近的额外敌人补算范围收益。

func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "风弹"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无风弹栏位"
	for slot in range(self_state.skills.size()):
		var bomb := self_state.skills[slot] as WindBombSkill
		if bomb == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := ai._choose_projectile_target(
			world, self_state, bomb.projectile_speed, bomb.max_distance,
			bomb.projectile_radius, bomb.get_damage(self_state.unit), ai.missile_enemy_ball_range,
			bomb.cooldown, bomb.explosion_radius, 1, "风弹|%d" % slot,
			bomb.get_ball_kick_speed(self_state.unit), true)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有合适目标"))
			continue
		_add_blast_value(world, self_state, bomb, option)
		if float(option.get("score", 0.0)) < float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)):
			reason_code = "low_value"
			reason_text = "可命中的风弹方案期望收益不足"
			continue
		var heading: Vector2 = option["direction"]
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		var target_label := String(option["target_label"])
		var action_text := "风弹·%s·%s(%.2f·命中%d%%)" % [
			purpose, target_label, value, roundi(float(option.get("hit_probability", 1.0)) * 100.0)]
		ai._offer_skill(
			slot, heading, skill_name, target_label, purpose, value, action_text,
			float(option["floor"]), String(option["target_kind"]) == "ball", false,
			option.get("actual_ball_contact") as ActualBallContact)
		ai._annotate_last_offer(option)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 直接命中敌人时，把命中点爆炸范围内的其他敌人收益按命中概率并入候选。
func _add_blast_value(
	world: WorldView, self_state: WorldView.UnitSnapshot,
	bomb: WindBombSkill, option: Dictionary
) -> void:
	if String(option.get("target_kind", "")) != "enemy" or not option.has("hit_point"):
		return
	var radius := maxf(bomb.explosion_radius, 0.0)
	if radius <= 0.0:
		return
	var center: Vector2 = option["hit_point"]
	var primary: WorldView.UnitSnapshot = option.get("primary_snapshot")
	var travel_time := maxf(float(option.get("travel_time", 0.0)), 0.0)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var damage := bomb.get_damage(self_state.unit)
	var extra_gross := 0.0
	var extra_count := 0
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if primary != null and other.unit == primary.unit:
			continue
		var predicted := other.position + other.velocity * travel_time * velocity_scale
		if predicted.distance_to(center) > radius + other.body_radius:
			continue
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, damage, false, ai.heavy_punch_ball_range)
		extra_gross += maxf(float(advantage["value"]), 0.2) * 0.55
		extra_count += 1
	if extra_count <= 0:
		return
	var probability := clampf(float(option.get("hit_probability", 1.0)), 0.0, 1.0)
	option["score"] = float(option.get("score", 0.0)) + extra_gross * probability
	option["gross_score"] = float(option.get("gross_score", 0.0)) + extra_gross
	option["target_label"] = "%s+溅%d" % [String(option.get("target_label", "敌")), extra_count]
