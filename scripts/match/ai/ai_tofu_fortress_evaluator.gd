extends AiSkillEvaluator

## 豆腐要塞的 AI 评估：把技能视为整体扇形封堵，先模拟无屏障基准球路，
## 再比较“扇形展开后”的球路结果，只在长冷却的付出能换来明显优势时出手。
##
## 用途分三类：
## 1. 即时保护球门：来球本来会进门，屏障能先挡住且反弹后不再进本方球门。
## 2. 即时组织进攻：屏障把来球反弹进对方球门，或改变球路/球权归属，让我方在进攻半场先拿到球。
## 3. 预判布置：对手明显会先拿到球、且屏障来得及铺满时，覆盖对手的射门线路或解围线路。
##
## AI 只估算墙截断后的扇形展开与屏障挡球，不预测每枚投射物途中碰到角色/炮台/球而提前落地；
## 球撞上已展开的圆形屏障时按法线反弹。推演不模拟重攻击伤害、击退或投射物直接击球。
## 同帧共享无屏障基准路径，首次反弹前复用其状态；完整候选模拟受每次选择与每帧预算限制，
## 遇到明确高价值结果会提前接受，因此不保证枚举全部方向或取得全局最优。

## 推演步长与物理帧一致。
const SIM_STEP := 1.0 / 60.0
## 单次球路推演的最长时长；实际还受技能 lifetime 限制。
const SIM_HORIZON := 2.0
## 预判布置只看对手在这么多秒内就会拿到球的局面。
const ZONE_LOOKAHEAD := 1.5
## 屏障瞄准的球路采样时间（秒）。
const BALL_AIM_TIMES := [0.0, 0.25, 0.6, 1.0, 1.5]
## 球门开口上的射门采样位置，按 goal_half_height 的比例。
const GOAL_SAMPLE_OFFSETS := [-0.85, -0.42, 0.0, 0.42, 0.85]
## 对手解围方向的采样夹角（弧度），围绕“指向本方球门”的基准方向。
const CLEARANCE_ANGLES := [-0.9, -0.45, 0.0, 0.45, 0.9]
## 预判布置的最低覆盖比例。
const ZONE_DEFENSE_MIN_COVERAGE := 0.75
const ZONE_OFFENSE_MIN_COVERAGE := 0.6
## 即时反弹组织的最低收益；长冷却不用于价值一般的碰撞。
const REBOUND_MIN_VALUE := 1.0
## 单次技能评估最多完整推演的即时球路方向；其余方向只做较便宜的扇形覆盖评分。
const MAX_IMMEDIATE_SIMS_PER_CHOICE := 2
## 同一 AI 物理帧内所有豆腐评估共享的完整球路推演上限，防止多个单位同时枚举造成尖峰。
const MAX_IMMEDIATE_SIMS_PER_FRAME := 3
const FRAME_SIM_USED_KEY := "tofu_immediate_sims_used"
## 屏障圆与球碰撞时用于“射线是否穿过屏障”的容差比例。
const COVERAGE_BALL_RADIUS_SCALE := 1.0


