class_name TofuBarrier
extends CharacterBody2D

## 豆腐要塞的一块圆形屏障：沿指定射线从施放者身边向外移动，到固定距离后停住并阻挡球。
## 只位于屏障碰撞层，不影响角色移动；碰到墙立即停下，碰到球时暂停前进、球离开后再继续，
## 不推挤球，也不会与墙或球重叠把球挤出场地。存在时间结束后或被清理时消失。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const FILL_COLOR := Color(0.99, 0.91, 0.74, 0.92)
const INNER_COLOR := Color(1.0, 0.97, 0.88, 0.55)
const OUTLINE_COLOR := Color(0.62, 0.43, 0.25, 0.96)

## 施放者与来源技能栏位；用于调试切换技能时按栏位清理。
var owner_unit: Unit
var source_slot := -1
## 圆形屏障半径，单位：像素。
var barrier_radius := 14.0
## 从起点到停止位置的移动速度，单位：像素/秒。
var travel_speed := 220.0
## 存在时间，从生成时开始计时，单位：秒。
var lifetime := 5.0

var _start_position := Vector2.ZERO
var _target_position := Vector2.ZERO
var _remaining := 0.0
var _stopped := false
var _dismissed := false

@onready var body_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	_remaining = maxf(lifetime, 0.0)
	add_to_group(EFFECT_GROUP_NAME)
	var shape := CircleShape2D.new()
	shape.radius = maxf(barrier_radius, 1.0)
	body_shape.shape = shape
	global_position = _start_position
	_stopped = global_position.distance_squared_to(_target_position) <= 0.0001
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return
	_remaining -= delta
	if _remaining <= 0.0:
		dismiss()
		return
	if _stopped:
		return
	var offset := _target_position - global_position
	var distance := offset.length()
	if distance <= 0.01:
		global_position = _target_position
		_stopped = true
		return
	var step := maxf(travel_speed, 0.0) * delta
	if step <= 0.0:
		return
	var motion := offset / distance * minf(step, distance)
	var collision := move_and_collide(motion)
	if collision != null:
		if collision.get_collider() is Ball:
			# 被球挡住：本帧停在接触位置，等球离开后再继续；不推球、不重叠。
			return
		# 墙、球门等静态阻挡：碰到就停止移动。
		_stopped = true
	elif global_position.distance_squared_to(_target_position) <= 0.0001:
		_stopped = true
	queue_redraw()


## 设置本次屏障的起点与终点；必须在加入场景树前调用。
func configure(
	unit: Unit, slot: int, radius: float, speed: float, duration: float,
	from_position: Vector2, to_position: Vector2
) -> void:
	owner_unit = unit
	source_slot = slot
	barrier_radius = maxf(radius, 1.0)
	travel_speed = maxf(speed, 0.0)
	lifetime = maxf(duration, 0.0)
	_start_position = from_position
	_target_position = to_position


## 是否已经抵达终点或碰到墙并停止移动。
func is_stopped() -> bool:
	return _stopped


## 当前中心位置；供 AI 或测试读取。
func get_center() -> Vector2:
	return global_position


## 到期或被清理：立即关闭碰撞并消失。
func dismiss() -> void:
	if _dismissed:
		return
	_dismissed = true
	set_physics_process(false)
	set_deferred("collision_layer", 0)
	queue_free()


func _draw() -> void:
	draw_circle(Vector2.ZERO, barrier_radius, FILL_COLOR)
	draw_circle(Vector2.ZERO, barrier_radius * 0.58, INNER_COLOR)
	draw_arc(Vector2.ZERO, barrier_radius, 0.0, TAU, 28, OUTLINE_COLOR, 1.6, true)
