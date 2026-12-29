extends AiSkillEvaluator

## 星坠：不被墙壁与屏障阻挡的穿透弧形重攻击，施放者站定到弧带减速为止。
## 只从敌人与球的预判位置生成少量方向；每个最终方向对完整飞行走廊做一次几何判定，不做逐帧推演。
## 成本模型：每次评估的候选数不超过敌人数加一；每个候选做一次通用出手命中评估、逐敌人一次弧带判定，
## 球路只在球落在该方向的走廊内时评估一次；没有多步模拟，也没有逐候选的地形搜索。

const SKILL_NAME := "星坠"
## 对敌收益没有给出明确目的时使用的通用目的键。
const DEFAULT_PURPOSE := "穿透压制"
## 同一条弧带扫到多个目标时，后续目标与附带击球的收益折减。
const EXTRA_ENEMY_WEIGHT := 0.64
const INCIDENTAL_BALL_WEIGHT := 0.65
## 用“弧带到达用时 ↔ 目标预判位置”做定点迭代的次数；弧带减速后远处的用时变化已很小。
const ENEMY_AIM_ITERATIONS := 2
const BALL_AIM_ITERATIONS := 3


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无星坠栏位"
	for slot in range(self_state.skills.size()):
		var skill := self_state.skills[slot] as StarFallSkill
		if skill == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_star_fall_option(world, self_state, skill, slot)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "星坠飞行走廊内没有值得攻击的目标"))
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
		if skill is StarFallSkill:
			return true
	return false


## 枚举敌人与球的预判方向，按整条弧带飞行走廊的收益选最优方案；墙体与屏障不参与阻挡判断。
func _choose_star_fall_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, skill: StarFallSkill, slot: int
) -> Dictionary:
	var origin := self_state.position
	var half_angle := skill.get_arc_half_angle()
	var start_radius := maxf(self_state.body_radius, 0.0)
	var reach := skill.get_max_reach(start_radius)
	if half_angle <= 0.0 or skill.launch_speed <= 0.0 or reach <= start_radius:
		return {"reason_code": "no_range", "reason_text": "星坠没有有效射程"}

	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var damage := skill.get_damage(self_state.unit)
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var anchors := _collect_enemy_anchors(world, self_state, skill, start_radius, velocity_scale)
	var ball_hit := _predict_ball_hit(world, origin, skill, start_radius, velocity_scale)
	if not ball_hit.is_empty():
		anchors.append({
			"position": ball_hit["point"],
			"enemy": null,
			"time": float(ball_hit["time"]),
			"speed": float(ball_hit["speed"]),
			"radius": world.ball_radius,
			"key": 0,
		})
	if anchors.is_empty():
		return {"reason_code": "no_target", "reason_text": "星坠射程内没有可命中的目标"}

	var best := {}
	var best_value := -INF
	var saw_low_value := false
	for anchor in anchors:
		var offset: Vector2 = anchor["position"] - origin
		var distance := offset.length()
		if distance <= 0.1:
			continue
		var primary_enemy: WorldView.UnitSnapshot = anchor.get("enemy")
		var is_ball_anchor := primary_enemy == null
		# 弧带越远越宽：复用通用出手评估（只借用它的命中概率与成本口径，与投射物词条无关），
		# 把该距离处的半弦长作为它的半径参数，得到随距离放宽的命中概率；
		# 瞄准误差只在这里叠加一次，命中与球路都使用叠加后的最终方向。
		var assessment := ai._assess_projectile_shot(
			world, self_state, "%s|%d|%s" % [SKILL_NAME, slot, str(anchor["key"])],
			offset.normalized(), maxf(float(anchor["time"]), 0.05),
			distance, float(anchor["speed"]), float(anchor["radius"]),
			distance * sin(half_angle), 0.0, 1,
			is_ball_anchor, skill.cooldown)
		var heading: Vector2 = assessment["direction"]

		var gross := 0.0
		var enemy_count := 0
		var purpose := ""
		var target_label := ""
		var contributions: Array = []
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			if _enemy_hit_time(skill, origin, heading, half_angle, start_radius, reach, other, velocity_scale) < 0.0:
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
		if (
			not ball_hit.is_empty()
			and SkillStarFall.circle_intersects_arc(
				origin, heading, half_angle, start_radius, reach,
				ball_hit["point"], world.ball_radius)
		):
			var ball_point: Vector2 = ball_hit["point"]
			var route := ai._evaluate_ball_skill_route(world, ball_point, heading)
			ball_purpose = String(route["purpose"])
			if not ball_purpose.is_empty():
				ball_value = float(route["value"]) * (
					1.0 if enemy_count == 0 else INCIDENTAL_BALL_WEIGHT)
				gross += ball_value
			contact = ActualBallContact.make(
				true, clampf(0.55 + 0.35 * velocity_scale, 0.0, 0.9), ball_point, heading,
				skill.get_ball_kick_speed(self_state.unit),
				ActualBallContact.Kind.PRIMARY if enemy_count == 0 else ActualBallContact.Kind.INCIDENTAL,
				ActualBallContact.Source.AREA_SWEEP, ball_value > 0.0, ball_purpose)

		if enemy_count <= 0 and contact == null:
			continue
		var floor := ball_floor if enemy_count <= 0 else AiController.SKILL_MIN_ADVANTAGE
		var probability := float(assessment["probability"])
		var value := gross * probability - float(assessment["cost"])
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
			"direction": heading,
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
			return {"reason_code": "low_value", "reason_text": "可命中的星坠方案收益不足"}
		return {"reason_code": "no_target", "reason_text": "星坠射程内没有可命中的目标"}
	return best


