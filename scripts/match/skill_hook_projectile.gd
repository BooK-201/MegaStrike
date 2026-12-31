class_name SkillHookProjectile
extends CharacterBody2D

## 钩子投射物：椭圆外形、逐渐减速；撞墙或屏障后停在原处，触发命中或到时间后消失。
## 触发时把碰到的球或敌方角色拉向释放者（角色为反向击退）。
## 本体只与墙/屏障碰撞，目标探测由子节点 Area2D 负责。

## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BODY_COLOR := Color(0.55, 0.9, 0.45, 1.0)
const OUTLINE_COLOR := Color(0.85, 1.0, 0.75, 0.95)

## 施放者与来源技能栏位；用于跳过自身命中以及调试切换技能时按栏位清理。
var owner_unit: Unit
var source_slot := -1
## 飞行方向与初始速度。
var direction := Vector2.RIGHT
var speed := 0.0
## 每秒减速量，单位：像素/秒²。
var deceleration := 0.0
## 最大飞行距离与最大存在时间。
var max_distance := 0.0
var max_duration := 0.0
## 命中后的拉动参数。
var pull_speed := 0.0
var ball_pull_speed := 0.0
var damage := 0.0
## 椭圆投射物的长轴与短轴尺寸。
var projectile_length := 28.0
var projectile_width := 14.0

var _travelled := 0.0
var _remaining := 0.0
var _stopped := false
var _consumed := false
var _initial_speed := 0.0

@onready var trigger: Area2D = $Trigger


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(Skill.REFLECTABLE_PROJECTILE_GROUP)
	_initial_speed = maxf(speed, 0.0)
	_remaining = maxf(max_duration, 0.0)
	rotation = direction.angle()
	if trigger != null:
		trigger.body_entered.connect(_on_trigger_body_entered)
	_sync_collision_size()

## 按投射物短轴同步本体与命中探测的碰撞半径，使变大的钩子具有对应的命中范围。
func _sync_collision_size() -> void:
	var radius := maxf(projectile_width, 1.0) * 0.5
	_set_collision_radius(^"CollisionShape2D", radius)
	_set_collision_radius(^"Trigger/CollisionShape2D", radius)


func _set_collision_radius(path: NodePath, radius: float) -> void:
	var shape_node := get_node_or_null(path) as CollisionShape2D
	if shape_node == null:
		return
	var circle := shape_node.shape as CircleShape2D
	if circle == null:
		return
	var scaled := circle.duplicate() as CircleShape2D
	if scaled == null:
		return
	scaled.radius = radius
	shape_node.shape = scaled


func _physics_process(delta: float) -> void:
	if _consumed:
		return

	_remaining -= delta
	if _remaining <= 0.0:
		_consume()
		return

	if _stopped:
		return

	speed = maxf(speed - maxf(deceleration, 0.0) * delta, 0.0)
	if speed <= 0.0:
		_stopped = true
		return

	var step := speed * delta
	var collision := move_and_collide(direction * step)
	_travelled += step
	if collision != null:
		_stopped = true
		speed = 0.0
		return
	if max_distance > 0.0 and _travelled >= max_distance:
		_stopped = true
		speed = 0.0


func _on_trigger_body_entered(body: Node) -> void:
	if _consumed or body == null or body == owner_unit:
		return
	if body is Unit:
		var target := body as Unit
		if target.is_frozen_state():
			if owner_unit == null:
				return
			var frozen_pull_direction := owner_unit.global_position - target.global_position
			if frozen_pull_direction.is_zero_approx():
				frozen_pull_direction = direction
			target.redirect_as_ball(maxf(ball_pull_speed, 0.0), frozen_pull_direction, owner_unit)
			_consume()
			return
		if owner_unit == null or target.team == owner_unit.team or target.is_invulnerable():
			return
		_pull_target(target, owner_unit.global_position - target.global_position)
		_consume()
		return
	if body is Ball:
		if owner_unit == null:
			return
		var pull_direction := owner_unit.global_position - (body as Ball).global_position
		if pull_direction.is_zero_approx():
			pull_direction = direction
		(body as Ball).redirect(maxf(ball_pull_speed, 0.0), pull_direction, owner_unit)
		_consume()


## 把角色沿指向施放者的方向拉回，表现为反向击退。
func _pull_target(target: Unit, pull_direction: Vector2) -> void:
	var resolved := pull_direction.normalized() if not pull_direction.is_zero_approx() else direction
	target.take_heavy_hit(damage, resolved, pull_speed, owner_unit)


## 反射力场判定力场范围时附加的投射物半径。
func get_reflect_radius() -> float:
	return maxf(projectile_width, 1.0) * 0.5


## 被反射力场反弹（D-250）：沿原路反向、改为新施放者的投射物，恢复初速与存在时间。
func reflect_projectile(new_owner: Unit) -> void:
	if _consumed or new_owner == null or not is_instance_valid(new_owner):
		return
	owner_unit = new_owner
	source_slot = -1
	direction = -direction if not direction.is_zero_approx() else Vector2.RIGHT
	rotation = direction.angle()
	_travelled = 0.0
	_remaining = maxf(max_duration, 0.0)
	_stopped = false
	speed = _initial_speed


## 触发命中或到达存在时间后消失。
func _consume() -> void:
	if _consumed:
		return
	_consumed = true
	queue_free()


## 由球场在重新开球时调用：立即停止并消失。
func dismiss() -> void:
	if _consumed:
		return
	_consumed = true
	set_physics_process(false)
	queue_free()



func get_perspective_visual_state() -> Dictionary:
	return {
		"kind": "hook",
		"length": maxf(projectile_length, 1.0),
		"width": maxf(projectile_width, 1.0),
		"body_color": BODY_COLOR,
		"outline_color": OUTLINE_COLOR,
		"direction": direction,
	}
