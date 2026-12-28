extends AiSkillEvaluator

## 滚动出击的 AI 评估：预测球路与地形，但不完整预测敌人的未来移动；
## 滚动接触按双方当前位置近似，再根据“撞击时球有没有被停住、停住后哪一方先能拿球”决定是否出手。
##
## 滚动速度慢、方向锁定、首次接触或撞墙就停下并触发范围攻击，之后进入命中后摇：
## 因此它只适合在对手本来会先拿到球时反抢，或来球将威胁本方球门时封堵；
## 不用来主动追无威胁的球，也不允许出现“先撞到人、停球范围却够不到球”的空交。

## 推演步长与物理帧一致，保证接触时刻与运行时逐帧判定大致对齐。
const SIM_STEP := 1.0 / 60.0
## 球路瞄准采样：以当前球路未来一段时间内的位置作为候选方向。
const BALL_SAMPLE_FRACTIONS := [0.0, 0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1.0]
## 敌人只按当前位置提供一个候选方向；AI 不外推其后续移动轨迹。
## 两个候选方向夹角过小时只保留一个。
const DIRECTION_DEDUPE_DOT := 0.9995
## 非保门用途要求对手在正常走位下至少领先这么多秒，否则交给我方正常追球即可。
const CONTEST_MIN_ENEMY_LEAD := 0.10
## 停球后我方要领先对手这么多秒才算真正拿到球权。
const CONTEST_RACE_MARGIN := 0.05
## 保门用途的容错：停球后双方几乎同时到位时仍可接受。
const DEFEND_RACE_TOLERANCE := 0.10
## 球速低于该值时不构成“正在飞向球门的来球”。
const THREAT_MIN_SPEED := 30.0
## 单次评估最多完整推演的滚动方向数；其余方向只做廉价的停球可达预筛。
const MAX_ROLL_SIMS_PER_CHOICE := 4
## 同一 AI 物理帧内所有滚动评估共享的完整推演上限，防止多个单位同时枚举造成尖峰。
const MAX_ROLL_SIMS_PER_FRAME := 8
const FRAME_SIM_USED_KEY := "roll_sims_used"
## 技能内部明细计时槽位：一次评估内本地累加，评估结束时批量提交给性能采样器。
const DETAIL_KEYS := [
	"detail|roll_ball_path",
	"detail|roll_normal_control",
	"detail|roll_reach",
	"detail|roll_sim",
	"detail|roll_score",
	"detail|roll_race",
]
const DETAIL_ROLL_BALL_PATH := 0
const DETAIL_ROLL_NORMAL_CONTROL := 1
const DETAIL_ROLL_REACH := 2
const DETAIL_ROLL_SIM := 3
const DETAIL_ROLL_SCORE := 4
const DETAIL_ROLL_RACE := 5
var _detail_us := PackedInt64Array()
var _detail_calls := PackedInt64Array()
var _detail_max := PackedInt64Array()
var _detail_active := false


func _init() -> void:
	_detail_us.resize(DETAIL_KEYS.size())
	_detail_calls.resize(DETAIL_KEYS.size())
	_detail_max.resize(DETAIL_KEYS.size())


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var perf := world.perf
	_detail_active = perf != null and perf.detailed_evaluators and perf.is_in_tick()
	if _detail_active:
		for index in range(DETAIL_KEYS.size()):
			_detail_us[index] = 0
			_detail_calls[index] = 0
			_detail_max[index] = 0
	_evaluate_core(world, self_state)
	if _detail_active:
		_flush_details(perf)


