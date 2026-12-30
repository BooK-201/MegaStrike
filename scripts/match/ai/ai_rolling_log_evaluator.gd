extends AiSkillEvaluator

## 滚木：站定按住蓄力后向身前扔出一根匀速后减速的滚木，穿过屏障、碰墙停止。
## 只从敌人与球的预判位置生成少量方向；每个候选方向对整条滚木滚动走廊做一次几何判定，
## 不做逐帧推演。蓄力期间由 handle_charge() 独占接管：每帧按蓄满射程把瞄准方向更新为最优方向，
## 蓄满即沿当前实际瞄准方向松开。
## 成本模型：每次评估的候选数不超过敌人数加一；每个候选一次通用出手评估、一次墙面截断查询
## （未拦墙时只调用一次直线可通行）、逐敌人一次射程用时与线段圆判定，球路只在球落在走廊内时评估一次。

const SKILL_NAME := "滚木"
## 对敌收益没有给出明确目的时使用的通用目的键。
const DEFAULT_PURPOSE := "远程压制"
## 同一条滚木扫到多个目标时，后续目标与附带击球的收益折减。
const EXTRA_ENEMY_WEIGHT := 0.64
const INCIDENTAL_BALL_WEIGHT := 0.65
## 用“滚木到达用时 ↔ 目标预判位置”做定点迭代的次数。
const ENEMY_AIM_ITERATIONS := 2
const BALL_AIM_ITERATIONS := 2
## 滚木生成在施放者身前时与体型、判定半径之间的间隙，与 RollingLogSkill.release_hold 一致。
const SPAWN_GAP := 2.0
## 蓄力中已锁定目标时，其他目标收益要高出当前目标这么多（比例与绝对值取较大者）才换目标。
const CHARGE_SWITCH_GAIN_RATIO := 0.15
const CHARGE_SWITCH_MIN_GAIN := 0.12

