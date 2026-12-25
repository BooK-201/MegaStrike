class_name SkillLightningStrike
extends Area2D

## 闪电冲击的长方形 Area2D 投射物：命中首个有效敌方目标后消耗并结算周围连锁。
## 队友与跳跃空中目标不阻挡飞行；墙、球门、屏障和球会将其消耗。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BODY_COLOR := Color(0.48, 0.82, 1.0, 0.92)
const CORE_COLOR := Color(0.94, 0.99, 1.0, 0.98)

var owner_unit: Unit
var source_slot := -1
var direction := Vector2.RIGHT
var speed := 520.0
var max_distance := 420.0
var projectile_length := 34.0
var projectile_width := 16.0
var chain_radius := 88.0
var damage := 1.0
var knockback_speed := 1.0
var knockback_duration := 0.28
var ball_kick_speed := 0.0
var chain_visual_duration := 0.22

var _travelled := 0.0
var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	collision_layer = 0
	collision_mask = 15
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
	var step := maxf(speed, 0.0) * delta
	global_position += direction * step
	_travelled += step
	if max_distance > 0.0 and _travelled >= max_distance:
		_consume()


func _on_body_entered(body: Node) -> void:
	if _consumed or body == null or body == owner_unit:
		return

	if body is Unit:
		var target := body as Unit
		if not is_instance_valid(owner_unit) or target.team == owner_unit.team or target.is_invulnerable():
			return
		var source := owner_unit if is_instance_valid(owner_unit) else null
		target.take_heavy_hit(
			damage, direction, knockback_speed, knockback_duration, source)
		_apply_chain(target.global_position, target)
		_spawn_chain_visual(target.global_position)
		_consume()
		return

	if body is SkillTurret:
		var turret := body as SkillTurret
		if not is_instance_valid(owner_unit) or turret.team == owner_unit.team or not turret.is_alive():
			return
		turret.take_heavy_hit(damage, direction, knockback_speed, knockback_duration)
		_apply_chain(turret.global_position, turret)
		_spawn_chain_visual(turret.global_position)
		_consume()
		return

	if body is Ball:
		var ball := body as Ball
		var source := owner_unit if is_instance_valid(owner_unit) else null
		ball.redirect(maxf(ball_kick_speed, 0.0), direction, source)
		_consume()
		return

	# 墙、球门、屏障等不属于可攻击目标：只消耗闪电，不造成伤害或连锁。
	_consume()


## 对直接命中点周围的其他敌方角色、炮台与球各结算一次轻攻击。
## 每个目标的方向都从直接命中目标指向该目标，而不是沿用投射物飞行方向。
func _apply_chain(origin: Vector2, primary: Node) -> void:
	var source := owner_unit if is_instance_valid(owner_unit) else null
	var source_team := owner_unit.team if is_instance_valid(owner_unit) else -1

	if source_team >= 0:
		for node in get_tree().get_nodes_in_group(Unit.GROUP_NAME):
			var target := node as Unit
			if target == null or target == primary or target.team == source_team or target.is_invulnerable():
				continue
			var offset := target.global_position - origin
			if offset.length() > chain_radius + target.get_body_radius():
				continue
			var hit_direction := offset.normalized() if not offset.is_zero_approx() else direction
			target.take_light_hit(
				damage, hit_direction, knockback_speed, knockback_duration, source)

		for node in get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
			var turret := node as SkillTurret
			if turret == null or turret == primary or turret.team == source_team or not turret.is_alive():
				continue
			var turret_offset := turret.global_position - origin
			if turret_offset.length() > chain_radius + turret.get_body_radius():
				continue
			var turret_direction := turret_offset.normalized() if not turret_offset.is_zero_approx() else direction
			turret.take_light_hit(
				damage, turret_direction, knockback_speed, knockback_duration)

	var balls := get_tree().get_nodes_in_group(Ball.GROUP_NAME)
	for node in balls:
		var ball := node as Ball
		if ball == null:
			continue
		var ball_offset := ball.global_position - origin
		if ball_offset.length() > chain_radius + ball.get_radius():
			continue
		var ball_direction := ball_offset.normalized() if not ball_offset.is_zero_approx() else direction
		ball.redirect(maxf(ball_kick_speed, 0.0), ball_direction, source)


## 在球场层生成固定于命中点的连锁范围亮显，不跟随投射物消失。
func _spawn_chain_visual(origin: Vector2) -> void:
	var field := get_parent()
	if field == null:
		return
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = owner_unit if is_instance_valid(owner_unit) else null
	visual.source_slot = source_slot
	visual.shape = SkillTelegraphVisual.Shape.CIRCLE
	visual.radius = maxf(chain_radius, 0.0)
	visual.windup_time = 0.0
	visual.impact_duration = maxf(chain_visual_duration, 0.0)
	field.add_child(visual)
	visual.global_position = origin
	visual.begin_impact()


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
	draw_rect(
		Rect2(-half_length, -half_width, half_length * 2.0, half_width * 2.0),
		Color(BODY_COLOR, 0.16))
	var points := PackedVector2Array()
	var segments := 6
	for index in range(segments + 1):
		var ratio := float(index) / float(segments)
		var x := lerpf(-half_length, half_length, ratio)
		var y := 0.0 if index == 0 or index == segments else (
			-half_width * 0.55 if index % 2 == 0 else half_width * 0.55)
		points.append(Vector2(x, y))
	draw_polyline(points, BODY_COLOR, maxf(projectile_width * 0.34, 1.5), true)
	draw_polyline(points, CORE_COLOR, maxf(projectile_width * 0.14, 0.8), true)
