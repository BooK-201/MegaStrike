class_name AiMovePolicy
extends RefCounted

## AI 的职责走位策略：门将站位/出击、主追球者追球、副前锋前插/抢二点/回收。
## 只决定移动目标并写入控制器的移动意图；共享参数与观测文本由控制器持有。

enum SupportMode { RUN, REBOUND, COVER }
enum Role { GOALKEEPER, FORWARD }

var _ai_ref: WeakRef
var ai: AiController:
	get:
		return _ai_ref.get_ref() if _ai_ref != null else null

var _support_mode := SupportMode.RUN
var _support_target := Vector2.ZERO
var _support_hold_left := 0.0
var _keeper_target := Vector2.ZERO
var _keeper_debug := "守位"


func bind(controller) -> void:
	_ai_ref = weakref(controller)


func reset() -> void:
	_support_mode = SupportMode.RUN
	_support_hold_left = 0.0
	_keeper_debug = "守位"
	if ai != null and ai.unit != null:
		_support_target = ai.unit.global_position
		_keeper_target = ai.unit.global_position


## 按当前职责更新走位；每帧只产生移动意图，不直接移动单位。
func update(world: WorldView, self_state: WorldView.UnitSnapshot, delta: float) -> void:
	if ai.role == Role.GOALKEEPER:
		_update_goalkeeper(world, self_state)
	elif ai.is_primary_chaser:
		_update_chaser(world, self_state)
	else:
		_update_support(world, self_state, delta)

