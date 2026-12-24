class_name SkillIgnite
extends Area2D

## 点火：飞行速度逐渐降低的圆形轻攻击射弹，可穿透多个敌方角色并施加灼伤；
## 命中球时沿飞行方向把球击飞一次，射弹继续飞行。
## 墙、球门与屏障会阻挡。到达最长存在时间后停止判定并逐渐淡出。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BODY_COLOR := Color(1.0, 0.48, 0.16, 1.0)
const CORE_COLOR := Color(1.0, 0.88, 0.45, 0.95)

var owner_unit: Unit
var source_slot := -1
var direction := Vector2.RIGHT
var speed := 57.5
var deceleration := 15.0
var max_duration := 2.0
var fade_duration := 0.3
var radius := 6.5
var damage := 6.0
var knockback_speed := 150.0
var knockback_duration := 0.15
## 命中球时赋予球的击飞速度；轻攻击只击飞球，不消耗射弹。
var ball_kick_speed := 0.0
var burn_duration := 5.0
var burn_tick_interval := 0.5
var burn_damage := 1.5

var _age := 0.0
var _fade_left := 0.0
var _hit_targets := {}
var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	collision_layer = 0
	collision_mask = 15
	monitoring = true
	rotation = direction.angle()
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = maxf(radius, 1.0)
	shape_node.shape = circle
	add_child(shape_node)
	body_entered.connect(_on_body_entered)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _consumed:
		return
	_age += delta
	if _age >= maxf(max_duration, 0.0):
		if _fade_left <= 0.0 and not is_queued_for_deletion():
			_fade_left = maxf(fade_duration, 0.0)
			set_deferred("monitoring", false)
		_fade_left -= delta
		if _fade_left <= 0.0:
			_consume()
			return
	speed = maxf(speed - maxf(deceleration, 0.0) * delta, 0.0)
	global_position += direction * speed * delta
	queue_redraw()


func _on_body_entered(body: Node) -> void:
	if _consumed or _age >= maxf(max_duration, 0.0) or body == null or body == owner_unit:
		return
	if body is Unit:
		var target := body as Unit
		if owner_unit == null or target.team == owner_unit.team or target.is_invulnerable():
			return
		if _hit_targets.has(target.get_instance_id()):
			return
		_hit_targets[target.get_instance_id()] = true
		target.take_light_hit(
			damage, direction, knockback_speed, knockback_duration, owner_unit)
		target.apply_burn(
			burn_duration, burn_tick_interval, burn_damage, owner_unit)
		return
	if body is SkillTurret:
		var turret := body as SkillTurret
		if owner_unit == null or turret.team == owner_unit.team or not turret.is_alive():
			return
		if _hit_targets.has(turret.get_instance_id()):
			return
		_hit_targets[turret.get_instance_id()] = true
		turret.take_light_hit(damage, direction, knockback_speed, knockback_duration)
		return
	if body is Ball:
		var ball := body as Ball
		if _hit_targets.has(ball.get_instance_id()):
			return
		_hit_targets[ball.get_instance_id()] = true
		ball.redirect(maxf(ball_kick_speed, 0.0), direction, owner_unit)
		return
	_consume()


func _consume() -> void:
	if _consumed:
		return
	_consumed = true
	set_deferred("monitoring", false)
	queue_free()


## 重新开球或调试替换技能栏位时立即清理。
func dismiss() -> void:
	if _consumed:
		return
	_consumed = true
	set_physics_process(false)
	set_deferred("monitoring", false)
	queue_free()


func _draw() -> void:
	var alpha := 1.0
	if _age >= maxf(max_duration, 0.0) and fade_duration > 0.0:
		alpha = clampf(_fade_left / maxf(fade_duration, 0.001), 0.0, 1.0)
	var body_radius := maxf(radius, 1.0) * (0.55 + alpha * 0.45)
	draw_circle(Vector2.ZERO, body_radius, Color(BODY_COLOR, alpha))
	draw_circle(Vector2.ZERO, body_radius * 0.48, Color(CORE_COLOR, alpha))
	draw_arc(Vector2.ZERO, body_radius + 2.0, 0.0, TAU, 18, Color(BODY_COLOR, 0.55 * alpha), 1.5, true)


func get_perspective_visual_state() -> Dictionary:
	var alpha := 1.0
	if _age >= maxf(max_duration, 0.0) and fade_duration > 0.0:
		alpha = clampf(_fade_left / maxf(fade_duration, 0.001), 0.0, 1.0)
	return {
		"kind": "ignite",
		"radius": maxf(radius, 1.0) * (0.55 + alpha * 0.45),
		"body_color": Color(BODY_COLOR, alpha),
		"highlight_color": Color(CORE_COLOR, alpha),
		"outline_color": Color(BODY_COLOR, 0.55 * alpha),
		"direction": direction,
	}
