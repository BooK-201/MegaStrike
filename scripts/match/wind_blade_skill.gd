class_name WindBladeSkill
extends Skill

## 风刃：向前方发射可穿透多个敌方角色与球的轻攻击风刃，会被墙、球门或屏障阻挡。
## 命中球时沿飞行方向把球击飞，风刃继续飞行且只结算一次。

@export_group("风刃")
## 风刃飞行速度、最大距离与命中半径。
@export var projectile_speed: float = 360.0
@export var max_distance: float = 380.0
@export var projectile_radius: float = 7.0
## 目标无生命值时的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.2


func _init() -> void:
	knockback_multiplier = 1.43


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
	var blade := SkillWindBlade.new()
	blade.name = "SkillWindBlade"
	blade.owner_unit = unit
	blade.source_slot = slot
	blade.direction = launch_direction
	blade.speed = maxf(projectile_speed, 0.0)
	blade.max_distance = maxf(max_distance, 0.0)
	blade.radius = maxf(projectile_radius, 1.0)
	blade.damage = maxf(get_damage(unit), 0.0)
	blade.knockback_speed = maxf(get_knockback_speed(unit), 0.0)
	blade.knockback_duration = maxf(knockback_duration, 0.0)
	blade.ball_kick_speed = maxf(get_ball_kick_speed(unit), 0.0)
	field.add_child(blade)
	blade.global_position = unit.global_position + launch_direction * (unit.get_body_radius() + blade.radius + 2.0)
	unit.start_skill_cooldown(slot, cooldown)
	return true


func get_max_travel_distance() -> float:
	return maxf(max_distance, 0.0)