func _evaluate_core(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "滚动出击"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无滚动出击栏位"
	for slot in range(self_state.skills.size()):
		var roll := self_state.skills[slot] as RollingAttackSkill
		if roll == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_roll_option(world, self_state, roll)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_target"))
			reason_text = String(option.get("reason_text", "没有值得滚动出击的球权机会"))
			continue
		var value := float(option["score"])
		ai._offer_skill(
			slot, option["direction"], skill_name, String(option.get("target_label", "球路")),
			String(option.get("purpose", "争抢球权")), value,
			"滚动出击·%s(%.2f)" % [String(option.get("purpose", "争抢球权")), value],
			AiController.SKILL_MIN_ADVANTAGE, true, false,
			option.get("actual_ball_contact") as ActualBallContact)
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 先做与技能无关的硬门槛检查，再枚举方向逐个推演。
func _choose_roll_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, roll: RollingAttackSkill
) -> Dictionary:
	var speed := maxf(roll.roll_speed, 0.0)
	var duration := maxf(roll.roll_duration, 0.0)
	if speed <= 0.0 or duration <= 0.0 or maxf(roll.get_max_distance(), 0.0) <= 0.0:
		return {"reason_code": "no_range", "reason_text": "滚动出击没有有效距离"}
	if world.ball_attack_protected:
		return {"reason_code": "ball_protected", "reason_text": "球正被包裹控制，停不住"}

	# 普通击打能直接处理时不再用滚动：滚动只会把球停在脚边并开始冷却。
	if self_state.ball_in_range and self_state.can_strike_normal and ai._can_strike_ball(world, self_state):
		return {"reason_code": "can_strike", "reason_text": "球已在击打范围内，普通击打更直接"}
	for other in world.units:
		if other.team != ai.team or other.unit == self_state.unit:
			continue
		# 与普通击打同一条合法性：跳跃空中击打不算行动锁，其余锁定/眩晕出不了脚。
		if other.ball_in_range and other.can_strike_normal:
			return {"reason_code": "teammate_can_strike", "reason_text": "队友已能直接击球"}

	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var horizon := maxf(duration, maxf(world.prediction_horizon, duration))
	var detail_started := _detail_start(world)
	var ball_path := _simulate_ball_path(world, horizon, velocity_scale)
	_detail_add(DETAIL_ROLL_BALL_PATH, detail_started)
	var roll_steps := maxi(1, int(ceil(duration / SIM_STEP)))
	var threat_time := _own_goal_reach_time(world, ball_path)
	detail_started = _detail_start(world)
	var normal_race := _normal_control_times(world, velocity_scale)
	_detail_add(DETAIL_ROLL_NORMAL_CONTROL, detail_started)
	var own_normal := float(normal_race["own"])
	var enemy_normal := float(normal_race["enemy"])

	# 来球正在飞向本方球门：只有正常走位来不及在门前接到时才考虑滚动封堵。
	if threat_time >= 0.0:
		if own_normal <= threat_time:
			return {"reason_code": "normal_intercept", "reason_text": "正常走位即可在球到门前接到球"}
	else:
		if _is_our_attack(world):
			return {"reason_code": "own_attack", "reason_text": "球正朝对方球门运动，停下会打断我方进攻"}
		if enemy_normal >= INF - 0.001:
			return {"reason_code": "no_enemy_pressure", "reason_text": "对手并没有先拿到球"}
		if own_normal <= enemy_normal + CONTEST_MIN_ENEMY_LEAD:
			return {"reason_code": "normal_control", "reason_text": "我方正常走位并不落后，直接追球即可"}

	# 候选方向：未来球路采样 + 敌人当前位置。敌人的未来移动不可知也不做完整轨迹预测；
	# 方向交给统一瞄准误差后再推演，这样评估的就是本帧真正会提交的方向。
	var directions: Array[Vector2] = []
	var last_index := ball_path.size() - 1
	for fraction in BALL_SAMPLE_FRACTIONS:
		var index := clampi(roundi(float(fraction) * float(roll_steps)), 0, last_index)
		_add_candidate_direction(directions, ball_path[index] - self_state.position)
	for other in world.units:
		if other.team == ai.team or other.unit == self_state.unit or other.invulnerable:
			continue
		_add_candidate_direction(directions, other.position - self_state.position)

	# 先用廉价的停球可达预筛留下可能有效的方向，并按最早可能接触球的时间排序，
	# 让有限推演预算优先给更早停住球的方向。
	var candidates: Array[Dictionary] = []
	var reject_code := "no_contact"
	var reject_text := "滚动路径上没有能及时触发并停住球的机会"
	for base_direction in directions:
		var direction := ai._apply_aim_error(world, base_direction, 1.0)
		if direction.is_zero_approx():
			continue
		direction = direction.normalized()
		# 只有撞击发生在停球范围内才算有效；滚动扫掠段整个够不到球时，
		# 逐帧地形/单位/炮台检查不可能产生有效撞击，直接跳过这条方向。
		detail_started = _detail_start(world)
		var contact_step := _roll_ball_contact_step(
			self_state, roll, direction, ball_path, roll_steps, world.ball_radius)
		_detail_add(DETAIL_ROLL_REACH, detail_started)
		if contact_step <= 0:
			reject_code = "ball_out_of_reach"
			reject_text = "滚动路径靠近不了球，停不住球"
			continue
		candidates.append({
			"direction": direction,
			"contact_step": contact_step,
			"order": candidates.size(),
		})
	candidates.sort_custom(func(a, b):
		var a_step := int(a["contact_step"])
		var b_step := int(b["contact_step"])
		if a_step != b_step:
			return a_step < b_step
		return int(a["order"]) < int(b["order"]))

	var best := {}
	var best_score := -INF
	var sims_used := 0
	for candidate in candidates:
		var frame_sims := int(world.evaluator_cache.get(FRAME_SIM_USED_KEY, 0))
		if sims_used >= MAX_ROLL_SIMS_PER_CHOICE or frame_sims >= MAX_ROLL_SIMS_PER_FRAME:
			break
		world.evaluator_cache[FRAME_SIM_USED_KEY] = frame_sims + 1
		sims_used += 1
		var direction: Vector2 = candidate["direction"]
		detail_started = _detail_start(world)
		var outcome := _simulate_roll(
			world, self_state, roll, direction, ball_path, roll_steps)
		_detail_add(DETAIL_ROLL_SIM, detail_started)
		if String(outcome.get("outcome", "")) != "impact":
			continue
		if not bool(outcome.get("ball_stopped", false)):
			reject_code = "enemy_before_ball"
			reject_text = "滚动会先撞到敌人，且停球范围够不到球"
			continue
		detail_started = _detail_start(world)
		var scored := _score_impact(
			world, self_state, roll, outcome, threat_time, own_normal, enemy_normal, direction)
		_detail_add(DETAIL_ROLL_SCORE, detail_started)
		if not scored.has("score"):
			reject_code = String(scored.get("reason_code", reject_code))
			reject_text = String(scored.get("reason_text", reject_text))
			continue
		if float(scored["score"]) > best_score:
			best_score = float(scored["score"])
			best = scored
	if best.is_empty():
		return {"reason_code": reject_code, "reason_text": reject_text}
	return best


