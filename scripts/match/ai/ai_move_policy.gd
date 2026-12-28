class_name AiMovePolicy
extends RefCounted

## AI 的职责走位策略：门将站位/出击、主追球者追球、副前锋前插/抢二点/回收。
## 只决定移动目标并写入控制器的移动意图；共享参数与观测文本由控制器持有。

enum SupportMode { RUN, REBOUND, COVER }
enum Role { GOALKEEPER, FORWARD }

## 目标明显变化的判定：按当前体型半径放大，并保留最小像素阈值。
const PATH_RETARGET_RADIUS_SCALE := 1.5
const PATH_RETARGET_MIN_DISTANCE := 16.0
## 无实际位移判定与中间路点到达条件（结构性常量，不是玩法参数）。
const PATH_STUCK_TIME := 0.35
const PATH_PROGRESS_DISTANCE := 1.0
const PATH_WAYPOINT_REACH_SCALE := 0.5
const PATH_WAYPOINT_REACH_MIN := 4.0
const PATH_PROBE_RADIUS_SCALE := 0.75
const PATH_PROBE_MOVE_TIME_SCALE := 2.0

var _ai_ref: WeakRef
var ai: AiController:
	get:
		return _ai_ref.get_ref() if _ai_ref != null else null

var _support_mode := SupportMode.RUN
var _support_target := Vector2.ZERO
var _support_hold_left := 0.0
var _keeper_target := Vector2.ZERO
var _keeper_debug := "守位"

## 路径跟随状态：最终目标、平滑/原始路径、当前路点、路径对应半径、失败原因与无进展记录。
var _path_target := Vector2.ZERO
var _path_goal := Vector2.ZERO
var _path_raw := PackedVector2Array()
var _path_points := PackedVector2Array()
var _path_index := 0
var _path_radius := -1.0
var _path_status := "idle"
var _path_reason := ""
var _path_reason_text := ""
var _path_projected := false
var _path_planned_target := Vector2.ZERO
var _path_planned_origin := Vector2.ZERO
var _path_has_target := false
var _steer_separation_weight := 0.0
var _steer_arrival_radius := 0.0
var _no_progress_time := 0.0
var _no_progress_anchor := Vector2.ZERO
var _no_progress_active := false
var _no_progress_recoveries := 0
var _progress_initialized := false
var _holding_move := false


func bind(controller) -> void:
	_ai_ref = weakref(controller)


func reset() -> void:
	_support_mode = SupportMode.RUN
	_support_hold_left = 0.0
	_keeper_debug = "守位"
	_path_target = Vector2.ZERO
	_path_goal = Vector2.ZERO
	_path_raw = PackedVector2Array()
	_path_points = PackedVector2Array()
	_path_index = 0
	_path_radius = -1.0
	_path_status = "idle"
	_path_reason = ""
	_path_reason_text = ""
	_path_projected = false
	_path_planned_target = Vector2.ZERO
	_path_planned_origin = Vector2.ZERO
	_path_has_target = false
	_steer_separation_weight = 0.0
	_steer_arrival_radius = 0.0
	_no_progress_time = 0.0
	_no_progress_anchor = Vector2.ZERO
	_no_progress_active = false
	_no_progress_recoveries = 0
	_progress_initialized = false
	_holding_move = false
	if ai != null and ai.unit != null:
		_support_target = ai.unit.global_position
		_keeper_target = ai.unit.global_position
		_no_progress_anchor = ai.unit.global_position
		_progress_initialized = true


## 按当前职责更新走位；每帧只产生移动意图，不直接移动单位。
func update(world: WorldView, self_state: WorldView.UnitSnapshot, delta: float) -> void:
	_holding_move = false
	if ai.role == Role.GOALKEEPER:
		_update_goalkeeper(world, self_state, delta)
	elif ai.is_primary_chaser:
		_update_chaser(world, self_state, delta)
	else:
		_update_support(world, self_state, delta)


## 反应延迟或队伍刷新间隔内沿既有路径继续移动：不重新读取新局面做目标决策，也不重算目标，
## 但每帧检查路径与方向安全；路径失效或持续无位移时按同一目标恢复，无法安全前进时停下。
func update_held(
	world: WorldView, self_state: WorldView.UnitSnapshot, delta: float,
	track_progress: bool = true
) -> void:
	_holding_move = true
	ai.intent.move_direction = Vector2.ZERO
	if (
		not _path_has_target
		or _path_status == "idle"
		or _path_status == "unreachable"
		or _path_points.is_empty()
	):
		if track_progress:
			_reset_progress(self_state)
		return
	if track_progress and _track_no_progress(self_state, delta):
		_no_progress_recoveries += 1
		_update_path_plan(world, self_state, _path_target, self_state.body_radius, true)
		if _path_status == "unreachable" or _path_points.is_empty():
			ai.intent.move_direction = Vector2.ZERO
			return
	_steer_path(
		world, self_state, delta, _steer_separation_weight, _steer_arrival_radius, true)

