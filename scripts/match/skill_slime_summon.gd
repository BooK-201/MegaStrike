class_name SlimeSummon
extends SkillTurret

## 史莱姆召唤物：不移动，生命随时间自然衰减，也可被普通攻击与技能攻击伤害。
## 攻击范围与角色相同，按自身碰撞体型与单位的攻击范围倍率换算。
## 球进入攻击范围后先被史莱姆包裹控制；控制期间球不移动、不受攻击也不被屏障推动，
## 经过 hold_duration 后按控制开始时选好的方案踢出：优先寻找未被地形、屏障或人物阻挡的射门角度；
## 没有射门角度时寻找同队单位传球；连传球线路也不可用时向安全空当解围。
## 与炮台共用 SkillTurret 的分组与受击接口，因此沿用现有召唤物伤害、配色、清理与来源栏位规则。

## 本体绘制与碰撞半径，单位：像素；场景中的碰撞形状与之一致。
const RADIUS := 8.0
## 踢球后本体闪白的持续时长，单位：秒。
const KICK_FLASH_TIME := 0.14
## 包裹球时的本体视觉放大倍率；只影响绘制，不改变碰撞半径与攻击范围。
const HOLD_VISUAL_SCALE := 1.25
## 射门时在球门开口内依次尝试的纵向偏移比例（相对可用半高）。
const SHOT_ANGLE_FRACTIONS := [0.0, -0.45, 0.45, -0.8, 0.8, -1.0, 1.0]
## 没有传球线路时的解围方向，按进攻方向向两侧旋转的角度（弧度）。
const CLEAR_ANGLES := [
	0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.2, -1.2, PI * 0.5, -PI * 0.5
]

@export_group("史莱姆踢球")
## 两次踢球之间的最短间隔，单位：秒。
@export var kick_cooldown: float = 0.45
## 把球包裹住后，经过多少秒才踢出；期间球不能被攻击。
@export var hold_duration: float = 0.2
## 射门时赋予球的初速度，单位：像素/秒。
@export var shot_speed: float = 380.0
## 传球时赋予球的初速度，单位：像素/秒。
@export var pass_speed: float = 290.0
## 向安全空当解围时赋予球的初速度，单位：像素/秒。
@export var clear_speed: float = 250.0

var _kick_timer := 0.0
var _kick_flash_left := 0.0
var _age := 0.0
var _armed_collision_layer := 4
var _collision_armed := false
## 当前被包裹控制的球与剩余控制时间；控制期间保留捕获时选定的踢球目标与球速。
var _held_ball: Ball = null
var _hold_time_left := 0.0
var _pending_kick_target := Vector2.ZERO
var _pending_kick_speed := 0.0

## 每次踢球决策前从球场读取的只读局面；不持有场地节点，避免技能资源预加载时出现循环依赖。
var _ball_position := Vector2.ZERO
var _ball_radius := 0.0
var _field_bounds := Rect2()
var _left_goal_position := Vector2.ZERO
var _right_goal_position := Vector2.ZERO
var _goal_center_y := 0.0
var _goal_half_height := 0.0
var _terrain = null


func _ready() -> void:
	super._ready()
	PitchDraw.register(self)
	var circle := body_shape.shape.duplicate() as CircleShape2D
	if circle != null:
		circle.radius = RADIUS
		body_shape.shape = circle
	_armed_collision_layer = collision_layer
	# 生成后的第一个物理帧先尝试踢球，再启用本体碰撞，避免与刚被投射物命中的球初始重叠。
	collision_layer = 0
	_startup_remaining = 0.0
	_kick_timer = 0.0
	_kick_flash_left = 0.0
	_age = 0.0
	_collision_armed = false
	_held_ball = null
	_hold_time_left = 0.0
	_pending_kick_target = Vector2.ZERO
	_pending_kick_speed = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _removed:
		return
	var step := maxf(delta, 0.0)
	_age += step
	if health_decay_per_second > 0.0:
		health = maxf(health - health_decay_per_second * step, 0.0)
	# 包裹球期间即使生命耗尽也保持存在，等控球结束后再走消失流程。
	if health <= 0.0 and _held_ball == null:
		dismiss()
		return

	_kick_flash_left = maxf(_kick_flash_left - step, 0.0)
	_kick_timer = maxf(_kick_timer - step, 0.0)
	if _held_ball != null:
		_tick_held_ball(step)
		if _held_ball == null and health <= 0.0:
			dismiss()
			return
	elif _kick_timer <= 0.0:
		_try_start_kick()

	if not _collision_armed:
		_collision_armed = true
		collision_layer = _armed_collision_layer
	queue_redraw()


