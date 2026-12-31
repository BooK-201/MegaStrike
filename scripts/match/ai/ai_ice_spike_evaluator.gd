extends AiSkillEvaluator

## 冰锥：按蓄力剩余时间、连发中心时刻与单枚飞行时间预判敌人与球的位置，达到统一收益线才开始蓄力。
## 球与敌人都是直接候选目标；蓄力期间每帧重新计算预判方向，并交给运行时按技能允许的角速度逐步转向。
## 至少蓄出 1 枚后，球类直接目标/紧迫解围命中达标即提前松开，不再固定等到数量上限；
## 蓄力中球进入攻击范围时优先取消蓄力切回普通击打；无有效目标或全部候选有直入本门硬风险时取消蓄力。
## 蓄力控制由 handle_charge() 独占处理，不参与统一择优，也不被反应延迟拦住。

## 蓄力中已锁定目标时，其他目标收益要高出当前目标这么多（比例与绝对值取较大者）才换目标，避免来回摆头。
const CHARGE_SWITCH_GAIN_RATIO := 0.15
const CHARGE_SWITCH_MIN_GAIN := 0.12

## 松开时曾发现球路直指本门后的记忆：按时间衰减，只软扣随后同类击球候选，不阻止松开（D-153）。
const RELEASE_RISK_MEMORY_SECONDS := 6.0
const RELEASE_RISK_PENALTY := 0.22

## 当前枚数命中概率已经足够高时不再等待下一枚冰锥，按当前枚数提前松开。
const CHARGE_RELEASE_HIT_PROBABILITY := 0.82
## 提前松开前要求实际蓄力瞄准方向已基本对齐预判方向，避免松开瞬间一帧甩向新目标。
const CHARGE_RELEASE_MAX_AIM_ERROR_RADIANS := 0.25
## 取消蓄力后短时间内不再重新提交同一槽位的蓄力候选，避免“取消—重新蓄力”来回抖动。
const CHARGE_CANCEL_REOFFER_DELAY := 0.4
## 球作为直接目标时使用的锁定 id；与 Unit 实例 id（正整数）区分，0 表示尚未锁定。
const BALL_TARGET_ID := -1

## 当前蓄力锁定的目标实例 id；0 表示尚未锁定。蓄力结束、被打断或未蓄力时清空。
var _charge_target_id := 0
## 最近一次松开时发现直入本门风险的时刻；负无穷表示没有记忆。
var _release_risk_at := -INF
## 最近一次取消蓄力后重新允许提交蓄力候选的时刻；负无穷表示不受限。
var _cancel_reoffer_until := -INF
## 最近观察到的世界累计时间；时间回退（新开一场/重新开始）时清理跨场缓存。
var _last_world_elapsed_time := -INF


## 世界累计时间回退视为新一场或重启：清空目标锁定、风险记忆与取消重蓄冷却。
func _observe_world_time(world: WorldView) -> void:
	if world.elapsed_time + 0.0001 < _last_world_elapsed_time:
		_charge_target_id = 0
		_release_risk_at = -INF
		_cancel_reoffer_until = -INF
	_last_world_elapsed_time = world.elapsed_time


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	_observe_world_time(world)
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
		if world.elapsed_time < _cancel_reoffer_until:
			reason_code = "charge_cancelled"
			reason_text = "刚取消蓄力，暂不重新蓄力"
			continue
		if _ball_strike_priority(world, self_state):
			reason_code = "strike_priority"
			reason_text = "球已进入攻击范围，优先普通击打"
			continue
		var ball_urgent := _ball_threatens_own_goal(world)
		var max_count := maxi(spike.spike_count, 1)
		var interval := maxf(spike.charge_time, 0.0001)
		var total_charge := maxf(spike.get_charge_time(), 0.0)
		# 第一枚冰锥就绪时刻与蓄满时刻各评估一次：球类目标/急迫解围按第一枚预判，敌人目标按蓄满预判。
		var first_option := _choose_ice_spike_target(
			world, self_state, spike, slot, 0.0, 0, interval, 1, ball_urgent)
		var full_option := {}
		var option := {}
		var invalid_reason_option := first_option
		if ball_urgent:
			if _option_is_ball_primary(first_option) and _option_valid(world, first_option):
				option = first_option
			else:
				reason_code = "own_goal_risk"
				reason_text = "球逼近本方球门且没有可用的冰锥解围路线"
				continue
		elif _option_is_ball_primary(first_option) and _option_valid(world, first_option):
			option = first_option
		else:
			full_option = _choose_ice_spike_target(
				world, self_state, spike, slot, 0.0, 0, total_charge, max_count)
			if _option_valid(world, full_option):
				option = full_option
			elif _option_valid(world, first_option):
				option = first_option
			else:
				invalid_reason_option = full_option if not full_option.is_empty() else first_option
				reason_code = String(invalid_reason_option.get("reason_code", "no_target"))
				reason_text = String(invalid_reason_option.get("reason_text", "没有可命中的冰锥目标"))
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


