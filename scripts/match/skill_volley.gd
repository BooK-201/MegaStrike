class_name SkillVolley
extends Node2D

## 连射的发射器：按固定方向逐枚生成小飞弹，方向在创建后不再改变。
## 参数由 VolleySkill 写入；重新开球或调试切换时由球场的效果清理移除。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const MISSILE_SCENE: PackedScene = preload("res://scenes/match/skill_missile.tscn")

## 施放者与来源技能栏位；用于调试切换技能时按栏位清理。
var owner_unit: Unit
var source_slot := -1
## 固定发射方向。
var direction := Vector2.RIGHT
## 发射数量、间隔与单枚飞弹参数。
var shot_count := 6
var shot_interval := 0.1
var projectile_speed := 0.0
var max_distance := 0.0
var damage := 0.0
var knockback_speed := 0.0
var knockback_duration := 0.0
var ball_kick_speed := 0.0

var _shots_left := 0
var _timer := 0.0
var _dismissed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	_shots_left = maxi(shot_count, 0)
	_timer = 0.0
	if _shots_left <= 0:
		_finish()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return

	_timer -= delta
	while _shots_left > 0 and _timer <= 0.0:
		if not _fire_shot():
			_finish()
			return
		_shots_left -= 1
		_timer += maxf(shot_interval, 0.0)

	if _shots_left <= 0:
		_finish()


## 生成一枚小飞弹；施放者已失效时返回 false。
func _fire_shot() -> bool:
	if owner_unit == null or not is_instance_valid(owner_unit):
		return false
	var field := get_parent()
	if field == null:
		return false
	var missile := MISSILE_SCENE.instantiate() as SkillMissile
	if missile == null:
		return false

	missile.owner_unit = owner_unit
	missile.source_slot = source_slot
	missile.direction = direction
	missile.speed = maxf(projectile_speed, 0.0)
	missile.max_distance = maxf(max_distance, 0.0)
	missile.damage = maxf(damage, 0.0)
	missile.knockback_speed = maxf(knockback_speed, 0.0)
	missile.knockback_duration = maxf(knockback_duration, 0.0)
	missile.ball_kick_speed = maxf(ball_kick_speed, 0.0)
	field.add_child(missile)
	missile.global_position = owner_unit.global_position
	return true


## 全部发射完毕后清理发射器自身。
func _finish() -> void:
	if _dismissed:
		return
	_dismissed = true
	set_physics_process(false)
	queue_free()


## 由球场或调试切换清理：停止后续发射并消失。
func dismiss() -> void:
	_finish()
