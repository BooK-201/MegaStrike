class_name WindBombSkill
extends Skill

## 风弹：向瞄准方向发射一个圆形投射物；击中敌方角色、敌方召唤物、球或任何墙壁与屏障时爆炸，
## 以命中点为中心产生一次圆形轻攻击，范围内的敌方目标与球都沿“命中点 → 目标”的方向受击或击飞。
## 飞到最大距离仍未命中时直接消失，不触发爆炸。

@export_group("风弹")
## 风弹飞行速度，单位：像素/秒。
@export var projectile_speed: float = 330.0
## 最大飞行距离，单位：像素。
@export var max_distance: float = 420.0
## 圆形投射物半径，单位：像素。
@export var projectile_radius: float = 7.0
## 命中触发后的圆形范围半径，单位：像素。
@export var explosion_radius: float = 56.0
## 轻攻击在目标没有生命值时的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.2
## 命中爆炸范围亮显持续时间，单位：秒。
@export var visual_duration: float = 0.22


func _init() -> void:
	knockback_multiplier = 1.43


## 生成风弹投射物并立即开始冷却。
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

	var bomb := SkillWindBomb.new()
	bomb.name = "SkillWindBomb"
	bomb.owner_unit = unit
	bomb.source_slot = slot
	bomb.direction = launch_direction
	bomb.speed = maxf(projectile_speed, 0.0)
	bomb.max_distance = maxf(max_distance, 0.0)
	bomb.radius = maxf(projectile_radius, 1.0)
	bomb.explosion_radius = maxf(explosion_radius, 0.0)
	bomb.damage = maxf(get_damage(unit), 0.0)
	bomb.knockback_speed = maxf(get_knockback_speed(unit), 0.0)
	bomb.knockback_duration = maxf(knockback_duration, 0.0)
	bomb.ball_kick_speed = maxf(get_ball_kick_speed(unit), 0.0)
	bomb.visual_duration = maxf(visual_duration, 0.0)
	field.add_child(bomb)
	bomb.global_position = unit.global_position + launch_direction * (
		unit.get_body_radius() + bomb.radius + 1.0)
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 供 AI 与玩家预览读取的最大飞行距离。
func get_max_travel_distance() -> float:
	return maxf(max_distance, 0.0)