## 当前蓄力锁定的目标实例 id；0 表示尚未锁定。蓄力结束、被打断或未蓄力时清空。
var _charge_target_id := 0


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	_charge_target_id = 0
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无滚木栏位"
	for slot in range(self_state.skills.size()):
		var log_skill := self_state.skills[slot] as RollingLogSkill
		if log_skill == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_rolling_log_option(world, self_state, log_skill, slot, 0.0, 0)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "滚木路径上没有值得攻击的目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		var target_label := String(option["target_label"])
		ai._offer_skill(
			slot, option["direction"], SKILL_NAME, target_label, purpose, value,
			"%s·蓄力·%s(%.2f·命中%d%%)" % [
				SKILL_NAME, target_label, value,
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
		if skill is RollingLogSkill:
			return true
	return false


## 接管正在进行的滚木蓄力：每帧按蓄满射程把瞄准方向更新为最优方向；蓄满立即沿当前实际瞄准方向松开。
func handle_charge(world: WorldView, self_state: WorldView.UnitSnapshot) -> bool:
	for slot in range(self_state.skills.size()):
		var log_skill := self_state.skills[slot] as RollingLogSkill
		if log_skill == null:
			continue
		if slot >= self_state.skill_charging.size() or not self_state.skill_charging[slot]:
			continue
		var elapsed := 0.0
		if slot < self_state.skill_charge_elapsed.size():
			elapsed = self_state.skill_charge_elapsed[slot]
		var option := _choose_rolling_log_option(
			world, self_state, log_skill, slot, elapsed, _charge_target_id)
		if option.has("target_id"):
			_charge_target_id = int(option["target_id"])
		if elapsed + 0.0001 >= log_skill.get_charge_time():
			var score := maxf(float(option.get("score", 0.8)), 0.8)
			var purpose := String(option.get("purpose", DEFAULT_PURPOSE))
			var target_label := String(option.get("target_label", "前方"))
			_charge_target_id = 0
			ai._request_charge_release(
				world, slot, SKILL_NAME, target_label, purpose, score,
				"%s·释放·%s(%.2f)" % [SKILL_NAME, target_label, score],
				option.get("actual_ball_contact") as ActualBallContact)
		else:
			if option.has("direction"):
				ai.intent.charge_aim_direction = option["direction"]
				ai._report_skill_decision(world, SKILL_NAME, false, "", elapsed, 0.0, "charging", "蓄力中")
			else:
				ai._report_skill_decision(
					world, SKILL_NAME, false, "", elapsed, 0.0, "charging",
					String(option.get("reason_text", "蓄力中")))
		return true
	return false


## 枚举敌人与球的预判方向，按整条滚木滚动走廊的收益选最优方案；屏障不阻挡，墙面截断走廊。
func _choose_rolling_log_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, log_skill: RollingLogSkill,
	slot: int, elapsed: float, locked_target_id: int
) -> Dictionary:
	var charge_elapsed := maxf(elapsed, log_skill.get_charge_time())
	var total_distance := log_skill.get_total_distance(charge_elapsed)
	var speed := maxf(log_skill.roll_speed, 0.0)
	var log_radius := maxf(log_skill.log_radius, 1.0)
	var spawn_offset := maxf(self_state.body_radius, 0.0) + log_radius + SPAWN_GAP
	if total_distance <= 0.0 or speed <= 0.0:
		return {"reason_code": "no_range", "reason_text": "滚木没有有效射程"}
	var origin := self_state.position
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var damage := log_skill.get_damage(self_state.unit)
	var ball_floor := maxf(AiController.SKILL_MIN_ADVANTAGE, maxf(ai.missile_min_ball_score, 0.0))
	var anchors := _collect_enemy_anchors(
		world, self_state, log_skill, charge_elapsed, spawn_offset, velocity_scale)
	var ball_hit := _predict_ball_hit(
		world, origin, log_skill, charge_elapsed, spawn_offset, velocity_scale)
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
		return {"reason_code": "no_target", "reason_text": "滚木射程内没有可命中的目标"}

	var best := {}
	var best_value := -INF
	var locked := {}
	var locked_weighted := -INF
	var saw_low_value := false
	for anchor in anchors:
		var offset: Vector2 = anchor["position"] - origin
		var distance := offset.length()
		if distance <= 0.1:
			continue
		var primary_enemy: WorldView.UnitSnapshot = anchor.get("enemy")
		var is_ball_anchor := primary_enemy == null
		# 复用通用出手评估取命中概率与冷却成本，瞄准误差只在这里叠加一次。
		var assessment := ai._assess_projectile_shot(
			world, self_state, "%s|%d|%s" % [SKILL_NAME, slot, str(anchor["key"])],
			offset.normalized(), maxf(float(anchor["time"]), 0.05),
			distance, float(anchor["speed"]), float(anchor["radius"]),
			log_radius, 0.0, 1, is_ball_anchor, log_skill.cooldown)
		var heading: Vector2 = assessment["direction"]
		var spawn_point := origin + heading * spawn_offset
		var wall_travel := SkillRollingLog.clear_wall_distance(
			world.terrain, spawn_point, heading, maxf(total_distance, 0.0))
		var corridor := spawn_offset + wall_travel
		var corridor_end := origin + heading * corridor
		if corridor <= spawn_offset + 0.0001:
			continue

		var gross := 0.0
		var enemy_count := 0
		var purpose := ""
		var target_label := ""
		var first_target_id := 0
		var contributions: Array = []
		for other in world.units:
			if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
				continue
			if _enemy_hit_time(
				log_skill, origin, heading, corridor_end, spawn_offset,
				other, velocity_scale, charge_elapsed
			) < 0.0:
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
				first_target_id = other.unit.get_instance_id() if other.unit != null else 0
			enemy_count += 1

		# 附带击球即使没有明确球路收益也要登记，供控制器做自家球门风险判断。
		var contact: ActualBallContact = null
		var ball_purpose := ""
		var ball_value := 0.0
		if not ball_hit.is_empty() and SkillRollingLog.segment_hits_circle(
			origin, corridor_end, ball_hit["point"], world.ball_radius + log_radius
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
				log_skill.get_ball_kick_speed(self_state.unit),
				ActualBallContact.Kind.PRIMARY if enemy_count == 0 else ActualBallContact.Kind.INCIDENTAL,
				ActualBallContact.Source.DIRECT_PATH, ball_value > 0.0, ball_purpose)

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
		var option := {
			"direction": heading,
			"score": value,
			"purpose": purpose,
			"target_label": target_label,
			"target_id": first_target_id,
			"floor": floor,
			"ball_focus": enemy_count <= 0,
			"hit_probability": probability,
			"gross_score": gross,
			"cooldown_cost": float(assessment["cost"]),
			"angle_error": float(assessment["angle_error"]),
			"actual_ball_contact": contact,
			"contributions": contributions,
		}
		var weighted := ai.get_personality_weighted_value(purpose, SKILL_NAME, value, contributions)
		if first_target_id == locked_target_id:
			locked = option
			locked_weighted = weighted
		if weighted > best_value:
			best_value = weighted
			best = option
	if best.is_empty():
		if saw_low_value:
			return {"reason_code": "low_value", "reason_text": "可命中的滚木方案收益不足"}
		return {"reason_code": "no_target", "reason_text": "滚木射程内没有可命中的目标"}
	if not locked.is_empty() and int(best.get("target_id", 0)) != locked_target_id:
		var switch_gain := maxf(CHARGE_SWITCH_MIN_GAIN, absf(locked_weighted) * CHARGE_SWITCH_GAIN_RATIO)
		if best_value < locked_weighted + switch_gain:
			best = locked
	return best


## 敌人在滚木到达时的预判位置；飞不出那么远的敌人不作为候选。
func _collect_enemy_anchors(
	world: WorldView, self_state: WorldView.UnitSnapshot, log_skill: RollingLogSkill,
	charge_elapsed: float, spawn_offset: float, velocity_scale: float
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
			var travel := origin.distance_to(predicted) - spawn_offset
			if travel <= 0.0:
				time = 0.0
				predicted = other.position
				break
			var arrival := log_skill.get_travel_time(travel, charge_elapsed)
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


## 球在滚木到达时的预判位置与到达用时；球不可攻击或滚木够不着时返回空字典。
func _predict_ball_hit(
	world: WorldView, origin: Vector2, log_skill: RollingLogSkill,
	charge_elapsed: float, spawn_offset: float, velocity_scale: float
) -> Dictionary:
	if world.ball_attack_protected:
		return {}
	var point := world.ball_position
	var time := 0.0
	for _iteration in range(BALL_AIM_ITERATIONS):
		var travel := origin.distance_to(point) - spawn_offset
		if travel <= 0.0:
			time = 0.0
			point = world.predict_ball_position(0.0, velocity_scale)
			break
		var arrival := log_skill.get_travel_time(travel, charge_elapsed)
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


## 敌人是否会被沿 heading 滚到 corridor_end 的滚木扫到；会则返回预计命中用时，否则返回 -1。
func _enemy_hit_time(
	log_skill: RollingLogSkill, origin: Vector2, heading: Vector2, corridor_end: Vector2,
	spawn_offset: float, other: WorldView.UnitSnapshot, velocity_scale: float,
	charge_elapsed: float
) -> float:
	var along := maxf((other.position - origin).dot(heading) - spawn_offset, 0.0)
	var arrival := log_skill.get_travel_time(along, charge_elapsed)
	if arrival < 0.0:
		return -1.0
	var predicted := other.position + other.velocity * arrival * velocity_scale
	if not SkillRollingLog.segment_hits_circle(
		origin, corridor_end, predicted,
		other.body_radius + maxf(log_skill.log_radius, 1.0)
	):
		return -1.0
	return arrival
