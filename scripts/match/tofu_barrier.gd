class_name TofuBarrier
extends CharacterBody2D

## 豆腐要塞的一枚投射物/一块圆形屏障：先从施放者身边沿指定射线向外飞行，
## 碰到角色、墙（含球门）、球，或者到达停止半径时，原地变成圆形屏障并阻挡球。
## 碰到可命中的敌方角色、敌方炮台或球时先结算一次重攻击，再变成屏障，命中不会被成屏障吞掉。
## 飞行中不与球、角色发生实体碰撞，也不阻挡球；变成屏障后只位于屏障碰撞层，
## 不影响角色移动，也不推挤球或与墙重叠。存在时间结束后或被清理时消失。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const FILL_COLOR := Color(0.99, 0.91, 0.74, 0.92)
const INNER_COLOR := Color(1.0, 0.97, 0.88, 0.55)
const OUTLINE_COLOR := Color(0.62, 0.43, 0.25, 0.96)

## 飞行中的投射物：不占据碰撞层，只检测墙、球与角色/炮台。
const PROJECTILE_COLLISION_LAYER: int = 0
const PROJECTILE_COLLISION_MASK: int = 7
## 变成屏障后：位于屏障碰撞层，只阻挡墙与球。
const BARRIER_COLLISION_LAYER: int = 8
const BARRIER_COLLISION_MASK: int = 3

## 施放者与来源技能栏位；用于调试切换技能时按栏位清理。
var owner_unit: Unit
var source_slot := -1
## 圆形屏障半径，单位：像素。
var barrier_radius := 14.0
## 投射物从起点飞到停止位置的移动速度，单位：像素/秒。
var travel_speed := 220.0
## 存在时间，从生成时开始计时，单位：秒。
var lifetime := 5.0
## 碰到敌方角色或炮台时造成的重攻击伤害。
var hit_damage := 0.0
## 重攻击击退初速度，单位：像素/秒。
var knockback_speed := 0.0
## 重攻击击退持续时间，单位：秒。
var knockback_duration := 0.0
## 碰到球时把球击飞的速度，单位：像素/秒。
var ball_kick_speed := 0.0

var _start_position := Vector2.ZERO
var _target_position := Vector2.ZERO
var _remaining := 0.0
var _converted := false
var _dismissed := false

@onready var body_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	_remaining = maxf(lifetime, 0.0)
	add_to_group(EFFECT_GROUP_NAME)
	var shape := CircleShape2D.new()
	shape.radius = maxf(barrier_radius, 1.0)
	body_shape.shape = shape
	global_position = _start_position
	collision_layer = PROJECTILE_COLLISION_LAYER
	collision_mask = PROJECTILE_COLLISION_MASK
	if owner_unit != null and is_instance_valid(owner_unit) and owner_unit is PhysicsBody2D:
		add_collision_exception_with(owner_unit)
	if travel_speed <= 0.0:
		_enter_barrier_state()
	elif global_position.distance_squared_to(_target_position) <= 0.0001:
		global_position = _target_position
		_enter_barrier_state()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return
	_remaining -= delta
	if _remaining <= 0.0:
		dismiss()
		return
	if _converted:
		return
	var offset := _target_position - global_position
	var distance := offset.length()
	if distance <= 0.01:
		global_position = _target_position
		_enter_barrier_state()
		return
	var step := maxf(travel_speed, 0.0) * delta
	if step <= 0.0:
		return
	var travel_direction := offset / distance
	var motion := travel_direction * minf(step, distance)
	var collision := move_and_collide(motion)
	if collision != null:
		# 碰到角色、炮台、球或墙（含球门）：先结算命中，再停在接触位置原地变成屏障。
		_apply_contact_hit(collision.get_collider(), travel_direction)
		_enter_barrier_state()
	elif global_position.distance_squared_to(_target_position) <= 0.0001:
		global_position = _target_position
		_enter_barrier_state()