## 接管正在进行的冰锥蓄力：每帧更新瞄准目标；球进入攻击范围时取消切回普通击打，
## 至少蓄出 1 枚且当前方案达标时提前松开；无有效目标或硬风险时取消蓄力，不再蓄满硬放。
func handle_charge(world: WorldView, self_state: WorldView.UnitSnapshot) -> bool:
	_observe_world_time(world)
	for slot in range(self_state.skills.size()):
		var spike := self_state.skills[slot] as IceSpikeSkill
		if spike == null:
			continue
		if slot >= self_state.skill_charging.size() or not self_state.skill_charging[slot]:
			continue
		var elapsed := 0.0
		if slot < self_state.skill_charge_elapsed.size():
			elapsed = self_state.skill_charge_elapsed[slot]
		var max_count := maxi(spike.spike_count, 0)
		var interval := maxf(spike.charge_time, 0.0001)
		var total_charge := maxf(spike.get_charge_time(), 0.0)
		var charged := spike.get_spike_count_for_charge(elapsed)
		# 球已进入攻击范围且允许普通击打：立即取消蓄力，让同帧的普通击打接管防守/触球。
		if _ball_strike_priority(world, self_state):
			return _cancel_charge(
				world, self_state, slot, elapsed, "strike_priority", "取消蓄力：球已进入攻击范围")
		var ball_urgent := _ball_threatens_own_goal(world)
		var locked := _charge_target_id
		var current := {}
		if charged >= 1:
			current = _choose_ice_spike_target(
				world, self_state, spike, slot, elapsed, locked, 0.0, charged, ball_urgent)
		var current_valid := _option_valid(world, current)
		# 当前已蓄出的枚数就能直接处理球且达标：对齐后立即松开（或继续对准目标）。
		if current_valid and _option_is_ball_primary(current):
			return _release_or_aim(world, self_state, slot, elapsed, current)
		var next_delay := 0.0
		var next_count := charged
		if charged < max_count:
			next_delay = maxf(float(charged + 1) * interval - elapsed, 0.0)
			next_count = charged + 1
		var next_option := {}
		if next_count >= 1:
			next_option = _choose_ice_spike_target(
				world, self_state, spike, slot, elapsed, locked, next_delay, next_count, ball_urgent)
		var next_valid := _option_valid(world, next_option)
		if ball_urgent:
			if not (next_valid and _option_is_ball_primary(next_option)):
				return _cancel_charge(
					world, self_state, slot, elapsed, "own_goal_risk",
					"取消蓄力：球逼近本方球门且没有可用的冰锥解围路线")
			# 当前方案不处理球而下一枚可以解围：等下一枚，不再朝无关目标释放。
			return _continue_charge(world, self_state, slot, elapsed, next_option)
		if current_valid:
			var release_now := charged >= max_count or not next_valid
			if not release_now:
				var current_score := _effective_option_score(world, current)
				var next_score := _effective_option_score(world, next_option)
				release_now = (
					next_score <= current_score + 0.0001
					or float(current.get("hit_probability", 0.0))
						>= CHARGE_RELEASE_HIT_PROBABILITY)
			if release_now:
				return _release_or_aim(world, self_state, slot, elapsed, current)
			return _continue_charge(world, self_state, slot, elapsed, next_option)
		if charged >= max_count:
			return _cancel_charge(
				world, self_state, slot, elapsed, _invalid_charge_reason(current, next_option),
				"取消蓄力：没有值得出手的冰锥目标")
		if next_valid:
			return _continue_charge(world, self_state, slot, elapsed, next_option)
		# 第一/下一枚单独出手收益不足但蓄满后可能达标时，仍按蓄满预判继续蓄力。
		var full_option := {}
		if charged < max_count and next_count < max_count:
			full_option = _choose_ice_spike_target(
				world, self_state, spike, slot, elapsed, locked,
				maxf(total_charge - elapsed, 0.0), max_count)
		if _option_valid(world, full_option):
			return _continue_charge(world, self_state, slot, elapsed, full_option)
		return _cancel_charge(
			world, self_state, slot, elapsed, _invalid_charge_reason(current, next_option),
			"取消蓄力：没有值得出手的冰锥目标")
	return false


