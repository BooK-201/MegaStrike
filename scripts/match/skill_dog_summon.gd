class_name SkillDogSummon
extends SkillTurret

## 狗狗召唤物：只追球跑，带独立生命值与头顶血条，按体型倍率缩放。
## 生命值随时间衰减沿用召唤物规则，衰减速度由技能配置决定（默认不衰减）。
## 球进入攻击范围后按射门、传球、安全空当解围的顺序判断踢球方向。
## 球被踢出时按与召唤者相同的反应延迟延迟更新追击与踢球判断，反应期间沿原方向前进。
## 与炮台、史莱姆共用 SkillTurret 的分组与受击接口，因此沿用现有召唤物伤害、配色、清理与来源栏位规则。

## 角色标准体型半径；实际碰撞与绘制半径 = 该值 × body_scale。
const BASE_BODY_RADIUS := 10.0
## 踢球后本体闪白的持续时长，单位：秒。
const KICK_FLASH_TIME := 0.14
## 被挡时重新查询寻路路径的间隔，单位：秒。
const PATH_REFRESH_INTERVAL := 0.25
## 路点到达判定距离，单位：像素。
const PATH_ARRIVE_RADIUS := 4.0
## 射门时在球门开口内依次尝试的纵向偏移比例（相对可用半高）。
const SHOT_ANGLE_FRACTIONS := [0.0, -0.45, 0.45, -0.8, 0.8, -1.0, 1.0]
## 没有传球线路时的解围方向，按进攻方向向两侧旋转的角度（弧度）。
const CLEAR_ANGLES := [
	0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.2, -1.2, PI * 0.5, -PI * 0.5
]

@export_group("狗狗行为")
## 体型倍率（相对角色标准体型）。
@export var body_scale: float = 0.8
## 追球移动速度，单位：像素/秒。
@export var move_speed: float = 130.0
## 两次踢球之间的最短间隔，单位：秒。
@export var kick_cooldown: float = 0.45
## 射门、传球与解围时赋予球的初速度，单位：像素/秒。
@export var shot_speed: float = 380.0
@export var pass_speed: float = 290.0
@export var clear_speed: float = 250.0
## 球被踢出后的反应延迟，单位：秒；召唤时从召唤者读取。
@export var reaction_time: float = 0.0

var _age := 0.0
var _kick_timer := 0.0
var _kick_flash_left := 0.0
var _reaction_left := 0.0
var _facing := Vector2.RIGHT
var _last_move_direction := Vector2.ZERO
var _ball: Ball = null
var _path := PackedVector2Array()
var _path_index := 0
var _path_timer := 0.0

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
	# 召唤物位于角色/召唤物碰撞层，不阻挡球，只接受普通攻击与技能命中。
	collision_layer = 4
	collision_mask = 0
	z_index = 1
	super._ready()
	var circle := body_shape.shape.duplicate() as CircleShape2D
	if circle != null:
		circle.radius = BASE_BODY_RADIUS * maxf(body_scale, 0.01)
		body_shape.shape = circle
	_startup_remaining = 0.0
	_age = 0.0
	_kick_timer = 0.0
	_kick_flash_left = 0.0
	_reaction_left = 0.0
	_facing = Vector2.RIGHT if team == Unit.TEAM_OWN else Vector2.LEFT
	_last_move_direction = Vector2.ZERO
	_path = PackedVector2Array()
	_path_index = 0
	_path_timer = 0.0
	_bind_ball()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _removed:
		return
	var step := maxf(delta, 0.0)
	_age += step
	if health_decay_per_second > 0.0:
		health = maxf(health - health_decay_per_second * step, 0.0)
		if health <= 0.0:
			dismiss()
			return
	_kick_flash_left = maxf(_kick_flash_left - step, 0.0)
	_kick_timer = maxf(_kick_timer - step, 0.0)
	_reaction_left = maxf(_reaction_left - step, 0.0)
	_path_timer = maxf(_path_timer - step, 0.0)

	var ball := _bind_ball()
	if ball != null and not ball.is_queued_for_deletion():
		if _reaction_left > 0.0:
			_move_reaction(step)
		else:
			_chase_ball(ball, step)
			if _kick_timer <= 0.0 and not ball.is_attack_protected():
				_try_kick(ball)
	queue_redraw()


