class_name SkillTurretProjectile
extends Area2D

## 炮台的慢速射弹：轻攻击。命中敌方角色时，目标有生命值只扣血、不施加击退；
## 目标没有生命值（含这一下打到 0）时才击退。命中球时以较低球速重定向。
## 命中墙体、屏障、球门或跳跃空中的角色时消失；不会命中己方单位与召唤者。

## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const RADIUS := 4.0
const BODY_COLOR := Color(1.0, 0.78, 0.3, 1.0)
const TRAIL_COLOR := Color(1.0, 0.92, 0.65, 0.6)

var owner_unit: Unit
var source_slot := -1
var team: int = Unit.TEAM_OWN
var direction := Vector2.RIGHT
var speed := 0.0
var max_distance := 0.0
var _travelled := 0.0
var damage := 0.0
var knockback_speed := 0.0
var ball_kick_speed := 0.0
var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(Skill.REFLECTABLE_PROJECTILE_GROUP)
	body_entered.connect(_on_body_entered)

func _physics_process(delta: float) -> void:
	if _consumed:
		return

	var step := speed * delta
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
			BallLike.redirect(target, maxf(ball_kick_speed, 0.0), direction, owner_unit)
			_consume()
			return
		if target.team == team or target.is_invulnerable():
			return
		target.take_light_hit(damage, direction, knockback_speed, owner_unit)
		_consume()
		return

	if body is Ball:
		var ball := body as Ball
		ball.redirect(maxf(ball_kick_speed, 0.0), direction, owner_unit)
		_consume()
		return

	# 炮台之间不互射（包括发射者自身）；墙、屏障、球门等实体会挡住射弹。
	if body is Node and (body as Node).is_in_group(&"turrets"):
		return
	_consume()


## 反射力场判定力场范围时附加的投射物半径。
func get_reflect_radius() -> float:
	return RADIUS


## 被反射力场反弹（D-250）：沿原路反向、改为新施放者的队伍与投射物，并重置已飞行距离。
func reflect_projectile(new_owner: Unit) -> void:
	if _consumed or new_owner == null or not is_instance_valid(new_owner):
		return
	owner_unit = new_owner
	team = new_owner.team
	source_slot = -1
	direction = -direction if not direction.is_zero_approx() else Vector2.RIGHT
	_travelled = 0.0


func _consume() -> void:
	if _consumed:
		return
	_consumed = true
	set_deferred("monitoring", false)
	queue_free()


## 由球场在重新开球时调用：立即停止并消失。
func dismiss() -> void:
	if _consumed:
		return
	_consumed = true
	set_physics_process(false)
	set_deferred("monitoring", false)
	queue_free()



## 透视表现只读状态；飞行位置与方向仍以 2D 物理实体为准。
func get_perspective_visual_state() -> Dictionary:
	return {
		"kind": "orb",
		"radius": RADIUS,
		"body_color": BODY_COLOR,
		"trail_color": TRAIL_COLOR,
		"trail_length": 8.0,
		"trail_width": 2.0,
		"direction": direction,
	}