## 敌人在弧带到达自己时的预判位置；飞不出那么远的敌人不作为候选。
func _collect_enemy_anchors(
	world: WorldView, self_state: WorldView.UnitSnapshot, skill: StarFallSkill,
	start_radius: float, velocity_scale: float
) -> Array[Dictionary]:
	var origin := self_state.position
	var anchors: Array[Dictionary] = []
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		var predicted := other.position
		var time := 0.0
		var reachable := true
		for _iteration in range(ENEMY_AIM_ITERATIONS):
			var arrival := skill.get_arrival_time(origin.distance_to(predicted), start_radius)
			if arrival < 0.0:
				reachable = false
				break
			time = arrival
			predicted = other.position + other.velocity * time * velocity_scale
		if not reachable:
			continue
		anchors.append({
			"position": predicted,
			"enemy": other,
			"time": time,
			"speed": other.velocity.length(),
			"radius": other.body_radius,
			"key": other.unit.get_instance_id() if other.unit != null else 0,
		})
	return anchors


## 球在弧带到达时的预判位置与到达用时；球不可攻击或弧带够不着时返回空字典。
func _predict_ball_hit(
	world: WorldView, origin: Vector2, skill: StarFallSkill,
	start_radius: float, velocity_scale: float
) -> Dictionary:
	if world.ball_attack_protected:
		return {}
	var point := world.ball_position
	var time := 0.0
	for _iteration in range(BALL_AIM_ITERATIONS):
		var arrival := skill.get_arrival_time(origin.distance_to(point), start_radius)
		if arrival < 0.0:
			return {}
		# 球路只可信到预测时域；超出部分按时域末的位置估算。
		time = minf(arrival, maxf(world.prediction_horizon, 0.0))
		var next := world.predict_ball_position(time, velocity_scale)
		var converged := next.distance_to(point) < 0.5
		point = next
		if converged:
			break
	return {
		"point": point,
		"time": time,
		"speed": world.ball_velocity.length(),
	}


## 敌人是否会被沿 heading 飞行的弧带扫到；会则返回预计命中用时，否则返回 -1。
func _enemy_hit_time(
	skill: StarFallSkill, origin: Vector2, heading: Vector2, half_angle: float,
	start_radius: float, reach: float, other: WorldView.UnitSnapshot, velocity_scale: float
) -> float:
	var along := (other.position - origin).dot(heading)
	var arrival := skill.get_arrival_time(maxf(along, 0.0), start_radius)
	if arrival < 0.0:
		return -1.0
	var predicted := other.position + other.velocity * arrival * velocity_scale
	if not SkillStarFall.circle_intersects_arc(
		origin, heading, half_angle, start_radius, reach, predicted, other.body_radius
	):
		return -1.0
	return arrival