## 清除控球状态；被重新开球、替换来源栏位或场景销毁等外部清理打断时只释放球，不结算踢出。
func dismiss() -> void:
	_drop_held_ball()
	super.dismiss()


## 受到普通攻击或其他伤害：生命归零时若正在包裹球，则延迟到吐出后再消失。
func take_damage(amount: float) -> void:
	if _removed or amount <= 0.0:
		return
	health = maxf(health - amount, 0.0)
	queue_redraw()
	if health <= 0.0 and _held_ball == null:
		dismiss()


func _exit_tree() -> void:
	_drop_held_ball()
	super._exit_tree()


## 找到攻击范围内最近的、未被控制的球，并开始包裹或立即踢出；没有可执行方案时返回 false。
func _try_start_kick() -> bool:
	if shot_speed <= 0.0 and pass_speed <= 0.0 and clear_speed <= 0.0:
		return false
	var ball := _find_ball_in_range()
	if ball == null:
		return false
	if hold_duration > 0.0:
		return _begin_hold_and_plan(ball)
	if not _load_kick_context(ball):
		return false
	var plan := _choose_kick_plan()
	if plan.is_empty():
		return false
	var target: Vector2 = plan["target"]
	var kick_direction := target - _ball_position
	if kick_direction.is_zero_approx():
		return false
	var speed := maxf(float(plan["speed"]), 0.0)
	if speed <= 0.0:
		return false
	ball.redirect(speed, kick_direction.normalized(), _resolve_kick_attacker())
	_kick_timer = maxf(kick_cooldown, 0.01)
	_kick_flash_left = KICK_FLASH_TIME
	return true


## 先把球包裹进本体，再从包裹后的球位置选踢球方案并冻结目标与球速；
## 没有可用方案时把球放回原位并立即解除保护。
func _begin_hold_and_plan(ball: Ball) -> bool:
	var original_position := ball.global_position
	if not ball.begin_hold(self):
		return false
	_held_ball = ball
	_hold_time_left = maxf(hold_duration, 0.0)
	# 把球放进史莱姆体内；召唤物的 z_index 更高，本体图案会盖住球。
	ball.global_position = global_position
	if not _load_kick_context(ball):
		ball.global_position = original_position
		_drop_held_ball()
		return false
	var plan := _choose_kick_plan()
	if plan.is_empty():
		ball.global_position = original_position
		_drop_held_ball()
		return false
	var speed := maxf(float(plan["speed"]), 0.0)
	if speed <= 0.0:
		ball.global_position = original_position
		_drop_held_ball()
		return false
	_pending_kick_target = plan["target"]
	_pending_kick_speed = speed
	return true


## 推进包裹计时；球被移走或保护状态被重置时放弃本次踢球，否则计时到点后踢出。
func _tick_held_ball(step: float) -> void:
	if _held_ball == null:
		return
	if not is_instance_valid(_held_ball) or not _held_ball.is_attack_protected_by(self):
		_held_ball = null
		_hold_time_left = 0.0
		_pending_kick_target = Vector2.ZERO
		_pending_kick_speed = 0.0
		return
	_held_ball.global_position = global_position
	_hold_time_left -= step
	if _hold_time_left > 0.0:
		return

	var ball := _held_ball
	var target := _pending_kick_target
	var speed := _pending_kick_speed
	_held_ball = null
	_hold_time_left = 0.0
	_pending_kick_target = Vector2.ZERO
	_pending_kick_speed = 0.0
	var kick_direction := target - ball.global_position
	if speed <= 0.0 or kick_direction.is_zero_approx():
		ball.cancel_hold(self)
		return
	if ball.release_hold_and_kick(
		speed, kick_direction.normalized(), _resolve_kick_attacker(), self
	):
		_kick_timer = maxf(kick_cooldown, 0.01)
		_kick_flash_left = KICK_FLASH_TIME


## 丢弃当前包裹的球并恢复它的碰撞与可受击状态；不会把球踢出。
func _drop_held_ball() -> void:
	if _held_ball != null and is_instance_valid(_held_ball):
		_held_ball.cancel_hold(self)
	_held_ball = null
	_hold_time_left = 0.0
	_pending_kick_target = Vector2.ZERO
	_pending_kick_speed = 0.0


