class_name SkillLightningStrike
extends Area2D

## 闪电冲击的长方形 Area2D 投射物：命中首个有效敌方目标或球后消耗并结算周围连锁。
## 直接命中敌人/炮台用投射物伤害，直接命中球用投射物球速击飞；
## 周围连锁轻攻击使用独立的连锁伤害与击退/击球参数。
## 队友与跳跃空中目标不阻挡飞行；墙、球门、屏障会将其消耗。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BODY_COLOR := Color(0.48, 0.82, 1.0, 0.92)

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
var ball_kick_speed := 0.0
## 连锁轻攻击独立使用的伤害、击退初速度与对球击飞初速。
var chain_damage := 1.0
var chain_knockback_speed := 1.0
var chain_ball_kick_speed := 0.0
var chain_visual_duration := 0.22

var _travelled := 0.0
var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(Skill.REFLECTABLE_PROJECTILE_GROUP)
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
		if target.is_frozen_state():
			var frozen_source := owner_unit if is_instance_valid(owner_unit) else null
			target.redirect_as_ball(maxf(ball_kick_speed, 0.0), direction, frozen_source)
			_apply_chain(target.global_position, target)
			_spawn_chain_visual(target.global_position)
			_consume()
			return
		if not is_instance_valid(owner_unit) or target.team == owner_unit.team or target.is_invulnerable():
			return
		var source := owner_unit if is_instance_valid(owner_unit) else null
		target.take_heavy_hit(damage, direction, knockback_speed, source)
		_apply_chain(target.global_position, target)
		_spawn_chain_visual(target.global_position)
		_consume()
		return

	if body is SkillTurret:
		var turret := body as SkillTurret
		if not is_instance_valid(owner_unit) or turret.team == owner_unit.team or not turret.is_alive():
			return
		turret.take_heavy_hit(damage, direction, knockback_speed)
		_apply_chain(turret.global_position, turret)
		_spawn_chain_visual(turret.global_position)
		_consume()
		return

	if body is Ball:
		var ball := body as Ball
		var source := owner_unit if is_instance_valid(owner_unit) else null
		ball.redirect(maxf(ball_kick_speed, 0.0), direction, source)
		_apply_chain(ball.global_position, ball)
		_spawn_chain_visual(ball.global_position)
		_consume()
		return

	# 墙、球门、屏障等不属于可攻击目标：只消耗闪电，不造成伤害或连锁。
	_consume()


## 对直接命中点周围的其他敌方角色、炮台与球各结算一次轻攻击。
## 连锁使用独立的 chain_damage / chain_knockback_speed / chain_ball_kick_speed；
## 每个目标的方向都从直接命中目标指向该目标，而不是沿用投射物飞行方向；直接命中的球不重复参与连锁。
func _apply_chain(origin: Vector2, primary: Node) -> void:
	var source := owner_unit if is_instance_valid(owner_unit) else null
	var source_team := owner_unit.team if is_instance_valid(owner_unit) else -1

	if source_team >= 0:
		for node in get_tree().get_nodes_in_group(Unit.GROUP_NAME):
			var target := node as Unit
			if target == null or target == primary or target.team == source_team or target.is_invulnerable():
				continue
			if target.is_frozen_state():
				continue
			var offset := target.global_position - origin
			if offset.length() > chain_radius + target.get_body_radius():
				continue
			var hit_direction := offset.normalized() if not offset.is_zero_approx() else direction
			target.take_light_hit(chain_damage, hit_direction, chain_knockback_speed, source)

		for node in get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
			var turret := node as SkillTurret
			if turret == null or turret == primary or turret.team == source_team or not turret.is_alive():
				continue
			var turret_offset := turret.global_position - origin
			if turret_offset.length() > chain_radius + turret.get_body_radius():
				continue
			var turret_direction := turret_offset.normalized() if not turret_offset.is_zero_approx() else direction
			turret.take_light_hit(chain_damage, turret_direction, chain_knockback_speed)

	for ball in BallLike.collect(get_tree()):
		if ball == primary:
			continue
		var ball_offset := ball.global_position - origin
		if ball_offset.length() > chain_radius + BallLike.get_radius(ball):
			continue
		var ball_direction := ball_offset.normalized() if not ball_offset.is_zero_approx() else direction
		if chain_ball_kick_speed > 0.0:
			BallLike.redirect(ball, chain_ball_kick_speed, ball_direction, source)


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


## 反射力场判定力场范围时附加的投射物半长。
func get_reflect_radius() -> float:
	return maxf(maxf(projectile_length, projectile_width) * 0.5, 1.0)


## 被反射力场反弹（D-250）：沿原路反向、改为新施放者的投射物，并重置已飞行距离。
func reflect_projectile(new_owner: Unit) -> void:
	if _consumed or new_owner == null or not is_instance_valid(new_owner):
		return
	owner_unit = new_owner
	source_slot = -1
	direction = -direction if not direction.is_zero_approx() else Vector2.RIGHT
	_travelled = 0.0
	rotation = direction.angle()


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


func get_perspective_visual_state() -> Dictionary:
	return {
		"kind": "box",
		"length": maxf(projectile_length, 2.0),
		"width": maxf(projectile_width, 2.0),
		"height": maxf(projectile_width * 0.34, 1.5),
		"body_color": BODY_COLOR,
		"direction": direction,
	}
