extends AiSkillEvaluator

## 冰锥：按蓄力剩余时间、连发中心时刻与单枚飞行时间预判敌人位置，达到统一收益线才开始蓄力。
## 蓄力期间每帧重新计算预判方向，并交给运行时按技能允许的角速度逐步转向；
## 蓄满后沿当前实际瞄准方向松开，连发期间保持松开时方向，不逐枚重新瞄准。
## 蓄力控制由 handle_charge() 独占处理，不参与统一择优，也不被反应延迟拦住。

## 蓄力中已锁定目标时，其他目标收益要高出当前目标这么多（比例与绝对值取较大者）才换目标，避免来回摆头。
const CHARGE_SWITCH_GAIN_RATIO := 0.15
const CHARGE_SWITCH_MIN_GAIN := 0.12

## 当前蓄力锁定的目标实例 id；0 表示尚未锁定。蓄力结束、被打断或未蓄力时清空。
var _charge_target_id := 0


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	_charge_target_id = 0
	var skill_name := "冰锥"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无冰锥栏位"
	for slot in range(self_state.skills.size()):
		var spike := self_state.skills[slot] as IceSpikeSkill
		if spike == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_ice_spike_target(world, self_state, spike, slot, 0.0, 0)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有可命中的冰锥目标"))
			continue
		var value := float(option["score"])
		var purpose := String(option["purpose"])
		var target_label := String(option["target_label"])
		# 开始蓄力的方向就是第一次瞄准的方向；之后由蓄力中的逐帧转向逐步跟随目标。
		var offer_direction: Vector2 = ai._apply_aim_error(world, option["direction"], 1.0)
		ai._offer_skill(
			slot, offer_direction, skill_name, target_label, purpose, value,
			"冰锥·蓄力·%s(%.2f)" % [target_label, value], float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)))
		ai._annotate_last_offer(option)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 接管正在进行的冰锥蓄力：每帧把瞄准目标更新为按剩余蓄力时间预判的方向；蓄满立即直接松开。
func handle_charge(world: WorldView, self_state: WorldView.UnitSnapshot) -> bool:
	for slot in range(self_state.skills.size()):
		var spike := self_state.skills[slot] as IceSpikeSkill
		if spike == null:
			continue
		if slot >= self_state.skill_charging.size() or not self_state.skill_charging[slot]:
			continue
		var elapsed := 0.0
		if slot < self_state.skill_charge_elapsed.size():
			elapsed = self_state.skill_charge_elapsed[slot]
		var option := _choose_ice_spike_target(
			world, self_state, spike, slot, elapsed, _charge_target_id)
		if option.has("target_id"):
			_charge_target_id = int(option["target_id"])
		if elapsed + 0.0001 >= spike.get_charge_time():
			var score := maxf(float(option.get("score", 0.8)), 0.8)
			var purpose := String(option.get("purpose", "范围压制"))
			var target_label := String(option.get("target_label", "前方"))
			_charge_target_id = 0
			# 释放方向传零向量：由运行时沿用蓄力期间逐步转到的当前实际瞄准方向，不再一帧甩向新方向。
			ai._request_charge_release(
				world, slot, "冰锥", target_label, purpose, score,
				"冰锥·释放·%s(%.2f)" % [target_label, score])
		else:
			if option.has("direction"):
				ai.intent.charge_aim_direction = ai._apply_aim_error(world, option["direction"], 1.0)
			ai._report_skill_decision(world, "冰锥", false, "", elapsed, 0.0, "charging", "蓄力中")
		return true
	return false


## 比较所有未被灼伤（灼伤会抵消冰冻）的有效敌人，按连发命中概率折减期望收益。
## elapsed 为当前已蓄力时间：0 表示评估是否开始蓄力，大于 0 表示蓄力中按剩余时间更新预判。
## locked_target_id 非 0 时对该目标保留小幅优势，只有其他目标明显更优才换目标。
func _choose_ice_spike_target(
	world: WorldView, self_state: WorldView.UnitSnapshot, spike: IceSpikeSkill, slot: int,
	elapsed: float = 0.0, locked_target_id: int = 0
) -> Dictionary:
	if spike.projectile_speed <= 0.0 or spike.max_distance <= 0.0 or spike.spike_count <= 0:
		return {"reason_code": "no_range", "reason_text": "冰锥没有有效射程"}
	var total_charge := maxf(spike.get_charge_time(), 0.0)
	var remaining_charge := clampf(total_charge - maxf(elapsed, 0.0), 0.0, total_charge)
	var salvo_count := maxi(spike.spike_count, 1)
	var volley_center_time := maxf(0.0, float(salvo_count - 1) * maxf(spike.shot_interval, 0.0) * 0.5)
	var prediction_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var best := {}
	var best_value := -INF
	var locked := {}
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if other.burning:
			continue
		var current_distance := self_state.position.distance_to(other.position)
		var travel_time := current_distance / maxf(spike.projectile_speed, 1.0)
		var lead_time := (remaining_charge + volley_center_time + travel_time) * prediction_scale
		var predicted := other.position + other.velocity * lead_time
		var offset := predicted - self_state.position
		var distance := offset.length()
		if distance <= 0.1 or distance > spike.get_max_travel_distance():
			continue
		var direction := offset / distance
		if not world.has_ball_line(self_state.position, predicted):
			continue
		var effective_damage := spike.damage + (4.0 if other.frozen else 6.0)
		var advantage := ai._evaluate_enemy_skill_advantage(
			world, other, effective_damage, true, ai.heavy_punch_ball_range)
		var gross := float(advantage["value"])
		if not other.frozen:
			gross += 0.25
		var assessment := ai._assess_projectile_shot(
			world, self_state, "冰锥|%d|%d" % [slot, other.unit.get_instance_id()],
			direction, maxf(travel_time, 0.05), distance, other.velocity.length(),
			other.body_radius, spike.projectile_radius, 0.0, salvo_count,
			false, spike.cooldown)
		var value := gross * float(assessment["probability"]) - float(assessment["cost"])
		var option := {
			"direction": assessment["direction"],
			"score": value,
			"purpose": String(advantage["purpose"]),
			"target_label": "敌·%s" % (other.unit.display_name if other.unit != null else ""),
			"target_id": other.unit.get_instance_id() if other.unit != null else 0,
			"floor": AiController.SKILL_MIN_ADVANTAGE,
			"hit_probability": float(assessment["probability"]),
			"gross_score": gross,
			"cooldown_cost": float(assessment["cost"]),
			"angle_error": float(assessment["angle_error"]),
			"stun_damage": float(advantage["value"]),
		}
		if int(option["target_id"]) == locked_target_id:
			locked = option
		if value > best_value:
			best = option
			best_value = value
	if best.is_empty():
		return {"reason_code": "no_target", "reason_text": "没有可命中的有效敌人"}
	if not locked.is_empty() and int(best["target_id"]) != locked_target_id:
		var locked_value := float(locked["score"])
		var switch_gain := maxf(CHARGE_SWITCH_MIN_GAIN, absf(locked_value) * CHARGE_SWITCH_GAIN_RATIO)
		if best_value < locked_value + switch_gain:
			best = locked
	return best