## 松开前的最后一步：实际瞄准方向已基本对齐目标时松开，否则继续向该目标逐步转向。
func _release_or_aim(
	world: WorldView, self_state: WorldView.UnitSnapshot, slot: int, elapsed: float,
	option: Dictionary
) -> bool:
	var option_direction := Vector2(option.get("direction", Vector2.ZERO))
	if _charge_aim_aligned(self_state, slot, option_direction):
		return _release_charge(world, self_state, slot, elapsed, option)
	return _continue_charge(world, self_state, slot, elapsed, option)


## 继续蓄力并更新瞄准目标；只读更新意图方向与调试记录。
func _continue_charge(
	world: WorldView, _self_state: WorldView.UnitSnapshot, _slot: int, elapsed: float,
	option: Dictionary
) -> bool:
	if option.has("target_id"):
		_charge_target_id = int(option["target_id"])
	if option.has("direction"):
		ai.intent.charge_aim_direction = option["direction"]
	ai._report_skill_decision(world, "冰锥", false, "", elapsed, 0.0, "charging", "蓄力中")
	return true


## 按当前已蓄出的枚数与当前实际瞄准方向松开冰锥；沿用运行时逐步转到的当前方向（D-153）。
func _release_charge(
	world: WorldView, _self_state: WorldView.UnitSnapshot, slot: int, _elapsed: float,
	option: Dictionary
) -> bool:
	var effective_score := _effective_option_score(world, option)
	if effective_score <= -INF:
		return _cancel_charge(
			world, _self_state, slot, _elapsed, "own_goal_risk",
			"取消蓄力：预计球路直指本方球门")
	var score := maxf(effective_score, 0.8)
	var purpose := String(option.get("purpose", "范围压制"))
	var target_label := String(option.get("target_label", "前方"))
	_charge_target_id = 0
	# 松开瞬间才看清的直入本门风险只记入短期记忆，用来降低随后同类击球选择；
	# 本次松开仍按 D-153 直接放行，不因风险改向或取消。
	if bool(option.get("saw_hard_risk", false)) \
			or String(option.get("reason_code", "")) == "own_goal_risk":
		_release_risk_at = world.elapsed_time
	ai._request_charge_release(
		world, slot, "冰锥", target_label, purpose, score,
		"冰锥·释放·%s(%.2f)" % [target_label, score],
		option.get("actual_ball_contact") as ActualBallContact)
	return true


## 取消当前蓄力：不释放、不开始冷却；记录短暂的重蓄抑制并报告调试原因。
func _cancel_charge(
	world: WorldView, _self_state: WorldView.UnitSnapshot, _slot: int, elapsed: float,
	reason_code: String, reason_text: String
) -> bool:
	_charge_target_id = 0
	_cancel_reoffer_until = world.elapsed_time + CHARGE_CANCEL_REOFFER_DELAY
	ai.intent.cancel_skill_charge = true
	ai._report_skill_decision(world, "冰锥", false, "", elapsed, 0.0, reason_code, reason_text)
	return true


