class_name SkillMissile
extends Area2D

## 飞弹投射物：由 MissileSkill 生成并配置参数。
## 命中角色时按轻攻击处理：目标有生命值只扣血，没有生命值（含这一下打到 0）时才击退。
## 命中球时把球沿飞行方向击飞；命中其他实体（墙、球门、屏障）后消失。
## 队友与跳跃空中的角色不会被命中，飞弹会继续飞行。

## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const RADIUS := 5.0
const BODY_COLOR := Color(1.0, 0.55, 0.15, 1.0)
const TRAIL_COLOR := Color(1.0, 0.9, 0.55, 0.65)

## 施放者与来源技能栏位；用于跳过自身命中以及调试切换技能时按栏位清理。
var owner_unit: Unit
var source_slot := -1
## 飞行方向与速度。
var direction := Vector2.RIGHT
var speed := 0.0
## 最大飞行距离与已飞行距离。
var max_distance := 0.0
var _travelled := 0.0
## 命中角色时的轻攻击参数（目标没有生命值时的击退速度与持续时间）。
var damage := 0.0
var knockback_speed := 0.0
var knockback_duration := 0.0
## 命中球时赋予球的速度。
var ball_kick_speed := 0.0

var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	body_entered.connect(_on_body_entered)
	queue_redraw()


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
		if owner_unit != null and target.team == owner_unit.team:
			return
		if target.is_invulnerable():
			return
		target.take_light_hit(damage, direction, knockback_speed, knockback_duration, owner_unit)
		_consume()
		return

	if body is Ball:
		(body as Ball).redirect(ball_kick_speed, direction, owner_unit)
		_consume()
		return

	if body is SkillTurret:
		var turret := body as SkillTurret
		if owner_unit != null and turret.team == owner_unit.team:
			return
		if not turret.is_alive():
			return
		turret.take_light_hit(damage, direction, knockback_speed, knockback_duration)
		_consume()
		return
	_consume()


## 命中或到达最大距离后消失。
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


func _draw() -> void:
	draw_line(Vector2.ZERO, -direction * 12.0, TRAIL_COLOR, 2.0, true)
	draw_circle(Vector2.ZERO, RADIUS, BODY_COLOR)


func get_perspective_visual_state() -> Dictionary:
	return {
		"kind": "orb",
		"radius": RADIUS,
		"body_color": BODY_COLOR,
		"trail_color": TRAIL_COLOR,
		"trail_length": 12.0,
		"trail_width": 2.0,
		"direction": direction,
	}
