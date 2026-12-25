class_name BatSwarmSkill
extends Skill

## 蝙蝠群：向瞄准方向发射一群蝙蝠，形成穿透轻攻击矩形。
## 矩形不被墙壁与屏障阻挡，飞行固定时间后消失；沿途每个敌方角色、敌方召唤物和球只结算一次。
## 命中敌方目标时按实际造成的伤害比例回复施放者生命（吸血词条对应 lifesteal_ratio）。

@export_group("蝙蝠群")
## 蝙蝠群飞行速度，单位：像素/秒。
@export var projectile_speed: float = 360.0
## 蝙蝠群存在时间，单位：秒；到达后消失。
@export var lifetime: float = 1.1
## 穿透矩形的长度与宽度，单位：像素。
@export var projectile_length: float = 64.0
@export var projectile_width: float = 26.0
## 轻攻击在目标没有生命值时的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.2


func _init() -> void:
	knockback_multiplier = 1.43
	lifesteal_ratio = 0.5


## 生成穿透矩形蝙蝠群并立即开始冷却。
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

	var swarm := SkillBatSwarm.new()
	swarm.name = "SkillBatSwarm"
	swarm.owner_unit = unit
	swarm.source_slot = slot
	swarm.direction = launch_direction
	swarm.speed = maxf(projectile_speed, 0.0)
	swarm.lifetime = maxf(lifetime, 0.0)
	swarm.projectile_length = maxf(projectile_length, 2.0)
	swarm.projectile_width = maxf(projectile_width, 2.0)
	swarm.damage = maxf(get_damage(unit), 0.0)
	swarm.knockback_speed = maxf(get_knockback_speed(unit), 0.0)
	swarm.knockback_duration = maxf(knockback_duration, 0.0)
	swarm.ball_kick_speed = maxf(get_ball_kick_speed(unit), 0.0)
	swarm.lifesteal_ratio = clampf(lifesteal_ratio, 0.0, 1.0)
	field.add_child(swarm)
	swarm.global_position = unit.global_position + launch_direction * (
		unit.get_body_radius() + swarm.projectile_length * 0.5)
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 供 AI 与玩家预览读取的最大飞行距离。
func get_max_travel_distance() -> float:
	return maxf(projectile_speed, 0.0) * maxf(lifetime, 0.0)