## 找到场景中的球并监听球被踢出事件，用于反应延迟。
func _bind_ball() -> Ball:
	if _ball != null and is_instance_valid(_ball):
		return _ball
	_ball = null
	if not is_inside_tree():
		return null
	for node in get_tree().get_nodes_in_group(Ball.GROUP_NAME):
		var candidate := node as Ball
		if candidate == null:
			continue
		_ball = candidate
		if not _ball.attacked.is_connected(_on_ball_attacked):
			_ball.attacked.connect(_on_ball_attacked)
		break
	return _ball


## 球被任何人踢中后进入召唤者的反应延迟；自己踢出的球在踢出后立即清零。
func _on_ball_attacked(_attacker: Node) -> void:
	if _removed:
		return
	_reaction_left = maxf(reaction_time, 0.0)
	_path = PackedVector2Array()
	_path_index = 0
	_path_timer = 0.0


## 反应期间沿上一次移动方向前进；前方无路或方向不安全时停下等待反应结束。
func _move_reaction(step: float) -> void:
	if _last_move_direction.is_zero_approx() or move_speed <= 0.0:
		return
	var next_position := global_position + _last_move_direction * maxf(move_speed, 0.0) * step
	var terrain = _resolve_terrain()
	if terrain != null:
		if not terrain.is_standable_circle(next_position, get_body_radius()):
			return
		if not terrain.has_walkable_clear_line(
			global_position, next_position, get_body_radius()):
			return
	global_position = next_position


## 只追球：直线可通时直达，被墙体挡住时沿同体型寻路路径前进；球已进入攻击范围时停步。
func _chase_ball(ball: Ball, step: float) -> void:
	var target := ball.global_position
	if global_position.distance_to(target) <= get_attack_radius() + ball.get_radius():
		_last_move_direction = Vector2.ZERO
		_path = PackedVector2Array()
		return
	var terrain = _resolve_terrain()
	if terrain == null:
		_move_towards(target, step)
		return
	var radius := get_body_radius()
	if terrain.has_walkable_clear_line(global_position, target, radius):
		_path = PackedVector2Array()
		_move_towards(target, step)
		return
	if _path.is_empty() or _path_index >= _path.size() or _path_timer <= 0.0:
		_recompute_path(terrain, target, radius)
		_path_timer = PATH_REFRESH_INTERVAL
	if _path.is_empty() or _path_index >= _path.size():
		_last_move_direction = Vector2.ZERO
		return
	var waypoint := _path[_path_index]
	while _path_index + 1 < _path.size() \
			and global_position.distance_to(waypoint) <= PATH_ARRIVE_RADIUS:
		_path_index += 1
		waypoint = _path[_path_index]
	_move_towards(waypoint, step, terrain, radius)


func _recompute_path(terrain, goal: Vector2, radius: float) -> void:
	_path = PackedVector2Array()
	_path_index = 0
	if terrain == null:
		return
	var result: Dictionary = terrain.find_walk_path(global_position, goal, radius)
	if not bool(result.get("ok", false)):
		return
	var path_value: Variant = result.get("path", PackedVector2Array())
	if path_value is PackedVector2Array:
		_path = path_value as PackedVector2Array


## 朝目标移动一步；传入地形时要求新位置仍可站立且线路可通。
func _move_towards(
	target: Vector2, step: float, terrain = null, radius: float = 0.0
) -> void:
	var offset := target - global_position
	var distance := offset.length()
	if distance <= 0.001 or move_speed <= 0.0:
		_last_move_direction = Vector2.ZERO
		return
	var direction := offset / distance
	var travel := minf(maxf(move_speed, 0.0) * step, distance)
	var next_position := global_position + direction * travel
	if terrain != null:
		if not terrain.is_standable_circle(next_position, radius):
			_last_move_direction = Vector2.ZERO
			return
		if not terrain.has_walkable_clear_line(global_position, next_position, radius):
			_last_move_direction = Vector2.ZERO
			return
	global_position = next_position
	_facing = direction
	_last_move_direction = direction


