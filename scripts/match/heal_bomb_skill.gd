class_name HealBombSkill
extends Skill

## 治疗弹：追踪瞄准点最近的队友，命中后回复其生命并产生一次环形重攻击冲击。

@export_group("治疗弹")
## 追踪飞行速度、转向角速度、弹体半径。
@export var projectile_speed: float = 240.0
@export var turn_radians_per_second: float = 8.0
@export var projectile_radius: float = 7.0
## 命中指定队友时回复的生命值。
@export var heal_amount: float = 25.0
## 命中队友时环形重攻击冲击的半径、伤害、击退速度与持续时间。
@export var pulse_radius: float = 58.0
@export var pulse_damage: float = 18.0
@export var pulse_knockback_speed: float = 220.0
@export var pulse_knockback_duration: float = 0.25
## 环形冲击命中球时赋予球的击飞速度。
@export var pulse_ball_speed: float = 240.0
## 冲击视觉的持续时间。
@export var pulse_visual_duration: float = 0.35


## 在施放者所在队伍内选择离点 aim_point 最近的队友（不含施放者自己）。
func find_target_for_point(caster: Unit, aim_point: Vector2) -> Unit:
	if caster == null or not is_instance_valid(caster) or caster.get_tree() == null:
		return null
	var best: Unit = null
	var best_distance := INF
	for node in caster.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var ally := node as Unit
		if ally == null or ally == caster or ally.team != caster.team:
			continue
		if ally.is_queued_for_deletion():
			continue
		var distance := ally.global_position.distance_squared_to(aim_point)
		if distance < best_distance:
			best_distance = distance
			best = ally
	return best


## direction 的终点（caster.global_position + direction）作为目标选择基准：
## 玩家传入指向鼠标的向量，AI 传入指向所选队友的向量，因此双方共用“离指定点最近的队友”。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null or direction.is_zero_approx():
		return false
	var target := find_target_for_point(unit, unit.global_position + direction)
	if target == null:
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var travel := target.global_position - unit.global_position
	var launch_direction := travel.normalized() if not travel.is_zero_approx() else unit.facing.normalized()
	var bomb := SkillHealBomb.new()
	bomb.name = "SkillHealBomb"
	bomb.owner_unit = unit
	bomb.source_slot = slot
	bomb.target_unit = target
	bomb.direction = launch_direction
	bomb.speed = maxf(projectile_speed, 0.0)
	bomb.turn_radians_per_second = maxf(turn_radians_per_second, 0.0)
	bomb.radius = maxf(projectile_radius, 1.0)
	bomb.heal_amount = maxf(heal_amount, 0.0)
	bomb.pulse_radius = maxf(pulse_radius, 0.0)
	bomb.pulse_damage = maxf(pulse_damage, 0.0)
	bomb.pulse_knockback_speed = maxf(pulse_knockback_speed, 0.0)
	bomb.pulse_knockback_duration = maxf(pulse_knockback_duration, 0.0)
	bomb.pulse_ball_speed = maxf(pulse_ball_speed, 0.0)
	bomb.pulse_visual_duration = maxf(pulse_visual_duration, 0.0)
	field.add_child(bomb)
	bomb.global_position = unit.global_position + launch_direction * (unit.get_body_radius() + bomb.radius + 1.0)
	unit.start_skill_cooldown(slot, cooldown)
	return true