func _resolve_kick_attacker() -> Node:
	if owner_unit != null and is_instance_valid(owner_unit):
		return owner_unit
	return self


## 攻击范围与角色同规则：碰撞体型半径 × 当前单位的攻击范围倍率。
func get_attack_radius() -> float:
	var range_scale := Unit.DEFAULT_ATTACK_RANGE_SCALE
	if owner_unit != null and is_instance_valid(owner_unit):
		range_scale = owner_unit.attack_range_scale
	return get_body_radius() * maxf(range_scale, 0.0)


func _find_ball_in_range() -> Ball:
	var attack_radius := get_attack_radius()
	if attack_radius <= 0.0:
		return null
	var best: Ball = null
	var best_distance := INF
	for node in get_tree().get_nodes_in_group(Ball.GROUP_NAME):
		var candidate := node as Ball
		if candidate == null or candidate.is_attack_protected():
			continue
		# 与角色 AttackRange 的圆形判定一致：攻击半径与球半径重叠即可踢到球。
		var distance := candidate.global_position.distance_to(global_position)
		if distance <= attack_radius + candidate.get_radius() + 0.001 and distance < best_distance:
			best = candidate
			best_distance = distance
	return best


## 从球场与球读取一次只读局面；只取球门、球和地形有关的字段。
func _load_kick_context(ball: Ball) -> bool:
	var pitch := get_parent()
	if pitch == null or ball == null:
		return false
	var bounds_value: Variant = pitch.get("field_bounds")
	if not (bounds_value is Rect2):
		return false
	var left_goal := pitch.get_node_or_null("LeftGoal") as Goal
	var right_goal := pitch.get_node_or_null("RightGoal") as Goal
	if left_goal == null or right_goal == null:
		return false
	_ball_position = ball.global_position
	_ball_radius = ball.get_radius()
	_field_bounds = bounds_value
	_left_goal_position = left_goal.global_position
	_right_goal_position = right_goal.global_position
	_goal_center_y = right_goal.global_position.y
	_goal_half_height = right_goal.get_half_length()
	_terrain = null
	if owner_unit != null and is_instance_valid(owner_unit):
		_terrain = owner_unit.terrain_map
	if _terrain == null:
		_terrain = pitch.get("_terrain_map")
	return true


## 依次尝试射门、传球与安全空当解围；都不可用时返回空字典。
func _choose_kick_plan() -> Dictionary:
	if shot_speed > 0.0:
		var shot_target := _find_shot_target()
		if shot_target != Vector2.INF:
			return {"target": shot_target, "speed": shot_speed}
	if pass_speed > 0.0:
		var pass_target := _find_pass_target()
		if pass_target != Vector2.INF:
			return {"target": pass_target, "speed": pass_speed}
	if clear_speed > 0.0:
		var clear_target := _find_clear_target()
		if clear_target != Vector2.INF:
			return {"target": clear_target, "speed": clear_speed}
	return {}


## 在对方球门开口内尝试多个落点；首个线路未被地形、屏障、人物或自己本体阻挡的落点即射门目标。
func _find_shot_target() -> Vector2:
	var attack_goal := _attack_goal_position()
	if (attack_goal.x - _ball_position.x) * _attack_sign() <= 0.0:
		return Vector2.INF
	var usable_half_height := maxf(_goal_half_height - _ball_radius, 0.0)
	if usable_half_height <= 0.0:
		return Vector2.INF
	for fraction in SHOT_ANGLE_FRACTIONS:
		var target := Vector2(
			attack_goal.x, _goal_center_y + usable_half_height * float(fraction))
		if _is_ball_path_clear(_ball_position, target, null):
			return target
	return Vector2.INF


## 选择线路最通畅、尽量向前且落点周围对手较少的同队单位作为传球目标。
func _find_pass_target() -> Vector2:
	var best := Vector2.INF
	var best_score := -INF
	for node in get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var ally := node as Unit
		if ally == null or ally.team != team or ally.is_invulnerable():
			continue
		var target := ally.global_position
		if target.distance_to(_ball_position) <= 0.001:
			continue
		if _aims_at_own_goal(target):
			continue
		if not _is_ball_path_clear(_ball_position, target, ally):
			continue
		var score := _score_pass_target(target)
		if score > best_score:
			best_score = score
			best = target
	return best


