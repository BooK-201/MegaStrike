class_name SlimeLaunchSkill
extends Skill

## 史莱姆弹射：朝瞄准方向直线发射史莱姆投射物；投射物首次碰到敌方单位、敌方召唤物或球时
## 先按重攻击结算伤害、击退或击球，随后仍在命中位置生成一个史莱姆召唤物。
## 碰到墙壁、屏障、友方或跳跃空中的单位时只生成召唤物；飞完最大射程仍未碰到任何物体时，
## 在最大射程末端生成召唤物。
## 召唤物的生命上限、自然衰减、包裹控球与踢球参数来自共享的史莱姆召唤物配置。

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/match/skill_slime_projectile.tscn")

@export_group("史莱姆弹射")
## 投射物直线飞行速度，单位：像素/秒。
@export var projectile_speed: float = 430.0
## 投射物最大飞行距离，单位：像素；未命中物体时在该距离末端生成召唤物。
@export var max_distance: float = 280.0
## 投射物碰撞半径，单位：像素。
@export var projectile_radius: float = 8.0
## 投射物重攻击命中敌方角色或敌方召唤物造成的伤害。
@export var damage: float = 16.0
## 投射物重攻击命中敌方目标时的击退初速度，单位：像素/秒。
@export var knockback_speed: float = 220.0
## 投射物重攻击击退的持续时间，单位：秒。
@export var knockback_duration: float = 0.22
## 投射物重攻击命中球时沿飞行方向赋予球的速度，单位：像素/秒。
@export var ball_kick_speed: float = 300.0

@export_group("史莱姆召唤物")
## 共享的史莱姆召唤物定义；与史莱姆弹跳引用同一实例。
@export var summon_profile: SlimeSummonProfile


func _init() -> void:
	if summon_profile == null:
		summon_profile = SlimeSummonProfile.new()


## 生成朝瞄准方向飞行的史莱姆投射物；成功立即开始冷却。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var launch_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if launch_direction.is_zero_approx():
		return false
	if projectile_speed <= 0.0 or max_distance <= 0.0:
		return false
	var field := unit.get_parent()
	if field == null:
		return false

	var projectile := PROJECTILE_SCENE.instantiate() as SkillSlimeProjectile
	if projectile == null:
		return false
	projectile.owner_unit = unit
	projectile.source_slot = slot
	projectile.team = unit.team
	projectile.body_color = unit.get_body_color()
	projectile.direction = launch_direction
	projectile.speed = maxf(projectile_speed, 0.0)
	projectile.max_distance = maxf(max_distance, 0.0)
	projectile.projectile_radius = maxf(projectile_radius, 1.0)
	projectile.damage = maxf(damage, 0.0)
	projectile.knockback_speed = maxf(knockback_speed, 0.0)
	projectile.knockback_duration = maxf(knockback_duration, 0.0)
	projectile.ball_kick_speed = maxf(ball_kick_speed, 0.0)
	projectile.summon_profile = summon_profile.snapshot() if summon_profile != null else SlimeSummonProfile.new()
	field.add_child(projectile)
	projectile.global_position = unit.global_position + launch_direction * (
		unit.get_body_radius() + projectile.projectile_radius + 2.0)
	unit.start_skill_cooldown(slot, cooldown)
	return true
