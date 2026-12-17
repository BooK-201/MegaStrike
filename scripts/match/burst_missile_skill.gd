class_name BurstMissileSkill
extends Skill

## 爆裂飞弹：向前发射一枚独立配置的飞弹；命中墙、角色或球时在命中点产生一次小型重攻击爆炸。
## 飞弹的数值由本技能自己的参数决定，与“飞弹”技能无关。

const MISSILE_SCENE: PackedScene = preload("res://scenes/match/skill_burst_missile.tscn")

@export_group("爆裂飞弹")
## 投射物飞行速度，单位：像素/秒。
@export var projectile_speed: float = 380.0
## 最大飞行距离，单位：像素；到达后消失。
@export var max_distance: float = 520.0
## 命中点爆炸半径，单位：像素。
@export var explosion_radius: float = 54.0
## 爆炸命中角色时造成的伤害。
@export var damage: float = 14.0
## 爆炸重攻击的击退速度，单位：像素/秒。
@export var knockback_speed: float = 220.0
## 爆炸重攻击的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.22
## 爆炸命中球时赋予球的击飞速度，单位：像素/秒。
@export var ball_kick_speed: float = 260.0
## 爆炸范围视觉的持续时间，单位：秒。
@export var visual_duration: float = 0.2


## 生成爆裂飞弹并立即开始冷却。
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

	var missile := MISSILE_SCENE.instantiate() as SkillBurstMissile
	if missile == null:
		return false

	missile.owner_unit = unit
	missile.source_slot = slot
	missile.direction = launch_direction
	missile.speed = maxf(projectile_speed, 0.0)
	missile.max_distance = maxf(max_distance, 0.0)
	missile.explosion_radius = maxf(explosion_radius, 0.0)
	missile.damage = maxf(damage, 0.0)
	missile.knockback_speed = maxf(knockback_speed, 0.0)
	missile.knockback_duration = maxf(knockback_duration, 0.0)
	missile.ball_kick_speed = maxf(ball_kick_speed, 0.0)
	missile.visual_duration = maxf(visual_duration, 0.0)

	field.add_child(missile)
	missile.global_position = unit.global_position
	unit.start_skill_cooldown(slot, cooldown)
	return true