## 把球按当前速度、减速、反弹与地形预测成逐帧位置表；索引 i 对应 i * SIM_STEP 秒。
func _simulate_ball_path(
	world: WorldView, horizon: float, velocity_scale: float
) -> PackedVector2Array:
	var cache_key := "roll_ball_path|%s|%s" % [
		var_to_str(horizon), var_to_str(velocity_scale)]
	if world.evaluator_cache.has(cache_key):
		return world.evaluator_cache[cache_key]
	var steps := maxi(int(ceil(horizon / SIM_STEP)), 1)
	var path := world.ball_path_positions(SIM_STEP, steps, velocity_scale)
	world.evaluator_cache[cache_key] = path
	return path


## 球按预测轨迹首次到达本方球门线、且落点在球门开口内的时间；不构成威胁时返回 -1。
func _own_goal_reach_time(world: WorldView, ball_path: PackedVector2Array) -> float:
	if world.ball_velocity.length() < THREAT_MIN_SPEED:
		return -1.0
	var attack_sign := ai._attack_sign()
	if -world.ball_velocity.x * attack_sign <= 1.0:
		return -1.0
	var goal_line_x := world.field_bounds.position.x if attack_sign > 0.0 else world.field_bounds.end.x
	for index in range(1, ball_path.size()):
		var point := ball_path[index]
		var depth := (point.x - goal_line_x) * attack_sign
		if depth > world.ball_radius + 0.75:
			continue
		if absf(point.y - world.goal_center_y) <= world.goal_half_height - world.ball_radius * 0.5:
			return float(index) * SIM_STEP
	return -1.0


## 正常走位下两队各自最早能进入击打范围的时间（复用共享触球模型，忽略地形绕行与反应延迟）。
func _normal_control_times(world: WorldView, velocity_scale: float) -> Dictionary:
	var cache_key := "roll_normal_control|%d|%s" % [
		ai.team, var_to_str(velocity_scale)]
	if world.evaluator_cache.has(cache_key):
		return world.evaluator_cache[cache_key]
	var own := INF
	var enemy := INF
	for other in world.units:
		var touch := world.estimate_normal_touch(other, velocity_scale)
		var control_time := INF
		if bool(touch.get("ok", false)):
			control_time = float(touch["time"])
		if other.team == ai.team:
			own = minf(own, control_time)
		else:
			enemy = minf(enemy, control_time)
	var result := {"own": own, "enemy": enemy}
	world.evaluator_cache[cache_key] = result
	return result


