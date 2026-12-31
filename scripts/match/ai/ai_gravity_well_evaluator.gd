extends AiSkillEvaluator

## 引力井（D-248，偏移词条）：在射程内瞄准落点生成短时引力点，持续把范围内球与敌方角色拉向中心。
## 候选落点取每个敌方角色的落地预判位置与球落地预判位置；每个候选只扫描一遍单位列表，
## 用一次通用对敌优势评估与一次球路评估计算收益；不模拟逐帧牵引，成本随敌人数线性增长。

const SKILL_NAME := "引力井"
const EXTRA_ENEMY_WEIGHT := 0.65
const BALL_ROUTE_WEIGHT := 0.65
const ENEMY_BASE_WEIGHT := 0.34
const ENEMY_ADVANTAGE_WEIGHT := 0.6


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无引力井栏位"
	for slot in range(self_state.skills.size()):
		var well := self_state.skills[slot] as GravityWellSkill
		if well == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_gravity_well_option(world, self_state, well)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "落点内没有值得牵引的目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		var target_label := String(option["target_label"])
		ai._offer_skill(
			slot, option["direction"], SKILL_NAME, target_label, purpose, value,
			"引力井·%s·%s(%.2f)" % [purpose, target_label, value],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
			false, false, option.get("actual_ball_contact") as ActualBallContact,
			option.get("contributions", []))
		return
	if not has_slot:
		ai._clear_skill_decision(SKILL_NAME)
		return
	ai._report_skill_decision(world, SKILL_NAME, false, "", 0.0, 0.0, reason_code, reason_text)


## 枚举敌人与球的落地预判落点，选牵引收益最高的方案；落点含瞄准误差并钳制在球场范围内。
func _choose_gravity_well_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, well: GravityWellSkill
) -> Dictionary:
	var cast_range := maxf(well.cast_range, 0.0)
	var pull_radius := maxf(well.radius, 0.0)
	var pull_duration := maxf(well.duration, 0.0)
	var ball_accel := maxf(well.ball_pull_acceleration, 0.0)
	var unit_speed := maxf(well.unit_pull_speed, 0.0)
	if cast_range <= 0.0 or pull_radius <= 0.0 or pull_duration <= 0.0:
		return {"reason_code": "no_range", "reason_text": "引力井没有有效范围"}
	if ball_accel <= 0.0 and unit_speed <= 0.0:
		return {"reason_code": "no_gain", "reason_text": "引力井没有牵引效果"}
	var landing_time := maxf(well.landing_time, 0.0)
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var origin := self_state.position
	var ball_affects := not world.ball_attack_protected and ball_accel > 0.0
	var ball_contact_point := Vector2.ZERO
	if ball_affects:
		var ball_time := minf(landing_time, maxf(world.prediction_horizon, 0.0))
		ball_contact_point = world.predict_ball_position(ball_time, velocity_scale)

	var anchors: Array[Vector2] = []
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if other.frozen:
			continue
		anchors.append(other.position + other.velocity * landing_time * velocity_scale)
	if ball_affects:
		anchors.append(ball_contact_point)

	var best := {}
	var best_value := -INF
	for anchor in anchors:
		var offset := (anchor - origin).limit_length(cast_range)
		if offset.length() <= 0.5:
			continue
		var aim_offset := ai._apply_aim_error(world, offset, 0.85).limit_length(cast_range)
		var target := GravityWellSkill.resolve_target_position(origin, aim_offset, world.field_bounds)
		var contributions: Array = []
		var gross := 0.0
		var enemy_count := 0
		var first_enemy_purpose := ""
		var target_label := "落点"
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			if other.frozen or unit_speed <= 0.0:
				continue
			var predicted := other.position + other.velocity * landing_time * velocity_scale
			if predicted.distance_to(target) > pull_radius + other.body_radius:
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, 0.0, true, ai.heavy_punch_ball_range)
			var enemy_value := (
				ENEMY_BASE_WEIGHT + float(advantage["value"]) * ENEMY_ADVANTAGE_WEIGHT)
			if enemy_count > 0:
				enemy_value *= EXTRA_ENEMY_WEIGHT
			gross += enemy_value
			contributions.append({"purpose": String(advantage["purpose"]), "value": enemy_value})
			if enemy_count == 0:
				first_enemy_purpose = String(advantage["purpose"])
				if other.unit != null and not other.unit.display_name.is_empty():
					target_label = "敌·%s" % other.unit.display_name
			enemy_count += 1

		var contact: ActualBallContact = null
		var ball_purpose := ""
		var ball_value := 0.0
		if ball_affects and ball_contact_point.distance_to(target) <= pull_radius + world.ball_radius:
			var pull_direction := target - ball_contact_point
			if pull_direction.is_zero_approx():
				pull_direction = aim_offset
			pull_direction = (
				pull_direction.normalized() if not pull_direction.is_zero_approx() else Vector2.RIGHT)
			var route := ai._evaluate_ball_skill_route(world, ball_contact_point, pull_direction)
			ball_purpose = String(route.get("purpose", ""))
			if not ball_purpose.is_empty():
				ball_value = float(route.get("value", 0.0)) * BALL_ROUTE_WEIGHT
				if enemy_count > 0:
					ball_value *= EXTRA_ENEMY_WEIGHT
				gross += ball_value
			contact = ActualBallContact.make(
				true, clampf(0.62 - landing_time * 0.2, 0.35, 0.62),
				ball_contact_point, pull_direction, ball_accel * pull_duration,
				ActualBallContact.Kind.PRIMARY if enemy_count == 0 else ActualBallContact.Kind.INCIDENTAL,
				ActualBallContact.Source.AREA_SWEEP, ball_value > 0.0, ball_purpose)
			if contact.has_contact():
				var risk := world.assess_own_goal_risk(
					contact, ai._own_goal_position(world), ai.team)
				if bool(risk.get("hard", false)):
					continue
		if enemy_count <= 0 and contact == null:
			continue
		var purpose := first_enemy_purpose if enemy_count > 0 else ball_purpose
		if not ball_purpose.is_empty() and (enemy_count <= 0 or purpose.is_empty()):
			purpose = ball_purpose
		if purpose.is_empty():
			purpose = "范围压制"
		if enemy_count <= 0:
			target_label = "球"
		elif ball_value > 0.0:
			target_label += "+球"
		if enemy_count > 1:
			target_label += "×%d" % enemy_count
		if ball_value > 0.0 and not ball_purpose.is_empty():
			contributions.append({"purpose": ball_purpose, "value": ball_value})
		var floor := maxf(AiController.SKILL_MIN_ADVANTAGE, 0.0)
		if gross < floor:
			continue
		var weighted := ai.get_personality_weighted_value(purpose, SKILL_NAME, gross, contributions)
		if weighted <= best_value:
			continue
		best_value = weighted
		best = {
			"direction": aim_offset,
			"score": gross,
			"purpose": purpose,
			"target_label": target_label,
			"floor": floor,
			"actual_ball_contact": contact,
			"contributions": contributions,
		}
	if best.is_empty():
		return {"reason_code": "low_value", "reason_text": "引力井落点收益不足"}
	return best


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is GravityWellSkill:
			return true
	return false