func evaluate(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var skill_name := "豆腐要塞"
	var has_slot := false
	var reason_code := "no_slot"
	var reason_text := "无豆腐要塞栏位"
	for slot in range(self_state.skills.size()):
		var fortress := self_state.skills[slot] as TofuFortressSkill
		if fortress == null:
			continue
		has_slot = true
		var block_reason := ai._skill_block_reason(self_state, slot)
		if not block_reason.is_empty():
			reason_code = "unavailable"
			reason_text = block_reason
			continue
		var option := _choose_fortress_option(world, self_state, fortress)
		if not option.has("direction"):
			reason_code = String(option.get("reason_code", "no_opportunity"))
			reason_text = String(option.get("reason_text", "当前没有值得展开的防线"))
			continue
		var value := float(option["score"])
		var purpose := String(option.get("purpose", "保护球门"))
		ai._offer_skill(
			slot, option["direction"], skill_name, String(option.get("target_label", "来球线路")),
			purpose, value, "豆腐要塞·%s(%.2f)" % [purpose, value],
			AiController.SKILL_MIN_ADVANTAGE, bool(option.get("ball_contact", false)))
		return
	if not has_slot:
		ai._clear_skill_decision(skill_name)
		return
	ai._report_skill_decision(world, skill_name, false, "", 0.0, 0.0, reason_code, reason_text)


## 先算无屏障的基准球路与预判布置的前提，再枚举瞄准方向逐一推演比较。
func _choose_fortress_option(
	world: WorldView, self_state: WorldView.UnitSnapshot, fortress: TofuFortressSkill
) -> Dictionary:
	var duration := maxf(fortress.lifetime, 0.0)
	if duration <= 0.0 or maxf(fortress.barrier_radius, 0.0) <= 0.0:
		return {"reason_code": "no_range", "reason_text": "豆腐要塞没有有效的屏障参数"}
	var horizon := minf(duration, SIM_HORIZON)
	var caster_pos := self_state.position
	var detail_started := 0
	# 无屏障路径与队伍无关：每帧、每个 horizon 只推进一次，两队触球时间也在同一次扫描中取得。
	var baseline_key := "tofu_baseline|%d|%s" % [ai.team, var_to_str(horizon)]
	var baseline: Dictionary
	if world.evaluator_cache.has(baseline_key):
		baseline = world.evaluator_cache[baseline_key]
	else:
		var shared_key := "tofu_baseline_shared|%s" % var_to_str(horizon)
		var shared: Dictionary
		if world.evaluator_cache.has(shared_key):
			shared = world.evaluator_cache[shared_key]
		else:
			detail_started = _detail_start(world)
			shared = _simulate_ball(
				world, fortress, [], Vector2.ZERO,
				world.ball_position, world.ball_velocity, horizon)
			_detail_end(world, "tofu_baseline_sim", detail_started)
			var control_started := _detail_start(world)
			shared["control_by_team"] = _control_times_by_team(world, shared["path"])
			_detail_end(world, "tofu_control", control_started)
			world.evaluator_cache[shared_key] = shared
		baseline = _baseline_for_team(world, shared)
		world.evaluator_cache[baseline_key] = baseline
	detail_started = _detail_start(world)
	var zone_context := _build_zone_context(world, self_state, fortress, baseline)
	_detail_end(world, "tofu_zone_context", detail_started)
	var zone_enabled := bool(zone_context.get("enabled", false))
	# 预判布置不成立时只剩“屏障改变即时反弹结果”这一类收益：球正进对方球门，
	# 或我方正常走位已能在门前接到球，任何方向都不会得分。直接退出，不枚举方向。
	if not zone_enabled:
		var pre_goal := String(baseline["goal"])
		if pre_goal == "enemy":
			return {"reason_code": "own_attack", "reason_text": "球正飞向对方球门，屏障不会改善即时结果"}
		if pre_goal == "own":
			var base_control: Dictionary = baseline["control"]
			var base_own := float(base_control["own"])
			if base_own < INF - 0.001 and base_own <= float(baseline["goal_time"]) - 0.02:
				return {"reason_code": "normal_intercept", "reason_text": "正常走位已能在门前接到球"}
	var directions := _collect_candidate_directions(
		world, self_state, baseline, horizon, fortress)
	var baseline_path: Array = baseline["path"]
	# 基准球路在球速低于阈值处提前截断；后续球仍可能以极低速漂移，留出这段余量。
	var drift_slack := 0.5 * horizon
	var reach_start_radius := maxf(fortress.get_start_radius(self_state.unit), 0.0)
	var reach_stop_radius := maxf(fortress.get_stop_radius(self_state.unit), reach_start_radius)
	var reach_clearance := (
		maxf(fortress.barrier_radius, 1.0) + maxf(world.ball_radius, 0.0)
		+ maxf(drift_slack, 0.0))
	var reach_prune_radius := reach_stop_radius + reach_clearance
	var reach_prune_radius_squared := reach_prune_radius * reach_prune_radius
	var reach_path: Array = []
	for point: Vector2 in baseline_path:
		if point.distance_squared_to(caster_pos) <= reach_prune_radius_squared:
			reach_path.append(point)
	var best := {}
	var best_score := -INF
	var reject_code := "no_opportunity"
	var reject_text := "当前没有值得展开的防线"
	var immediate_sims := 0

	for base_direction in directions:
		var direction := ai._apply_aim_error(world, base_direction, 1.0)
		if direction.is_zero_approx():
			continue
		direction = direction.normalized()
		var frame_sims := int(world.evaluator_cache.get(FRAME_SIM_USED_KEY, 0))
		var can_simulate := (
			immediate_sims < MAX_IMMEDIATE_SIMS_PER_CHOICE
			and frame_sims < MAX_IMMEDIATE_SIMS_PER_FRAME)
		# 没有预判布置收益时，预算用完后剩余方向不可能再产生候选。
		if not zone_enabled and not can_simulate:
			break
		var reaches_path := false
		if can_simulate:
			detail_started = _detail_start(world)
			reaches_path = _barriers_reach_path(
				fortress, self_state.unit, caster_pos, direction, reach_path,
				reach_clearance, reach_start_radius, reach_stop_radius)
			_detail_end(world, "tofu_reach", detail_started)
			# 屏障扫不到基准球路就不会有首次反弹，即时评分必然为空；预判布置关闭时
			# 直接跳过这个方向，省掉墙体扫掠与整段逐帧推演。
			if not reaches_path and not zone_enabled:
				continue
		detail_started = _detail_start(world)
		var placements := fortress.get_barrier_placements(
			self_state.unit, direction, world.wall_space)
		_detail_end(world, "tofu_placements", detail_started)
		if not _has_usable_barrier(placements, fortress):
			continue
		var options: Array[Dictionary] = []
		if can_simulate and reaches_path:
			world.evaluator_cache[FRAME_SIM_USED_KEY] = frame_sims + 1
			immediate_sims += 1
			detail_started = _detail_start(world)
			var simulated := _simulate_ball(
				world, fortress, placements, caster_pos,
				world.ball_position, world.ball_velocity, horizon, baseline)
			_detail_end(world, "tofu_candidate_sim", detail_started)
			options.append(_score_immediate(
				world, self_state, fortress, baseline, simulated, horizon, direction))
		detail_started = _detail_start(world)
		var zone_option := _score_zone(
			world, self_state, fortress, zone_context, placements, caster_pos, direction)
		_detail_end(world, "tofu_zone_score", detail_started)
		options.append(zone_option)
		for option in options:
			if option.is_empty():
				continue
			if option.has("reason_code"):
				reject_code = String(option["reason_code"])
				reject_text = String(option.get("reason_text", reject_text))
				continue
			var purpose := String(option.get("purpose", ""))
			# 明确的保门或反弹进门已经是高价值结果，不再为比较其余方向重复付费。
			if purpose == "保护球门" or purpose == "射门":
				return option
			if float(option["score"]) > best_score:
				best_score = float(option["score"])
				best = option
	if best.is_empty():
		return {"reason_code": reject_code, "reason_text": reject_text}
	return best


## 候选瞄准方向：沿无屏障球路的未来位置采样，再补上场地中心、两侧球门中心与球门开口两端。
func _collect_candidate_directions(
	world: WorldView, self_state: WorldView.UnitSnapshot, baseline: Dictionary, horizon: float,
	fortress: TofuFortressSkill
) -> Array[Vector2]:
	var directions: Array[Vector2] = []
	var path: Array = baseline["path"]
	# 保门时先瞄准“屏障刚好展开、球也到达”的路径点，让少量完整预算优先检查有效方向。
	if String(baseline.get("goal", "")) == "own":
		var goal_time := float(baseline.get("goal_time", INF))
		if is_finite(goal_time):
			var travel_time := fortress.get_travel_time(self_state.unit)
			var intercept_time := maxf(0.0, goal_time - (travel_time if is_finite(travel_time) else 0.0))
			var intercept_index := clampi(
				roundi(intercept_time / SIM_STEP), 0, path.size() - 1)
			_add_candidate_direction(directions, path[intercept_index] - self_state.position)
	for sample_time in BALL_AIM_TIMES:
		var clamped_time := minf(float(sample_time), horizon)
		var index := clampi(roundi(clamped_time / SIM_STEP), 0, path.size() - 1)
		var point: Vector2 = path[index]
		_add_candidate_direction(directions, point - self_state.position)
	var field_center := world.field_bounds.get_center()
	_add_candidate_direction(directions, field_center - self_state.position)
	var own_goal := ai._own_goal_position(world)
	var attack_goal := ai._attack_goal_position(world)
	_add_candidate_direction(directions, own_goal - self_state.position)
	_add_candidate_direction(directions, attack_goal - self_state.position)
	for y_factor in [-0.8, 0.8]:
		var y := world.goal_center_y + float(y_factor) * world.goal_half_height
		_add_candidate_direction(directions, Vector2(own_goal.x, y) - self_state.position)
		_add_candidate_direction(directions, Vector2(attack_goal.x, y) - self_state.position)
	return directions


func _has_usable_barrier(placements: Array, fortress: TofuFortressSkill) -> bool:
	var minimum_radius := maxf(fortress.barrier_radius, 1.0)
	for placement in placements:
		if float(placement["stop_radius"]) >= minimum_radius:
			return true
	return false


## 推演一段球路：球按预测规则减速/反弹/撞地形，屏障按扇形展开到被墙截断的停止半径。
## AI 不逐个预测投射物撞到角色、炮台或球而提前变形，只保留展开后的圆形屏障反弹；
## 这样评估的是整体扇形封堵效果，而不是难以预测的个体碰撞。placements 为空时是无屏障基准球路。
func _simulate_ball(
	world: WorldView, fortress: TofuFortressSkill, placements: Array,
	caster_pos: Vector2, start_position: Vector2, start_velocity: Vector2, horizon: float,
	baseline: Dictionary = {}
) -> Dictionary:
	var barrier_radius := maxf(fortress.barrier_radius, 1.0)
	var ball_radius := maxf(world.ball_radius, 0.0)
	var travel_speed := maxf(fortress.travel_speed, 0.0)
	var directions: Array[Vector2] = []
	var radii: Array[float] = []
	var target_radii: Array[float] = []
	for placement in placements:
		directions.append(placement["direction"])
		var start_radius := maxf(float(placement["start_radius"]), 0.0)
		radii.append(start_radius)
		target_radii.append(maxf(float(placement["stop_radius"]), start_radius))
	var barrier_count := directions.size()
	var converted: Array[bool] = []
	var remaining_deploy := 0
	var minimum_start_radius := INF
	var maximum_target_radius := 0.0
	for barrier_index in range(barrier_count):
		var is_converted := (
			travel_speed <= 0.0
			or radii[barrier_index] >= target_radii[barrier_index] - 0.0001)
		converted.append(is_converted)
		if not is_converted:
			remaining_deploy += 1
		minimum_start_radius = minf(minimum_start_radius, radii[barrier_index])
		maximum_target_radius = maxf(maximum_target_radius, target_radii[barrier_index])
	var contact_distance := barrier_radius + ball_radius
	var contact_distance_squared := contact_distance * contact_distance
	var position := start_position
	var velocity := start_velocity
	var bounds := world.field_bounds.grow(-ball_radius)
	var step_count := maxi(int(ceil(horizon / SIM_STEP)), 1)
	var path: Array[Vector2] = [position]
	var velocities: Array = [velocity]
	var last_simulated_step := 0
	var goal_step := -1
	var baseline_path: Array = baseline.get("path", [])
	var baseline_velocities: Array = baseline.get("velocities", [])
	var baseline_last_step := int(baseline.get("last_simulated_step", -1))
	var baseline_goal_step := int(baseline.get("goal_step", -1))
	var bounces: Array[Dictionary] = []
	var goal := ""
	var goal_side := ""
	var goal_time := INF

	var step_started := _detail_start(world)
	for step_index in range(1, step_count + 1):
		var elapsed := float(step_index) * SIM_STEP
		# 首次屏障反弹前，候选球与无屏障基准球路完全相同；直接复用逐帧状态，
		# 不再为每个候选重复做减速、地形求交和墙面反弹。
		var reuse_baseline := (
			not baseline.is_empty() and bounces.is_empty()
			and step_index <= baseline_last_step
			and step_index < baseline_path.size()
			and step_index < baseline_velocities.size())
		if reuse_baseline:
			position = baseline_path[step_index]
			velocity = baseline_velocities[step_index]
			if step_index == baseline_goal_step:
				goal = String(baseline["goal"])
				goal_side = String(baseline.get("goal_side", ""))
				goal_time = float(baseline["goal_time"])
				goal_step = step_index
				last_simulated_step = step_index
				path.append(position)
				velocities.append(velocity)
				break
		else:
			var speed := world.decay_ball_speed(velocity.length(), SIM_STEP)
			var next_velocity := Vector2.ZERO if speed <= 0.0 else velocity.normalized() * speed
			var raw_position := position + next_velocity * SIM_STEP
			goal_side = _goal_side_at(world, raw_position)
			if not goal_side.is_empty():
				goal = "own" if ((goal_side == "left") == (ai._attack_sign() > 0.0)) else "enemy"
				goal_time = elapsed
				goal_step = step_index
				last_simulated_step = step_index
				position = raw_position
				velocity = next_velocity
				path.append(position)
				velocities.append(velocity)
				break
			var state: Dictionary = world._advance_ball(position, next_velocity, SIM_STEP, bounds)
			position = state["position"]
			velocity = state["velocity"]

		# 扇形整体展开：只推进各道屏障的半径；不预测投射物与角色/炮台/球的个体接触。
		if remaining_deploy > 0:
			for barrier_index in range(barrier_count):
				if converted[barrier_index]:
					continue
				var from_radius := radii[barrier_index]
				var target_radius := target_radii[barrier_index]
				var next_radius := minf(from_radius + travel_speed * SIM_STEP, target_radius)
				radii[barrier_index] = next_radius
				if next_radius >= target_radius - 0.0001:
					radii[barrier_index] = target_radius
					converted[barrier_index] = true
					remaining_deploy -= 1

		# 圆环外接范围只是保守剔除；进入范围后再用径向/垂距排除大多数屏障，
		# 只有接近具体圆心时才做向量距离与开方。
		if barrier_count > 0:
			var caster_offset := position - caster_pos
			var offset_length_squared := caster_offset.length_squared()
			var inner_radius := maxf(minimum_start_radius - contact_distance, 0.0)
			var outer_radius := maximum_target_radius + contact_distance
			if (offset_length_squared >= inner_radius * inner_radius
				and offset_length_squared <= outer_radius * outer_radius):
				for barrier_index in range(barrier_count):
					if not converted[barrier_index] or radii[barrier_index] <= 0.0001:
						continue
					var radial_projection := caster_offset.dot(directions[barrier_index])
					var radial_delta := radial_projection - radii[barrier_index]
					if radial_delta * radial_delta > contact_distance_squared:
						continue
					var perpendicular_squared := maxf(
						offset_length_squared - radial_projection * radial_projection, 0.0)
					if perpendicular_squared > contact_distance_squared:
						continue
					var center_offset := (
						caster_offset - directions[barrier_index] * radii[barrier_index])
					var distance_squared := center_offset.length_squared()
					if distance_squared > contact_distance_squared:
						continue
					var distance := sqrt(distance_squared)
					var normal: Vector2
					if distance > 0.0001:
						normal = center_offset / distance
					elif not velocity.is_zero_approx():
						normal = -velocity.normalized()
					else:
						normal = directions[barrier_index]
					if velocity.dot(normal) < 0.0:
						var incoming := velocity
						velocity = incoming.bounce(normal)
						bounces.append({
							"time": elapsed,
							"position": position,
							"incoming": incoming,
							"outgoing": velocity,
						})
		path.append(position)
		velocities.append(velocity)
		last_simulated_step = step_index

		# 球已停下且所有投射物都已变成屏障：之后不会再有新的变化，补满路径以继续计算谁先拿到球。
		if velocity.length() < 0.5 and remaining_deploy == 0:
			break
	_detail_end(world, "tofu_step", step_started)

	var expected_length := step_count + 1
	while path.size() < expected_length:
		path.append(path[path.size() - 1])
	while velocities.size() < expected_length:
		velocities.append(velocities[velocities.size() - 1])
	# 无反弹候选会在即时评分开头直接返回，不需要逐单位扫描整条球路；
	# 真正产生反弹的候选才计算触球竞速，基准路径则由共享缓存单独扫描。
	var control := {"own": INF, "enemy": INF}
	if not bounces.is_empty():
		var control_started := _detail_start(world)
		control = _control_times(world, path)
		_detail_end(world, "tofu_control", control_started)
	return {
		"path": path,
		"velocities": velocities,
		"last_simulated_step": last_simulated_step,
		"goal_step": goal_step,
		"goal": goal,
		"goal_side": goal_side,
		"goal_time": goal_time,
		"bounces": bounces,
		"first_bounce_time": float(bounces[0]["time"]) if not bounces.is_empty() else INF,
		"control": control,
		"end_position": path[path.size() - 1],
		"progress": ai._field_progress(world, path[path.size() - 1]),
	}


## 本帧球沿速度前进一小步时，是否会先撞上球门正面；返回 "left"/"right" 或空字符串。
func _goal_side_at(world: WorldView, raw_position: Vector2) -> String:
	var usable_half_height := world.goal_half_height - world.ball_radius
	if usable_half_height <= 0.0:
		return ""
	if absf(raw_position.y - world.goal_center_y) > usable_half_height:
		return ""
	var left_plane_x := world.field_bounds.position.x + world.ball_radius
	var right_plane_x := world.field_bounds.end.x - world.ball_radius
	if raw_position.x <= left_plane_x:
		return "left"
	if raw_position.x >= right_plane_x:
		return "right"
	return ""


## 把两队共享的基准路径结果转换成当前控制器视角；数组仍只读共享，不复制整条球路。
func _baseline_for_team(world: WorldView, shared: Dictionary) -> Dictionary:
	var result := shared.duplicate()
	var goal_side := String(shared.get("goal_side", ""))
	if goal_side.is_empty():
		result["goal"] = ""
	else:
		result["goal"] = "own" if (
			(goal_side == "left") == (ai._attack_sign() > 0.0)) else "enemy"
	var enemy_team := (
		AiController.Team.ENEMY if ai.team == AiController.Team.OWN else AiController.Team.OWN)
	var control_by_team: Dictionary = shared["control_by_team"]
	result["control"] = {
		"own": float(control_by_team[ai.team]),
		"enemy": float(control_by_team[enemy_team]),
	}
	result["progress"] = ai._field_progress(world, shared["end_position"])
	return result


## 沿给定球路，两队各自最早能进入击打范围的时间（不计地形绕行与反应延迟，尊重击打冷却）。
func _control_times(world: WorldView, path: Array) -> Dictionary:
	var control_by_team := _control_times_by_team(world, path)
	var enemy_team := (
		AiController.Team.ENEMY if ai.team == AiController.Team.OWN else AiController.Team.OWN)
	return {
		"own": float(control_by_team[ai.team]),
		"enemy": float(control_by_team[enemy_team]),
	}


## 一次扫描同时记录双方队伍的最早触球时间，供同帧双方 AI 共享基准球路。
func _control_times_by_team(world: WorldView, path: Array) -> Dictionary:
	var result := {
		AiController.Team.OWN: INF,
		AiController.Team.ENEMY: INF,
	}
	var last_index := path.size() - 1
	for other in world.units:
		if other.stunned or other.action_locked:
			continue
		var reach := other.attack_radius + world.ball_radius
		var move_speed := maxf(other.move_speed, 1.0)
		var control_time := INF
		for index in range(last_index + 1):
			var elapsed := float(index) * SIM_STEP
			if elapsed + 0.0001 < other.strike_cooldown_left:
				continue
			var point: Vector2 = path[index]
			if point.distance_to(other.position) <= reach + move_speed * elapsed:
				control_time = elapsed
				break
		result[other.team] = minf(float(result[other.team]), control_time)
	return result


## 预判布置的前提：对手明显先拿到球、球不正在进本方球门、屏障来得及在对手拿球前铺满。
func _build_zone_context(
	world: WorldView, self_state: WorldView.UnitSnapshot, fortress: TofuFortressSkill,
	baseline: Dictionary
) -> Dictionary:
	var context := {"enabled": false}
	var control: Dictionary = baseline["control"]
	var enemy_control := float(control["enemy"])
	var own_control := float(control["own"])
	var deploy_time := fortress.get_travel_time(self_state.unit)
	if not is_finite(deploy_time):
		return context
	if enemy_control >= INF - 0.001 or (
		own_control < INF - 0.001 and enemy_control + 0.1 >= own_control
	):
		return context
	if enemy_control < deploy_time + 0.05 or enemy_control > ZONE_LOOKAHEAD:
		return context
	var path: Array = baseline["path"]
	var index := clampi(roundi(enemy_control / SIM_STEP), 0, path.size() - 1)
	var launch: Vector2 = path[index]
	var own_goal := ai._own_goal_position(world)
	var shot_range := maxf(ai.shot_range, 60.0)
	var progress := ai._field_progress(world, launch)
	context["enabled"] = true
	context["enemy_control"] = enemy_control
	context["launch"] = launch
	context["progress"] = progress
	context["can_defend"] = (
		String(baseline["goal"]) != "own"
		and launch.distance_to(own_goal) <= shot_range + world.ball_radius)
	context["can_press"] = String(baseline["goal"]) != "own" and progress >= 0.2
	return context


## 即时结果评分：保门、反弹进球、或明显改善球权/推进的反弹。没有足够收益就不提交。
func _score_immediate(
	world: WorldView, self_state: WorldView.UnitSnapshot, fortress: TofuFortressSkill,
	baseline: Dictionary, simulated: Dictionary, horizon: float, direction: Vector2
) -> Dictionary:
	var bounces: Array = simulated["bounces"]
	if bounces.is_empty():
		return {}
	var pre_goal := String(baseline["goal"])
	var post_goal := String(simulated["goal"])
	if post_goal == "own":
		return {"reason_code": "still_concedes", "reason_text": "屏障挡下后球仍进本方球门"}
	var base_control: Dictionary = baseline["control"]
	var post_control: Dictionary = simulated["control"]
	var base_own := float(base_control["own"])
	var base_enemy := float(base_control["enemy"])
	var post_own := float(post_control["own"])
	var post_enemy := float(post_control["enemy"])

	# 1) 即时保门：基准球路会进本方球门，而且正常走位来不及在门前接到。
	if pre_goal == "own":
		var base_goal_time := float(baseline["goal_time"])
		var own_can_intercept := base_own < INF - 0.001 and base_own <= base_goal_time - 0.02
		if own_can_intercept:
			return {}
		var urgency := clampf(1.0 - base_goal_time / maxf(horizon, 0.001), 0.0, 1.0)
		var own_first_after := post_own < INF - 0.001 and post_own <= post_enemy + 0.15
		var defend_value := 1.55 + urgency * 0.55 + (0.22 if own_first_after else 0.0)
		return _make_option(direction, defend_value, "保护球门", "来球线路", true)

	# 2) 反弹制造进球：基准没有进对方球门，屏障反弹后进了。
	if post_goal == "enemy" and pre_goal != "enemy":
		var goal_speed_bonus := clampf(
			1.0 - float(simulated["goal_time"]) / maxf(horizon, 0.001), 0.0, 1.0)
		return _make_option(direction, 1.85 + goal_speed_bonus * 0.3, "射门", "反弹线路", true)
	if pre_goal == "enemy":
		# 本来就是我方的射门/攻势球，屏障没有带来进球，不值得打断。
		return {}

	# 3) 组织与球权：比较有/无屏障时谁先能拿球、球最终推进到哪。
	var base_own_first := base_own < INF - 0.001 and base_own <= base_enemy + 0.05
	var base_enemy_first := base_enemy < INF - 0.001 and base_enemy + 0.05 < base_own
	var post_own_first := post_own < INF - 0.001 and post_own <= post_enemy + 0.05
	var possession_flip := base_enemy_first and post_own_first
	var simulated_progress := float(simulated["progress"])
	var base_progress := float(baseline["progress"])
	var progress_gain := simulated_progress - base_progress
	var value := 0.0
	if possession_flip:
		value += 0.50
		var race_margin := clampf((post_enemy - post_own) / 0.5, 0.0, 1.0)
		value += race_margin * 0.25
	if progress_gain > 0.05:
		value += clampf(progress_gain, 0.0, 0.45)
	if simulated_progress > 0.2 and (possession_flip or progress_gain > 0.08):
		value += 0.16 + clampf(simulated_progress, 0.0, 1.0) * 0.2
	var first_bounce_position: Vector2 = bounces[0]["position"]
	var bounce_progress := ai._field_progress(world, first_bounce_position)
	if bounce_progress < -0.05 and possession_flip:
		value += 0.15 + clampf(-bounce_progress, 0.0, 1.0) * 0.15
	# 我方本来就先能拿球时，除非明显把球推进到更有利的位置，否则不为一次普通反弹交长冷却。
	if base_own_first and value < REBOUND_MIN_VALUE:
		return {}
	if value < REBOUND_MIN_VALUE:
		return {"reason_code": "low_rebound_value", "reason_text": "屏障反弹带来的球权/推进收益不足"}
	var purpose := "推进"
	if possession_flip and not (progress_gain > 0.08 and simulated_progress > base_progress):
		purpose = "争抢球权"
	return _make_option(direction, value, purpose, "反弹落点", true)


## 预判布置评分：不依赖当前球真的撞上屏障，而是检查铺满后的防线能否覆盖对手的射门/解围线路。
func _score_zone(
	world: WorldView, self_state: WorldView.UnitSnapshot, fortress: TofuFortressSkill,
	context: Dictionary, placements: Array, caster_pos: Vector2, direction: Vector2
) -> Dictionary:
	if not bool(context.get("enabled", false)):
		return {}
	var launch: Vector2 = context["launch"]
	var enemy_control := float(context["enemy_control"])
	var urgency := clampf(1.0 - enemy_control / ZONE_LOOKAHEAD, 0.0, 1.0)
	var best := {}
	if bool(context.get("can_defend", false)):
		var coverage_info := _goal_shot_coverage(world, placements, caster_pos, fortress, launch)
		var coverage := float(coverage_info["coverage"])
		if int(coverage_info["feasible"]) > 0 and coverage >= ZONE_DEFENSE_MIN_COVERAGE:
			var goal_distance := launch.distance_to(ai._own_goal_position(world))
			var danger := clampf(1.0 - goal_distance / maxf(maxf(ai.shot_range, 1.0), 1.0), 0.0, 1.0)
			var defend_value := 1.0 + coverage * 0.3 + danger * 0.3 + urgency * 0.15
			best = _make_option(direction, defend_value, "封锁球路", "射门线路", false)
	if bool(context.get("can_press", false)):
		var coverage_info := _clearance_coverage(world, placements, caster_pos, fortress, launch)
		var coverage := float(coverage_info["coverage"])
		if int(coverage_info["feasible"]) > 0 and coverage >= ZONE_OFFENSE_MIN_COVERAGE:
			var progress := clampf(float(context["progress"]), 0.0, 1.0)
			var press_value := 0.95 + coverage * 0.32 + progress * 0.3 + urgency * 0.12
			if press_value > float(best.get("score", -INF)):
				best = _make_option(direction, press_value, "封锁球路", "解围线路", false)
	return best


## 从对手拿球位置射向本方球门各采样点的线路中，有多少条会先碰到我方最终位置的屏障。
func _goal_shot_coverage(
	world: WorldView, placements: Array, caster_pos: Vector2, fortress: TofuFortressSkill,
	launch: Vector2
) -> Dictionary:
	var attack_sign := ai._attack_sign()
	var goal_line_x := world.field_bounds.position.x if attack_sign > 0.0 else world.field_bounds.end.x
	var inside_offset := attack_sign * (world.ball_radius + 2.0)
	var feasible := 0
	var blocked := 0
	for factor in GOAL_SAMPLE_OFFSETS:
		var target := Vector2(
			goal_line_x + inside_offset,
			world.goal_center_y + float(factor) * world.goal_half_height)
		if not world.has_ball_line(launch, target):
			continue
		feasible += 1
		if _segment_hits_fortress(
			launch, target, placements, caster_pos, fortress, world.ball_radius):
			blocked += 1
	var coverage := 0.0 if feasible == 0 else float(blocked) / float(feasible)
	return {"feasible": feasible, "blocked": blocked, "coverage": coverage}


## 从对手拿球位置朝我方半场解围的各采样方向中，有多少条会被屏障挡下。
func _clearance_coverage(
	world: WorldView, placements: Array, caster_pos: Vector2, fortress: TofuFortressSkill,
	launch: Vector2
) -> Dictionary:
	var own_goal := ai._own_goal_position(world)
	var reference := own_goal - launch
	if reference.length_squared() <= 1.0:
		return {"feasible": 0, "blocked": 0, "coverage": 0.0}
	var base_angle := reference.angle()
	var clear_length := maxf(world.field_bounds.size.x * 0.5, 1.0)
	var feasible := 0
	var blocked := 0
	for angle_offset in CLEARANCE_ANGLES:
		var end := launch + Vector2.RIGHT.rotated(base_angle + float(angle_offset)) * clear_length
		end = world.clamp_to_field(end, 2.0)
		if end.distance_to(launch) <= 1.0 or not world.has_ball_line(launch, end):
			continue
		feasible += 1
		if _segment_hits_fortress(
			launch, end, placements, caster_pos, fortress, world.ball_radius):
			blocked += 1
	var coverage := 0.0 if feasible == 0 else float(blocked) / float(feasible)
	return {"feasible": feasible, "blocked": blocked, "coverage": coverage}


## 线段是否穿过任一屏障的最终圆形位置。
func _segment_hits_fortress(
	from_position: Vector2, to_position: Vector2, placements: Array, caster_pos: Vector2,
	fortress: TofuFortressSkill, ball_radius: float
) -> bool:
	var clearance := maxf(fortress.barrier_radius, 1.0) + ball_radius * COVERAGE_BALL_RADIUS_SCALE
	var clearance_squared := clearance * clearance
	for placement in placements:
		var stop_radius := float(placement["stop_radius"])
		if stop_radius <= 0.001:
			continue
		var radial_direction: Vector2 = placement["direction"]
		var center := caster_pos + radial_direction * stop_radius
		if _segment_distance_squared(
			center, from_position, to_position) <= clearance_squared:
			return true
	return false


func _make_option(
	direction: Vector2, value: float, purpose: String, target_label: String, ball_contact: bool
) -> Dictionary:
	return {
		"direction": direction,
		"score": value,
		"purpose": purpose,
		"target_label": target_label,
		"ball_contact": ball_contact,
	}


func _add_candidate_direction(directions: Array[Vector2], offset: Vector2) -> void:
	if offset.length_squared() <= 0.0001:
		return
	var direction := offset.normalized()
	for existing in directions:
		if existing.dot(direction) >= 0.9995:
			return
	directions.append(direction)


func _detail_start(world: WorldView) -> int:
	var perf := world.perf
	if perf == null or not perf.detailed_evaluators or not perf.is_in_tick():
		return 0
	return Time.get_ticks_usec()


func _detail_end(world: WorldView, key: String, started_us: int) -> void:
	if started_us <= 0:
		return
	var perf := world.perf
	if perf != null:
		perf.record("detail|" + key, Time.get_ticks_usec() - started_us)


func _segment_distance_squared(
	point: Vector2, from_position: Vector2, to_position: Vector2
) -> float:
	var segment := to_position - from_position
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return point.distance_squared_to(to_position)
	var weight := clampf((point - from_position).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_squared_to(from_position + segment * weight)


## 扇形径向扫掠是否有机会碰到基准球路。先用整扇面的外接矩形排除球路点，
## 再对留下的点检查各条径向线段；矩形只做保守剔除，不改变“是否可能接触”的判定。
func _barriers_reach_path(
	fortress: TofuFortressSkill, caster: Unit, caster_pos: Vector2, direction: Vector2,
	path: Array, clearance: float, start_radius: float, stop_radius: float
) -> bool:
	var segments: Array[Dictionary] = []
	var bounds := Rect2()
	var has_bounds := false
	for radial_direction: Vector2 in fortress.get_radial_directions(direction, caster):
		var from_position := caster_pos + radial_direction * start_radius
		var to_position := caster_pos + radial_direction * stop_radius
		segments.append({"from": from_position, "to": to_position})
		if not has_bounds:
			bounds = Rect2(from_position, Vector2.ZERO)
			has_bounds = true
		bounds = bounds.expand(from_position).expand(to_position)
	if segments.is_empty():
		return false
	bounds = bounds.grow(clearance + 0.001)
	var clearance_squared := clearance * clearance
	for point: Vector2 in path:
		if not bounds.has_point(point):
			continue
		for segment in segments:
			if _segment_distance_squared(
				point, segment["from"], segment["to"]) <= clearance_squared:
				return true
	return false
