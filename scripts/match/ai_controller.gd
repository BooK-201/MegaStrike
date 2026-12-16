class_name AiController
extends RefCounted

## 单个 AI 球员的控制器：读取 WorldView，输出 AiIntent。
## 只做决策，不直接移动单位或踢球；由 Pitch 每物理帧读取意图并施加到 Unit 上。

enum Team { OWN, ENEMY }
enum Role { GOALKEEPER, FORWARD }
enum KickKind { SHOT, PASS, SPACE }

## 追球/接应时距目标点小于该值就不再主动移动。
const STOP_DISTANCE := 2.0
## 目标点离场地内框的最小边距，避免把单位指挥进墙体。
const EDGE_MARGIN := 12.0
## 球门开口高度占场地内部高度的比例（5 格 / 9 格），用于判断踢球射线是否会进入球门。
const GOAL_MOUTH_HALF_HEIGHT_RATIO := 5.0 / 18.0

## 所属单位；由 Pitch 在生成单位时注入。
var unit: Unit

## 所属队伍与职责；由 Pitch 按重生点槽位注入。
var team: int = Team.OWN
var role: int = Role.FORWARD

## 该单位的初始重生点，用作回位/接应的基准位置。
var home_position := Vector2.ZERO

## 本帧是否被 TeamAI 选为主追球者。
var is_primary_chaser := false

## 本帧输出的行动意图。
var intent := AiIntent.new()

## 最近一次决策选择的目标点；供调试显示使用。
var target_position := Vector2.ZERO

## 当前决策状态的中文描述；供调试显示使用。
var debug_state := "待机"

## AI 调参；由 Pitch 的 AI 分组参数注入。
var separation_distance := 36.0
var keeper_lane_limit := 72.0
var keeper_advance_limit := 48.0
var support_advance := 80.0
## 预测球速时按比例低估的幅度；0 表示完全准确。
var prediction_error := 0.0
## 瞄准方向上的摆动误差，单位：弧度；0 表示无误差。
var aim_error_radians := 0.0
## 射门判定的最大球到对方球门距离，单位：像素。
var shot_range := 220.0
## 传球判定的最大球到队友距离，单位：像素。
var pass_range := 260.0
## 判定踢球线路通畅所需的最小对手间距，单位：像素。
var kick_lane_clearance := 48.0

## 瞄准误差的确定性摆动频率；不引入随机数，保证同一参数下可复现。
const AIM_ERROR_FREQUENCY := 2.3


## 重新开球/冻结时清空控制状态，单位由 Pitch 复位。
func reset() -> void:
	intent.reset()
	is_primary_chaser = false
	debug_state = "待机"
	if unit != null:
		target_position = unit.global_position


## 每物理帧决策一次：门将、主追球者和接应前锋分别处理移动，再在攻击范围内选择踢球方向。
func update(world: WorldView, _delta: float) -> void:
	intent.reset()
	var self_state := world.find_unit(unit)
	if self_state == null:
		debug_state = "无快照"
		return
	target_position = self_state.position

	if role == Role.GOALKEEPER:
		_update_goalkeeper(world, self_state)
	elif is_primary_chaser:
		_update_chaser(world, self_state)
	else:
		_update_support(world, self_state)

	_strike_if_possible(world, self_state)


