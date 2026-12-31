class_name SkillWindBomb
extends Area2D

## 风弹圆形投射物：由 WindBombSkill 生成并配置参数。
## 碰到任何墙壁、屏障、敌方角色、敌方召唤物或球时，在命中点产生圆形范围轻攻击然后消失；
## 范围内每个敌方角色、敌方召唤物和球只结算一次，受击方向从命中点指向目标（径向）。
## 队友、己方召唤物与跳跃空中的角色不触发爆炸，投射物继续飞行；达到最大距离无命中时直接消失。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BODY_COLOR := Color(0.55, 0.9, 0.78, 0.95)
const TRAIL_COLOR := Color(0.8, 1.0, 0.92, 0.6)
const BLAST_COLOR := Color(0.55, 0.95, 0.8, 0.9)

var owner_unit: Unit
var source_slot := -1
var direction := Vector2.RIGHT
var speed := 330.0
var max_distance := 420.0
var radius := 7.0
var explosion_radius := 56.0
var damage := 0.0
var knockback_speed := 0.0
var ball_kick_speed := 0.0
var visual_duration := 0.22

var _travelled := 0.0
var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(Skill.REFLECTABLE_PROJECTILE_GROUP)
	collision_layer = 0
	# 命中墙壁（层 1）、球（层 2）、角色/召唤物（层 4）与屏障（层 8）都会触发爆炸。
	collision_mask = 15
	monitoring = true
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = maxf(radius, 1.0)
	shape_node.shape = circle
	add_child(shape_node)
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if _consumed:
		return
	var step := maxf(speed, 0.0) * maxf(delta, 0.0)
	global_position += direction * step
	_travelled += step
	if max_distance > 0.0 and _travelled >= max_distance:
		_consume()


func _on_body_entered(body: Node) -> void:
	if _consumed or body == null or body == owner_unit:
		return

	if body is Unit:
		var target := body as Unit
		if not target.is_frozen_state():
			if owner_unit == null or target.team == owner_unit.team or target.is_invulnerable():
				return
		_explode()
		return

	if body is SkillTurret:
		var turret := body as SkillTurret
		if owner_unit == null or turret.team == owner_unit.team or not turret.is_alive():
			return
		_explode()
		return

	if body is Ball:
		_explode()
		return

	# 墙壁、球门、屏障与弹力墙等其他碰撞体都会触发爆炸。
	_explode()


## 在命中点结算圆形轻攻击：角色与召唤物沿“命中点 → 目标”方向受到轻攻击，球沿同一径向方向击飞。
func _explode() -> void:
	if _consumed:
		return
	var blast_center := global_position
	var field := get_parent()
	var source := owner_unit if is_instance_valid(owner_unit) else null
	var fallback_direction := direction.normalized() if not direction.is_zero_approx() else Vector2.RIGHT
	var blast_radius := maxf(explosion_radius, 0.0)

	if source != null:
		var source_team := source.team
		for node in get_tree().get_nodes_in_group(Unit.GROUP_NAME):
			var target := node as Unit
			if target == null or target.team == source_team or target.is_invulnerable():
				continue
			if target.is_frozen_state():
				continue
			var offset := target.global_position - blast_center
			if offset.length() > blast_radius + target.get_body_radius():
				continue
			var radial := offset.normalized() if not offset.is_zero_approx() else fallback_direction
			target.take_light_hit(damage, radial, knockback_speed, source)

		for node in get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
			var turret := node as SkillTurret
			if turret == null or turret.team == source_team or not turret.is_alive():
				continue
			var turret_offset := turret.global_position - blast_center
			if turret_offset.length() > blast_radius + turret.get_body_radius():
				continue
			var turret_radial := (
				turret_offset.normalized() if not turret_offset.is_zero_approx()
				else fallback_direction)
			turret.take_light_hit(damage, turret_radial, knockback_speed)

		for ball in BallLike.collect(get_tree()):
			var ball_offset := ball.global_position - blast_center
			if ball_offset.length() > blast_radius + BallLike.get_radius(ball):
				continue
			var ball_radial := (
				ball_offset.normalized() if not ball_offset.is_zero_approx()
				else fallback_direction)
			BallLike.redirect(ball, maxf(ball_kick_speed, 0.0), ball_radial, source)

		if field != null:
			var visual := SkillAreaVisual.new()
			visual.owner_unit = source
			visual.source_slot = source_slot
			visual.radius = blast_radius
			visual.duration = maxf(visual_duration, 0.0)
			visual.color = BLAST_COLOR
			field.add_child(visual)
			visual.global_position = blast_center

	_consume()


## 反射力场判定力场范围时附加的投射物半径。
func get_reflect_radius() -> float:
	return maxf(radius, 1.0)


## 被反射力场反弹（D-250）：沿原路反向、改为新施放者的投射物，并重置已飞行距离。
func reflect_projectile(new_owner: Unit) -> void:
	if _consumed or new_owner == null or not is_instance_valid(new_owner):
		return
	owner_unit = new_owner
	source_slot = -1
	direction = -direction if not direction.is_zero_approx() else Vector2.RIGHT
	_travelled = 0.0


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
		"kind": "orb",
		"radius": maxf(radius, 0.0),
		"body_color": BODY_COLOR,
		"trail_color": TRAIL_COLOR,
		"trail_length": 12.0,
		"trail_width": 2.0,
		"direction": direction,
	}