## 门将：按球距本方球门的距离选择纵深，站在球门到球的连线上；球到身后或朝球门飞来时回收封门。
## 目标每帧重算并平滑接近，避免球离得远时在最大前压边界附近反复起步、停步。
func _update_goalkeeper(
	world: WorldView, self_state: WorldView.UnitSnapshot, delta: float
) -> void:
	var attack_sign := ai._attack_sign()
	var goal_x := _own_goal_line_x(world, attack_sign)
	_keeper_target = _choose_keeper_target(world, self_state, goal_x)

	ai.debug_state = _keeper_debug
	# 只在常规站位时平滑接近；接球与退到门线拦截点时要保持全速。
	var arrival_radius := ai.KEEPER_ARRIVE_RADIUS if _keeper_debug == "出击" or _keeper_debug == "守位" else 0.0
	_set_move_target(world, self_state, _keeper_target, 0.7, arrival_radius, delta)


## 门将选点：纵深由球到门线的距离决定；横向取球门到球连线在当前纵深的交点。
## 球已远离球门、纵深被限制在最大前压边界时，不按球速向门线回收，避免在边界来回抽动。
## 成为本队球权认领者且能提前接到球时优先去接球，否则留在门线站位与封堵。
func _choose_keeper_target(world: WorldView, self_state: WorldView.UnitSnapshot, goal_x: float) -> Vector2:
	var attack_sign := ai._attack_sign()
	var goal := ai._own_goal_position(world)
	var min_depth := ai.EDGE_MARGIN
	var home_depth := maxf((ai.home_position.x - goal_x) * attack_sign, min_depth)
	var max_depth := home_depth + maxf(ai.keeper_advance_limit, 0.0)
	var ball_from_goal := maxf((world.ball_position.x - goal_x) * attack_sign, 0.0)
	var base_depth := ball_from_goal * clampf(ai.keeper_depth_ratio, 0.0, 1.0)
	var depth := clampf(base_depth, min_depth, max_depth)

	if base_depth < max_depth:
		var toward_goal_speed := -world.ball_velocity.x * attack_sign
		var threat := clampf(toward_goal_speed / maxf(ai.ball_speed_reference, 0.001), 0.0, 1.0)
		depth = clampf(depth * lerpf(1.0, clampf(ai.keeper_threat_depth_scale, 0.0, 1.0), threat), min_depth, max_depth)

	var ball_behind := (self_state.position.x - world.ball_position.x) * attack_sign > 0.0
	_keeper_debug = "出击" if depth > home_depth + 1.0 else "守位"

	if ai.is_primary_chaser:
		var challenge := _keeper_challenge_estimate(world, self_state, goal_x)
		if bool(challenge.get("ok", false)):
			_keeper_debug = "接球"
			return world.clamp_to_field(challenge["target"], ai.EDGE_MARGIN)

	if ball_behind:
		depth = min_depth
		_keeper_debug = "退防"

	var shot_y := _predict_goal_line_shot_y(world, goal_x)
	var target_y: float
	if not is_nan(shot_y):
		depth = min_depth
		target_y = shot_y
		_keeper_debug = "退防"
	else:
		target_y = _keeper_line_y(world, goal_x + attack_sign * depth, goal)

	target_y = clampf(target_y, goal.y - ai.keeper_lane_limit, goal.y + ai.keeper_lane_limit)
	return world.clamp_to_field(Vector2(goal_x + attack_sign * depth, target_y), ai.EDGE_MARGIN)


