class_name LightningStrikeSkill
extends Skill

## 闪电冲击：发射一道长方形闪电投射物。
## 首次命中敌方角色或炮台时，沿飞行方向对直接目标造成重攻击；
## 再以直接命中点为中心，对周围其他敌方目标造成轻攻击，方向由直接目标指向各目标。
## 墙、球门等非角色碰撞只会消耗投射物，不会触发连锁。

@export_group("闪电冲击")
## 闪电飞行速度，单位：像素/秒。
@export var projectile_speed: float = 520.0
## 投射物最大飞行距离，单位：像素。
@export var max_distance: float = 420.0
## 长方形弹体沿飞行方向的长度与垂直宽度，单位：像素。
@export var projectile_length: float = 34.0
@export var projectile_width: float = 16.0
## 以直接命中目标为中心的连锁半径，单位：像素；目标边缘接触范围边缘也算命中。
@export var chain_radius: float = 88.0
## 重攻击与致命轻攻击的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.28
## 连锁范围亮显持续时间，单位：秒。
@export var chain_visual_duration: float = 0.22


func _init() -> void:
	knockback_multiplier = 3.8


## 生成纯代码长方形投射物；冷却在成功生成后开始。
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

	var lightning := SkillLightningStrike.new()
	lightning.name = "SkillLightningStrike"
	lightning.owner_unit = unit
	lightning.source_slot = slot
	lightning.direction = launch_direction
	lightning.speed = maxf(projectile_speed, 0.0)
	lightning.max_distance = maxf(max_distance, 0.0)
	lightning.projectile_length = maxf(projectile_length, 2.0)
	lightning.projectile_width = maxf(projectile_width, 2.0)
	lightning.chain_radius = maxf(chain_radius, 0.0)
	lightning.damage = maxf(get_damage(unit), 0.0)
	lightning.knockback_speed = maxf(get_knockback_speed(unit), 0.0)
	lightning.knockback_duration = maxf(knockback_duration, 0.0)
	lightning.ball_kick_speed = maxf(get_ball_kick_speed(unit), 0.0)
	lightning.chain_visual_duration = maxf(chain_visual_duration, 0.0)
	field.add_child(lightning)
	lightning.global_position = unit.global_position + launch_direction * (
		unit.get_body_radius() + lightning.projectile_length * 0.5)
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 供 AI 与玩家预览读取的最大飞行距离。
func get_max_travel_distance() -> float:
	return maxf(max_distance, 0.0)
