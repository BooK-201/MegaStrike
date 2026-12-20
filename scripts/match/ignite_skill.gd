class_name IgniteSkill
extends Skill

## 点火：发射逐渐减速的穿透轻攻击射弹，命中敌人后附加持续伤害与禁止呼吸回血的灼伤；
## 命中球时沿飞行方向把球击飞，射弹继续飞行且只结算一次。

@export_group("点火")
## 射弹初速、每秒减速量与最长有效飞行时间。
@export var projectile_speed: float = 57.5
## 与初速同比例下调，使射弹仍用完整的最长飞行时间渐减速并在之后淡出。
@export var deceleration: float = 15.0
@export var max_duration: float = 2.0
## 到达最长有效飞行时间后的淡出时长。
@export var fade_duration: float = 0.3
@export var projectile_radius: float = 6.5
## 直接命中的轻攻击伤害，及目标无生命值时的击退参数。
@export var damage: float = 6.0
@export var knockback_speed: float = 150.0
@export var knockback_duration: float = 0.15
## 轻攻击命中球时赋予球的击飞速度，单位：像素/秒。
@export var ball_kick_speed: float = 120.0
## 命中后的灼伤总时长、相邻结算间隔与每次伤害。
@export var burn_duration: float = 5.0
@export var burn_tick_interval: float = 0.5
@export var burn_damage: float = 1.5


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
	var ignite := SkillIgnite.new()
	ignite.name = "SkillIgnite"
	ignite.owner_unit = unit
	ignite.source_slot = slot
	ignite.direction = launch_direction
	ignite.speed = maxf(projectile_speed, 0.0)
	ignite.deceleration = maxf(deceleration, 0.0)
	ignite.max_duration = maxf(max_duration, 0.0)
	ignite.fade_duration = maxf(fade_duration, 0.0)
	ignite.radius = maxf(projectile_radius, 1.0)
	ignite.damage = maxf(damage, 0.0)
	ignite.knockback_speed = maxf(knockback_speed, 0.0)
	ignite.knockback_duration = maxf(knockback_duration, 0.0)
	ignite.ball_kick_speed = maxf(ball_kick_speed, 0.0)
	ignite.burn_duration = maxf(burn_duration, 0.0)
	ignite.burn_tick_interval = maxf(burn_tick_interval, 0.05)
	ignite.burn_damage = maxf(burn_damage, 0.0)
	field.add_child(ignite)
	ignite.global_position = unit.global_position + launch_direction * (unit.get_body_radius() + ignite.radius + 2.0)
	unit.start_skill_cooldown(slot, cooldown)
	return true


func get_max_travel_distance() -> float:
	var resolved_speed := maxf(projectile_speed, 0.0)
	return maxf(resolved_speed * maxf(max_duration, 0.0) - 0.5 * maxf(deceleration, 0.0) * maxf(max_duration, 0.0) * maxf(max_duration, 0.0), 0.0)


func get_average_speed() -> float:
	var resolved_speed := maxf(projectile_speed, 0.0)
	var end_speed := maxf(resolved_speed - maxf(deceleration, 0.0) * maxf(max_duration, 0.0), 0.0)
	return maxf((resolved_speed + end_speed) * 0.5, 1.0)


func get_damage_over_time() -> float:
	return maxf(burn_damage, 0.0) * floorf(maxf(burn_duration, 0.0) / maxf(burn_tick_interval, 0.05))