## 评估一个可用的传球落点：前进距离、线路空旷度与接球点周围空间。
func _score_pass_target(target: Vector2) -> float:
	var field_width := maxf(_field_bounds.size.x, 1.0)
	var forward := clampf(
		(target.x - _ball_position.x) * _attack_sign() / field_width, -1.0, 1.0)
	var lane_clearance := INF
	var target_space := INF
	for node in get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var opponent := node as Unit
		if opponent == null or opponent.team == team:
			continue
		lane_clearance = minf(
			lane_clearance,
			_distance_point_to_segment(opponent.global_position, _ball_position, target))
		target_space = minf(target_space, opponent.global_position.distance_to(target))
	var lane_ratio := 1.0 if lane_clearance == INF else clampf(lane_clearance / 64.0, 0.0, 1.0)
	var target_ratio := 1.0 if target_space == INF else clampf(target_space / 64.0, 0.0, 1.0)
	return (
		forward * 1.8
		+ lane_ratio * 0.7
		+ target_ratio * 0.4
		- target.distance_to(_ball_position) / field_width * 0.1
	)


## 没有可用射门与传球目标时的兜底：朝对方半场不同角度寻找线路畅通、远离本方球门的空当。
func _find_clear_target() -> Vector2:
	var attack_axis := Vector2(_attack_sign(), 0.0)
	var probe_length := maxf(_field_bounds.size.x * 0.5, 64.0)
	for angle in CLEAR_ANGLES:
		var target := _clamp_to_field(
			_ball_position + attack_axis.rotated(float(angle)) * probe_length,
			_ball_radius + 2.0)
		if target.distance_to(_ball_position) <= 1.0:
			continue
		if _aims_at_own_goal(target):
			continue
		if _is_ball_path_clear(_ball_position, target, null):
			return target
	return Vector2.INF


## 球的直线线路是否没有地形、屏障、自己本体或其他人物阻挡。
## ignored_unit 用于传球时忽略接球队友本身；其余单位（含队友）都会挡住球。
func _is_ball_path_clear(from: Vector2, to: Vector2, ignored_unit: Unit) -> bool:
	if from.distance_squared_to(to) <= 0.000001:
		return false
	if not _has_ball_line(from, to):
		return false
	var self_radius := get_body_radius() + _ball_radius
	if _path_hits_circle(from, to, global_position, self_radius):
		return false
	for node in get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var other := node as Unit
		if other == null or other == ignored_unit:
			continue
		var blocking_radius := _ball_radius + other.get_body_radius()
		if _path_hits_circle(from, to, other.global_position, blocking_radius):
			return false
	return true


## 球的直线线路是否未被地形、屏障或弹力墙阻挡；目标在球门外时还要求从球门开口内通过。
func _has_ball_line(from: Vector2, to: Vector2) -> bool:
	if _terrain != null and not _terrain.has_clear_line(from, to, true):
		return false
	if _field_bounds.has_point(to):
		return true
	if to.x > _field_bounds.end.x:
		return _ball_goal_exit_clear(from, to, _field_bounds.end.x)
	if to.x < _field_bounds.position.x:
		return _ball_goal_exit_clear(from, to, _field_bounds.position.x)
	return true


## 检查球从 from 飞向场外 to 时，到达边界那一刻是否仍处于球门开口内并给球留出半径。
func _ball_goal_exit_clear(from: Vector2, to: Vector2, side_x: float) -> bool:
	var direction_x := to.x - from.x
	if absf(direction_x) <= 0.001:
		return false
	var edge_x := side_x - signf(direction_x) * _ball_radius
	var scale := (edge_x - from.x) / direction_x
	if scale < 0.0:
		return false
	var y_at_edge := from.y + (to.y - from.y) * scale
	return absf(y_at_edge - _goal_center_y) <= _goal_half_height - _ball_radius


## 把目标点夹在场地内部并预留边距。
func _clamp_to_field(position: Vector2, margin: float) -> Vector2:
	var inner := _field_bounds.grow(-margin)
	if inner.size.x <= 0.0 or inner.size.y <= 0.0:
		return position
	return Vector2(
		clampf(position.x, inner.position.x, inner.end.x),
		clampf(position.y, inner.position.y, inner.end.y))