## 门将：在球门附近横向跟球，并按可调上限适度向场内出击。
func _update_goalkeeper(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var attack_sign := _attack_sign()
	var lane_y := clampf(world.ball_position.y, -keeper_lane_limit, keeper_lane_limit)
	var toward_field := (world.ball_position.x - home_position.x) * attack_sign
	var advance := clampf(toward_field, 0.0, keeper_advance_limit)
	var target := Vector2(home_position.x + attack_sign * advance, lane_y)
	debug_state = "出击" if advance > 0.0 else "守位"
	_set_move_target(world, self_state, target, 0.7)


## 主追球者：按球路预测选拦截点并移动，进入攻击范围后按局面选择踢球方向。
func _update_chaser(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var reach := self_state.attack_radius + world.ball_radius
	var velocity_scale := clampf(1.0 - prediction_error, 0.0, 1.0)
	var target := world.find_intercept_position(self_state.position, self_state.move_speed, reach, velocity_scale)
	debug_state = "追球"
	_set_move_target(world, self_state, target, 0.35)


## 非主追球者前锋：保持自己的边路，随球的前压/回收适度移动接应。
func _update_support(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	var attack_sign := _attack_sign()
	var half_width := maxf(world.field_bounds.size.x * 0.5, 1.0)
	var push := clampf(world.ball_position.x * attack_sign / half_width, -1.0, 1.0)
	var target := home_position + Vector2(attack_sign * support_advance * push, 0.0)
	debug_state = "接应"
	_set_move_target(world, self_state, target, 0.8)


## 我方进攻方向为右（+1），敌方为左（-1）。
func _attack_sign() -> float:
	return 1.0 if team == Team.OWN else -1.0


## 设置移动目标：把目标约束到场地内，叠加队友/对手避让后输出意图。
func _set_move_target(world: WorldView, self_state: WorldView.UnitSnapshot, target: Vector2, separation_weight: float) -> void:
	var clamped := world.clamp_to_field(target, EDGE_MARGIN)
	target_position = clamped

	var move_target := world.find_next_move_target(self_state.position, clamped)
	var to_target := move_target - self_state.position
	var desired := Vector2.ZERO
	if to_target.length() > STOP_DISTANCE:
		desired = to_target.normalized()

	var steering := desired + _separation(world, self_state) * separation_weight
	if steering.length() > 0.01:
		intent.move_direction = steering.normalized()
	else:
		intent.move_direction = Vector2.ZERO


## 与附近单位保持间距；单位之间没有实体碰撞，由 AI 自己避让。
func _separation(world: WorldView, self_state: WorldView.UnitSnapshot) -> Vector2:
	var result := Vector2.ZERO
	for other in world.units:
		if other.unit == self_state.unit:
			continue
		var offset := self_state.position - other.position
		var distance := offset.length()
		if distance > 0.001 and distance < separation_distance:
			result += offset / distance * (1.0 - distance / separation_distance)
	return result


## 攻击范围内有球且冷却就绪时，按当前局面选择射门、传球或解围/推进方向并击打。
func _strike_if_possible(world: WorldView, self_state: WorldView.UnitSnapshot) -> void:
	if not self_state.ball_in_range:
		return
	if not self_state.strike_ready:
		debug_state = "冷却"
		return

	var option := _choose_kick_option(world)
	var target: Vector2 = option["target"]
	var kind: int = option["kind"]
	var aim := target - world.ball_position
	if aim.is_zero_approx():
		return

	intent.strike = true
	intent.strike_direction = _apply_aim_error(world, aim.normalized())
	debug_state = _kick_state_label(kind, world)


## 生成候选踢球目标并评分：射门、传球、边路空当；守门员不选择射门候选。
func _choose_kick_option(world: WorldView) -> Dictionary:
	var options: Array[Dictionary] = []
	var ball := world.ball_position

	for target in _space_targets(world):
		if _can_kick_toward(world, target):
			options.append({"target": target, "kind": KickKind.SPACE})

	if role != Role.GOALKEEPER:
		var attack_goal := _attack_goal_position(world)
		if ball.distance_to(attack_goal) <= maxf(shot_range, 0.0) and _can_kick_toward(world, attack_goal):
			options.append({"target": attack_goal, "kind": KickKind.SHOT})

	for other in world.units:
		if other.team != team or other.unit == unit:
			continue
		var pass_target := other.position
		if ball.distance_to(pass_target) <= 1.0 or ball.distance_to(pass_target) > maxf(pass_range, 0.0):
			continue
		if _can_kick_toward(world, pass_target):
			options.append({"target": pass_target, "kind": KickKind.PASS})

	if options.is_empty():
		return {"target": _fallback_space_target(world), "kind": KickKind.SPACE}

	var best: Dictionary = options[0]
	var best_score := -INF
	for option in options:
		var option_target: Vector2 = option["target"]
		var option_kind: int = option["kind"]
		var score := _score_kick_option(world, option_target, option_kind)
		if score > best_score:
			best_score = score
			best = option
	return best


## 候选方向的合法性：球路线不被墙/屏障阻挡，且不能直指本方球门；守门员与其他 AI 使用同一方向规则。
func _can_kick_toward(world: WorldView, target: Vector2) -> bool:
	if target.distance_to(world.ball_position) <= 0.001:
		return false
	if not world.has_ball_line(world.ball_position, target):
		return false
	if _aims_at_goal(world, target, _own_goal_position(world)):
		return false
	return true


## 候选方向评分：前进收益、远离本方球门、线路与落点周围对手密度，再按踢球类型加分。
func _score_kick_option(world: WorldView, target: Vector2, kind: int) -> float:
	var ball := world.ball_position
	var field_width := maxf(world.field_bounds.size.x, 1.0)
	var progress := clampf((target.x - ball.x) * _attack_sign() / field_width, -1.0, 1.0)
	var own_goal_safety := clampf(target.distance_to(_own_goal_position(world)) / field_width, 0.0, 1.0)
	var lane := _lane_clearance_ratio(world, ball, target)
	var target_open := _point_clearance_ratio(world, target)
	var score := progress * 0.75 + own_goal_safety * 0.45 + lane * 0.65 + target_open * 0.45

	match kind:
		KickKind.SHOT:
			var goal_distance := ball.distance_to(_attack_goal_position(world))
			var proximity := 1.0 - clampf(goal_distance / maxf(shot_range, 0.001), 0.0, 1.0)
			score += 0.9 + proximity * 0.5
		KickKind.PASS:
			score += 0.6
		KickKind.SPACE:
			score -= 0.1
	return score


## 边路空当目标：前后两档、上下两侧；供没有合适传球时推进或解围。
func _space_targets(world: WorldView) -> Array[Vector2]:
	var field := world.field_bounds
	var center := field.position + field.size * 0.5
	var half_width := field.size.x * 0.5
	var half_height := field.size.y * 0.5
	var attack_sign := _attack_sign()
	var side_offset := half_height * 0.65
	var targets: Array[Vector2] = []
	var x_fractions: Array[float] = [0.4, 0.8]
	for x_fraction in x_fractions:
		var x := center.x + attack_sign * half_width * x_fraction
		targets.append(world.clamp_to_field(Vector2(x, center.y - side_offset), EDGE_MARGIN))
		targets.append(world.clamp_to_field(Vector2(x, center.y + side_offset), EDGE_MARGIN))
	return targets


## 所有空当目标都不可用时的兜底：优先合法边路目标，再绕球一圈找可通方向。
func _fallback_space_target(world: WorldView) -> Vector2:
	var targets := _space_targets(world)
	for target in targets:
		if _can_kick_toward(world, target):
			return target

	var ball := world.ball_position
	var attack_axis := Vector2(_attack_sign(), 0.0)
	var probe_length := world.field_bounds.size.x * 0.5
	var angles: Array[float] = [
		0.0, 0.35, -0.35, 0.7, -0.7, 1.05, -1.05, 1.4, -1.4,
		1.75, -1.75, 2.1, -2.1, PI * 0.5, -PI * 0.5, 2.6, -2.6, PI]
	for angle in angles:
		var target := world.clamp_to_field(ball + attack_axis.rotated(angle) * probe_length, EDGE_MARGIN)
		if target.distance_to(ball) > 1.0 and _can_kick_toward(world, target):
			return target

	if not targets.is_empty():
		return targets[0]
	return ball + attack_axis


## 判断从球出发、朝目标延伸的射线是否会穿过指定球门开口。
func _aims_at_goal(world: WorldView, target: Vector2, goal_position: Vector2) -> bool:
	var direction := target - world.ball_position
	if absf(direction.x) <= 0.001:
		return false
	var scale := (goal_position.x - world.ball_position.x) / direction.x
	if scale <= 0.0:
		return false
	var mouth_half_height := world.field_bounds.size.y * GOAL_MOUTH_HALF_HEIGHT_RATIO
	var y_at_goal := world.ball_position.y + direction.y * scale
	return absf(y_at_goal) <= mouth_half_height


## 踢球线路周围最近对手与安全间距的比值，范围 0..1。
func _lane_clearance_ratio(world: WorldView, from: Vector2, to: Vector2) -> float:
	var nearest := INF
	for other in world.units:
		if other.team == team:
			continue
		nearest = minf(nearest, _distance_point_to_segment(other.position, from, to))
	if nearest == INF:
		return 1.0
	return clampf(nearest / maxf(kick_lane_clearance, 0.001), 0.0, 1.0)


## 落点周围最近对手与安全间距的比值，范围 0..1。
func _point_clearance_ratio(world: WorldView, point: Vector2) -> float:
	var nearest := INF
	for other in world.units:
		if other.team == team:
			continue
		nearest = minf(nearest, other.position.distance_to(point))
	if nearest == INF:
		return 1.0
	return clampf(nearest / maxf(kick_lane_clearance, 0.001), 0.0, 1.0)


func _distance_point_to_segment(point: Vector2, from: Vector2, to: Vector2) -> float:
	var segment := to - from
	var length_sq := segment.length_squared()
	if length_sq <= 0.000001:
		return point.distance_to(from)
	var t := clampf((point - from).dot(segment) / length_sq, 0.0, 1.0)
	return point.distance_to(from + segment * t)


func _attack_goal_position(world: WorldView) -> Vector2:
	return world.right_goal_position if team == Team.OWN else world.left_goal_position


func _own_goal_position(world: WorldView) -> Vector2:
	return world.left_goal_position if team == Team.OWN else world.right_goal_position


## 踢球决策的调试文字：射门 / 传球 / 解围 / 推进。
func _kick_state_label(kind: int, world: WorldView) -> String:
	match kind:
		KickKind.SHOT:
			return "射门"
		KickKind.PASS:
			return "传球"
		_:
			if role == Role.GOALKEEPER or world.ball_position.x * _attack_sign() < 0.0:
				return "解围"
			return "推进"


## 按确定性摆动给踢球方向叠加瞄准误差；aim_error_radians 为 0 时原样返回。
func _apply_aim_error(world: WorldView, direction: Vector2) -> Vector2:
	if aim_error_radians <= 0.0:
		return direction

	var phase := home_position.x * 0.031 + home_position.y * 0.017 + float(team) * 1.3 + float(role) * 0.9
	var error_angle := sin(world.elapsed_time * AIM_ERROR_FREQUENCY + phase) * aim_error_radians
	return direction.rotated(error_angle)
