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
const MAX_IMMEDIATE_SIMS_PER_CHOICE := 1
## 同一 AI 物理帧内所有豆腐评估共享的完整球路推演上限，防止多个单位同时枚举造成尖峰。
const MAX_IMMEDIATE_SIMS_PER_FRAME := 2
const FRAME_SIM_USED_KEY := "tofu_immediate_sims_used"
## 屏障圆与球碰撞时用于“射线是否穿过屏障”的容差比例。
const COVERAGE_BALL_RADIUS_SCALE := 1.0
## 技能内部明细计时槽位：一次评估内本地累加，评估结束时批量提交给性能采样器。
const DETAIL_KEYS := [
	"detail|tofu_baseline_sim",
	"detail|tofu_control",
	"detail|tofu_zone_context",
	"detail|tofu_reach",
	"detail|tofu_placements",
	"detail|tofu_candidate_sim",
	"detail|tofu_zone_score",
	"detail|tofu_step",
]
const DETAIL_TOFU_BASELINE_SIM := 0
const DETAIL_TOFU_CONTROL := 1
const DETAIL_TOFU_ZONE_CONTEXT := 2
const DETAIL_TOFU_REACH := 3
const DETAIL_TOFU_PLACEMENTS := 4
const DETAIL_TOFU_CANDIDATE_SIM := 5
const DETAIL_TOFU_ZONE_SCORE := 6
const DETAIL_TOFU_STEP := 7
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
			_detail_add(DETAIL_TOFU_BASELINE_SIM, detail_started)
			var control_started := _detail_start(world)
			shared["control_by_team"] = _control_times_by_team(
				world, shared["path"], int(shared["last_simulated_step"]))
			_detail_add(DETAIL_TOFU_CONTROL, control_started)
			world.evaluator_cache[shared_key] = shared
		baseline = _baseline_for_team(world, shared)
		world.evaluator_cache[baseline_key] = baseline
	detail_started = _detail_start(world)
	var zone_context := _build_zone_context(world, self_state, fortress, baseline)
	_detail_add(DETAIL_TOFU_ZONE_CONTEXT, detail_started)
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
	var baseline_path: PackedVector2Array = baseline["path"]
	# 基准球路在球速低于阈值处提前截断；后续球仍可能以极低速漂移，留出这段余量。
	var drift_slack := 0.5 * horizon
	var reach_start_radius := maxf(fortress.get_start_radius(self_state.unit), 0.0)
	var reach_stop_radius := maxf(fortress.get_stop_radius(self_state.unit), reach_start_radius)
	var reach_clearance := (
		maxf(fortress.barrier_radius, 1.0) + maxf(world.ball_radius, 0.0)
		+ maxf(drift_slack, 0.0))
	var reach_prune_radius := reach_stop_radius + reach_clearance
	var reach_prune_radius_squared := reach_prune_radius * reach_prune_radius
	# 相对施放者的球路点偏移：各候选方向共用，扇形可达检查直接用偏移做径向投影。
	var reach_offsets := PackedVector2Array()
	var reach_steps := PackedInt32Array()
	var caster_x := caster_pos.x
	var caster_y := caster_pos.y
	for index in range(baseline_path.size()):
		var point := baseline_path[index]
		var dx := point.x - caster_x
		var dy := point.y - caster_y
		if dx * dx + dy * dy <= reach_prune_radius_squared:
			reach_offsets.append(Vector2(dx, dy))
			reach_steps.append(index)
	# 屏障未被墙截断时所有投射物同时展开到同一停止半径：按圆环范围一次筛出基准球路上
	# 可能接触屏障的步号，供该次评估的所有候选方向复用，免去逐个方向扫描整条基准路径。
	var barrier_contact_distance := (
		maxf(fortress.barrier_radius, 1.0) + maxf(world.ball_radius, 0.0))
	var uniform_contact_possible := (
		fortress.travel_speed > 0.0 and reach_stop_radius > reach_start_radius + 0.0001)
	var uniform_convert_step := 1
	if uniform_contact_possible:
		uniform_convert_step = maxi(int(ceil(
			(reach_stop_radius - 0.0001 - reach_start_radius)
			/ (fortress.travel_speed * SIM_STEP))), 1)
	var shared_contact_steps := PackedInt32Array()
	var shared_contact_ready := false
	var baseline_last_step := int(baseline.get("last_simulated_step", -1))
	var coverage_clearance := (
		maxf(fortress.barrier_radius, 1.0)
		+ maxf(world.ball_radius, 0.0) * COVERAGE_BALL_RADIUS_SCALE)
	var coverage_clearance_squared := coverage_clearance * coverage_clearance
	# 覆盖评分只可能命中离施放者足够近的目标线：全部目标线都够不到时，任何方向的
	# 覆盖比例都是 0，跳过这些方向的物理扫掠与覆盖评分（结果不变）。
	var zone_has_possible_target := false
	if zone_enabled:
		var zone_test_radius := reach_stop_radius + coverage_clearance
		var zone_test_radius_squared := zone_test_radius * zone_test_radius
		var launch: Vector2 = zone_context["launch"]
		for target: Vector2 in zone_context["targets"]:
			if _segment_distance_squared(caster_pos, launch, target) <= zone_test_radius_squared:
				zone_has_possible_target = true
				break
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
		var can_zone := zone_enabled and zone_has_possible_target
		# 没有预判布置收益时，预算用完后剩余方向不可能再产生候选。
		if not can_zone and not can_simulate:
			break
		var reaches_path := false
		var radial_directions := fortress.get_radial_directions(direction, self_state.unit)
		if can_simulate:
			detail_started = _detail_start(world)
			reaches_path = _barriers_reach_path(
				radial_directions, reach_offsets,
				reach_clearance, reach_start_radius, reach_stop_radius)
			_detail_add(DETAIL_TOFU_REACH, detail_started)
			# 屏障扫不到基准球路就不会有首次反弹，即时评分必然为空；预判布置关闭时
			# 直接跳过这个方向，省掉墙体扫掠与整段逐帧推演。
			if not reaches_path and not can_zone:
				continue
		detail_started = _detail_start(world)
		var placements := fortress.get_barrier_placements(
			self_state.unit, direction, world.wall_space, radial_directions)
		_detail_add(DETAIL_TOFU_PLACEMENTS, detail_started)
		var usable := _has_usable_barrier(placements, fortress)
		var centers := PackedVector2Array()
		if usable and can_zone:
			centers = _placement_centers(placements, caster_pos)
		if not usable:
			continue
		var options: Array[Dictionary] = []
		if can_simulate and reaches_path:
			world.evaluator_cache[FRAME_SIM_USED_KEY] = frame_sims + 1
			immediate_sims += 1
			var uniform_placements := uniform_contact_possible
			if uniform_placements:
				for placement in placements:
					if (
						absf(float(placement["stop_radius"]) - reach_stop_radius) > 0.000001
						or absf(float(placement["start_radius"]) - reach_start_radius) > 0.000001
					):
						uniform_placements = false
						break
			if uniform_placements and not shared_contact_ready:
				shared_contact_ready = true
				var contact_inner := maxf(reach_stop_radius - barrier_contact_distance, 0.0)
				var contact_inner_squared := contact_inner * contact_inner
				var contact_outer := reach_stop_radius + barrier_contact_distance
				var contact_outer_squared := contact_outer * contact_outer
				for reach_index in range(reach_offsets.size()):
					var reach_step := reach_steps[reach_index]
					if reach_step < uniform_convert_step or reach_step > baseline_last_step:
						continue
					var reach_offset := reach_offsets[reach_index]
					var offset_length_squared := (
						reach_offset.x * reach_offset.x + reach_offset.y * reach_offset.y)
					if (
						offset_length_squared >= contact_inner_squared
						and offset_length_squared <= contact_outer_squared
					):
						shared_contact_steps.append(reach_step)
			detail_started = _detail_start(world)
			var simulated := _simulate_ball(
				world, fortress, placements, caster_pos,
				world.ball_position, world.ball_velocity, horizon, baseline,
				uniform_placements, shared_contact_steps)
			_detail_add(DETAIL_TOFU_CANDIDATE_SIM, detail_started)
			options.append(_score_immediate(
				world, self_state, fortress, baseline, simulated, horizon, direction))
		if can_zone:
			detail_started = _detail_start(world)
			var zone_option := _score_zone(
				world, self_state, fortress, zone_context, centers,
				coverage_clearance_squared, direction)
			_detail_add(DETAIL_TOFU_ZONE_SCORE, detail_started)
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
	var path: PackedVector2Array = baseline["path"]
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
	baseline: Dictionary = {}, uniform_contact: bool = false,
	contact_steps: PackedInt32Array = PackedInt32Array()
) -> Dictionary:
	if placements.is_empty() and baseline.is_empty():
		return _simulate_ball_baseline(world, start_position, start_velocity, horizon)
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
	var centers := PackedVector2Array()
	centers.resize(barrier_count)
	var convert_steps := PackedInt32Array()
	convert_steps.resize(barrier_count)
	var pending := PackedInt32Array()
	var converted_min_radius := INF
	var converted_max_radius := 0.0
	var converted_any := false
	var deploy_rate := travel_speed * SIM_STEP
	for barrier_index in range(barrier_count):
		var start_radius := radii[barrier_index]
		var target_radius := target_radii[barrier_index]
		var is_converted := (
			travel_speed <= 0.0 or start_radius >= target_radius - 0.0001)
		converted.append(is_converted)
		if is_converted:
			centers[barrier_index] = caster_pos + directions[barrier_index] * start_radius
			if start_radius > 0.0001:
				converted_min_radius = minf(converted_min_radius, start_radius)
				converted_max_radius = maxf(converted_max_radius, start_radius)
				converted_any = true
		else:
			var step_needed := int(ceil((target_radius - 0.0001 - start_radius) / deploy_rate))
			convert_steps[barrier_index] = maxi(step_needed, 1)
			# 按转换步号升序插入，循环里只需推进指针。
			var insert_at := pending.size()
			while (
				insert_at > 0
				and convert_steps[pending[insert_at - 1]] > convert_steps[barrier_index]
			):
				insert_at -= 1
			pending.insert(insert_at, barrier_index)
	var pending_count := pending.size()
	var pending_index := 0
	var contact_distance := barrier_radius + ball_radius
	var contact_distance_squared := contact_distance * contact_distance
	var inner_contact_squared := 0.0
	var outer_contact_squared := 0.0
	if converted_any:
		var initial_inner := maxf(converted_min_radius - contact_distance, 0.0)
		inner_contact_squared = initial_inner * initial_inner
		var initial_outer := converted_max_radius + contact_distance
		outer_contact_squared = initial_outer * initial_outer
	var position := start_position
	var velocity := start_velocity
	var bounds := world.field_bounds.grow(-ball_radius)
	var bounds_min_x := bounds.position.x
	var bounds_min_y := bounds.position.y
	var bounds_max_x := bounds.end.x
	var bounds_max_y := bounds.end.y
	var has_bounds := bounds.size.x > 0.0 and bounds.size.y > 0.0
	var step_count := maxi(int(ceil(horizon / SIM_STEP)), 1)
	var path := PackedVector2Array()
	path.append(position)
	var velocities := PackedVector2Array()
	velocities.append(velocity)
	var last_simulated_step := 0
	var goal_step := -1
	var baseline_path: PackedVector2Array = baseline.get("path", PackedVector2Array())
	var baseline_velocities: PackedVector2Array = baseline.get("velocities", PackedVector2Array())
	var baseline_last_step := int(baseline.get("last_simulated_step", -1))
	var baseline_goal_step := int(baseline.get("goal_step", -1))
	var bounces: Array[Dictionary] = []
	var goal := ""
	var goal_side := ""
	var goal_time := INF
	var materialized := baseline.is_empty()
	# 逐步推进时反复读取的世界与地形字段先取到本地，减少热循环里的属性访问与方法调用。
	var terrain_ref := world.terrain
	var terrain_has_shapes := terrain_ref != null and terrain_ref._has_ball_shapes
	var terrain_origin := Vector2.ZERO
	var terrain_cell_size := 1.0
	var terrain_max_x := 0
	var terrain_max_y := 0
	if terrain_ref != null:
		terrain_origin = terrain_ref.field_bounds.position
		terrain_cell_size = terrain_ref.cell_size
		terrain_max_x = terrain_ref.grid_size.x - 1
		terrain_max_y = terrain_ref.grid_size.y - 1
	var decel_base := maxf(world.ball_deceleration, 0.0)
	var decel_threshold := maxf(world.ball_high_speed_threshold, 0.0)
	var decel_rate := maxf(world.ball_high_speed_deceleration_rate, 0.0)
	var decel_scale := world.ball_high_speed_deceleration_scale
	var usable_half_height := world.goal_half_height - world.ball_radius
	var goal_center_y := world.goal_center_y
	var left_plane_x := world.field_bounds.position.x + world.ball_radius
	var right_plane_x := world.field_bounds.end.x - world.ball_radius
	var attack_right := ai._attack_sign() > 0.0

	var step_started := _detail_start(world)
	# 先沿基准路径复用：首次屏障反弹前候选球与基准球完全相同，这里只做屏障转换与接触判断。
	var full_start := 1
	if not baseline.is_empty():
		var reuse_limit := maxi(
			mini(baseline_last_step, mini(baseline_path.size(), baseline_velocities.size()) - 1), 0)
		full_start = reuse_limit + 1
		if uniform_contact and reuse_limit > 0:
			# 屏障均匀展开到同一停止半径：只检查预先筛出的接触候选步与球门终点。
			var handled := false
			var first_contact := -1
			for contact_index in range(contact_steps.size()):
				var candidate_step := contact_steps[contact_index]
				if candidate_step > reuse_limit:
					break
				first_contact = candidate_step
				break
			if (
				baseline_goal_step >= 1 and baseline_goal_step <= reuse_limit
				and (first_contact < 0 or baseline_goal_step <= first_contact)
			):
				path = baseline_path.slice(0, baseline_goal_step + 1)
				velocities = baseline_velocities.slice(0, baseline_goal_step + 1)
				materialized = true
				goal = String(baseline["goal"])
				goal_side = String(baseline.get("goal_side", ""))
				goal_time = float(baseline["goal_time"])
				goal_step = baseline_goal_step
				last_simulated_step = baseline_goal_step
				full_start = step_count + 1
				handled = true
			if not handled:
				for contact_index in range(contact_steps.size()):
					var contact_step := contact_steps[contact_index]
					if contact_step > reuse_limit:
						break
					if (
						baseline_goal_step >= 1 and baseline_goal_step <= reuse_limit
						and baseline_goal_step <= contact_step
					):
						path = baseline_path.slice(0, baseline_goal_step + 1)
						velocities = baseline_velocities.slice(0, baseline_goal_step + 1)
						materialized = true
						goal = String(baseline["goal"])
						goal_side = String(baseline.get("goal_side", ""))
						goal_time = float(baseline["goal_time"])
						goal_step = baseline_goal_step
						last_simulated_step = baseline_goal_step
						full_start = step_count + 1
						handled = true
						break
					while pending_index < pending_count:
						var next_barrier: int = pending[pending_index]
						if convert_steps[next_barrier] > contact_step:
							break
						radii[next_barrier] = target_radii[next_barrier]
						converted[next_barrier] = true
						centers[next_barrier] = (
							caster_pos + directions[next_barrier] * target_radii[next_barrier])
						var converted_radius := target_radii[next_barrier]
						if converted_radius > 0.0001:
							if converted_radius < converted_min_radius:
								converted_min_radius = converted_radius
							if converted_radius > converted_max_radius:
								converted_max_radius = converted_radius
							converted_any = true
							var new_inner := maxf(converted_min_radius - contact_distance, 0.0)
							inner_contact_squared = new_inner * new_inner
							var new_outer := converted_max_radius + contact_distance
							outer_contact_squared = new_outer * new_outer
						pending_index += 1
					if not converted_any:
						continue
					position = baseline_path[contact_step]
					velocity = baseline_velocities[contact_step]
					var bounced := false
					for barrier_index in range(barrier_count):
						if not converted[barrier_index] or radii[barrier_index] <= 0.0001:
							continue
						var center_offset := position - centers[barrier_index]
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
							bounced = true
							var incoming := velocity
							velocity = incoming.bounce(normal)
							bounces.append({
								"time": float(contact_step) * SIM_STEP,
								"position": position,
								"incoming": incoming,
								"outgoing": velocity,
							})
					if bounced:
						path = baseline_path.slice(0, contact_step)
						velocities = baseline_velocities.slice(0, contact_step)
						path.append(position)
						velocities.append(velocity)
						materialized = true
						last_simulated_step = contact_step
						full_start = contact_step + 1
						handled = true
						break
			if not handled:
				path = baseline_path.slice(0, reuse_limit + 1)
				velocities = baseline_velocities.slice(0, reuse_limit + 1)
				materialized = true
				last_simulated_step = reuse_limit
				position = baseline_path[reuse_limit]
				velocity = baseline_velocities[reuse_limit]
				if (
					pending_index >= pending_count
					and baseline_velocities[reuse_limit].length_squared() < 0.25
				):
					full_start = step_count + 1
		else:
			var reuse_done := false
			for step_index in range(1, reuse_limit + 1):
				position = baseline_path[step_index]
				velocity = baseline_velocities[step_index]
				if step_index == baseline_goal_step:
					path = baseline_path.slice(0, step_index + 1)
					velocities = baseline_velocities.slice(0, step_index + 1)
					materialized = true
					goal = String(baseline["goal"])
					goal_side = String(baseline.get("goal_side", ""))
					goal_time = float(baseline["goal_time"])
					goal_step = step_index
					last_simulated_step = step_index
					reuse_done = true
					break
				while pending_index < pending_count:
					var next_barrier: int = pending[pending_index]
					if convert_steps[next_barrier] > step_index:
						break
					radii[next_barrier] = target_radii[next_barrier]
					converted[next_barrier] = true
					centers[next_barrier] = (
						caster_pos + directions[next_barrier] * target_radii[next_barrier])
					var converted_radius := target_radii[next_barrier]
					if converted_radius > 0.0001:
						if converted_radius < converted_min_radius:
							converted_min_radius = converted_radius
						if converted_radius > converted_max_radius:
							converted_max_radius = converted_radius
						converted_any = true
						var new_inner := maxf(converted_min_radius - contact_distance, 0.0)
						inner_contact_squared = new_inner * new_inner
						var new_outer := converted_max_radius + contact_distance
						outer_contact_squared = new_outer * new_outer
					pending_index += 1
				if converted_any:
					var caster_offset := position - caster_pos
					var offset_length_squared := caster_offset.length_squared()
					if (
						offset_length_squared >= inner_contact_squared
						and offset_length_squared <= outer_contact_squared
					):
						var bounced := false
						for barrier_index in range(barrier_count):
							if not converted[barrier_index] or radii[barrier_index] <= 0.0001:
								continue
							var center_offset := position - centers[barrier_index]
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
								bounced = true
								var incoming := velocity
								velocity = incoming.bounce(normal)
								bounces.append({
									"time": float(step_index) * SIM_STEP,
									"position": position,
									"incoming": incoming,
									"outgoing": velocity,
								})
						if bounced:
							path = baseline_path.slice(0, step_index)
							velocities = baseline_velocities.slice(0, step_index)
							path.append(position)
							velocities.append(velocity)
							materialized = true
							last_simulated_step = step_index
							full_start = step_index + 1
							reuse_done = true
							break
				if pending_index >= pending_count and velocity.length_squared() < 0.25:
					path = baseline_path.slice(0, step_index + 1)
					velocities = baseline_velocities.slice(0, step_index + 1)
					materialized = true
					last_simulated_step = step_index
					full_start = step_count + 1
					reuse_done = true
					break
			if not reuse_done:
				path = baseline_path.slice(0, full_start)
				velocities = baseline_velocities.slice(0, full_start)
				materialized = true
				last_simulated_step = reuse_limit
				if reuse_limit > 0:
					position = baseline_path[reuse_limit]
					velocity = baseline_velocities[reuse_limit]
	# 从首次反弹或基准路径结束之后进入完整推进。
	for step_index in range(full_start, step_count + 1):
		var elapsed := float(step_index) * SIM_STEP
		var length := velocity.length()
		var speed := length
		if length > 0.0:
			var decel := decel_base
			if speed > decel_threshold:
				if decel_scale > 0.0:
					decel += decel_rate * decel_scale * (
						exp((speed - decel_threshold) / decel_scale) - 1.0)
				else:
					decel += (speed - decel_threshold) * decel_rate
			speed = maxf(speed - decel * SIM_STEP, 0.0)
		var next_velocity := Vector2.ZERO
		if speed > 0.0:
			next_velocity = velocity / length * speed
		var raw_position := position + next_velocity * SIM_STEP
		goal_side = ""
		if raw_position.x <= left_plane_x:
			if usable_half_height > 0.0 and absf(raw_position.y - goal_center_y) <= usable_half_height:
				goal_side = "left"
		elif raw_position.x >= right_plane_x:
			if usable_half_height > 0.0 and absf(raw_position.y - goal_center_y) <= usable_half_height:
				goal_side = "right"
		if not goal_side.is_empty():
			goal = "own" if ((goal_side == "left") == attack_right) else "enemy"
			goal_time = elapsed
			goal_step = step_index
			last_simulated_step = step_index
			position = raw_position
			velocity = next_velocity
			path.append(position)
			velocities.append(velocity)
			break
		# 第二次减速与移动对应原 _step_ball 的推进；保持原有逐步双重减速口径。
		var speed2 := speed
		if speed > 0.0:
			var decel2 := decel_base
			if speed2 > decel_threshold:
				if decel_scale > 0.0:
					decel2 += decel_rate * decel_scale * (
						exp((speed2 - decel_threshold) / decel_scale) - 1.0)
				else:
					decel2 += (speed2 - decel_threshold) * decel_rate
			speed2 = maxf(speed2 - decel2 * SIM_STEP, 0.0)
		if speed2 <= 0.0:
			velocity = Vector2.ZERO
		else:
			velocity = next_velocity / speed * speed2
			var previous_position := position
			position += velocity * SIM_STEP
			if has_bounds:
				if position.x < bounds_min_x:
					position.x = bounds_min_x * 2.0 - position.x
					velocity.x = absf(velocity.x)
				elif position.x > bounds_max_x:
					position.x = bounds_max_x * 2.0 - position.x
					velocity.x = -absf(velocity.x)
				if position.y < bounds_min_y:
					position.y = bounds_min_y * 2.0 - position.y
					velocity.y = absf(velocity.y)
				elif position.y > bounds_max_y:
					position.y = bounds_max_y * 2.0 - position.y
					velocity.y = -absf(velocity.y)
			if terrain_ref != null:
				var local := previous_position - terrain_origin
				var from_x := clampi(int(floor(local.x / terrain_cell_size)), 0, terrain_max_x)
				var from_y := clampi(int(floor(local.y / terrain_cell_size)), 0, terrain_max_y)
				local = position - terrain_origin
				var to_x := clampi(int(floor(local.x / terrain_cell_size)), 0, terrain_max_x)
				var to_y := clampi(int(floor(local.y / terrain_cell_size)), 0, terrain_max_y)
				var slope_hit := {}
				if terrain_has_shapes:
					var has_shape := false
					if from_x == to_x and from_y == to_y:
						var single_cell := Vector2i(from_x, from_y)
						has_shape = (
							terrain_ref._ball_poly_cells.has(single_cell)
							or terrain_ref._ball_cyl_cells.has(single_cell))
					else:
						var scan_x0 := mini(from_x, to_x)
						var scan_x1 := maxi(from_x, to_x)
						var scan_y0 := mini(from_y, to_y)
						var scan_y1 := maxi(from_y, to_y)
						for scan_y in range(scan_y0, scan_y1 + 1):
							for scan_x in range(scan_x0, scan_x1 + 1):
								var scan_cell := Vector2i(scan_x, scan_y)
								if (
									terrain_ref._ball_poly_cells.has(scan_cell)
									or terrain_ref._ball_cyl_cells.has(scan_cell)
								):
									has_shape = true
									break
							if has_shape:
								break
					if has_shape:
						slope_hit = terrain_ref._find_shape_collision(previous_position, position, true)
				if not slope_hit.is_empty():
					var slope_normal: Vector2 = slope_hit["normal"]
					velocity = velocity.bounce(slope_normal)
					if bool(slope_hit.get("bounce", false)):
						velocity = world._apply_bounce_wall_bonus(velocity)
					position = previous_position
				elif from_x != to_x or from_y != to_y:
					var to_cell := Vector2i(to_x, to_y)
					if (
						terrain_ref.walls.has(to_cell)
						or terrain_ref.barriers.has(to_cell)
						or terrain_ref.bounce_walls.has(to_cell)
					):
						if absf(velocity.x) >= absf(velocity.y):
							velocity.x = -velocity.x
						else:
							velocity.y = -velocity.y
						if terrain_ref.bounce_walls.has(to_cell):
							velocity = world._apply_bounce_wall_bonus(velocity)
						position = previous_position
		while pending_index < pending_count:
			var next_barrier: int = pending[pending_index]
			if convert_steps[next_barrier] > step_index:
				break
			radii[next_barrier] = target_radii[next_barrier]
			converted[next_barrier] = true
			centers[next_barrier] = (
				caster_pos + directions[next_barrier] * target_radii[next_barrier])
			var converted_radius := target_radii[next_barrier]
			if converted_radius > 0.0001:
				if converted_radius < converted_min_radius:
					converted_min_radius = converted_radius
				if converted_radius > converted_max_radius:
					converted_max_radius = converted_radius
				converted_any = true
				var new_inner := maxf(converted_min_radius - contact_distance, 0.0)
				inner_contact_squared = new_inner * new_inner
				var new_outer := converted_max_radius + contact_distance
				outer_contact_squared = new_outer * new_outer
			pending_index += 1
		if converted_any:
			var caster_offset := position - caster_pos
			var offset_length_squared := caster_offset.length_squared()
			if (
				offset_length_squared >= inner_contact_squared
				and offset_length_squared <= outer_contact_squared
			):
				for barrier_index in range(barrier_count):
					if not converted[barrier_index] or radii[barrier_index] <= 0.0001:
						continue
					var center_offset := position - centers[barrier_index]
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
		if pending_index >= pending_count and velocity.length_squared() < 0.25:
			break
	_detail_add(DETAIL_TOFU_STEP, step_started)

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
		control = _control_times(world, path, last_simulated_step)
		_detail_add(DETAIL_TOFU_CONTROL, control_started)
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