## 球是不是我方已经在向对方球门发展的攻势球（射门或队友踢出的前向球）。
func _is_our_attack(world: WorldView) -> bool:
	if world.ball_velocity.length() <= THREAT_MIN_SPEED:
		return false
	var attack_sign := ai._attack_sign()
	if world.ball_velocity.x * attack_sign <= 20.0:
		return false
	if ai._direction_aims_at_goal(
		world.ball_position, world.ball_velocity,
		ai._attack_goal_position(world), world.goal_half_height):
		return true
	var kicker: Unit = world.ball_last_kicker
	if kicker != null and is_instance_valid(kicker):
		var kicker_team := AiController.Team.OWN if kicker.team == Unit.TEAM_OWN else AiController.Team.ENEMY
		if kicker_team == ai.team:
			return true
	return false


## 按本帧瞄准方向推演滚动；首次接触或撞墙后立刻停下并结算范围。
## 敌人保持当前快照位置，只有球路继续使用共享的未来预测。
func _simulate_roll(
	world: WorldView, self_state: WorldView.UnitSnapshot, roll: RollingAttackSkill,
	direction: Vector2, ball_path: PackedVector2Array, roll_steps: int
) -> Dictionary:
	var speed := maxf(roll.roll_speed, 0.0)
	var body_radius := maxf(self_state.body_radius, 0.0)
	var attack_radius := roll.get_attack_radius(body_radius)
	var start := self_state.position
	var previous := start
	var last_ball_index := ball_path.size() - 1
	var roll_end := start + direction * speed * float(roll_steps) * SIM_STEP
	var field_limit := world.field_bounds.grow(1.0)
	# 滚动是恒向直线位移：整条滚动路径的撞墙时刻一次算完，循环里只比较步号。
	var wall_step := 0
	if world.terrain != null:
		wall_step = world.terrain.first_walk_blocked_step(
			start, direction, speed, SIM_STEP, roll_steps)

	# 敌人和炮台只按当前位置参与推演。先用整条滚动路径排除不可能接触的目标，
	# 后续逐帧只检查预筛后的小集合；这不预测敌人的移动轨迹。
	var nearby_enemies: Array[WorldView.UnitSnapshot] = []
	for other in world.units:
		if other.team == ai.team or other.unit == self_state.unit or other.invulnerable:
			continue
		var contact_radius := body_radius + other.body_radius
		if _segment_distance_squared(other.position, start, roll_end) <= contact_radius * contact_radius:
			nearby_enemies.append(other)
	var nearby_turrets: Array = []
	for turret in world.turrets:
		if turret.team == ai.team:
			continue
		var contact_radius := body_radius + turret.body_radius
		if _segment_distance_squared(turret.position, start, roll_end) <= contact_radius * contact_radius:
			nearby_turrets.append(turret)

	for step_index in range(1, roll_steps + 1):
		var elapsed := float(step_index) * SIM_STEP
		var center := start + direction * speed * elapsed
		var ball_at_time := ball_path[mini(step_index, last_ball_index)]
		var hit_wall := step_index == wall_step or not field_limit.has_point(center)
		if hit_wall:
			# 运行时撞墙同样停下并结算范围攻击；以最后一段可行走位置近似撞墙点。
			return _impact_outcome(
				world, self_state, attack_radius, previous, elapsed, ball_at_time)
		# 本步位移线段对球、敌人与炮台共用，避免逐个目标重算线段向量与长度。
		var segment := center - previous
		var segment_len_sq := segment.length_squared()
		var segment_x := segment.x
		var segment_y := segment.y
		var has_segment := segment_len_sq > 0.000001
		var previous_x := previous.x
		var previous_y := previous.y
		var touched := false
		if not world.ball_attack_protected:
			var ball_contact_radius := body_radius + world.ball_radius
			var dx := ball_at_time.x - previous_x
			var dy := ball_at_time.y - previous_y
			var weight := 0.0
			if has_segment:
				weight = clampf((dx * segment_x + dy * segment_y) / segment_len_sq, 0.0, 1.0)
			var ox := dx - segment_x * weight
			var oy := dy - segment_y * weight
			if ox * ox + oy * oy <= ball_contact_radius * ball_contact_radius:
				touched = true
		if not touched:
			for other in nearby_enemies:
				var contact_radius := body_radius + other.body_radius
				var dx := other.position.x - previous_x
				var dy := other.position.y - previous_y
				var weight := 0.0
				if has_segment:
					weight = clampf((dx * segment_x + dy * segment_y) / segment_len_sq, 0.0, 1.0)
				var ox := dx - segment_x * weight
				var oy := dy - segment_y * weight
				if ox * ox + oy * oy <= contact_radius * contact_radius:
					touched = true
					break
		if not touched:
			for turret in nearby_turrets:
				var contact_radius: float = body_radius + float(turret.body_radius)
				var dx: float = turret.position.x - previous_x
				var dy: float = turret.position.y - previous_y
				var weight := 0.0
				if has_segment:
					weight = clampf((dx * segment_x + dy * segment_y) / segment_len_sq, 0.0, 1.0)
				var ox := dx - segment_x * weight
				var oy := dy - segment_y * weight
				if ox * ox + oy * oy <= contact_radius * contact_radius:
					touched = true
					break
		if not touched:
			previous = center
			continue

		# 首次接触发生在本帧：运行时在移动后的位置结算一次范围攻击/停球。
		return _impact_outcome(
			world, self_state, attack_radius, center, elapsed, ball_at_time)
	return {"outcome": "timeout", "time": float(roll_steps) * SIM_STEP}