## 门将短距离可接的球：拦截点与到达成本都走路径模型；预测能赶到、且不会离开球门太远时去接球。
## 球在门将身后朝本方球门运动时，只有按路径到达成本赶在球越过门线前能触到才去接；
## 路径不可达、预算未能验证或来不及就直接交给门线退防，不沿球路倒追射门。
## 返回 {ok, target, effective_distance, reason, intercept}；不要求已经是认领者，供 TeamAI 比较。
func _keeper_challenge_estimate(
	world: WorldView, self_state: WorldView.UnitSnapshot, goal_x: float
) -> Dictionary:
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var intercept := world.find_intercept_estimate(self_state, velocity_scale)
	if not bool(intercept.get("ok", false)):
		return {"ok": false, "reason": String(intercept.get("reason", "unreachable"))}
	var effective_distance := float(intercept.get("effective_distance", INF))
	if effective_distance > maxf(ai.keeper_challenge_range, 0.0):
		return {"ok": false, "reason": "out_of_range"}
	var intercept_point: Vector2 = intercept["position"]
	var attack_sign := ai._attack_sign()
	var depth := (intercept_point.x - goal_x) * attack_sign
	if depth < 0.0 or depth > maxf(ai.keeper_challenge_depth, 0.0):
		return {"ok": false, "reason": "out_of_depth"}
	var toward_goal_speed := -world.ball_velocity.x * attack_sign
	var keeper_depth := (self_state.position.x - goal_x) * attack_sign
	if toward_goal_speed > 0.0 and depth < keeper_depth:
		var time_to_goal := _ball_time_to_goal_line(world, goal_x, velocity_scale)
		var reach_time := effective_distance / maxf(self_state.move_speed, 0.001)
		if time_to_goal >= 0.0 and reach_time > time_to_goal:
			return {"ok": false, "reason": "outpaced"}
	return {
		"ok": true,
		"target": intercept_point,
		"effective_distance": effective_distance,
		"reason": "ok",
		"intercept": intercept,
	}


func keeper_claim_estimate(world: WorldView, self_state: WorldView.UnitSnapshot) -> Dictionary:
	if ai.role != Role.GOALKEEPER:
		return {"ok": false, "reason": "not_keeper"}
	var attack_sign := ai._attack_sign()
	var goal_x := _own_goal_line_x(world, attack_sign)
	return _keeper_challenge_estimate(world, self_state, goal_x)


## 门将当前符合主动接球条件时返回接球点，否则返回 Vector2.INF；不要求已经是认领者，供 TeamAI 比较。
func keeper_claim_target(world: WorldView, self_state: WorldView.UnitSnapshot) -> Vector2:
	var estimate := keeper_claim_estimate(world, self_state)
	if bool(estimate.get("ok", false)):
		return estimate["target"]
	return Vector2.INF


## 本方球门线所在的 x：我方进攻向右时是场地左边界，敌方进攻向左时是场地右边界。
func _own_goal_line_x(world: WorldView, attack_sign: float) -> float:
	return world.field_bounds.position.x if attack_sign > 0.0 else world.field_bounds.end.x


## 球门到球的连线在指定 x 上的 y 坐标。
func _keeper_line_y(world: WorldView, target_x: float, goal: Vector2) -> float:
	var denominator := world.ball_position.x - goal.x
	if absf(denominator) <= 0.001:
		return world.ball_position.y
	var ratio := (target_x - goal.x) / denominator
	return goal.y + (world.ball_position.y - goal.y) * ratio


## 球按当前速度与减速到达本方球门线的用时；不朝球门、减速停下前到不了或超过预测时限时返回 -1。
func _ball_time_to_goal_line(world: WorldView, goal_x: float, velocity_scale: float = 1.0) -> float:
	var attack_sign := ai._attack_sign()
	var velocity := world.ball_velocity * velocity_scale
	var toward_goal_speed := -velocity.x * attack_sign
	if toward_goal_speed <= 0.001:
		return -1.0

	var distance := (world.ball_position.x - goal_x) * attack_sign
	if distance <= 0.0:
		return -1.0

	var speed := velocity.length()
	if speed <= 0.001:
		return -1.0
	var path_distance := distance * speed / toward_goal_speed
	var time := world.ball_time_to_travel(speed, path_distance)
	if time < 0.0 or time > world.prediction_horizon:
		return -1.0
	return time


## 预测球按当前速度与减速到达门线时的 y；不构成射向球门开口的轨迹时返回 NAN。
func _predict_goal_line_shot_y(world: WorldView, goal_x: float) -> float:
	var attack_sign := ai._attack_sign()
	var velocity := world.ball_velocity
	var speed := velocity.length()
	var time := _ball_time_to_goal_line(world, goal_x)
	if time < 0.0 or speed <= 0.001 or absf(velocity.x) <= 0.000001:
		return NAN

	# 球沿当前方向直线飞行，减速只改变用时，不改变到达门线时的横向比例。
	var y_at_goal := (
		world.ball_position.y + velocity.y * (goal_x - world.ball_position.x) / velocity.x)
	if absf(y_at_goal - world.goal_center_y) > world.goal_half_height:
		return NAN

	var goal := ai._own_goal_position(world)
	var goal_outset := absf(goal.x - goal_x)
	var outside_point := Vector2(goal_x - attack_sign * maxf(goal_outset, 1.0), y_at_goal)
	if not world.has_ball_line(world.ball_position, outside_point):
		return NAN
	return y_at_goal


