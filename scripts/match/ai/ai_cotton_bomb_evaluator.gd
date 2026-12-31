extends AiSkillEvaluator

## 棉花炸弹 AI：固定落地时间、越过地形与屏障的大范围低伤害重攻击，不分队伍波及范围内
## 所有角色、召唤物与球。候选落点取每个敌方单位的预判位置与球预判位置；己方也会受伤，
## 但不硬性放弃：落点波及的每个己方单位（含施放者本人与己方召唤物）折算成误伤惩罚，
## 从原始收益中扣除后仍超过门槛才会释放，有收益就承担风险。
## 成本模型：候选数不超过敌人数加一；每个候选一次通用出手评估与一轮单位/召唤物扫描，
## 无多步模拟、无逐帧推演、无新增快照字段。

const SKILL_NAME := "棉花炸弹"
## 对敌收益没有给出明确目的时使用的通用目的键。
const DEFAULT_PURPOSE := "范围爆发"
## 同一次爆炸扫到多个敌人时，后续目标与附带击球的收益折减。
const EXTRA_ENEMY_WEIGHT := 0.55
const INCIDENTAL_BALL_WEIGHT := 0.65
## 己方误伤折减：每个被波及的己方单位或己方召唤物计基础惩罚 + 伤害占生命上限比例 × 伤害权重；
## 施放者本人额外加一项惩罚。
const ALLY_HIT_BASE_PENALTY := 0.6
const ALLY_HIT_DAMAGE_WEIGHT := 1.0
const SELF_HIT_EXTRA_PENALTY := 0.4


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无棉花炸弹栏位"
	for slot in range(self_state.skills.size()):
		var bomb := self_state.skills[slot] as CottonBombSkill
		if bomb == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_cotton_bomb_option(world, self_state, bomb, slot)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有合适落点"))
			continue
		var purpose := String(option["purpose"])
		var target_label := String(option["target_label"])
		var value := float(option["score"])
		ai._offer_skill(
			slot, option["direction"], SKILL_NAME, target_label, purpose, value,
			"%s·%s·%s(%.2f·命中%d%%)" % [
				SKILL_NAME, purpose, target_label, value,
				roundi(float(option.get("hit_probability", 1.0)) * 100.0)],
			float(option["floor"]), bool(option.get("ball_focus", false)), false,
			option.get("actual_ball_contact") as ActualBallContact,
			option.get("contributions", []))
		ai._annotate_last_offer(option)
		return
	if not has_slot:
		ai._clear_skill_decision(SKILL_NAME)
		return
	ai._report_skill_decision(world, SKILL_NAME, false, "", 0.0, 0.0, reason_code, reason_text)


func has_skill(self_state: WorldView.UnitSnapshot) -> bool:
	for skill in self_state.skills:
		if skill is CottonBombSkill:
			return true
	return false