## 无屏障基准球路：与候选推演使用同一套逐步双重减速、球门与地形规则，
## 但没有屏障、复用与候选分支，热循环更紧凑。
func _simulate_ball_baseline(
	world: WorldView, start_position: Vector2, start_velocity: Vector2, horizon: float
) -> Dictionary:
	var ball_radius := maxf(world.ball_radius, 0.0)
	var position := start_position
	var velocity := start_velocity
	var bounds := world.field_bounds.grow(-ball_radius)
	var bounds_min_x := bounds.position.x
	var bounds_min_y := bounds.position.y
	var bounds_max_x := bounds.end.x
	var bounds_max_y := bounds.end.y
	var has_bounds := bounds.size.x > 0.0 and bounds.size.y > 0.0
	var step_count := maxi(int(ceil(horizon / SIM_STEP)), 1)
	var path := PackedVector2Array()
	path.append(position)
	var velocities := PackedVector2Array()
	velocities.append(velocity)
	var last_simulated_step := 0
	var goal_step := -1
	var goal := ""
	var goal_side := ""
	var goal_time := INF
	var terrain_ref := world.terrain
	var terrain_has_shapes := terrain_ref != null and terrain_ref._has_ball_shapes
	var terrain_origin := Vector2.ZERO
	var terrain_cell_size := 1.0
	var terrain_max_x := 0
	var terrain_max_y := 0
	if terrain_ref != null:
		terrain_origin = terrain_ref.field_bounds.position
		terrain_cell_size = terrain_ref.cell_size
		terrain_max_x = terrain_ref.grid_size.x - 1
		terrain_max_y = terrain_ref.grid_size.y - 1
	var decel_base := maxf(world.ball_deceleration, 0.0)
	var decel_threshold := maxf(world.ball_high_speed_threshold, 0.0)
	var decel_rate := maxf(world.ball_high_speed_deceleration_rate, 0.0)
	var decel_scale := world.ball_high_speed_deceleration_scale
	var usable_half_height := world.goal_half_height - world.ball_radius
	var goal_center_y := world.goal_center_y
	var left_plane_x := world.field_bounds.position.x + world.ball_radius
	var right_plane_x := world.field_bounds.end.x - world.ball_radius
	var attack_right := ai._attack_sign() > 0.0

	var step_started := _detail_start(world)
	for step_index in range(1, step_count + 1):
		var length := velocity.length()
		var speed := length
		if length > 0.0:
			var decel := decel_base
			if speed > decel_threshold:
				if decel_scale > 0.0:
					decel += decel_rate * decel_scale * (
						exp((speed - decel_threshold) / decel_scale) - 1.0)
				else:
					decel += (speed - decel_threshold) * decel_rate
			speed = maxf(speed - decel * SIM_STEP, 0.0)
		var next_velocity := Vector2.ZERO
		if speed > 0.0:
			next_velocity = velocity / length * speed
		var raw_position := position + next_velocity * SIM_STEP
		if raw_position.x <= left_plane_x or raw_position.x >= right_plane_x:
			if usable_half_height > 0.0 and absf(raw_position.y - goal_center_y) <= usable_half_height:
				goal_side = "left" if raw_position.x <= left_plane_x else "right"
				goal = "own" if ((goal_side == "left") == attack_right) else "enemy"
				goal_time = float(step_index) * SIM_STEP
				goal_step = step_index
				last_simulated_step = step_index
				position = raw_position
				velocity = next_velocity
				path.append(position)
				velocities.append(velocity)
				break
		var speed2 := speed
		if speed > 0.0:
			var decel2 := decel_base
			if speed2 > decel_threshold:
				if decel_scale > 0.0:
					decel2 += decel_rate * decel_scale * (
						exp((speed2 - decel_threshold) / decel_scale) - 1.0)
				else:
					decel2 += (speed2 - decel_threshold) * decel_rate
			speed2 = maxf(speed2 - decel2 * SIM_STEP, 0.0)
		if speed2 <= 0.0:
			velocity = Vector2.ZERO
		else:
			velocity = next_velocity / speed * speed2
			var previous_position := position
			position += velocity * SIM_STEP
			if has_bounds:
				if position.x < bounds_min_x:
					position.x = bounds_min_x * 2.0 - position.x
					velocity.x = absf(velocity.x)
				elif position.x > bounds_max_x:
					position.x = bounds_max_x * 2.0 - position.x
					velocity.x = -absf(velocity.x)
				if position.y < bounds_min_y:
					position.y = bounds_min_y * 2.0 - position.y
					velocity.y = absf(velocity.y)
				elif position.y > bounds_max_y:
					position.y = bounds_max_y * 2.0 - position.y
					velocity.y = -absf(velocity.y)
			if terrain_ref != null:
				var local := previous_position - terrain_origin
				var from_x := clampi(int(floor(local.x / terrain_cell_size)), 0, terrain_max_x)
				var from_y := clampi(int(floor(local.y / terrain_cell_size)), 0, terrain_max_y)
				local = position - terrain_origin
				var to_x := clampi(int(floor(local.x / terrain_cell_size)), 0, terrain_max_x)
				var to_y := clampi(int(floor(local.y / terrain_cell_size)), 0, terrain_max_y)
				var slope_hit := {}
				if terrain_has_shapes:
					var has_shape := false
					if from_x == to_x and from_y == to_y:
						var single_cell := Vector2i(from_x, from_y)
						has_shape = (
							terrain_ref._ball_poly_cells.has(single_cell)
							or terrain_ref._ball_cyl_cells.has(single_cell))
					else:
						var scan_x0 := mini(from_x, to_x)
						var scan_x1 := maxi(from_x, to_x)
						var scan_y0 := mini(from_y, to_y)
						var scan_y1 := maxi(from_y, to_y)
						for scan_y in range(scan_y0, scan_y1 + 1):
							for scan_x in range(scan_x0, scan_x1 + 1):
								var scan_cell := Vector2i(scan_x, scan_y)
								if (
									terrain_ref._ball_poly_cells.has(scan_cell)
									or terrain_ref._ball_cyl_cells.has(scan_cell)
								):
									has_shape = true
									break
							if has_shape:
								break
					if has_shape:
						slope_hit = terrain_ref._find_shape_collision(previous_position, position, true)
				if not slope_hit.is_empty():
					var slope_normal: Vector2 = slope_hit["normal"]
					velocity = velocity.bounce(slope_normal)
					if bool(slope_hit.get("bounce", false)):
						velocity = world._apply_bounce_wall_bonus(velocity)
					position = previous_position
				elif from_x != to_x or from_y != to_y:
					var to_cell := Vector2i(to_x, to_y)
					if (
						terrain_ref.walls.has(to_cell)
						or terrain_ref.barriers.has(to_cell)
						or terrain_ref.bounce_walls.has(to_cell)
					):
						if absf(velocity.x) >= absf(velocity.y):
							velocity.x = -velocity.x
						else:
							velocity.y = -velocity.y
						if terrain_ref.bounce_walls.has(to_cell):
							velocity = world._apply_bounce_wall_bonus(velocity)
						position = previous_position
		path.append(position)
		velocities.append(velocity)
		last_simulated_step = step_index
		if velocity.length_squared() < 0.25:
			break
	_detail_add(DETAIL_TOFU_STEP, step_started)

	var expected_length := step_count + 1
	while path.size() < expected_length:
		path.append(path[path.size() - 1])
	while velocities.size() < expected_length:
		velocities.append(velocities[velocities.size() - 1])
	var bounces: Array[Dictionary] = []
	return {
		"path": path,
		"velocities": velocities,
		"last_simulated_step": last_simulated_step,
		"goal_step": goal_step,
		"goal": goal,
		"goal_side": goal_side,
		"goal_time": goal_time,
		"bounces": bounces,
		"first_bounce_time": INF,
		"control": {"own": INF, "enemy": INF},
		"end_position": path[path.size() - 1],
		"progress": ai._field_progress(world, path[path.size() - 1]),
	}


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
func _control_times(
	world: WorldView, path: PackedVector2Array, last_simulated_step: int
) -> Dictionary:
	var control_by_team := _control_times_by_team(world, path, last_simulated_step)
	var enemy_team := (
		AiController.Team.ENEMY if ai.team == AiController.Team.OWN else AiController.Team.OWN)
	return {
		"own": float(control_by_team[ai.team]),
		"enemy": float(control_by_team[enemy_team]),
	}