## 在撞击位置按推演时刻的敌方位置与球位生成一次范围攻击结果。
func _impact_outcome(
	world: WorldView, self_state: WorldView.UnitSnapshot, attack_radius: float,
	center: Vector2, elapsed: float, ball_at_time: Vector2
) -> Dictionary:
	var hit_enemies: Array[WorldView.UnitSnapshot] = []
	for other in world.units:
		if other.team == ai.team or other.unit == self_state.unit or other.invulnerable:
			continue
		if other.position.distance_to(center) <= attack_radius + other.body_radius:
			hit_enemies.append(other)
	var hit_turrets := 0
	for turret in world.turrets:
		if turret.team == ai.team:
			continue
		if turret.position.distance_to(center) <= attack_radius + turret.body_radius:
			hit_turrets += 1
	var ball_stopped := (
		not world.ball_attack_protected
		and ball_at_time.distance_to(center) <= attack_radius + world.ball_radius
	)
	return {
		"outcome": "impact",
		"time": elapsed,
		"center": center,
		"ball_position": ball_at_time,
		"ball_stopped": ball_stopped,
		"hit_enemies": hit_enemies,
		"hit_turrets": hit_turrets,
	}


## 根据撞击结果给方案打分：只有停住球、且停球后我方先能拿球，才可能提交。
func _score_impact(
	world: WorldView, self_state: WorldView.UnitSnapshot, roll: RollingAttackSkill,
	outcome: Dictionary, threat_time: float, own_normal: float, enemy_normal: float,
	direction: Vector2
) -> Dictionary:
	var impact_time := float(outcome["time"])
	if threat_time >= 0.0 and impact_time + 0.02 >= threat_time:
		return {"reason_code": "too_late", "reason_text": "滚动停球晚于来球到达门前"}
	var detail_started := _detail_start(world)
	var race := _race_after_impact(world, self_state, roll, outcome)
	_detail_add(DETAIL_ROLL_RACE, detail_started)
	var own_after := float(race["own"])
	var enemy_after := float(race["enemy"])
	if own_after >= INF - 0.001:
		return {"reason_code": "no_possession", "reason_text": "停球后我方无人能先去拿球"}
	var hit_units: Array = outcome["hit_enemies"]
	var hit_count := hit_units.size()
	var center: Vector2 = outcome["center"]
	var closeness := clampf(1.0 - impact_time / maxf(roll.roll_duration, 0.001), 0.0, 1.0)
	# 滚动出击的实际效果是把球停住，不是把球踢向某个方向；这里只记录停球接触，
	# 让日志区分“主要目的就是处理球”和别的附带着球，不产生出球方向或风险扣分。
	var ball_contact := _stop_ball_contact(outcome)

	# 保门：来球本来就会在正常拦截之前进门，此时停球本身就是收益，仍要求停球后不立刻又丢给对手。
	if threat_time >= 0.0:
		if own_after > enemy_after + DEFEND_RACE_TOLERANCE:
			return {"reason_code": "leak_after_stop", "reason_text": "停球后对手仍会先拿到球"}
		var urgency := clampf(
			1.0 - threat_time / maxf(roll.roll_duration + 0.5, 0.001), 0.0, 1.0)
		var race_bonus := 1.0
		if enemy_after < INF - 0.001:
			race_bonus = clampf((enemy_after - own_after) / 0.45, 0.0, 1.0)
		var defend_value := 1.45 + urgency * 0.55 + race_bonus * 0.35
		defend_value += minf(float(hit_count), 3.0) * 0.06
		return {
			"direction": direction,
			"score": defend_value,
			"purpose": "保护球门",
			"target_label": "来球线路",
			"ball_contact": true,
			"actual_ball_contact": ball_contact,
		}

	# 反抢：对手本来会先拿到球。停球后我方必须真正领先才能提交，堵住“撞了人球却漏了”的旧问题。
	if own_after + CONTEST_RACE_MARGIN > enemy_after:
		return {"reason_code": "leak_after_stop", "reason_text": "停球后对手仍会先拿到球"}
	var swing := 1.0
	if enemy_after < INF - 0.001:
		swing = clampf((enemy_after - own_after) / 0.45, 0.0, 1.0)
	var pre_lead := 1.0 if own_normal >= INF - 0.001 else clampf(
		(own_normal - enemy_normal) / 0.25, 0.0, 1.0)
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var own_goal := ai._own_goal_position(world)
	var danger := clampf(
		1.0 - center.distance_to(own_goal) / maxf(field_width * 0.45, 0.001), 0.0, 1.0)
	var progress := ai._field_progress(world, center)
	var value := 0.62 + swing * 0.38 + pre_lead * 0.28 + danger * 0.22
	value += clampf(progress, 0.0, 1.0) * 0.12 + minf(float(hit_count), 3.0) * 0.07
	value += closeness * 0.10
	return {
		"direction": direction,
		"score": value,
		"purpose": "争抢球权",
		"target_label": _impact_target_label(hit_units),
		"ball_contact": true,
		"actual_ball_contact": ball_contact,
	}


