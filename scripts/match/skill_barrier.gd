class_name SkillBarrier
extends StaticBody2D

## 技能生成的临时屏障：位于碰撞层 4（屏障层），只阻挡球；角色可以穿过。
## 参数由 BarrierSkill 写入；存在时间到了或被球场清理时消失。

## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"
## 球所在分组；与 Ball.GROUP_NAME 一致，用于检测被屏障推到或压住的球。
const BALL_GROUP_NAME: StringName = &"balls"
const FILL_COLOR := Color(0.4, 0.85, 1.0, 0.35)
const OUTLINE_COLOR := Color(0.75, 0.95, 1.0, 0.9)

## 施放者与来源技能栏位；用于调试切换技能时按栏位清理。
var owner_unit: Unit
var source_slot := -1

## 屏障尺寸：x 为厚度，y 为长度（沿朝向的垂直方向）。
@export var barrier_size := Vector2(8.0, 80.0)
## 屏障存在时间，单位：秒。
@export var duration := 3.0

## 跟随目标与相对目标的固定偏移；为空时屏障固定在生成位置。
var follow_unit: Unit
var follow_offset := Vector2.ZERO
## 为真时，跟随目标不再处于突进状态就立即消失；供盾击使用。
var dismiss_when_not_dashing := false

var _remaining := 0.0
var _dismissed := false
## 本帧屏障随跟随目标移动的实际速度；静止屏障保持为零。
var _push_velocity := Vector2.ZERO

@onready var body_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	_remaining = maxf(duration, 0.0)
	add_to_group(EFFECT_GROUP_NAME)

	var shape := body_shape.shape.duplicate() as RectangleShape2D
	if shape != null:
		shape.size = barrier_size
		body_shape.shape = shape
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return
	_follow_owner(delta)
	if _dismissed:
		return
	_remaining -= delta
	if _remaining <= 0.0:
		dismiss()
		return
	_push_overlapping_balls()


## 跟随目标运动：绝对位置取“目标位置 + 固定偏移”，保持朝向与生成时一致。
func _follow_owner(delta: float) -> void:
	_push_velocity = Vector2.ZERO
	if follow_unit == null:
		return
	if not is_instance_valid(follow_unit):
		dismiss()
		return
	if dismiss_when_not_dashing and not follow_unit.is_dashing():
		dismiss()
		return
	var next_position := follow_unit.global_position + follow_offset
	if delta > 0.0:
		_push_velocity = (next_position - global_position) / delta
	global_position = next_position
	rotation = follow_offset.angle()


## 返回屏障本帧的推动速度；静止或未跟随目标时为零。
func get_push_velocity() -> Vector2:
	return _push_velocity


## 把移动的屏障推进球里：对重叠且慢于屏障推动速度的球直接赋予屏障的推动速度（D-128）。
func _push_overlapping_balls() -> void:
	if _push_velocity.length_squared() <= 0.0:
		return
	var half := barrier_size * 0.5
	for node in get_tree().get_nodes_in_group(BALL_GROUP_NAME):
		if not node.has_method("receive_barrier_push"):
			continue
		var ball := node as Node2D
		if ball == null:
			continue
		var local := to_local(ball.global_position)
		var closest := Vector2(clampf(local.x, -half.x, half.x), clampf(local.y, -half.y, half.y))
		var radius: float = ball.call("get_radius")
		if local.distance_squared_to(closest) > radius * radius:
			continue
		ball.call("receive_barrier_push", _push_velocity)


## 到期或被清理：立即关闭碰撞并消失。
func dismiss() -> void:
	if _dismissed:
		return
	_dismissed = true
	_push_velocity = Vector2.ZERO
	set_physics_process(false)
	set_deferred("collision_layer", 0)
	queue_free()


func _draw() -> void:
	var rect := Rect2(-barrier_size * 0.5, barrier_size)
	draw_rect(rect, FILL_COLOR)
	draw_rect(rect, OUTLINE_COLOR, false, 1.0, true)
