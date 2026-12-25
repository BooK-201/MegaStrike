class_name SkillBatSwarm
extends Area2D

## 蝙蝠群穿透轻攻击矩形：纯代码 Area2D + RectangleShape2D，只检测角色、召唤物与球所在的层，
## 因此不会撞墙、球门或屏障，飞行固定时间后消失。
## 穿透命中多个目标时每个目标只结算一次：敌方目标受到轻攻击并按实际伤害吸血，
## 球沿飞行方向击飞一次并继续飞行；队友、己方召唤物与跳跃空中角色不受影响。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BODY_COLOR := Color(0.42, 0.2, 0.58, 0.95)
const OUTLINE_COLOR := Color(0.82, 0.62, 1.0, 0.95)

var owner_unit: Unit
var source_slot := -1
var direction := Vector2.RIGHT
var speed := 360.0
var lifetime := 1.1
var projectile_length := 64.0
var projectile_width := 26.0
var damage := 0.0
var knockback_speed := 0.0
var knockback_duration := 0.2
var ball_kick_speed := 0.0
## 吸血比例：按对敌方实际造成的伤害比例回复施放者生命。
var lifesteal_ratio := 0.0

var _elapsed := 0.0
var _hit_targets := {}
var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	collision_layer = 0
	# 只检测球（层 2）与角色/召唤物（层 4）；墙壁（层 1）与屏障（层 8）不在掩码内。
	collision_mask = 2 | 4
	monitoring = true
	rotation = direction.angle()
	var shape_node := CollisionShape2D.new()
	var rectangle := RectangleShape2D.new()
	rectangle.size = Vector2(maxf(projectile_length, 2.0), maxf(projectile_width, 2.0))
	shape_node.shape = rectangle
	add_child(shape_node)
	body_entered.connect(_on_body_entered)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _consumed:
		return
	var step := maxf(delta, 0.0)
	global_position += direction * maxf(speed, 0.0) * step
	_elapsed += step
	if _elapsed >= maxf(lifetime, 0.0):
		_consume()


func _on_body_entered(body: Node) -> void:
	if _consumed or body == null or body == owner_unit:
		return

	if body is Unit:
		var target := body as Unit
		if owner_unit == null or not is_instance_valid(owner_unit):
			return
		if target.team == owner_unit.team or target.is_invulnerable():
			return
		if _hit_targets.has(target.get_instance_id()):
			return
		_hit_targets[target.get_instance_id()] = true
		var health_before := target.get_health()
		target.take_light_hit(
			damage, direction, knockback_speed, knockback_duration, owner_unit)
		_apply_lifesteal(health_before - target.get_health())
		return

	if body is SkillTurret:
		var turret := body as SkillTurret
		if owner_unit == null or not is_instance_valid(owner_unit):
			return
		if turret.team == owner_unit.team or not turret.is_alive():
			return
		if _hit_targets.has(turret.get_instance_id()):
			return
		_hit_targets[turret.get_instance_id()] = true
		var turret_health_before := turret.health
		turret.take_light_hit(
			damage, direction, knockback_speed, knockback_duration)
		_apply_lifesteal(turret_health_before - turret.health)
		return

	if body is Ball:
		var ball := body as Ball
		if _hit_targets.has(ball.get_instance_id()):
			return
		_hit_targets[ball.get_instance_id()] = true
		ball.redirect(maxf(ball_kick_speed, 0.0), direction, owner_unit if is_instance_valid(owner_unit) else null)
		return


## 按本次实际造成的伤害回复施放者生命。
func _apply_lifesteal(actual_damage: float) -> void:
	if actual_damage <= 0.0 or lifesteal_ratio <= 0.0:
		return
	if owner_unit == null or not is_instance_valid(owner_unit):
		return
	owner_unit.heal(actual_damage * lifesteal_ratio)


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
	var half_length := maxf(projectile_length, 2.0) * 0.5
	var half_width := maxf(projectile_width, 2.0) * 0.5
	var rect := Rect2(-half_length, -half_width, half_length * 2.0, half_width * 2.0)
	draw_rect(rect, Color(BODY_COLOR, 0.16))
	draw_rect(rect, Color(OUTLINE_COLOR, 0.55), false, 1.2, true)
	draw_line(
		Vector2(half_length, -half_width), Vector2(half_length, half_width),
		OUTLINE_COLOR, 2.0, true)
	var count := 4
	for index in range(count):
		var ratio := 0.0 if count <= 1 else float(index) / float(count - 1)
		var x := lerpf(-half_length * 0.65, half_length * 0.55, ratio)
		var wing := half_width * 0.55
		var y_offset := sin(_elapsed * 18.0 + float(index) * 1.7) * half_width * 0.18
		draw_colored_polygon(PackedVector2Array([
			Vector2(x - 4.0, y_offset),
			Vector2(x, y_offset - wing),
			Vector2(x + 4.0, y_offset),
			Vector2(x, y_offset + wing),
		]), Color(BODY_COLOR, 0.9))
