class_name HookSkill
extends Skill

## 钩子：向瞄准方向丢出椭圆投射物；投射物逐渐减速，撞墙后停住，触发命中或到时间后消失。
## 触发时把碰到的球或敌方角色拉向释放者；对角色表现为反向击退。

const HOOK_SCENE: PackedScene = preload("res://scenes/match/skill_hook_projectile.tscn")

@export_group("钩子")
## 投射物初速，单位：像素/秒。
@export var projectile_speed: float = 520.0
## 每秒减速量，单位：像素/秒²。
@export var deceleration: float = 620.0
## 最大飞行距离，单位：像素。
@export var max_distance: float = 420.0
## 最大存在时间，单位：秒；到时间后消失。
@export var max_duration: float = 2.5
## 命中角色时的拉动击退速度，单位：像素/秒。
@export var pull_speed: float = 260.0
## 拉动击退的持续时间，单位：秒。
@export var pull_duration: float = 0.45
## 命中球时赋予球的拉回速度，单位：像素/秒。
@export var ball_pull_speed: float = 320.0
## 命中角色时造成的伤害。
@export var damage: float = 22.0
## 椭圆投射物的长轴尺寸，单位：像素。
@export var projectile_length: float = 42.0
## 椭圆投射物的短轴尺寸，单位：像素。
@export var projectile_width: float = 24.0


## 生成钩子投射物并立即开始冷却。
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

	var hook := HOOK_SCENE.instantiate() as SkillHookProjectile
	if hook == null:
		return false

	hook.owner_unit = unit
	hook.source_slot = slot
	hook.direction = launch_direction
	hook.speed = maxf(projectile_speed, 0.0)
	hook.deceleration = maxf(deceleration, 0.0)
	hook.max_distance = maxf(max_distance, 0.0)
	hook.max_duration = maxf(max_duration, 0.0)
	hook.pull_speed = maxf(pull_speed, 0.0)
	hook.pull_duration = maxf(pull_duration, 0.0)
	hook.ball_pull_speed = maxf(ball_pull_speed, 0.0)
	hook.damage = maxf(damage, 0.0)
	hook.projectile_length = maxf(projectile_length, 1.0)
	hook.projectile_width = maxf(projectile_width, 1.0)

	field.add_child(hook)
	hook.global_position = unit.global_position
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 理论最大可达距离（受最大距离、减速与存在时间共同限制）；供 AI 选择目标使用。
func get_max_reach() -> float:
	var reach := INF
	if max_distance > 0.0:
		reach = minf(reach, max_distance)
	var initial_speed := maxf(projectile_speed, 0.0)
	var drop := maxf(deceleration, 0.0)
	if drop > 0.0:
		reach = minf(reach, initial_speed * initial_speed / (2.0 * drop))
	if max_duration > 0.0:
		var stop_time := INF if drop <= 0.0 else initial_speed / drop
		var flight_time := minf(maxf(max_duration, 0.0), stop_time)
		reach = minf(reach, initial_speed * flight_time - 0.5 * drop * flight_time * flight_time)
	if is_inf(reach):
		return 0.0
	return maxf(reach, 0.0)


## 弹体沿发射方向飞过指定距离所需的时间；超过最大飞行距离、减速停住或超过存在时间时返回 INF。
## 供 AI 按钩子自身减速飞行的真实用时预判目标命中点，不使用匀速近似。
func get_travel_time(distance: float) -> float:
	if distance <= 0.0:
		return 0.0
	var initial_speed := maxf(projectile_speed, 0.0)
	if initial_speed <= 0.0:
		return INF
	if max_distance > 0.0 and distance > max_distance:
		return INF
	var drop := maxf(deceleration, 0.0)
	var flight_time := 0.0
	if drop > 0.0:
		if distance > initial_speed * initial_speed / (2.0 * drop):
			return INF
		flight_time = (
			initial_speed - sqrt(maxf(initial_speed * initial_speed - 2.0 * drop * distance, 0.0))
		) / drop
	else:
		flight_time = distance / initial_speed
	if max_duration > 0.0 and flight_time > max_duration:
		return INF
	return flight_time
