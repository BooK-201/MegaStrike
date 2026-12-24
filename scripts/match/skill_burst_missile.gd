class_name SkillBurstMissile
extends Area2D

## 爆裂飞弹投射物：由 BurstMissileSkill 生成并配置参数。
## 命中墙、球门、屏障、敌方角色、敌方召唤物或球时，在命中点产生一次小型重攻击爆炸并消失。
## 队友、己方召唤物与跳跃空中的角色不会被命中，投射物会继续飞行。

## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const RADIUS := 15.0
const BODY_COLOR := Color(1.0, 0.35, 0.25, 1.0)
const TRAIL_COLOR := Color(1.0, 0.75, 0.45, 0.65)

## 施放者与来源技能栏位；用于跳过自身命中以及调试切换技能时按栏位清理。
var owner_unit: Unit
var source_slot := -1
## 飞行方向与速度。
var direction := Vector2.RIGHT
var speed := 0.0
## 最大飞行距离与已飞行距离。
var max_distance := 0.0
var _travelled := 0.0
## 命中点爆炸的参数。
var explosion_radius := 0.0
var damage := 0.0
var knockback_speed := 0.0
var knockback_duration := 0.0
var ball_kick_speed := 0.0
var visual_duration := 0.2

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
		if owner_unit == null or target.team == owner_unit.team:
			return
		if target.is_invulnerable():
			return
	# 己方召唤物（炮台、史莱姆召唤物、礼花气球）不阻挡己方飞弹；敌方召唤物仍会引爆飞弹。
	if body is SkillTurret:
		var turret := body as SkillTurret
		if owner_unit == null or turret.team == owner_unit.team or not turret.is_alive():
			return

	_explode_at_hit_point()


## 在命中点结算爆炸并消失；爆炸位置取当前命中点，而不是施放者位置。
func _explode_at_hit_point() -> void:
	if _consumed:
		return

	var blast_point := global_position
	if owner_unit != null and is_instance_valid(owner_unit):
		SkillArea.apply_blast(
			owner_unit, blast_point, explosion_radius, damage, knockback_speed,
			knockback_duration, ball_kick_speed)

		var field := get_parent()
		if field != null:
			var visual := SkillAreaVisual.new()
			visual.owner_unit = owner_unit
			visual.source_slot = source_slot
			visual.radius = maxf(explosion_radius, 0.0)
			visual.duration = maxf(visual_duration, 0.0)
			visual.color = BODY_COLOR
			field.add_child(visual)
			visual.global_position = blast_point

	_consume()


## 引爆、命中或到达最大距离后消失。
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
