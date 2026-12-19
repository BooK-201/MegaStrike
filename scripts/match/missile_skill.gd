class_name MissileSkill
extends Skill

## 飞弹：向前发射一枚投射物，命中角色时按轻攻击造成伤害，只有目标没有生命值（含这一下打到 0）时才击退；命中球时把球击飞。
## 投射物在命中第一个有效目标或地形后消失。

const MISSILE_SCENE: PackedScene = preload("res://scenes/match/skill_missile.tscn")

@export_group("飞弹")
## 投射物飞行速度，单位：像素/秒。
@export var projectile_speed: float = 420.0
## 最大飞行距离，单位：像素；到达后消失。
@export var max_distance: float = 600.0
## 命中角色时造成的伤害。
@export var damage: float = 22.0
## 轻攻击在目标没有生命值时的击退速度，单位：像素/秒。
@export var knockback_speed: float = 240.0
## 轻攻击在目标没有生命值时的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.22
## 命中球时赋予球的击飞速度，单位：像素/秒。
@export var ball_kick_speed: float = 320.0


## 生成飞弹并立即开始冷却。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var launch_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if launch_direction.is_zero_approx():
		return false

	var field := unit.get_parent()
	if field == null:
		return false

	var missile := MISSILE_SCENE.instantiate() as SkillMissile
	if missile == null:
		return false

	missile.owner_unit = unit
	missile.source_slot = slot
	missile.direction = launch_direction
	missile.speed = maxf(projectile_speed, 0.0)
	missile.max_distance = maxf(max_distance, 0.0)
	missile.damage = maxf(damage, 0.0)
	missile.knockback_speed = maxf(knockback_speed, 0.0)
	missile.knockback_duration = maxf(knockback_duration, 0.0)
	missile.ball_kick_speed = maxf(ball_kick_speed, 0.0)

	field.add_child(missile)
	missile.global_position = unit.global_position
	unit.start_skill_cooldown(slot, cooldown)
	return true