## 一次扫描同时记录双方队伍的最早触球时间，供同帧双方 AI 共享基准球路。
## 只逐点扫描到球实际推进的最后一步；球停下后的重复尾点直接解析求最早满足条件的时刻。
func _control_times_by_team(
	world: WorldView, path: PackedVector2Array, last_simulated_step: int
) -> Dictionary:
	var result := {
		AiController.Team.OWN: INF,
		AiController.Team.ENEMY: INF,
	}
	var last_index := path.size() - 1
	var scan_end := clampi(last_simulated_step, 0, last_index)
	var tail_point: Vector2 = path[scan_end]
	for other in world.units:
		if other.stunned or other.action_locked:
			continue
		var reach := other.attack_radius + world.ball_radius
		var move_speed := maxf(other.move_speed, 1.0)
		var other_x := other.position.x
		var other_y := other.position.y
		var cooldown := other.strike_cooldown_left
		var control_time := INF
		for index in range(scan_end + 1):
			var elapsed := float(index) * SIM_STEP
			if elapsed + 0.0001 < cooldown:
				continue
			var point: Vector2 = path[index]
			var allowed := reach + move_speed * elapsed
			var dx := point.x - other_x
			var dy := point.y - other_y
			if dx * dx + dy * dy <= allowed * allowed:
				control_time = elapsed
				break
		if control_time >= INF - 0.001 and scan_end < last_index:
			var tail_dx := tail_point.x - other_x
			var tail_dy := tail_point.y - other_y
			var tail_distance := sqrt(tail_dx * tail_dx + tail_dy * tail_dy)
			var need_time := 0.0
			if tail_distance > reach:
				need_time = (tail_distance - reach) / move_speed
			var need_index := maxi(scan_end + 1, int(ceil(need_time / SIM_STEP)))
			# 按原逐点条件做少量修正，保证与逐点扫描一致。
			while need_index <= last_index:
				var e := float(need_index) * SIM_STEP
				if e + 0.0001 >= cooldown and tail_distance <= reach + move_speed * e:
					break
				need_index += 1
			while need_index > scan_end + 1:
				var previous_e := float(need_index - 1) * SIM_STEP
				if previous_e + 0.0001 >= cooldown and tail_distance <= reach + move_speed * previous_e:
					need_index -= 1
				else:
					break
			if need_index <= last_index:
				control_time = float(need_index) * SIM_STEP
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
	var path: PackedVector2Array = baseline["path"]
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
	context["goal_distance"] = launch.distance_to(own_goal)
	# 目标线与候选方向无关：每次评估只求一次线路可行性，同队单位经 evaluator_cache 共享。
	var targets: Array[Vector2] = []
	if bool(context["can_defend"]):
		var shot_targets := _zone_shot_targets(world, launch)
		context["shot_targets"] = shot_targets
		for target in shot_targets:
			targets.append(target)
	if bool(context["can_press"]):
		var clearance_targets := _zone_clearance_targets(world, launch)
		context["clearance_targets"] = clearance_targets
		for target in clearance_targets:
			targets.append(target)
	context["targets"] = targets
	return context