## 门将：按球距本方球门的距离选择纵深，站在球门到球的连线上；球到身后或朝球门飞来时回收封门。
## 目标每帧重算并平滑接近，避免球离得远时在最大前压边界附近反复起步、停步。
func _update_goalkeeper(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var attack_sign := ai._attack_sign()
	var goal_x := _own_goal_line_x(world, attack_sign)
	_keeper_target = _choose_keeper_target(world, self_state, goal_x)

	ai.debug_state = _keeper_debug
	# 只在常规站位时平滑接近；接球与退到门线拦截点时要保持全速。
	var arrival_radius := ai.KEEPER_ARRIVE_RADIUS if _keeper_debug == "出击" or _keeper_debug == "守位" else 0.0
	_set_move_target(world, self_state, _keeper_target, 0.7, arrival_radius)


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

	var challenge_target := Vector2.INF
	if ai.is_primary_chaser:
		challenge_target = _keeper_challenge_target(world, self_state, goal_x)
	if challenge_target != Vector2.INF:
		_keeper_debug = "接球"
		return world.clamp_to_field(challenge_target, ai.EDGE_MARGIN)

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


## 门将短距离可接的球：预测能赶到、且不会离开球门太远时，直接去接球位置。
## 球在门将身后朝本方球门运动时，只有赶在球越过门线前能触到才去接；
## 来不及就直接交给门线退防，不沿球路倒追射门。
func _keeper_challenge_target(world: WorldView, self_state: WorldView.UnitSnapshot, goal_x: float) -> Vector2:
	var reach := self_state.attack_radius + world.ball_radius
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var intercept := world.find_intercept_position(self_state.position, self_state.move_speed, reach, velocity_scale)
	if intercept.distance_to(self_state.position) > maxf(ai.keeper_challenge_range, 0.0):
		return Vector2.INF
	var attack_sign := ai._attack_sign()
	var depth := (intercept.x - goal_x) * attack_sign
	if depth < 0.0 or depth > maxf(ai.keeper_challenge_depth, 0.0):
		return Vector2.INF
	var toward_goal_speed := -world.ball_velocity.x * attack_sign
	var keeper_depth := (self_state.position.x - goal_x) * attack_sign
	if toward_goal_speed > 0.0 and depth < keeper_depth:
		var time_to_goal := _ball_time_to_goal_line(world, goal_x, velocity_scale)
		var reach_time := maxf(intercept.distance_to(self_state.position) - reach, 0.0) / maxf(self_state.move_speed, 0.001)
		if time_to_goal >= 0.0 and reach_time > time_to_goal:
			return Vector2.INF
	return intercept


## 门将当前符合主动接球条件时返回接球点，否则返回 Vector2.INF；不要求已经是认领者，供 TeamAI 比较。
func keeper_claim_target(world: WorldView, self_state: WorldView.UnitSnapshot) -> Vector2:
	if ai.role != Role.GOALKEEPER:
		return Vector2.INF
	var attack_sign := ai._attack_sign()
	var goal_x := _own_goal_line_x(world, attack_sign)
	return _keeper_challenge_target(world, self_state, goal_x)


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
	var deceleration := maxf(world.ball_deceleration, 0.0)
	var accel := deceleration * toward_goal_speed / speed
	var time := 0.0
	if accel <= 0.0001:
		time = distance / toward_goal_speed
	else:
		var discriminant := toward_goal_speed * toward_goal_speed - 2.0 * accel * distance
		if discriminant < 0.0:
			return -1.0
		time = (toward_goal_speed - sqrt(discriminant)) / accel
	if time < 0.0 or time > world.prediction_horizon:
		return -1.0
	return time


## 预测球按当前速度与减速到达门线时的 y；不构成射向球门开口的轨迹时返回 NAN。
func _predict_goal_line_shot_y(world: WorldView, goal_x: float) -> float:
	var attack_sign := ai._attack_sign()
	var velocity := world.ball_velocity
	var speed := velocity.length()
	var time := _ball_time_to_goal_line(world, goal_x)
	if time < 0.0 or speed <= 0.001:
		return NAN

	var deceleration := maxf(world.ball_deceleration, 0.0)
	var accel_y := -deceleration * velocity.y / speed
	var y_at_goal := world.ball_position.y + velocity.y * time + 0.5 * accel_y * time * time
	if absf(y_at_goal - world.goal_center_y) > world.goal_half_height:
		return NAN

	var goal := ai._own_goal_position(world)
	var goal_outset := absf(goal.x - goal_x)
	var outside_point := Vector2(goal_x - attack_sign * maxf(goal_outset, 1.0), y_at_goal)
	if not world.has_ball_line(world.ball_position, outside_point):
		return NAN
	return y_at_goal


## 主追球者：按球路预测选拦截点并移动，进入攻击范围后按局面选择踢球方向。
func _update_chaser(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var reach := self_state.attack_radius + world.ball_radius
	var velocity_scale := clampf(1.0 - ai.prediction_error, 0.0, 1.0)
	var target := world.find_intercept_position(self_state.position, self_state.move_speed, reach, velocity_scale)
	ai.debug_state = "追球"
	_set_move_target(world, self_state, target, 0.35)


## 非主追球者前锋：按局面在前插接应、抢二点/抢点、回收保护之间切换选位。
func _update_support(world: WorldView, self_state: WorldView.UnitSnapshot, delta: float) -> void:
	_support_hold_left = maxf(_support_hold_left - maxf(delta, 0.0), 0.0)
	if _support_hold_left <= 0.0:
		_choose_support_target(world, self_state)
		_support_hold_left = maxf(ai.support_hold_time, 0.0)

	ai.debug_state = _support_mode_label(_support_mode)
	# 球到脚边时按击球者门槛正常接球；站位目标不再被球或主追球者推开，避免“球过来人躲开”。
	_set_move_target(world, self_state, _support_target, 0.8)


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
func _support_mode_for(world: WorldView) -> int:
	var half_width := maxf(world.field_bounds.size.x * 0.5, 1.0)
	var progress := world.ball_position.x * ai._attack_sign() / half_width
	var own_distance := _nearest_team_ball_distance(world, ai.team)
	var enemy_distance := _nearest_team_ball_distance(world, 1 - ai.team)
	if enemy_distance < own_distance and progress < ai.SUPPORT_COVER_PROGRESS:
		return SupportMode.COVER

	var ball_speed := world.ball_velocity.length()
	if progress > ai.SUPPORT_REBOUND_PROGRESS and (ball_speed >= ai.ball_speed_reference * ai.SUPPORT_REBOUND_SPEED_RATIO or progress > ai.SUPPORT_REBOUND_DEEP_PROGRESS):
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

	return progress * 0.7 + depth * 0.5 + spacing * 0.4 + openness * 0.5 + lane * 0.4 + safety * 0.2 + home_side_bonus


## 抢二点/抢点：站到对方球门前，横向与纵向以出生点边路为基准，并受球位死区平移。
func _support_rebound_target(world: WorldView) -> Vector2:
	var field := world.field_bounds
	var field_width := maxf(field.size.x, 1.0)
	var attack_goal := ai._attack_goal_position(world)
	var anchor := Vector2(
		attack_goal.x - ai._attack_sign() * field_width * clampf(ai.support_rebound_depth_fraction, 0.0, 1.0),
		_support_lane_y(world))
	return world.clamp_to_field(anchor + _support_ball_shift(world, anchor), ai.EDGE_MARGIN)


## 回收：退到本方半场与球门之间，横向留在出生点边路，并受球位死区平移。
func _support_cover_target(world: WorldView) -> Vector2:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var own_goal := ai._own_goal_position(world)
	var anchor := Vector2(
		lerpf(center.x, own_goal.x, clampf(ai.support_cover_fraction, 0.0, 1.0)),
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


## 设置移动目标：把目标约束到场地内，叠加队友/对手避让后输出意图。
## arrival_radius 大于 0 时按距离比例降低移动速度，用于门将平滑接近会缓慢移动的目标。
func _set_move_target(
	world: WorldView,
	self_state: WorldView.UnitSnapshot,
	target: Vector2,
	separation_weight: float,
	arrival_radius: float = 0.0
) -> void:
	var clamped := world.clamp_to_field(target, ai.EDGE_MARGIN)
	ai.target_position = clamped

	var move_target := world.find_next_move_target(self_state.position, clamped)
	var to_target := move_target - self_state.position
	var distance := to_target.length()
	var desired := Vector2.ZERO
	if arrival_radius > 0.0:
		if distance > 0.01:
			desired = to_target / distance * clampf(distance / arrival_radius, 0.0, 1.0)
	elif distance > ai.STOP_DISTANCE:
		desired = to_target / distance

	var steering := desired + _separation(world, self_state) * separation_weight
	if steering.length() > 0.01:
		if arrival_radius > 0.0:
			ai.intent.move_direction = steering.limit_length(1.0)
		else:
			ai.intent.move_direction = steering.normalized()
	else:
		ai.intent.move_direction = Vector2.ZERO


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
