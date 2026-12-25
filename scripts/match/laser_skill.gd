class_name LaserSkill
extends Skill

## 激光：站定前摇后，对指定方向的细长矩形区域结算一次重攻击。
## 它不是近战，也不是投射物；没有飞行弹体、穿透段数或位移效果。

@export_group("激光")
## 前摇时长，单位：秒；期间角色站定且无法行动。
@export var windup_time: float = 0.5
## 矩形从角色中心向前延伸的长度，单位：像素。
@export var reach: float = 360.0
## 矩形垂直于攻击方向的宽度，单位：像素。
@export var width: float = 22.0
## 重攻击的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.32
## 命中生效后范围亮显继续保留的时长，单位：秒。
@export var hit_visual_duration: float = 0.12


func _init() -> void:
	knockback_multiplier = 4.29


## 进入站定前摇并开始冷却；前摇被打断时不结算攻击。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var attack_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if attack_direction.is_zero_approx():
		return false

	var token := unit.begin_skill_action(slot)
	if token == 0:
		return false
	unit.start_skill_cooldown(slot, cooldown)
	_spawn_range_visual(unit, slot, token, attack_direction)
	_resolve_after_windup(unit, token, attack_direction)
	return true


## 前摇期间显示淡矩形，结算时由通用视觉自动进入短暂亮显。
func _spawn_range_visual(unit: Unit, slot: int, token: int, attack_direction: Vector2) -> void:
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.caster = unit
	visual.action_token = token
	visual.shape = SkillTelegraphVisual.Shape.RECT
	visual.rect_length = maxf(reach, 0.0)
	visual.rect_width = maxf(width, 0.0)
	visual.windup_time = maxf(windup_time, 0.0)
	visual.impact_duration = maxf(hit_visual_duration, 0.0)
	unit.add_child(visual)
	visual.position = Vector2.ZERO
	visual.rotation = attack_direction.angle()


## 等待前摇结束；行动锁失效、被打断或重开时取消本次结算。
func _resolve_after_windup(unit: Unit, token: int, attack_direction: Vector2) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(windup_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return
	unit.end_skill_action(token)
	_apply_hit(unit, attack_direction)


## 对矩形内的敌方角色与炮台造成重攻击，并沿攻击方向击飞球。
func _apply_hit(unit: Unit, attack_direction: Vector2) -> void:
	var side := attack_direction.orthogonal()
	var attack_reach := maxf(reach, 0.0)
	var half_width := maxf(width, 0.0) * 0.5
	var skill_damage := maxf(get_damage(unit), 0.0)
	var skill_knockback := maxf(get_knockback_speed(unit), 0.0)
	var skill_ball_speed := maxf(get_ball_kick_speed(unit), 0.0)

	for node in unit.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == unit or target.team == unit.team or target.is_invulnerable():
			continue
		if not _point_in_rect(
			target.global_position - unit.global_position, attack_direction, side,
			target.get_body_radius(), attack_reach, half_width
		):
			continue
		target.take_heavy_hit(
			skill_damage, attack_direction, skill_knockback, knockback_duration, unit)

	for node in unit.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == unit.team or not turret.is_alive():
			continue
		if not _point_in_rect(
			turret.global_position - unit.global_position, attack_direction, side,
			turret.get_body_radius(), attack_reach, half_width
		):
			continue
		turret.take_heavy_hit(skill_damage, attack_direction, skill_knockback, knockback_duration)

	var ball := SkillArea._find_ball_in_region(
		unit, unit.global_position,
		sqrt(attack_reach * attack_reach + half_width * half_width) + 32.0)
	if ball == null:
		return
	if not _point_in_rect(
		ball.global_position - unit.global_position, attack_direction, side,
		ball.get_radius(), attack_reach, half_width
	):
		return
	ball.redirect(skill_ball_speed, attack_direction, unit)


## 目标圆是否接触从施放者中心向前延伸的矩形，使用与重拳相同的边缘容差。
func _point_in_rect(
	offset: Vector2, attack_direction: Vector2, side: Vector2, target_radius: float,
	attack_reach: float, half_width: float
) -> bool:
	var forward_distance := offset.dot(attack_direction)
	if forward_distance + target_radius < 0.0 or forward_distance - target_radius > attack_reach:
		return false
	return absf(offset.dot(side)) - target_radius <= half_width


## 供 AI 与玩家预览读取的最大矩形长度。
func get_max_reach() -> float:
	return maxf(reach, 0.0)
