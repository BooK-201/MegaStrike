class_name SkillBatSwarm
extends Area2D

## 蝙蝠群穿透轻攻击矩形：纯代码 Area2D + RectangleShape2D，只检测角色、召唤物与球所在的层，
## 因此不会撞墙、球门或屏障，飞行固定时间后消失。
## 穿透命中多个目标时每个目标只结算一次：敌方目标受到轻攻击并按实际伤害吸血，
## 球沿飞行方向击飞一次并继续飞行；队友、己方召唤物与跳跃空中角色不受影响。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BODY_COLOR := Color(0.42, 0.2, 0.58, 0.95)

var owner_unit: Unit
var source_slot := -1
var direction := Vector2.RIGHT
var speed := 360.0
var lifetime := 1.1
var projectile_length := 64.0
var projectile_width := 26.0
var damage := 0.0
var knockback_speed := 0.0
var ball_kick_speed := 0.0
## 吸血比例：按对敌方实际造成的伤害比例回复施放者生命。
var lifesteal_ratio := 0.0

var _elapsed := 0.0
var _hit_targets := {}
var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(Skill.REFLECTABLE_PROJECTILE_GROUP)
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
		if target.is_frozen_state():
			var frozen_id := target.get_instance_id()
			if _hit_targets.has(frozen_id):
				return
			_hit_targets[frozen_id] = true
			BallLike.redirect(
				target, maxf(ball_kick_speed, 0.0), direction,
				owner_unit if is_instance_valid(owner_unit) else null)
			return
		if owner_unit == null or not is_instance_valid(owner_unit):
			return
		if target.team == owner_unit.team or target.is_invulnerable():
			return
		if _hit_targets.has(target.get_instance_id()):
			return
		_hit_targets[target.get_instance_id()] = true
		var health_before := target.get_health()
		target.take_light_hit(damage, direction, knockback_speed, owner_unit)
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
		turret.take_light_hit(damage, direction, knockback_speed)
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


## 反射力场判定力场范围时附加的投射物半长。
func get_reflect_radius() -> float:
	return maxf(maxf(projectile_length, projectile_width) * 0.5, 1.0)


## 被反射力场反弹（D-250）：沿原路反向、改为新施放者的投射物，并重置飞行时间与命中记录。
func reflect_projectile(new_owner: Unit) -> void:
	if _consumed or new_owner == null or not is_instance_valid(new_owner):
		return
	owner_unit = new_owner
	source_slot = -1
	direction = -direction if not direction.is_zero_approx() else Vector2.RIGHT
	_elapsed = 0.0
	_hit_targets.clear()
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
		"height": maxf(projectile_width * 0.25, 1.0),
		"body_color": BODY_COLOR,
		"direction": direction,
	}