## 对手拿球位置射向本方球门各采样点中直线可达的目标点；只算一次并同帧共享。
func _zone_shot_targets(world: WorldView, launch: Vector2) -> Array[Vector2]:
	var cache_key := "tofu_zone_shot_lines|%d|%s" % [ai.team, var_to_str(launch)]
	if world.evaluator_cache.has(cache_key):
		return world.evaluator_cache[cache_key]
	var targets: Array[Vector2] = []
	var attack_sign := ai._attack_sign()
	var goal_line_x := world.field_bounds.position.x if attack_sign > 0.0 else world.field_bounds.end.x
	var inside_offset := attack_sign * (world.ball_radius + 2.0)
	for factor in GOAL_SAMPLE_OFFSETS:
		var target := Vector2(
			goal_line_x + inside_offset,
			world.goal_center_y + float(factor) * world.goal_half_height)
		if world.has_ball_line(launch, target):
			targets.append(target)
	world.evaluator_cache[cache_key] = targets
	return targets


## 对手朝我方半场解围的各采样方向中直线可达的终点；只算一次并同帧共享。
func _zone_clearance_targets(world: WorldView, launch: Vector2) -> Array[Vector2]:
	var cache_key := "tofu_zone_clearance_lines|%d|%s" % [ai.team, var_to_str(launch)]
	if world.evaluator_cache.has(cache_key):
		return world.evaluator_cache[cache_key]
	var targets: Array[Vector2] = []
	var own_goal := ai._own_goal_position(world)
	var reference := own_goal - launch
	if reference.length_squared() > 1.0:
		var base_angle := reference.angle()
		var clear_length := maxf(world.field_bounds.size.x * 0.5, 1.0)
		for angle_offset in CLEARANCE_ANGLES:
			var end := launch + Vector2.RIGHT.rotated(base_angle + float(angle_offset)) * clear_length
			end = world.clamp_to_field(end, 2.0)
			if end.distance_to(launch) <= 1.0 or not world.has_ball_line(launch, end):
				continue
			targets.append(end)
	world.evaluator_cache[cache_key] = targets
	return targets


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
## 目标线路已在评估上下文里预筛好，屏障圆心也已在方向循环中预计算一次。
func _score_zone(
	world: WorldView, self_state: WorldView.UnitSnapshot, fortress: TofuFortressSkill,
	context: Dictionary, centers: PackedVector2Array, clearance_squared: float,
	direction: Vector2
) -> Dictionary:
	if not bool(context.get("enabled", false)):
		return {}
	var launch: Vector2 = context["launch"]
	var enemy_control := float(context["enemy_control"])
	var urgency := clampf(1.0 - enemy_control / ZONE_LOOKAHEAD, 0.0, 1.0)
	var best := {}
	if bool(context.get("can_defend", false)):
		var shot_targets: Array = context.get("shot_targets", [])
		var coverage := _coverage_of(launch, shot_targets, centers, clearance_squared)
		if not shot_targets.is_empty() and coverage >= ZONE_DEFENSE_MIN_COVERAGE:
			var goal_distance := float(context.get("goal_distance", 0.0))
			var danger := clampf(1.0 - goal_distance / maxf(maxf(ai.shot_range, 1.0), 1.0), 0.0, 1.0)
			var defend_value := 1.0 + coverage * 0.3 + danger * 0.3 + urgency * 0.15
			best = _make_option(direction, defend_value, "封锁球路", "射门线路", false)
	if bool(context.get("can_press", false)):
		var clearance_targets: Array = context.get("clearance_targets", [])
		var coverage := _coverage_of(launch, clearance_targets, centers, clearance_squared)
		if not clearance_targets.is_empty() and coverage >= ZONE_OFFENSE_MIN_COVERAGE:
			var progress := clampf(float(context["progress"]), 0.0, 1.0)
			var press_value := 0.95 + coverage * 0.32 + progress * 0.3 + urgency * 0.12
			if press_value > float(best.get("score", -INF)):
				best = _make_option(direction, press_value, "封锁球路", "解围线路", false)
	return best