## 主追球者：按球路预测选拦截点并移动，进入攻击范围后按局面选择踢球方向。
func _update_chaser(
	world: WorldView, self_state: WorldView.UnitSnapshot, delta: float
) -> void:
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var intercept := world.find_intercept_estimate(self_state, velocity_scale)
	var target: Vector2 = intercept.get("position", world.ball_position)
	ai.debug_state = "追球"
	_set_move_target(world, self_state, target, 0.35, 0.0, delta)


## 非主追球者前锋：按局面在前插接应、抢二点/抢点、回收保护之间切换选位。
func _update_support(world: WorldView, self_state: WorldView.UnitSnapshot, delta: float) -> void:
	_support_hold_left = maxf(_support_hold_left - maxf(delta, 0.0), 0.0)
	if _support_hold_left <= 0.0:
		_choose_support_target(world, self_state)
		_support_hold_left = maxf(ai.support_hold_time, 0.0)

	ai.debug_state = _support_mode_label(_support_mode)
	# 球到脚边时按击球者门槛正常接球；站位目标不再被球或主追球者推开，避免“球过来人躲开”。
	_set_move_target(world, self_state, _support_target, 0.8, 0.0, delta)


## 重新评估副前锋职责并选择目标点；目标保持由 _update_support 控制。
func _choose_support_target(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	_support_mode = _support_mode_for(world)
	match _support_mode:
		SupportMode.COVER:
			_support_target = _support_cover_target(world)
		SupportMode.REBOUND:
			_support_target = _support_rebound_target(world)
		_:
			_support_target = _choose_support_run_target(world, self_state)


## 副前锋职责判断：对手在本方半场控球时回收；进攻半场出现快速球或深球时抢二点；其余前插。
## 性格只调整各模式切换阈值附近的倾向，保留基本阵型与自家半场安全边界。
func _support_mode_for(world: WorldView) -> int:
	var half_width := maxf(world.field_bounds.size.x * 0.5, 1.0)
	var progress := world.ball_position.x * ai._attack_sign() / half_width
	var own_distance := _nearest_team_ball_distance(world, ai.team)
	var enemy_distance := _nearest_team_ball_distance(world, 1 - ai.team)
	var team := ai.get_personality_unit("teamwork")
	var calm := ai.get_personality_unit("composure")
	var aggr := ai.get_personality_unit("aggression")
	var show := ai.get_personality_unit("showmanship")
	var init := ai.get_personality_unit("initiative")
	var cover_threshold := clampf(
		ai.SUPPORT_COVER_PROGRESS + team * 0.06 + calm * 0.03, 0.05, 0.30)
	if enemy_distance < own_distance and progress < cover_threshold:
		return SupportMode.COVER

	var rebound_threshold := clampf(
		ai.SUPPORT_REBOUND_PROGRESS - aggr * 0.10 - show * 0.08 - init * 0.07,
		0.25, 0.70)
	var rebound_deep := clampf(
		ai.SUPPORT_REBOUND_DEEP_PROGRESS - aggr * 0.10 - show * 0.05 - init * 0.05,
		0.45, 0.85)
	var ball_speed := world.ball_velocity.length()
	if progress > rebound_threshold and (ball_speed >= ai.ball_speed_reference * ai.SUPPORT_REBOUND_SPEED_RATIO or progress > rebound_deep):
		return SupportMode.REBOUND
	return SupportMode.RUN


## 前插：以场地中线与出生点边路为基准，球只在死区内平移；两档深度、出生点附近三个横向位置按空当与线路评分。
func _choose_support_run_target(world: WorldView, self_state: WorldView.UnitSnapshot) -> Vector2:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var half_height := maxf(field.size.y * 0.5, 1.0)
	var attack_sign := ai._attack_sign()
	var depth := maxf(ai.support_advance, field.size.x * clampf(ai.support_depth_fraction, 0.0, 1.0))
	var lane := half_height * clampf(ai.support_width_fraction, 0.0, 1.0) * 0.35
	var home_y := _support_lane_y(world)
	var anchor := Vector2(center.x + attack_sign * depth, home_y)
	var shift := _support_ball_shift(world, anchor)

	var best := world.clamp_to_field(anchor + shift, ai.EDGE_MARGIN)
	var best_score := -INF
	for depth_scale: float in [0.75, 1.0]:
		var x := center.x + attack_sign * depth * depth_scale + shift.x
		for y_offset: float in [-lane, 0.0, lane]:
			var candidate := world.clamp_to_field(Vector2(x, home_y + shift.y + y_offset), ai.EDGE_MARGIN)
			var score := _score_support_run_target(world, self_state, candidate)
			if score > best_score:
				best_score = score
				best = candidate
	return best


## 前插候选点评分：前进收益、与队友间距、落点空当、传球线路、远离本方球门与保持原位边路。
func _score_support_run_target(world: WorldView, self_state: WorldView.UnitSnapshot, target: Vector2) -> float:
	var field := world.field_bounds
	var field_width := maxf(field.size.x, 1.0)
	var half_width := maxf(field.size.x * 0.5, 1.0)
	var center := field.position + field.size * 0.5
	var attack_sign := ai._attack_sign()
	var progress := clampf(target.x * attack_sign / half_width, -1.0, 1.0)
	var depth := clampf((target.x - world.ball_position.x) * attack_sign / field_width, -1.0, 1.0)
	var spacing := clampf(_nearest_teammate_distance(world, self_state, target) / maxf(field_width * 0.25, 1.0), 0.0, 1.0)
	var openness := ai._point_clearance_ratio(world, target)
	var lane := ai._lane_clearance_ratio(world, world.ball_position, target)
	var safety := clampf(target.distance_to(ai._own_goal_position(world)) / field_width, 0.0, 1.0)

	var home_side_bonus := 0.0
	var home_side := signf(ai.home_position.y - center.y)
	if absf(home_side) > 0.01 and signf(target.y - center.y) == home_side:
		home_side_bonus = 0.15

	var score := progress * 0.7 + depth * 0.5 + spacing * 0.4 + openness * 0.5 + lane * 0.4 + safety * 0.2 + home_side_bonus
	var show := ai.get_personality_unit("showmanship")
	var aggr := ai.get_personality_unit("aggression")
	var team := ai.get_personality_unit("teamwork")
	var calm := ai.get_personality_unit("composure")
	var init := ai.get_personality_unit("initiative")
	score += (show * 0.18 + init * 0.16 + aggr * 0.10) * depth
	score += (team * 0.20 + calm * 0.08) * spacing
	score += (team * 0.16 + calm * 0.08) * lane
	score += (calm * 0.15 + team * 0.10) * safety
	score += show * 0.10 * openness
	return score


## 抢二点/抢点：站到对方球门前，横向与纵向以出生点边路为基准，并受球位死区平移。
## 好斗/表现欲更愿意贴近门前中路抢第一点，其余性格保留边路接应基准。
func _support_rebound_target(world: WorldView) -> Vector2:
	var field := world.field_bounds
	var field_width := maxf(field.size.x, 1.0)
	var attack_goal := ai._attack_goal_position(world)
	var aggr := ai.get_personality_unit("aggression")
	var show := ai.get_personality_unit("showmanship")
	var depth_fraction := clampf(
		ai.support_rebound_depth_fraction - aggr * 0.03 - show * 0.03, 0.05, 1.0)
	var lane_y := _support_lane_y(world)
	var center_pull := clampf(aggr * 0.10 + show * 0.08, 0.0, 0.25)
	var anchor := Vector2(
		attack_goal.x - ai._attack_sign() * field_width * depth_fraction,
		lerpf(lane_y, attack_goal.y, center_pull))
	return world.clamp_to_field(anchor + _support_ball_shift(world, anchor), ai.EDGE_MARGIN)


## 回收：退到本方半场与球门之间，横向留在出生点边路，并受球位死区平移。
## 团队意识/冷静越高，回收锚点越靠近本方球门一侧。
func _support_cover_target(world: WorldView) -> Vector2:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var own_goal := ai._own_goal_position(world)
	var team := ai.get_personality_unit("teamwork")
	var calm := ai.get_personality_unit("composure")
	var cover_fraction := clampf(ai.support_cover_fraction + team * 0.05 + calm * 0.03, 0.1, 0.85)
	var anchor := Vector2(
		lerpf(center.x, own_goal.x, cover_fraction),
		_support_lane_y(world))
	return world.clamp_to_field(anchor + _support_ball_shift(world, anchor), ai.EDGE_MARGIN)


## 副前锋的出生点边路 y；作为横向站位基准，不再跟随球左右漂移。
func _support_lane_y(world: WorldView) -> float:
	var field := world.field_bounds
	return clampf(ai.home_position.y, field.position.y + ai.EDGE_MARGIN, field.end.y - ai.EDGE_MARGIN)


## 球相对站位锚点的平移量，限制在死区内；避免副前锋随球整体收缩。
func _support_ball_shift(world: WorldView, anchor: Vector2) -> Vector2:
	var dead_zone := maxf(ai.support_ball_dead_zone, 0.0)
	var delta := world.ball_position - anchor
	return Vector2(clampf(delta.x, -dead_zone, dead_zone), clampf(delta.y, -dead_zone, dead_zone))


## 某一队距离球最近的单位与球的距离；用于判断球权倾向。
func _nearest_team_ball_distance(world: WorldView, team_id: int) -> float:
	var nearest := INF
	for other in world.units:
		if other.team != team_id:
			continue
		nearest = minf(nearest, other.position.distance_to(world.ball_position))
	return nearest


## 目标点与其他队友的最近距离；用于让副前锋找到空当，避免和主追球者挤在一起。
func _nearest_teammate_distance(world: WorldView, self_state: WorldView.UnitSnapshot, point: Vector2) -> float:
	var nearest := INF
	for other in world.units:
		if other.team != ai.team or other.unit == self_state.unit:
			continue
		nearest = minf(nearest, other.position.distance_to(point))
	return nearest


func _support_mode_label(mode: int) -> String:
	match mode:
		SupportMode.REBOUND:
			return "抢二点"
		SupportMode.COVER:
			return "回收"
		_:
			return "前插"


## 设置移动目标：把目标约束到场地内，按当前实际体型维护路径跟随状态，
## 叠加队友/对手避让并在修改方向后校验同体型安全通行；只产生移动意图，不直接移动单位。
## arrival_radius 大于 0 时只对最终目标按距离比例降低移动速度，中间路点不触发到站减速。
func _set_move_target(
	world: WorldView,
	self_state: WorldView.UnitSnapshot,
	target: Vector2,
	separation_weight: float,
	arrival_radius: float = 0.0,
	delta: float = 0.0
) -> void:
	var clamped := world.clamp_to_field(target, ai.EDGE_MARGIN)
	ai.target_position = clamped
	_steer_separation_weight = separation_weight
	_steer_arrival_radius = arrival_radius
	var radius := self_state.body_radius
	var stuck := _track_no_progress(self_state, delta)
	if stuck:
		_no_progress_recoveries += 1
	_update_path_plan(world, self_state, clamped, radius, stuck)
	if _path_status == "unreachable" or _path_points.is_empty():
		ai.intent.move_direction = Vector2.ZERO
		return
	_steer_path(world, self_state, delta, separation_weight, arrival_radius, true)


## 维护路径状态：直线胶囊可达时用廉价直达；否则仅在目标明显变化、路径失效或强制恢复时重规划。
func _update_path_plan(
	world: WorldView,
	self_state: WorldView.UnitSnapshot,
	goal: Vector2,
	radius: float,
	force_replan: bool
) -> void:
	var position := self_state.position
	if world.has_walkable_clear_line(position, goal, radius):
		_apply_direct_path(position, goal, radius)
		return
	var tolerance := maxf(radius * PATH_RETARGET_RADIUS_SCALE, PATH_RETARGET_MIN_DISTANCE)
	if (
		not force_replan
		and _path_has_target
		and absf(_path_radius - radius) <= 0.001
	):
		if (
			_path_status == "following"
			and _path_points.size() > 0
			and goal.distance_to(_path_planned_target) <= tolerance
		):
			var waypoint_index := clampi(_path_index, 0, _path_points.size() - 1)
			var waypoint := _path_points[waypoint_index]
			var at_end := (
				waypoint_index == _path_points.size() - 1
				and position.distance_to(waypoint) <= _arrival_stop_distance()
			)
			var end_gap := goal.distance_to(_path_goal)
			var reusable := not (at_end and not _path_projected and end_gap > ai.STOP_DISTANCE)
			if reusable and world.has_walkable_clear_line(position, waypoint, radius):
				_path_target = goal
				return
		elif (
			_path_status == "unreachable"
			and goal.distance_to(_path_planned_target) <= tolerance
			and position.distance_to(_path_planned_origin) <= tolerance
		):
			_path_target = goal
			return
	var result := world.find_walk_path(position, goal, radius)
	_apply_plan_result(result, position, goal, radius)


func _apply_direct_path(position: Vector2, goal: Vector2, radius: float) -> void:
	var was_direct := _path_status == "direct"
	_path_status = "direct"
	_path_target = goal
	_path_goal = goal
	_path_planned_target = goal
	_path_planned_origin = position
	_path_radius = radius
	_path_projected = false
	_path_reason = "ok"
	_path_reason_text = ""
	_path_has_target = true
	_path_index = 0
	_path_points = PackedVector2Array([goal])
	_path_raw = PackedVector2Array([position, goal])
	if not was_direct:
		_no_progress_time = 0.0
		_no_progress_anchor = position


func _apply_plan_result(result: Dictionary, position: Vector2, goal: Vector2, radius: float) -> void:
	_path_target = goal
	_path_planned_target = goal
	_path_planned_origin = position
	_path_radius = radius
	_path_has_target = true
	if bool(result.get("ok", false)):
		_path_status = "following"
		_path_points = result.get("path", PackedVector2Array())
		_path_raw = result.get("raw_path", PackedVector2Array())
		_path_index = 0
		_path_goal = result.get("goal", goal)
		_path_projected = bool(result.get("projected", false))
		_path_reason = "ok"
		_path_reason_text = ""
		if _path_points.is_empty():
			_path_status = "unreachable"
			_path_reason = "no_path"
			_path_reason_text = "没有可跟随的路点"
			_no_progress_time = 0.0
			_no_progress_anchor = position
			_no_progress_active = false
		return
	_path_status = "unreachable"
	_path_points = PackedVector2Array()
	_path_raw = PackedVector2Array()
	_path_index = 0
	_path_goal = Vector2.ZERO
	_path_projected = false
	_path_reason = String(result.get("reason", "no_path"))
	_path_reason_text = String(result.get("reason_text", "没有可达路径"))
	_no_progress_time = 0.0
	_no_progress_anchor = position
	_no_progress_active = false


## 沿当前路径生成移动意图；中间路点按到达条件切换，最终路点才使用 STOP_DISTANCE 或到站减速。
func _steer_path(
	world: WorldView,
	self_state: WorldView.UnitSnapshot,
	delta: float,
	separation_weight: float,
	arrival_radius: float,
	allow_replan: bool
) -> void:
	if _path_status == "unreachable" or _path_points.is_empty():
		ai.intent.move_direction = Vector2.ZERO
		return
	var radius := self_state.body_radius
	var reach := maxf(radius * PATH_WAYPOINT_REACH_SCALE, PATH_WAYPOINT_REACH_MIN)
	while _path_index < _path_points.size() - 1:
		if self_state.position.distance_to(_path_points[_path_index]) > reach:
			break
		var next_waypoint := _path_points[_path_index + 1]
		# 到达半径内且下一路段从实际位置直接可通时才推进，避免提前切路点导致切角。
		if not world.has_walkable_clear_line(self_state.position, next_waypoint, radius):
			break
		_path_index += 1
	_path_index = clampi(_path_index, 0, _path_points.size() - 1)
	var waypoint := _path_points[_path_index]
	var is_final := _path_index == _path_points.size() - 1
	var offset := waypoint - self_state.position
	var distance := offset.length()
	var desired := Vector2.ZERO
	var arrived := false
	if is_final:
		if arrival_radius > 0.0:
			if distance > 0.01:
				desired = offset / distance * clampf(distance / arrival_radius, 0.0, 1.0)
			else:
				arrived = true
		elif distance > ai.STOP_DISTANCE:
			desired = offset / distance
		else:
			arrived = true
	else:
		if distance > 0.001:
			desired = offset / distance
		else:
			arrived = true
	var separation := _separation(world, self_state) * separation_weight
	var steering := desired + separation
	var use_arrival_limit := is_final and arrival_radius > 0.0
	var candidate := Vector2.ZERO
	if steering.length() > 0.01:
		candidate = steering.limit_length(1.0) if use_arrival_limit else steering.normalized()
	var max_probe := maxf(
		radius * PATH_PROBE_RADIUS_SCALE,
		maxf(self_state.move_speed, 0.0) * maxf(delta, 0.0) * PATH_PROBE_MOVE_TIME_SCALE)
	var probe_length := minf(max_probe, maxf(distance, 0.01))
	if candidate.length() > 0.01:
		var candidate_unit := candidate.normalized()
		if not _is_direction_safe(world, self_state.position, candidate_unit, probe_length, radius):
			var fallback := Vector2.ZERO
			if desired.length() > 0.01:
				fallback = desired if use_arrival_limit else desired.normalized()
			if (
				fallback.length() > 0.01
				and _is_direction_safe(
					world, self_state.position, fallback.normalized(), probe_length, radius)
			):
				# 避让修正会贴墙或穿墙时放弃避让，优先沿路径方向继续。
				candidate = fallback
			elif not arrived and allow_replan:
				# 路径方向本身不安全：从实际位置重新接入/重规划同一目标后只重试一次。
				_update_path_plan(world, self_state, _path_target, radius, true)
				if _path_status != "unreachable" and not _path_points.is_empty():
					_steer_path(
						world, self_state, delta, separation_weight, arrival_radius, false)
					return
				candidate = Vector2.ZERO
			else:
				candidate = Vector2.ZERO
	else:
		candidate = Vector2.ZERO
	ai.intent.move_direction = candidate


func _is_direction_safe(
	world: WorldView, position: Vector2, direction: Vector2, probe_length: float, radius: float
) -> bool:
	if direction.is_zero_approx():
		return true
	var endpoint := position + direction.normalized() * maxf(probe_length, 0.01)
	return world.has_walkable_clear_line(position, endpoint, radius)


## 实际位移无进展判定：眩晕、行动锁、击退、技能锁、跳跃、冲撞等正常无法移动的状态不计入。
func _track_no_progress(self_state: WorldView.UnitSnapshot, delta: float) -> bool:
	if not _progress_initialized:
		_no_progress_anchor = self_state.position
		_progress_initialized = true
	if (
		_movement_suppressed(self_state)
		or _path_status == "idle"
		or _path_status == "unreachable"
		or _path_points.is_empty()
		or _is_at_final_target(self_state)
	):
		_reset_progress(self_state)
		return false
	if self_state.position.distance_to(_no_progress_anchor) >= PATH_PROGRESS_DISTANCE:
		_no_progress_anchor = self_state.position
		_no_progress_time = 0.0
		_no_progress_active = false
		return false
	_no_progress_time += maxf(delta, 0.0)
	if _no_progress_time >= PATH_STUCK_TIME:
		_no_progress_time = 0.0
		_no_progress_anchor = self_state.position
		_no_progress_active = true
		return true
	return false


func _reset_progress(self_state: WorldView.UnitSnapshot) -> void:
	_no_progress_anchor = self_state.position
	_no_progress_time = 0.0
	_no_progress_active = false


func _movement_suppressed(self_state: WorldView.UnitSnapshot) -> bool:
	return (
		self_state.stunned
		or self_state.action_locked
		or self_state.skill_use_blocked
		or self_state.invulnerable
		or self_state.rocket_charge_active
	)


func _is_at_final_target(self_state: WorldView.UnitSnapshot) -> bool:
	if _path_points.is_empty():
		return false
	var endpoint := _path_points[_path_points.size() - 1]
	var distance := self_state.position.distance_to(endpoint)
	if _steer_arrival_radius > 0.0:
		return distance <= maxf(0.5, _steer_arrival_radius * 0.25)
	return distance <= ai.STOP_DISTANCE


func _arrival_stop_distance() -> float:
	if _steer_arrival_radius > 0.0:
		return maxf(0.5, _steer_arrival_radius * 0.25)
	return ai.STOP_DISTANCE


## 路径调试信息：供现有 AI 观察场显示原始/平滑路径、当前路点、投影、不可达原因与无进展状态。
func get_path_debug() -> Dictionary:
	var waypoint := Vector2.ZERO
	if not _path_points.is_empty():
		waypoint = _path_points[clampi(_path_index, 0, _path_points.size() - 1)]
	return {
		"status": _path_status,
		"status_text": _path_status_text(_path_status),
		"target": _path_target,
		"goal": _path_goal,
		"projected": _path_projected,
		"projected_goal": _path_goal if _path_projected else Vector2.ZERO,
		"radius": _path_radius,
		"raw_path": _path_raw.duplicate(),
		"smooth_path": _path_points.duplicate(),
		"waypoint_index": _path_index,
		"waypoint": waypoint,
		"unreachable_reason": _path_reason if _path_status == "unreachable" else "",
		"unreachable_text": _path_reason_text if _path_status == "unreachable" else "",
		"no_progress_active": _no_progress_active,
		"no_progress_time": _no_progress_time,
		"no_progress_recoveries": _no_progress_recoveries,
		"holding": _holding_move,
	}


func _path_status_text(status: String) -> String:
	match status:
		"direct":
			return "直达"
		"following":
			return "跟随"
		"unreachable":
			return "不可达"
		_:
			return "空闲"


## 与附近单位保持间距；单位之间没有实体碰撞，由 AI 自己避让。
func _separation(world: WorldView, self_state: WorldView.UnitSnapshot) -> Vector2:
	var result := Vector2.ZERO
	for other in world.units:
		if other.unit == self_state.unit:
			continue
		var offset := self_state.position - other.position
		var distance := offset.length()
		if distance > 0.001 and distance < ai.separation_distance:
			result += offset / distance * (1.0 - distance / ai.separation_distance)
	return result
