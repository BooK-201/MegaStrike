class_name VolleySkill
extends Skill

## 连射：朝固定方向连续射出多枚小飞弹；方向在释放后不会改变。
## 每枚飞弹的数值由本技能自己的参数决定，与“飞弹”技能无关。

@export_group("连射")
## 连续发射的飞弹数量。
@export var shot_count: int = 6
## 相邻两枚飞弹的发射间隔，单位：秒。
@export var shot_interval: float = 0.1
## 单枚飞弹的飞行速度，单位：像素/秒。
@export var projectile_speed: float = 340.0
## 单枚飞弹的最大飞行距离，单位：像素。
@export var max_distance: float = 300.0
## 单枚飞弹命中角色时造成的伤害。
@export var damage: float = 8.0
## 单枚飞弹作为轻攻击、在目标没有生命值时的击退速度，单位：像素/秒。
@export var knockback_speed: float = 160.0
## 单枚飞弹作为轻攻击、在目标没有生命值时的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.15
## 单枚飞弹命中球时赋予球的击飞速度，单位：像素/秒。
@export var ball_kick_speed: float = 220.0


## 创建连射发射器并立即开始冷却。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var launch_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if launch_direction.is_zero_approx():
		return false
	if shot_count <= 0:
		return false

	var field := unit.get_parent()
	if field == null:
		return false

	var volley := SkillVolley.new()
	volley.name = "SkillVolley"
	volley.owner_unit = unit
	volley.source_slot = slot
	volley.direction = launch_direction
	volley.shot_count = shot_count
	volley.shot_interval = maxf(shot_interval, 0.0)
	volley.projectile_speed = maxf(projectile_speed, 0.0)
	volley.max_distance = maxf(max_distance, 0.0)
	volley.damage = maxf(damage, 0.0)
	volley.knockback_speed = maxf(knockback_speed, 0.0)
	volley.knockback_duration = maxf(knockback_duration, 0.0)
	volley.ball_kick_speed = maxf(ball_kick_speed, 0.0)

	field.add_child(volley)
	volley.global_position = unit.global_position
	unit.start_skill_cooldown(slot, cooldown)
	return true