## 枚举敌人与球的预判落点，跳过会波及己方单位的落点，按最终落点的收益选最优方案。
func _choose_cotton_bomb_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, bomb: CottonBombSkill, slot: int
) -> Dictionary:
	var explosion_radius := bomb.get_explosion_radius()
	if explosion_radius <= 0.0:
		return {"reason_code": "no_range", "reason_text": "棉花炸弹没有爆炸范围"}
	var landing_time := bomb.get_landing_time()
	var origin := self_state.position
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var damage := bomb.get_damage(self_state.unit)
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var anchors := _collect_enemy_anchors(world, self_state, landing_time, velocity_scale)
	var ball_hit := _predict_ball_hit(world, landing_time, velocity_scale)
	if not ball_hit.is_empty():
		anchors.append({
			"position": ball_hit["point"],
			"enemy": null,
			"speed": float(ball_hit["speed"]),
			"radius": float(ball_hit["radius"]),
			"key": 0,
		})
	if anchors.is_empty():
		return {"reason_code": "no_target", "reason_text": "棉花炸弹落点内没有可命中的目标"}

	var best := {}
	var best_value := -INF
	var saw_low_value := false
	for anchor in anchors:
		var offset: Vector2 = anchor["position"] - origin
		if offset.length() <= 0.1:
			continue
		var primary_enemy: WorldView.UnitSnapshot = anchor.get("enemy")
		var is_ball_anchor := primary_enemy == null
		var assessment := ai._assess_projectile_shot(
			world, self_state, "%s|%d|%s" % [SKILL_NAME, slot, str(anchor["key"])],
			offset, landing_time, offset.length(), float(anchor["speed"]), float(anchor["radius"]),
			0.0, explosion_radius, 1, is_ball_anchor, bomb.cooldown)
		var final_offset: Vector2 = assessment["direction"]
		var center := CottonBombSkill.resolve_target_position(origin, final_offset, world.field_bounds)
		var friendly_fire := _friendly_fire_penalty(
			world, self_state, center, explosion_radius, landing_time, velocity_scale, damage)
		var friendly_penalty := float(friendly_fire["penalty"])
		var friendly_count := int(friendly_fire["count"])

		var gross := 0.0
		var enemy_count := 0
		var purpose := ""
		var target_label := ""
		var contributions: Array = []
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			if other.frozen:
				continue
			var predicted := other.position + other.velocity * landing_time * velocity_scale
			if predicted.distance_to(center) > explosion_radius + other.body_radius:
				continue
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, damage, true, ai.heavy_punch_ball_range)
			var advantage_value := float(advantage["value"]) * (
				1.0 if enemy_count == 0 else EXTRA_ENEMY_WEIGHT)
			gross += advantage_value
			contributions.append({"purpose": String(advantage["purpose"]), "value": advantage_value})
			if enemy_count == 0:
				purpose = String(advantage["purpose"])
				target_label = "敌·%s" % (other.unit.display_name if other.unit != null else "")
			enemy_count += 1

		# 附带击球即使没有明确球路收益也要登记，供控制器做自家球门风险判断。
		var contact: ActualBallContact = null
		var ball_purpose := ""
		var ball_value := 0.0
		if not ball_hit.is_empty():
			var ball_point: Vector2 = ball_hit["point"]
			if ball_point.distance_to(center) <= explosion_radius + world.ball_radius:
				var ball_offset := ball_point - center
				var ball_direction := (
					ball_offset.normalized() if not ball_offset.is_zero_approx()
					else final_offset.normalized())
				var route := ai._evaluate_ball_skill_route(world, ball_point, ball_direction)
				ball_purpose = String(route["purpose"])
				if not ball_purpose.is_empty():
					ball_value = float(route["value"]) * (
						1.0 if enemy_count == 0 else INCIDENTAL_BALL_WEIGHT)
					gross += ball_value
				contact = ActualBallContact.make(
					true, clampf(0.6 + 0.3 * velocity_scale, 0.0, 0.9), ball_point, ball_direction,
					skill_ball_speed(bomb, self_state),
					ActualBallContact.Kind.PRIMARY if enemy_count == 0 else ActualBallContact.Kind.INCIDENTAL,
					ActualBallContact.Source.AREA_SWEEP, ball_value > 0.0, ball_purpose)

		if enemy_count <= 0 and contact == null:
			continue
		var floor := ball_floor if enemy_count <= 0 else AiController.SKILL_MIN_ADVANTAGE
		var probability := float(assessment["probability"])
		var value := (gross - friendly_penalty) * probability - float(assessment["cost"])
		if value < floor:
			saw_low_value = true
			continue
		if enemy_count <= 0:
			purpose = ball_purpose
			target_label = "球"
		elif ball_value > 0.0:
			target_label += "+球"
		if enemy_count > 1:
			target_label += "×%d" % enemy_count
		if friendly_count > 0:
			target_label += "·误伤%d" % friendly_count
		if purpose.is_empty():
			purpose = DEFAULT_PURPOSE
		if ball_value > 0.0:
			contributions.append({"purpose": ball_purpose, "value": ball_value})

		# 原始收益先过门槛；同类候选之间按性格加权后的值排序，与控制器择优口径一致。
		var weighted := ai.get_personality_weighted_value(purpose, SKILL_NAME, value, contributions)
		if weighted <= best_value:
			continue
		best_value = weighted
		best = {
			"direction": final_offset,
			"score": value,
			"purpose": purpose,
			"target_label": target_label,
			"floor": floor,
			"ball_focus": enemy_count <= 0,
			"hit_probability": probability,
			"gross_score": gross,
			"cooldown_cost": float(assessment["cost"]),
			"angle_error": float(assessment["angle_error"]),
			"actual_ball_contact": contact,
			"contributions": contributions,
		}

	if best.is_empty():
		if saw_low_value:
			return {"reason_code": "low_value", "reason_text": "可命中的棉花炸弹方案收益不足"}
		return {"reason_code": "no_target", "reason_text": "棉花炸弹落点内没有可命中的目标"}
	return best


## 落点在落地时波及己方单位（含施放者本人）或己方召唤物时的误伤惩罚；不硬性放弃，计入收益比较。
func _friendly_fire_penalty(
	world: WorldView, self_state: WorldView.UnitSnapshot, center: Vector2,
	radius: float, landing_time: float, velocity_scale: float, damage: float
) -> Dictionary:
	var penalty := 0.0
	var count := 0
	for other in world.units:
		if other.team != ai.team:
			continue
		# 施放者本人按当前位置保守判断，友方队友按落地时的预判位置判断。
		var predicted := other.position
		if other.unit != ai.unit:
			predicted += other.velocity * landing_time * velocity_scale
		if predicted.distance_to(center) > radius + other.body_radius:
			continue
		var damage_ratio := clampf(damage / maxf(other.max_health, 1.0), 0.0, 1.5)
		penalty += ALLY_HIT_BASE_PENALTY + damage_ratio * ALLY_HIT_DAMAGE_WEIGHT
		if other.unit == ai.unit:
			penalty += SELF_HIT_EXTRA_PENALTY
		count += 1
	for turret in world.turrets:
		if turret.team != ai.team:
			continue
		if turret.position.distance_to(center) > radius + turret.body_radius:
			continue
		penalty += ALLY_HIT_BASE_PENALTY
		count += 1
	return {"penalty": penalty, "count": count}


func skill_ball_speed(bomb: CottonBombSkill, self_state: WorldView.UnitSnapshot) -> float:
	return maxf(bomb.get_ball_kick_speed(self_state.unit), 0.0)


## 每个敌方单位的落地预判位置。
func _collect_enemy_anchors(
	world: WorldView, self_state: WorldView.UnitSnapshot,
	landing_time: float, velocity_scale: float
) -> Array[Dictionary]:
	var anchors: Array[Dictionary] = []
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if other.frozen:
			continue
		var predicted := other.position + other.velocity * landing_time * velocity_scale
		anchors.append({
			"position": predicted,
			"enemy": other,
			"speed": other.velocity.length(),
			"radius": other.body_radius,
			"key": other.unit.get_instance_id() if other.unit != null else 0,
		})
	return anchors


## 球在落地时的预判位置；球不可攻击或超出预测时域时按保守方式返回空字典。
func _predict_ball_hit(
	world: WorldView, landing_time: float, velocity_scale: float
) -> Dictionary:
	if world.ball_attack_protected:
		return {}
	var time := minf(landing_time, maxf(world.prediction_horizon, 0.0))
	var point := world.predict_ball_position(time, velocity_scale)
	return {
		"point": point,
		"speed": world.ball_velocity.length(),
		"radius": world.ball_radius,
	}