## 从 launch 出发的目标线路中，被任一屏障圆挡下的比例；空目标返回 0。
func _coverage_of(
	launch: Vector2, targets: Array, centers: PackedVector2Array, clearance_squared: float
) -> float:
	if targets.is_empty():
		return 0.0
	var blocked := 0
	for target in targets:
		if _segment_hits_centers(launch, target, centers, clearance_squared):
			blocked += 1
	return float(blocked) / float(targets.size())


## 每个候选方向的可命中屏障圆心（最终位置），供该方向所有覆盖线路复用。
func _placement_centers(placements: Array, caster_pos: Vector2) -> PackedVector2Array:
	var centers := PackedVector2Array()
	for placement in placements:
		var stop_radius := float(placement["stop_radius"])
		if stop_radius <= 0.001:
			continue
		var radial_direction: Vector2 = placement["direction"]
		centers.append(caster_pos + radial_direction * stop_radius)
	return centers


## 线段是否穿过任一屏障圆心对应的圆形范围。
func _segment_hits_centers(
	from_position: Vector2, to_position: Vector2, centers: PackedVector2Array,
	clearance_squared: float
) -> bool:
	for center in centers:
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


func _segment_distance_squared(
	point: Vector2, from_position: Vector2, to_position: Vector2
) -> float:
	var segment := to_position - from_position
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return point.distance_squared_to(to_position)
	var weight := clampf((point - from_position).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_squared_to(from_position + segment * weight)


## 扇形径向扫掠是否有机会碰到基准球路。球路点以相对施放者的偏移传入，
## 先用整扇面的径向范围排除太近或太远的点，再按径向投影检查到各条径向线段的距离；
## 只做保守剔除，不改变“是否可能接触”的判定。
func _barriers_reach_path(
	radial_directions: Array[Vector2],
	reach_offsets: PackedVector2Array, clearance: float, start_radius: float, stop_radius: float
) -> bool:
	var radial_count := radial_directions.size()
	if radial_count == 0:
		return false
	var clearance_squared := clearance * clearance
	var min_reach := start_radius - clearance
	var min_reach_squared := 0.0 if min_reach <= 0.0 else min_reach * min_reach
	var max_reach := stop_radius + clearance
	var max_reach_squared := max_reach * max_reach
	for offset in reach_offsets:
		var offset_length_squared := offset.length_squared()
		if offset_length_squared < min_reach_squared or offset_length_squared > max_reach_squared:
			continue
		for radial_index in range(radial_count):
			var radial := radial_directions[radial_index]
			var projection := offset.dot(radial)
			var clamped := clampf(projection, start_radius, stop_radius)
			var diff := offset - radial * clamped
			if diff.length_squared() <= clearance_squared:
				return true
	return false