## 从球到目标点的方向是否会越过本方球门开口；用于避免传球或解围直接踢向自家球门。
func _aims_at_own_goal(target: Vector2) -> bool:
	var own_goal := _own_goal_position()
	var direction_to_target := target - _ball_position
	if absf(direction_to_target.x) <= 0.001:
		return false
	var scale := (own_goal.x - _ball_position.x) / direction_to_target.x
	if scale <= 0.0:
		return false
	var y_at_goal := _ball_position.y + direction_to_target.y * scale
	return absf(y_at_goal - own_goal.y) <= _goal_half_height


## 我方进攻方向为右（+1），敌方为左（-1）。
func _attack_sign() -> float:
	return 1.0 if team == Unit.TEAM_OWN else -1.0


func _attack_goal_position() -> Vector2:
	return _right_goal_position if team == Unit.TEAM_OWN else _left_goal_position


func _own_goal_position() -> Vector2:
	return _left_goal_position if team == Unit.TEAM_OWN else _right_goal_position


## 点 p 到线段 a-b 的最短距离。
static func _distance_point_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var segment := b - a
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(segment) / length_squared, 0.0, 1.0)
	return p.distance_to(a + segment * t)


## 球从 start 出发后是否还会进入以 center 为圆心、radius 为半径的圆形身体。
## 球在起点就贴着或已经叠着某个身体时，不把这个身体算作后续线路的阻挡。
static func _path_hits_circle(start: Vector2, end: Vector2, center: Vector2, radius: float) -> bool:
	if radius <= 0.0 or center.distance_to(start) <= radius:
		return false
	var segment := end - start
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return false
	var t := clampf((center - start).dot(segment) / length_squared, 0.0, 1.0)
	return center.distance_to(start + segment * t) < radius - 0.0001


## 仅供表现层读取的本体视觉状态；半径放大与挤压不写回碰撞或攻击范围。
func get_visual_state() -> Dictionary:
	var radius := get_body_radius()
	var holding := _held_ball != null
	if holding:
		radius *= HOLD_VISUAL_SCALE
	var body := body_color
	if _kick_flash_left > 0.0:
		body = body_color.lerp(Color.WHITE, clampf(_kick_flash_left / KICK_FLASH_TIME, 0.0, 1.0))
	return {
		"radius": radius,
		"body_color": body,
		"bar_color": body_color,
		"outline_color": body_color.darkened(0.62),
		"squash": sin(_age * 10.0) * 0.05,
		"holding": holding,
		"bar_center": Vector2(0.0, -radius - 10.0),
	}


func _draw() -> void:
	_draw_body()
	_draw_status_bars()


func _draw_body() -> void:
	var state := get_visual_state()
	var radius: float = state["radius"]
	var body: Color = state["body_color"]
	var outline: Color = state["outline_color"]
	var squash: float = state["squash"]
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0 + squash, 1.0 - squash))
	if state["holding"]:
		# 包裹态在本体外画一圈半透明胶质，球本身被更高 z_index 的不透明本体盖住。
		draw_circle(
			Vector2.ZERO, radius + 2.5,
			Color(body_color.r, body_color.g, body_color.b, 0.5))
	draw_circle(Vector2.ZERO, radius, body)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, outline, 1.5, true)
	draw_circle(
		Vector2(-radius * 0.28, -radius * 0.32), radius * 0.24, Color(1.0, 1.0, 1.0, 0.45))
	var eye_radius := maxf(radius * 0.12, 1.0)
	draw_circle(Vector2(-radius * 0.25, 0.0), eye_radius, outline)
	draw_circle(Vector2(radius * 0.25, 0.0), eye_radius, outline)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_status_bars() -> void:
	var state := get_visual_state()
	var radius: float = state["radius"]
	var bar_color: Color = state["bar_color"]
	var half_width := radius * 1.5
	var bar := Rect2(Vector2(-half_width, -radius - 12.0), Vector2(half_width * 2.0, 4.0))
	PitchDraw.rect(self, bar.grow(1.0), Color(0.02, 0.03, 0.05, 0.9))
	PitchDraw.rect(self, bar, SkillTurret.HEALTH_BAR_BACK_COLOR)
	var ratio := 0.0
	if max_health > 0.0:
		ratio = clampf(health / max_health, 0.0, 1.0)
	if ratio > 0.0:
		PitchDraw.rect(
			self,
			Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)),
			bar_color)
