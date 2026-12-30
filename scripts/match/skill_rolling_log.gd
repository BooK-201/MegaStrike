class_name SkillRollingLog
extends Node2D

## 滚木本体：纯逻辑节点，沿施放方向滚动；前半段匀速，后半段以恒定减速度线性减速到停止。
## 不被屏障阻挡（只查墙面地形），碰到墙立即停止并消失；命中用几何扫掠判定，不建碰撞体。
## 对碰到的敌方角色、敌方炮台与球造成重攻击：同一目标两次命中至少间隔 rehit_interval，
## 因此可以多次命中但不会每帧连击。本体通过共享投影绘制在地面上。

## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const FILL_ALPHA := 0.88
const OUTLINE_ALPHA := 0.95
const OUTLINE_WIDTH := 2.0
const GRAIN_ALPHA := 0.45
const STOP_EPSILON := 0.0001

var owner_unit: Unit
var source_slot := -1
var direction := Vector2.RIGHT
var total_distance := 0.0
var constant_distance := 0.0
var roll_speed := 0.0
var log_radius := 16.0
var log_length := 48.0
var rehit_interval := 0.45
var damage := 0.0
var knockback_speed := 0.0
var ball_kick_speed := 0.0
var body_color := Color(0.62, 0.45, 0.28, 1.0)

var _time := 0.0
var _constant_time := 0.0
var _decel_distance := 0.0
var _decel_rate := 0.0
var _total_time := 0.0
var _travelled := 0.0
var _hit_cooldowns: Dictionary = {}
var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	PitchDraw.register(self)
	z_index = 1
	rotation = direction.angle()
	var total := maxf(total_distance, 0.0)
	var constant := clampf(constant_distance, 0.0, total)
	var speed := maxf(roll_speed, 0.0)
	_decel_distance = total - constant
	if speed > 0.0:
		_constant_time = constant / speed
		_decel_rate = speed * speed / (2.0 * _decel_distance) if _decel_distance > 0.0001 else 0.0
		_total_time = _constant_time + 2.0 * _decel_distance / speed
	else:
		_constant_time = 0.0
		_decel_rate = 0.0
		_total_time = 0.0
	if speed <= 0.0 or total <= 0.0001:
		_consume()
		return
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _consumed:
		return
	if owner_unit == null or not is_instance_valid(owner_unit):
		_consume()
		return
	var step_dt := maxf(delta, 0.0)
	_tick_hit_cooldowns(step_dt)
	_time += step_dt
	var target_travelled := minf(_distance_at(_time), total_distance)
	var step := target_travelled - _travelled
	if step > STOP_EPSILON:
		var previous := global_position
		var next := previous + direction * step
		var terrain := owner_unit.terrain_map
		if terrain != null and not terrain.has_clear_line(previous, next, false):
			# 碰到墙：移到墙前最近可通行位置，结算这一段后立即停止并消失。
			var allowed := clear_wall_distance(terrain, previous, direction, step)
			var stop_point := previous + direction * allowed
			_sweep(previous, stop_point, step_dt)
			global_position = stop_point
			_consume()
			return
		_sweep(previous, next, step_dt)
		global_position = next
		_travelled = target_travelled
	if _time >= _total_time - STOP_EPSILON or _travelled >= total_distance - STOP_EPSILON:
		_consume()
		return
	queue_redraw()


## 从起点移动到 time 时刻的行进距离：匀速段线性推进，减速段按恒定减速度二次曲线推进到射程尽头。
func _distance_at(time: float) -> float:
	var total := maxf(total_distance, 0.0)
	var constant := clampf(constant_distance, 0.0, total)
	var speed := maxf(roll_speed, 0.0)
	if time <= _constant_time:
		return minf(speed * time, constant)
	if _decel_rate <= 0.0:
		return total
	var decel_time := time - _constant_time
	var distance := constant + speed * decel_time - 0.5 * _decel_rate * decel_time * decel_time
	return clampf(distance, 0.0, total)


func _tick_hit_cooldowns(delta: float) -> void:
	if _hit_cooldowns.is_empty():
		return
	for key in _hit_cooldowns.keys():
		var left := float(_hit_cooldowns[key]) - delta
		if left <= 0.0:
			_hit_cooldowns.erase(key)
		else:
			_hit_cooldowns[key] = left