## 当前实际蓄力瞄准方向是否已基本对齐 desired；未记录方向时视为已对齐。
func _charge_aim_aligned(self_state: WorldView.UnitSnapshot, slot: int, desired: Vector2) -> bool:
	if desired.is_zero_approx():
		return false
	var current := Vector2.ZERO
	if slot < self_state.skill_charge_direction.size():
		current = self_state.skill_charge_direction[slot]
	if current.is_zero_approx():
		return true
	return absf(current.normalized().angle_to(desired.normalized())) <= CHARGE_RELEASE_MAX_AIM_ERROR_RADIANS


## 候选是否通过收益门槛与自家球门风险检查。
func _option_valid(world: WorldView, option: Dictionary) -> bool:
	if option.is_empty() or String(option.get("reason_code", "")) == "own_goal_risk":
		return false
	var score := _effective_option_score(world, option)
	if score <= -INF:
		return false
	var floor := float(option.get("floor", AiController.SKILL_MIN_ADVANTAGE))
	return score + 0.0001 >= floor


## 候选收益扣除自家球门软风险后的值；直入本方球门硬风险或无效候选返回 -INF。
func _effective_option_score(world: WorldView, option: Dictionary) -> float:
	if option.is_empty() or String(option.get("reason_code", "")) == "own_goal_risk":
		return -INF
	var score := float(option.get("score", -INF))
	if score <= -INF:
		return -INF
	var contact := option.get("actual_ball_contact") as ActualBallContact
	if contact == null or not contact.has_contact():
		return score
	var risk := world.assess_own_goal_risk(contact, ai._own_goal_position(world), ai.team)
	if not bool(risk.get("expected", false)):
		return score
	if bool(risk.get("hard", false)):
		return -INF
	score -= float(risk.get("penalty", 0.0)) * ai._own_goal_risk_weight(score)
	return score


## 候选是否以直接处理球为主要目的（直接射球，或打敌人前先撞到球）。
func _option_is_ball_primary(option: Dictionary) -> bool:
	return not option.is_empty() and bool(option.get("ball_primary", false))


## 取消蓄力时用于调试的原因码：优先沿用目标评估给出的原因。
func _invalid_charge_reason(current: Dictionary, next_option: Dictionary) -> String:
	if String(current.get("reason_code", "")) == "own_goal_risk" \
			or String(next_option.get("reason_code", "")) == "own_goal_risk":
		return "own_goal_risk"
	if current.has("reason_code"):
		return String(current["reason_code"])
	if next_option.has("reason_code"):
		return String(next_option["reason_code"])
	return "no_target"


## 球是否已进入普通击打范围且当前允许普通击打；用于优先取消蓄力切回普通击打。
func _ball_strike_priority(world: WorldView, self_state: WorldView.UnitSnapshot) -> bool:
	if not self_state.can_strike_normal:
		return false
	if not ai._can_strike_ball(world, self_state):
		return false
	var reach := maxf(self_state.attack_radius, 0.0) + maxf(world.ball_radius, 0.0)
	return self_state.position.distance_to(world.ball_position) <= reach + 0.001


## 球是否正在威胁或已进入本方门前危险区域；沿用球路评估的威胁阈值口径。
func _ball_threatens_own_goal(world: WorldView) -> bool:
	if world.ball_attack_protected:
		return false
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var own_goal := ai._own_goal_position(world)
	var ball_goal_distance := world.ball_position.distance_to(own_goal)
	var danger := clampf(1.0 - ball_goal_distance / maxf(field_width * 0.38, 1.0), 0.0, 1.0)
	var moving_to_own_goal := (
		world.ball_velocity.length_squared() > 1.0
		and world.ball_velocity.dot(own_goal - world.ball_position) > 0.0
	)
	var threat := danger
	if moving_to_own_goal:
		threat = maxf(threat, clampf(
			1.0 - ball_goal_distance / maxf(field_width * 0.55, 1.0), 0.0, 1.0))
	return threat >= 0.28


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