## 投射物接触目标时的重攻击结算：敌方角色/敌方炮台受击退，球被击飞；墙没有可命中目标。
func _apply_contact_hit(collider: Object, travel_direction: Vector2) -> void:
	if collider == null:
		return
	var owner_valid := owner_unit != null and is_instance_valid(owner_unit)
	if collider is Unit:
		var target := collider as Unit
		if target == owner_unit or target.is_invulnerable():
			return
		if owner_valid and target.team == owner_unit.team:
			return
		target.take_heavy_hit(
			hit_damage, travel_direction, knockback_speed, knockback_duration,
			owner_unit if owner_valid else null)
		return
	if collider is SkillTurret:
		var turret := collider as SkillTurret
		if not turret.is_alive() or (owner_valid and turret.team == owner_unit.team):
			return
		turret.take_heavy_hit(
			hit_damage, travel_direction, knockback_speed, knockback_duration)
		return
	if collider is Ball:
		var ball := collider as Ball
		if ball.is_attack_protected():
			return
		ball.redirect(ball_kick_speed, travel_direction, owner_unit if owner_valid else null)


func _enter_barrier_state() -> void:
	if _converted:
		return
	_converted = true
	collision_layer = BARRIER_COLLISION_LAYER
	collision_mask = BARRIER_COLLISION_MASK
	queue_redraw()


## 设置本次投射物的起点、停止位置与参数；必须在加入场景树前调用。
func configure(
	unit: Unit, slot: int, radius: float, speed: float, duration: float,
	contact_damage: float, contact_knockback_speed: float, contact_knockback_duration: float,
	contact_ball_kick_speed: float, from_position: Vector2, to_position: Vector2
) -> void:
	owner_unit = unit
	source_slot = slot
	barrier_radius = maxf(radius, 1.0)
	travel_speed = maxf(speed, 0.0)
	lifetime = maxf(duration, 0.0)
	hit_damage = maxf(contact_damage, 0.0)
	knockback_speed = maxf(contact_knockback_speed, 0.0)
	knockback_duration = maxf(contact_knockback_duration, 0.0)
	ball_kick_speed = maxf(contact_ball_kick_speed, 0.0)
	_start_position = from_position
	_target_position = to_position


## 是否已经落地变成屏障。
func is_converted() -> bool:
	return _converted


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
	if not _converted:
		_draw_projectile()
		return
	draw_circle(Vector2.ZERO, barrier_radius, FILL_COLOR)
	draw_circle(Vector2.ZERO, barrier_radius * 0.58, INNER_COLOR)
	draw_arc(Vector2.ZERO, barrier_radius, 0.0, TAU, 28, OUTLINE_COLOR, 1.6, true)


## 飞行中的投射物：与屏障同尺寸的圆，外加一段朝向来路的短拖尾；飞行全程大小不变。
func _draw_projectile() -> void:
	var projectile_radius := maxf(barrier_radius, 1.0)
	var forward := _target_position - _start_position
	if forward.length_squared() > 0.0001:
		var back := -forward.normalized()
		draw_line(back * projectile_radius * 1.2, back * projectile_radius * 2.8,
			Color(OUTLINE_COLOR, 0.45), 2.0, true)
	draw_circle(Vector2.ZERO, projectile_radius, FILL_COLOR)
	draw_circle(Vector2.ZERO, projectile_radius * 0.58, INNER_COLOR)
	draw_arc(Vector2.ZERO, projectile_radius, 0.0, TAU, 28, OUTLINE_COLOR, 1.6, true)


func get_perspective_visual_state() -> Dictionary:
	var travel_direction := _target_position - _start_position
	if travel_direction.length_squared() <= 0.0001:
		travel_direction = Vector2.RIGHT
	else:
		travel_direction = travel_direction.normalized()
	return {
		"kind": "tofu",
		"radius": maxf(barrier_radius, 1.0),
		"body_color": FILL_COLOR,
		"inner_color": INNER_COLOR,
		"outline_color": OUTLINE_COLOR,
		"trail_color": Color(OUTLINE_COLOR, 0.45),
		"trail_length": maxf(barrier_radius, 1.0) * 1.6,
		"trail_width": 2.0,
		"trail_offset": maxf(barrier_radius, 1.0) * 1.2,
		"direction": travel_direction,
		"show_trail": not _converted,
		"converted": _converted,
	}