## 对本次从 from 扫到 to 的滚木结算命中：每个目标在重复命中冷却外可以再次被命中。
func _sweep(from: Vector2, to: Vector2, delta: float) -> void:
	if owner_unit == null or not is_instance_valid(owner_unit):
		return
	var tree := get_tree()
	if tree == null:
		return
	var hit_radius := maxf(log_radius, 1.0)
	for node in tree.get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == owner_unit or target.team == owner_unit.team:
			continue
		if target.is_invulnerable():
			continue
		var key := target.get_instance_id()
		if _hit_cooldowns.has(key):
			continue
		if not _sweep_touches(
			from, to, target.global_position, target.velocity, delta,
			target.get_body_radius() + hit_radius
		):
			continue
		_hit_cooldowns[key] = rehit_interval
		target.take_heavy_hit(damage, direction, knockback_speed, owner_unit)

	for node in tree.get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == owner_unit.team or not turret.is_alive():
			continue
		var key := turret.get_instance_id()
		if _hit_cooldowns.has(key):
			continue
		if not _sweep_touches(
			from, to, turret.global_position, Vector2.ZERO, delta,
			turret.get_body_radius() + hit_radius
		):
			continue
		_hit_cooldowns[key] = rehit_interval
		turret.take_heavy_hit(damage, direction, knockback_speed)

	for node in tree.get_nodes_in_group(Ball.GROUP_NAME):
		var ball := node as Ball
		if ball == null:
			continue
		var key := ball.get_instance_id()
		if _hit_cooldowns.has(key):
			continue
		if not _sweep_touches(
			from, to, ball.global_position, ball.velocity, delta,
			ball.get_radius() + hit_radius
		):
			continue
		_hit_cooldowns[key] = rehit_interval
		ball.redirect(ball_kick_speed, direction, owner_unit)


## 移动目标可能在两帧之间穿过滚木，因此同时检查当前位置与按速度回推的上一帧位置。
func _sweep_touches(
	from: Vector2, to: Vector2, position: Vector2, velocity: Vector2,
	delta: float, radius: float
) -> bool:
	if segment_hits_circle(from, to, position, radius):
		return true
	var previous := position - velocity * delta
	if previous.is_equal_approx(position):
		return false
	return segment_hits_circle(from, to, previous, radius)


func _consume() -> void:
	if _consumed:
		return
	_consumed = true
	set_physics_process(false)
	queue_free()


## 重新开球、试验场复位或调试替换技能栏位时立即消失。
func dismiss() -> void:
	_consume()


func _draw() -> void:
	var radius := maxf(log_radius, 1.0)
	var length := maxf(log_length, radius * 2.0)
	# 节点局部 +x 是滚动方向；木身横放（长轴垂直于滚动方向）。
	var rect := Rect2(-radius, -length * 0.5, radius * 2.0, length)
	PitchDraw.rect(self, rect, Color(body_color, body_color.a * FILL_ALPHA))
	PitchDraw.rect(
		self, rect, Color(body_color.lightened(0.3), OUTLINE_ALPHA), false, OUTLINE_WIDTH, true)
	var grain := Color(body_color.darkened(0.35), body_color.a * GRAIN_ALPHA)
	for offset in [-radius * 0.35, radius * 0.35]:
		PitchDraw.line(
			self, Vector2(offset, -length * 0.42), Vector2(offset, length * 0.42),
			grain, 1.5, true)


## 滚木扫掠（线段 from→to）是否触及圆心为 center、半径为 radius 的目标圆。
static func segment_hits_circle(from: Vector2, to: Vector2, center: Vector2, radius: float) -> bool:
	var segment := to - from
	var length_sq := segment.length_squared()
	if length_sq <= 0.000001:
		return from.distance_to(center) <= radius
	var weight := clampf((center - from).dot(segment) / length_sq, 0.0, 1.0)
	return (from + segment * weight).distance_to(center) <= radius


## 从 from 沿 direction 到首个墙面的距离（只查墙与弹力墙，忽略屏障）；地形为空时返回 max_distance。
static func clear_wall_distance(
	terrain: TerrainMap, from: Vector2, direction: Vector2, max_distance: float
) -> float:
	if terrain == null or max_distance <= 0.0:
		return maxf(max_distance, 0.0)
	if direction.is_zero_approx():
		return 0.0
	var heading := direction.normalized()
	if terrain.has_clear_line(from, from + heading * max_distance, false):
		return max_distance
	var low := 0.0
	var high := max_distance
	for _iteration in range(12):
		var mid := (low + high) * 0.5
		if terrain.has_clear_line(from, from + heading * mid, false):
			low = mid
		else:
			high = mid
	return low