## 滚动停球接触：出球速度为零，只作为实际碰球的诊断，不产生球路风险。
func _stop_ball_contact(outcome: Dictionary) -> ActualBallContact:
	var ball_point: Vector2 = outcome["ball_position"]
	return ActualBallContact.make(
		true, 0.85, ball_point, Vector2.ZERO, 0.0,
		ActualBallContact.Kind.PROTECT_STOP, ActualBallContact.Source.DIRECT_PATH)


## 撞击后（球已停住）双方最早能进入击打范围的时间。被范围命中且未处于火箭冲撞的敌人
## 还要先吃完整段击退，再走剩下的距离。
func _race_after_impact(
	world: WorldView, self_state: WorldView.UnitSnapshot, roll: RollingAttackSkill,
	outcome: Dictionary
) -> Dictionary:
	var center: Vector2 = outcome["center"]
	var ball_position: Vector2 = outcome["ball_position"]
	var impact_time := float(outcome["time"])
	var hit_ids: Dictionary = {}
	for snapshot in outcome["hit_enemies"]:
		hit_ids[snapshot.get_instance_id()] = true
	var own_time := INF
	var enemy_time := INF
	for other in world.units:
		var is_self := other.unit == self_state.unit
		if other.team == ai.team and not is_self and (other.stunned or other.action_locked):
			continue
		var reach := other.attack_radius + world.ball_radius
		var move_speed := maxf(other.move_speed, 1.0)
		# 不预测敌人在滚动期间的移动；统一按本帧快照位置估算撞击后的球权竞争。
		var position_at_impact: Vector2 = other.position
		if is_self:
			position_at_impact = center
		var travel_time := maxf(position_at_impact.distance_to(ball_position) - reach, 0.0) / move_speed
		var cooldown_delay := maxf(other.strike_cooldown_left - impact_time, 0.0)
		var control_time := maxf(travel_time, cooldown_delay)
		if other.team == ai.team:
			if is_self:
				# 运行时命中后施放者会进入后摇，拿球前需先等后摇结束。
				control_time = maxf(
					maxf(roll.recovery_duration, 0.0) + travel_time, cooldown_delay)
			own_time = minf(own_time, control_time)
			continue
		if hit_ids.has(other.get_instance_id()) and not other.rocket_charge_active:
			var knock_direction := (position_at_impact - center).normalized()
			if knock_direction.is_zero_approx():
				knock_direction = (ball_position - center).normalized()
			var knockback_speed := maxf(roll.get_knockback_speed(self_state.unit), 0.0)
			var knockback_travel := self_state.unit.get_knockback_distance(knockback_speed)
			var knockback_control := self_state.unit.get_knockback_control_time(knockback_speed)
			var displacement := knock_direction * knockback_travel
			var after_position := position_at_impact + displacement
			var after_geom := maxf(after_position.distance_to(ball_position) - reach, 0.0) / move_speed
			control_time = maxf(knockback_control + after_geom, cooldown_delay)
		enemy_time = minf(enemy_time, control_time)
	return {"own": own_time, "enemy": enemy_time}