## 比较所有未被灼伤的有效敌人与球，按连发命中概率折减期望收益。
## elapsed 为当前已蓄力时间；release_delay_override >= 0 时改用指定剩余蓄力时间，
## salvo_count_override > 0 时改用指定连发数量（供蓄力中按当前已蓄出枚数提前释放评估）。
## locked_target_id 非 0 时对该目标保留小幅优势，只有其他目标明显更优才换目标。
## ball_primary_only 为真时只保留会实际处理球的候选（球逼近本方球门时强制优先解围）。
func _choose_ice_spike_target(
	world: WorldView, self_state: WorldView.UnitSnapshot, spike: IceSpikeSkill, slot: int,
	elapsed: float = 0.0, locked_target_id: int = 0,
	release_delay_override: float = -1.0, salvo_count_override: int = 0,
	ball_primary_only: bool = false
) -> Dictionary:
	if spike.projectile_speed <= 0.0 or spike.max_distance <= 0.0 or spike.spike_count <= 0:
		return {"reason_code": "no_range", "reason_text": "冰锥没有有效射程"}
	var total_charge := maxf(spike.get_charge_time(), 0.0)
	var remaining_charge := clampf(total_charge - maxf(elapsed, 0.0), 0.0, total_charge)
	if release_delay_override >= 0.0:
		remaining_charge = maxf(release_delay_override, 0.0)
	var salvo_count := maxi(spike.spike_count, 1)
	if salvo_count_override > 0:
		salvo_count = clampi(salvo_count_override, 1, maxi(spike.spike_count, 1))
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
			var effective_damage := spike.get_damage(self_state.unit) + (4.0 if other.chilled else 6.0)
			var advantage := ai._evaluate_enemy_skill_advantage(
				world, other, effective_damage, true, ai.heavy_punch_ball_range)
			var gross := float(advantage["value"])
			if not other.chilled:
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
		if ball_primary_only and not bool(option.get("ball_primary", false)):
			continue
		if int(option["target_id"]) == locked_target_id:
			locked = option
		if option_value > best_value:
			best = option
			best_value = option_value
	# 球作为直接目标：沿预判球位射击；被敌人/炮台先挡住时不作为球目标（由敌人候选处理）。
	var ball_result := _build_ball_target_option(
		world, self_state, spike, slot, remaining_charge, volley_center_time,
		salvo_count, prediction_scale)
	if bool(ball_result.get("hard_risk", false)):
		saw_hard_risk = true
		hard_reason = String(ball_result.get("reason_text", "球路直指本方球门"))
	elif not ball_result.is_empty():
		var ball_option := ball_result
		if int(ball_option["target_id"]) == locked_target_id:
			locked = ball_option
		var ball_value := float(ball_option["score"])
		if ball_value > best_value:
			best = ball_option
			best_value = ball_value
	if best.is_empty():
		if saw_hard_risk:
			return {
				"reason_code": "own_goal_risk",
				"reason_text": "预计触球后%s，放弃该冰锥目标" % hard_reason,
			}
		return {"reason_code": "no_target", "reason_text": "没有可命中的有效敌人或球"}
	if not locked.is_empty() and int(best["target_id"]) != locked_target_id:
		var locked_value := float(locked["score"])
		var switch_gain := maxf(CHARGE_SWITCH_MIN_GAIN, absf(locked_value) * CHARGE_SWITCH_GAIN_RATIO)
		if best_value < locked_value + switch_gain:
			best = locked
	if saw_hard_risk:
		best["saw_hard_risk"] = true
	return best


