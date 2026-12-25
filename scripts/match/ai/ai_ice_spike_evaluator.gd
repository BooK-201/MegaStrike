extends AiSkillEvaluator

## 冰锥：按蓄力剩余时间、连发中心时刻与单枚飞行时间预判敌人位置，达到统一收益线才开始蓄力。
## 蓄力期间每帧重新计算预判方向，并交给运行时按技能允许的角速度逐步转向；
## 蓄满后沿当前实际瞄准方向松开，连发期间保持松开时方向，不逐枚重新瞄准。
## 蓄力控制由 handle_charge() 独占处理，不参与统一择优，也不被反应延迟拦住。

## 蓄力中已锁定目标时，其他目标收益要高出当前目标这么多（比例与绝对值取较大者）才换目标，避免来回摆头。
const CHARGE_SWITCH_GAIN_RATIO := 0.15
const CHARGE_SWITCH_MIN_GAIN := 0.12

## 松开时曾发现球路直指本门后的记忆：按时间衰减，只软扣随后同类击球候选，不阻止松开（D-153）。
const RELEASE_RISK_MEMORY_SECONDS := 6.0
const RELEASE_RISK_PENALTY := 0.22

## 当前蓄力锁定的目标实例 id；0 表示尚未锁定。蓄力结束、被打断或未蓄力时清空。
var _charge_target_id := 0
## 最近一次松开时发现直入本门风险的时刻；负无穷表示没有记忆。
var _release_risk_at := -INF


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
		# 方向已在 _choose_ice_spike_target 内按最终施放方向（含瞄准误差）定好，
		# 球路收益与自家球门风险也按同一方向结算，这里不再二次叠误差。
		ai._offer_skill(
			slot, option["direction"], skill_name, target_label, purpose, value,
			"冰锥·蓄力·%s(%.2f)" % [target_label, value],
			float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE)),
			bool(option.get("ball_primary", false)), false,
			option.get("actual_ball_contact") as ActualBallContact)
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
			# 松开瞬间才看清的直入本门风险只记入短期记忆，用来降低随后同类击球选择；
			# 本次松开仍按 D-153 直接放行，不因风险改向或取消。
			if bool(option.get("saw_hard_risk", false)) \
					or String(option.get("reason_code", "")) == "own_goal_risk":
				_release_risk_at = world.elapsed_time
			# 松开放行仍走 D-153 链路；这里只把本帧预判的球接触交给事件做只读记录，不据此取消释放。
			ai._request_charge_release(
				world, slot, "冰锥", target_label, purpose, score,
				"冰锥·释放·%s(%.2f)" % [target_label, score],
				option.get("actual_ball_contact") as ActualBallContact)
		else:
			if option.has("direction"):
				ai.intent.charge_aim_direction = option["direction"]
				ai._report_skill_decision(world, "冰锥", false, "", elapsed, 0.0, "charging", "蓄力中")
			elif String(option.get("reason_code", "")) == "own_goal_risk":
				# 蓄力中所有候选的预计球路都直指本方球门：不再改朝向，保持当前瞄准角继续蓄力。
				# 松开仍按 D-153 在蓄满时进行；这里只记录风险，供观察与回溯。
				ai._report_skill_decision(
					world, "冰锥", false, "", elapsed, 0.0, "own_goal_risk",
					String(option.get("reason_text", "蓄力瞄准方向的球路直指本方球门")))
			else:
				ai._report_skill_decision(world, "冰锥", false, "", elapsed, 0.0, "charging", "蓄力中")
		return true
	return false