## 球在踢球范围内时选择射门、传球或解围方向并踢出；没有可用方案时不进入冷却。
func _try_kick(ball: Ball) -> bool:
	if global_position.distance_to(ball.global_position) > get_attack_radius() + ball.get_radius() + 0.001:
		return false
	if not _load_kick_context(ball):
		return false
	var plan := _choose_kick_plan()
	if plan.is_empty():
		return false
	var target: Vector2 = plan["target"]
	var kick_direction := target - _ball_position
	var speed := maxf(float(plan["speed"]), 0.0)
	if speed <= 0.0 or kick_direction.is_zero_approx():
		return false
	var resolved := kick_direction.normalized()
	ball.redirect(speed, resolved, _resolve_kick_attacker())
	# 自己踢球不触发自己的反应延迟；信号回调会先写入延迟，这里再清零。
	_reaction_left = 0.0
	_kick_timer = maxf(kick_cooldown, 0.01)
	_kick_flash_left = KICK_FLASH_TIME
	_facing = resolved
	return true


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


func _resolve_terrain():
	if _terrain != null:
		return _terrain
	if owner_unit != null and is_instance_valid(owner_unit):
		_terrain = owner_unit.terrain_map
	if _terrain == null:
		var pitch := get_parent()
		if pitch != null:
			_terrain = pitch.get("_terrain_map")
	return _terrain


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
	_terrain = _resolve_terrain()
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


func _draw() -> void:
	var radius := get_body_radius()
	var body := body_color
	if _kick_flash_left > 0.0:
		body = body_color.lerp(Color.WHITE, clampf(_kick_flash_left / KICK_FLASH_TIME, 0.0, 1.0))
	var outline := body_color.darkened(0.62)
	var facing := _facing.normalized() if not _facing.is_zero_approx() else Vector2.RIGHT
	var side := facing.orthogonal()
	var bob := sin(_age * 8.0) * radius * 0.06
	draw_set_transform(Vector2(0.0, bob), 0.0, Vector2.ONE)
	# 尾巴
	draw_line(
		-facing * radius * 0.9,
		-facing * radius * (1.45 + sin(_age * 14.0) * 0.12),
		outline, maxf(radius * 0.18, 1.5), true)
	# 耷拉的耳朵
	var ear_back := -facing * radius * 0.35 - side * radius * 0.62
	var ear_front := -facing * radius * 0.35 + side * radius * 0.62
	draw_colored_polygon(PackedVector2Array([
		ear_back,
		ear_back - facing * radius * 0.42 - side * radius * 0.16,
		ear_back + side * radius * 0.34,
	]), outline)
	draw_colored_polygon(PackedVector2Array([
		ear_front,
		ear_front - facing * radius * 0.42 + side * radius * 0.16,
		ear_front - side * radius * 0.34,
	]), outline)
	draw_circle(Vector2.ZERO, radius, body)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 24, outline, 1.5, true)
	# 口鼻与眼睛
	draw_circle(facing * radius * 0.5, radius * 0.34, body.lightened(0.22))
	draw_circle(facing * radius * 0.82, radius * 0.12, outline)
	var eye_radius := maxf(radius * 0.12, 1.0)
	draw_circle(facing * radius * 0.28 + side * radius * 0.34, eye_radius, outline)
	draw_circle(facing * radius * 0.28 - side * radius * 0.34, eye_radius, outline)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	var half_width := radius * 1.5
	var bar := Rect2(Vector2(-half_width, -radius - 12.0), Vector2(half_width * 2.0, 4.0))
	draw_rect(bar.grow(1.0), Color(0.02, 0.03, 0.05, 0.9))
	draw_rect(bar, SkillTurret.HEALTH_BAR_BACK_COLOR)
	var ratio := 0.0
	if max_health > 0.0:
		ratio = clampf(health / max_health, 0.0, 1.0)
	if ratio > 0.0:
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), body_color)
