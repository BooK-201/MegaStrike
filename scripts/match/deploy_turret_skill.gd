class_name DeployTurretSkill
extends Skill

## 召唤炮台：在瞄准方向上、距离自身不超过 deploy_distance 的位置召唤一个固定炮台。
## 目标点会沿方向就近寻找可站立位置，且不会超过最大召唤距离；同时存在的炮台受 max_active_turrets 限制。

const TURRET_SCENE: PackedScene = preload("res://scenes/match/skill_turret.tscn")

@export_group("召唤炮台")
## 最大召唤距离，单位：像素。
@export var deploy_distance: float = 64.0
## 最近召唤距离，单位：像素；沿方向找不到可站立位置时不召唤。
@export var min_deploy_distance: float = 20.0
## 遇到墙体时回退寻找可站立位置的步长，单位：像素。
@export var deploy_search_step: float = 6.0
## 炮台占地半径；用于判断落点是否可站立。
@export var placement_radius: float = 11.0
## 同时存在的炮台上限；小于等于 0 表示不限制。
@export var max_active_turrets: int = 1
## 炮台最大生命值。
@export var turret_max_health: float = 200.0
## 炮台每秒自然损失的生命值。
@export var turret_health_decay_per_second: float = 40.0
## 炮台部署后的启动时间，单位：秒；期间不索敌、不转向也不射击。
@export var turret_startup_time: float = 1.0
## 炮台射击间隔，单位：秒。
@export var turret_fire_interval: float = 0.25
## 炮台索敌与射击范围，单位：像素。
@export var turret_fire_range: float = 260.0
## 炮台射弹速度，单位：像素/秒。
@export var turret_projectile_speed: float = 170.0
## 炮台射弹最大飞行距离，单位：像素。
@export var turret_projectile_max_distance: float = 150.0
## 炮台射弹命中角色造成的轻攻击伤害（目标有生命值时只扣血不击退）。
@export var turret_projectile_damage: float = 6.0
## 炮台射弹是轻攻击；目标没有生命值（含这一下打到 0）时的击退初速度，单位：像素/秒。
@export var turret_projectile_knockback_speed: float = 160.0
## 炮台射弹轻攻击击退的持续时间，单位：秒。
@export var turret_projectile_knockback_duration: float = 0.18
## 炮台射弹命中球时赋予球的速度。
@export var turret_ball_kick_speed: float = 150.0


## 在最大召唤距离内寻找可站立落点并生成炮台；成功立即开始冷却。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var deploy_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if deploy_direction.is_zero_approx():
		return false
	if max_active_turrets > 0 and unit.get_active_turret_count() >= max_active_turrets:
		return false

	var placement := find_deploy_position(unit, deploy_direction)
	if placement.is_empty():
		return false
	var field := unit.get_parent()
	if field == null:
		return false

	var turret := TURRET_SCENE.instantiate() as SkillTurret
	if turret == null:
		return false
	turret.owner_unit = unit
	turret.source_slot = slot
	turret.team = unit.team
	turret.body_color = unit.get_body_color()
	turret.max_health = maxf(turret_max_health, 1.0)
	turret.health_decay_per_second = maxf(turret_health_decay_per_second, 0.0)
	turret.startup_time = maxf(turret_startup_time, 0.0)
	turret.fire_interval = maxf(turret_fire_interval, 0.01)
	turret.fire_range = maxf(turret_fire_range, 0.0)
	turret.projectile_speed = maxf(turret_projectile_speed, 0.0)
	turret.projectile_max_distance = maxf(turret_projectile_max_distance, 0.0)
	turret.projectile_damage = maxf(turret_projectile_damage, 0.0)
	turret.projectile_knockback_speed = maxf(turret_projectile_knockback_speed, 0.0)
	turret.projectile_knockback_duration = maxf(turret_projectile_knockback_duration, 0.0)
	turret.ball_kick_speed = maxf(turret_ball_kick_speed, 0.0)
	field.add_child(turret)
	turret.global_position = placement["position"]
	unit.register_turret(turret)
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 计算沿 direction 的合法落点；从最大距离向自身方向逐步回退，返回空字典表示无合法位置。
## 预览、AI 与实际召唤共用这一函数，保证显示位置与生成位置一致。
func find_deploy_position(unit: Unit, direction: Vector2) -> Dictionary:
	if unit == null or direction.is_zero_approx():
		return {}
	var max_distance := maxf(deploy_distance, 0.0)
	var min_distance := clampf(min_deploy_distance, 0.0, max_distance)
	if max_distance <= 0.0:
		return {}
	var resolved := direction.normalized()
	var step := maxf(deploy_search_step, 1.0)
	var distance := max_distance
	while distance >= min_distance - 0.001:
		var point := unit.global_position + resolved * distance
		if unit.terrain_map == null or unit.terrain_map.is_standable_circle(
			point, maxf(placement_radius, 1.0)):
			return {"position": point, "direction": resolved, "distance": distance}
		distance -= step
	return {}