## 松开时记录的风险按时间线性衰减，返回本帧对同类击球候选的软惩罚。
## 只影响候选收益比较，不拦截松开、不改瞄准误差，也不跨对局持久化。
func _release_risk_penalty(world: WorldView) -> float:
	if _release_risk_at < 0.0:
		return 0.0
	var since := maxf(world.elapsed_time - _release_risk_at, 0.0)
	var remaining := clampf(1.0 - since / RELEASE_RISK_MEMORY_SECONDS, 0.0, 1.0)
	if remaining <= 0.0:
		_release_risk_at = -INF
		return 0.0
	return RELEASE_RISK_PENALTY * remaining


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
	var saw_hard_risk := false
	var hard_reason := ""
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if other.burning:
			continue
		var current_distance := self_state.position.distance_to(other.position)
		var travel_time := current_distance / maxf(spike.projectile_speed, 1.0)
		var shot_time := maxf(travel_time, 0.05)
		var lead_time := (remaining_charge + volley_center_time + travel_time) * prediction_scale
		var predicted := other.position + other.velocity * lead_time
		var offset := predicted - self_state.position
		var distance := offset.length()
		if distance <= 0.1 or distance > spike.get_max_travel_distance():
			continue
		var direction := offset / distance
		if not world.has_ball_line(self_state.position, predicted):
			continue
		var shot := ai._assess_projectile_shot(
			world, self_state, "冰锥|%d|%d" % [slot, other.unit.get_instance_id()],
			direction, shot_time, distance, other.velocity.length(),
			other.body_radius, spike.projectile_radius, 0.0, salvo_count,
			false, spike.cooldown)
		# 蓄力与释放的实际朝向就是这里给出的方向（含瞄准误差与难度摆动），球路结算必须用同一方向，
		# 否则会出现“评估认为安全、实际弹道却直指本门”的偏差。这里只叠一次，调用方不再重复叠。
		var final_direction: Vector2 = ai._apply_aim_error(world, shot["direction"], 1.0)
		var kick_speed := maxf(spike.get_ball_kick_speed(self_state.unit), 0.0)
		var ball_side := {}
		if kick_speed > 0.0:
			ball_side = ai._projectile_ball_side_effect(
				world, self_state.position, final_direction, distance,
				remaining_charge + shot_time, spike.projectile_radius, 0.0, false,
				other, prediction_scale)
		var ball_first := (
			not ball_side.is_empty() and not bool(ball_side.get("enemy_hit", true)))
		var option := {}
		var option_value := 0.0
		if ball_first:
			# 冰锥撞到球即消失：球先于敌人被命中时敌人不会被打中，这次出手只剩球路效果。
			if kick_speed <= 0.0:
				# 撞球却没有击球速度，等于白白消耗一次冰锥，不再作为候选。
				continue
			var ball_route := ai._evaluate_ball_skill_route(
				world, ball_side["point"], final_direction)
			if String(ball_route.get("purpose", "")).is_empty():
				continue
			var contact := ai._projectile_ball_contact(
				world, self_state.position, ball_side["point"], final_direction,
				float(shot["probability"]), kick_speed, false,
				ActualBallContact.Kind.PRIMARY, true,
				ball_side.get("out_direction", Vector2.ZERO),
				float(ball_side.get("confidence_scale", 1.0)))
			contact.purpose = String(ball_route["purpose"])
			var risk := world.assess_own_goal_risk(
				contact, ai._own_goal_position(world), ai.team)
			if bool(risk.get("hard", false)):
				saw_hard_risk = true
				hard_reason = String(risk.get("reason", "球路直指本方球门"))
				continue
			var ball_gross := float(ball_route["value"])
			# 松开时见过的直入本门风险只在这里软扣一次，随记忆时间衰减；不叠加第二次风险扣分。
			var risk_memory := _release_risk_penalty(world)
			option_value = (
				ball_gross * float(shot["probability"]) - float(shot["cost"]) - risk_memory)
			option = {
				"direction": final_direction,
				"score": option_value,
				"purpose": String(ball_route["purpose"]),
				"target_label": "球",
				"target_id": other.unit.get_instance_id() if other.unit != null else 0,
				"floor": AiController.SKILL_MIN_ADVANTAGE,
				"hit_probability": float(shot["probability"]),
				"gross_score": ball_gross,
				"cooldown_cost": float(shot["cost"]),
				"angle_error": float(shot["angle_error"]),
				"stun_damage": 0.0,
				"ball_primary": true,
				"risk_memory_penalty": risk_memory,
				"actual_ball_contact": contact,
			}
		else:
			var effective_damage := spike.get_damage(self_state.unit) + (4.0 if other.frozen else 6.0)
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, effective_damage, true, ai.heavy_punch_ball_range)
			var gross := float(advantage["value"])
			if not other.frozen:
				gross += 0.25
			option_value = gross * float(shot["probability"]) - float(shot["cost"])
			option = {
				"direction": final_direction,
				"score": option_value,
				"purpose": String(advantage["purpose"]),
				"target_label": "敌·%s" % (other.unit.display_name if other.unit != null else ""),
				"target_id": other.unit.get_instance_id() if other.unit != null else 0,
				"floor": AiController.SKILL_MIN_ADVANTAGE,
				"hit_probability": float(shot["probability"]),
				"gross_score": gross,
				"cooldown_cost": float(shot["cost"]),
				"angle_error": float(shot["angle_error"]),
				"stun_damage": float(advantage["value"]),
				"ball_primary": false,
			}
		if int(option["target_id"]) == locked_target_id:
			locked = option
		if option_value > best_value:
			best = option
			best_value = option_value
	if best.is_empty():
		if saw_hard_risk:
			return {
				"reason_code": "own_goal_risk",
				"reason_text": "预计触球后%s，放弃该冰锥目标" % hard_reason,
			}
		return {"reason_code": "no_target", "reason_text": "没有可命中的有效敌人"}
	if not locked.is_empty() and int(best["target_id"]) != locked_target_id:
		var locked_value := float(locked["score"])
		var switch_gain := maxf(CHARGE_SWITCH_MIN_GAIN, absf(locked_value) * CHARGE_SWITCH_GAIN_RATIO)
		if best_value < locked_value + switch_gain:
			best = locked
	if saw_hard_risk:
		best["saw_hard_risk"] = true
	return best