func _impact_target_label(hit_units: Array) -> String:
	if hit_units.is_empty():
		return "球路"
	var first: WorldView.UnitSnapshot = hit_units[0]
	if first.unit != null:
		return "敌·%s" % first.unit.display_name
	return "球路"


func _detail_start(_world: WorldView) -> int:
	if not _detail_active:
		return 0
	return Time.get_ticks_usec()


## 明细计时先累加在评估器本地的定长数组里，结束时统一批量提交给性能采样器。
func _detail_add(index: int, started_us: int) -> void:
	if started_us <= 0:
		return
	var elapsed := Time.get_ticks_usec() - started_us
	_detail_us[index] += elapsed
	_detail_calls[index] += 1
	if elapsed > _detail_max[index]:
		_detail_max[index] = elapsed


func _flush_details(perf: AiPerfSampler) -> void:
	for index in range(DETAIL_KEYS.size()):
		var calls := int(_detail_calls[index])
		if calls <= 0:
			continue
		perf.record_batch(
			String(DETAIL_KEYS[index]), int(_detail_us[index]), calls, int(_detail_max[index]))


func _add_candidate_direction(directions: Array[Vector2], offset: Vector2) -> void:
	if offset.length_squared() <= 0.0001:
		return
	var direction := offset.normalized()
	for existing in directions:
		if existing.dot(direction) >= DIRECTION_DEDUPE_DOT:
			return
	directions.append(direction)


## 滚动中心在持续时间内扫过的线段，最早在哪一步能把球纳入停球范围；0 表示全程够不到。
## 这是“停住球”的必要条件：够不到球时不必逐帧推演地形与撞击顺序；步号同时用作推演优先级。
func _roll_ball_contact_step(
	self_state: WorldView.UnitSnapshot, roll: RollingAttackSkill, direction: Vector2,
	ball_path: PackedVector2Array, roll_steps: int, ball_radius: float
) -> int:
	var reach := roll.get_attack_radius(self_state.body_radius) + maxf(ball_radius, 0.0) + 0.001
	var reach_squared := reach * reach
	var from_position := self_state.position
	var to_position := from_position + direction * maxf(roll.roll_speed, 0.0) \
		* float(roll_steps) * SIM_STEP
	var segment := to_position - from_position
	var length_squared := segment.length_squared()
	var last_ball_index := ball_path.size() - 1
	for step_index in range(1, roll_steps + 1):
		var point: Vector2 = ball_path[mini(step_index, last_ball_index)]
		var distance_squared := 0.0
		if length_squared <= 0.000001:
			distance_squared = point.distance_squared_to(from_position)
		else:
			var weight := clampf((point - from_position).dot(segment) / length_squared, 0.0, 1.0)
			distance_squared = point.distance_squared_to(from_position + segment * weight)
		if distance_squared <= reach_squared:
			return step_index
	return 0


## 点到线段的最近距离平方；避免候选预筛在高频循环里反复开方。
func _segment_distance_squared(
	point: Vector2, from_position: Vector2, to_position: Vector2
) -> float:
	var segment := to_position - from_position
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return point.distance_squared_to(to_position)
	var weight := clampf((point - from_position).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_squared_to(from_position + segment * weight)
