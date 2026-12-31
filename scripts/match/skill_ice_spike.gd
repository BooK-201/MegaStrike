class_name SkillIceSpike
extends Area2D

## 冰锥：命中首个阻挡物即消失的小型重攻击射弹；命中敌方角色时造成伤害、击退并附加冰冻，
## 命中球时沿飞行方向击飞球；两者都会消耗该枚冰锥。
## 由 SkillIceSpikeVolley 生成并配置参数，不计入角色的普通击球。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BODY_COLOR := Color(0.52, 0.84, 1.0, 1.0)
const OUTLINE_COLOR := Color(0.88, 0.97, 1.0, 0.95)

var owner_unit: Unit
var source_slot := -1
var direction := Vector2.RIGHT
var speed := 300.0
var max_distance := 260.0
var radius := 5.0
var damage := 14.0
var knockback_speed := 220.0
## 重攻击命中球时赋予球的击飞速度，方向沿飞行方向。
var ball_kick_speed := 0.0
var freeze_duration := 1.0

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
	var circle := CircleShape2D.new()
	circle.radius = maxf(radius, 1.0)
	shape_node.shape = circle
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
			# 冰冻状态被视为球：沿飞行方向击飞并消耗冰锥。
			target.redirect_as_ball(maxf(ball_kick_speed, 0.0), direction, owner_unit)
			_consume()
			return
		if owner_unit != null and target.team == owner_unit.team:
			return
		if target.is_invulnerable():
			return
		target.take_heavy_hit(damage, direction, knockback_speed, owner_unit)
		target.apply_chill(freeze_duration)
		_consume()
		return
	if body is SkillTurret:
		var turret := body as SkillTurret
		if owner_unit != null and turret.team == owner_unit.team:
			return
		if not turret.is_alive():
			return
		turret.take_heavy_hit(damage, direction, knockback_speed)
		_consume()
		return
	if body is Ball:
		(body as Ball).redirect(maxf(ball_kick_speed, 0.0), direction, owner_unit)
		_consume()
		return
	# 冰锥无法穿透：墙、球门与屏障都会让它消失。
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
	var half_length := maxf(radius * 1.7, 4.0)
	var half_width := maxf(radius * 0.75, 2.5)
	return {
		"kind": "spike",
		"length": half_length * 2.0,
		"width": half_width * 2.0,
		"body_color": BODY_COLOR,
		"outline_color": OUTLINE_COLOR,
		"direction": direction,
	}