## 评估直接以球为目标的冰锥出手：按发射时球位预判，计算命中率、球路收益与自家球门风险。
## 返回候选字典；直入本方球门硬风险返回 {"hard_risk": true}；无有效路线返回空字典。
func _build_ball_target_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, spike: IceSpikeSkill, slot: int,
	remaining_charge: float, volley_center_time: float, salvo_count: int,
	prediction_scale: float
) -> Dictionary:
	if world.ball_attack_protected or self_state.unit == null:
		return {}
	var kick_speed := maxf(spike.get_ball_kick_speed(self_state.unit), 0.0)
	if kick_speed <= 0.0:
		return {}
	var projectile_speed := maxf(spike.projectile_speed, 1.0)
	var max_travel := spike.get_max_travel_distance()
	var travel_time := self_state.position.distance_to(world.ball_position) / projectile_speed
	var lead_time := (remaining_charge + volley_center_time + travel_time) * prediction_scale
	var predicted := world.predict_ball_position(lead_time, prediction_scale)
	for _iteration in range(2):
		var offset := predicted - self_state.position
		var distance := offset.length()
		if distance <= 0.1:
			return {}
		travel_time = distance / projectile_speed
		lead_time = (remaining_charge + volley_center_time + travel_time) * prediction_scale
		predicted = world.predict_ball_position(lead_time, prediction_scale)
	var ball_offset := predicted - self_state.position
	var ball_distance := ball_offset.length()
	if ball_distance <= 0.1 or ball_distance > max_travel:
		return {}
	var direction := ball_offset / ball_distance
	if not world.has_ball_line(self_state.position, predicted):
		return {}
	if _ball_shot_blocked(world, self_state, spike, predicted):
		return {}
	var shot_time := maxf(ball_distance / projectile_speed, 0.05)
	var shot := ai._assess_projectile_shot(
		world, self_state, "冰锥|球|%d" % slot, direction, shot_time, ball_distance,
		world.ball_velocity.length(), world.ball_radius, spike.projectile_radius,
		0.0, salvo_count, true, spike.cooldown)
	var final_direction: Vector2 = ai._apply_aim_error(world, shot["direction"], 1.0)
	var ball_route := ai._evaluate_ball_skill_route(world, predicted, final_direction)
	if String(ball_route.get("purpose", "")).is_empty():
		return {}
	var contact := ai._projectile_ball_contact(
		world, self_state.position, predicted, final_direction,
		float(shot["probability"]), kick_speed, false,
		ActualBallContact.Kind.PRIMARY, true)
	contact.purpose = String(ball_route["purpose"])
	var risk := world.assess_own_goal_risk(contact, ai._own_goal_position(world), ai.team)
	if bool(risk.get("expected", false)) and bool(risk.get("hard", false)):
		return {
			"hard_risk": true,
			"reason_text": String(risk.get("reason", "球路直指本方球门")),
		}
	var gross := float(ball_route["value"])
	return {
		"direction": final_direction,
		"score": gross * float(shot["probability"]) - float(shot["cost"]),
		"purpose": String(ball_route["purpose"]),
		"target_label": "球",
		"target_id": BALL_TARGET_ID,
		"floor": AiController.SKILL_MIN_ADVANTAGE,
		"hit_probability": float(shot["probability"]),
		"gross_score": gross,
		"cooldown_cost": float(shot["cost"]),
		"angle_error": float(shot["angle_error"]),
		"stun_damage": 0.0,
		"ball_primary": true,
		"actual_ball_contact": contact,
	}


## 球目标弹道上是否有敌人或敌方炮台先于球被命中（冰锥命中首个单位即消耗）。
func _ball_shot_blocked(
	world: WorldView, self_state: WorldView.UnitSnapshot, spike: IceSpikeSkill,
	target_point: Vector2
) -> bool:
	var projectile_radius := maxf(spike.projectile_radius, 0.0)
	for other in world.units:
		if other.team == ai.team or other.unit == ai.unit or other.invulnerable:
			continue
		if _segment_hits_circle(
			self_state.position, target_point, other.position,
			other.body_radius + projectile_radius):
			return true
	for turret in world.turrets:
		if turret.team == ai.team:
			continue
		if _segment_hits_circle(
			self_state.position, target_point, turret.position,
			turret.body_radius + projectile_radius):
			return true
	return false


## 线段与圆是否相交；用于判断球目标弹道上的首个阻挡单位。
func _segment_hits_circle(
	from: Vector2, to: Vector2, center: Vector2, radius: float
) -> bool:
	var segment := to - from
	var length_sq := segment.length_squared()
	if length_sq <= 0.000001:
		return from.distance_to(center) <= radius
	var t := clampf((center - from).dot(segment) / length_sq, 0.0, 1.0)
	return (from + segment * t).distance_to(center) <= radius
