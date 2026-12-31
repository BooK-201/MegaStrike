class_name CloudHandSkill
extends Skill

## 云手：朝瞄准方向在身前矩形范围内瞬间推出一掌，只结算一次。
## 敌方角色按轻攻击扣血，目标仍有生命值时不被击退；球沿施放方向击飞。
## 不包含持续掌风、多段命中、护体或额外状态。
## 带“近战”词条：矩形长度与宽度都随施放者体型半径缩放。

@export_group("云手")
## 矩形从角色中心向前延伸的长度相对施放者体型半径的倍率。
@export var reach_multiplier: float = 3.2
## 矩形垂直于攻击方向的宽度相对施放者体型半径的倍率。
@export var width_multiplier: float = 3.2
## 命中后范围覆盖层继续显示的时长，单位：秒。
@export var hit_visual_duration: float = 0.1


func _init() -> void:
	knockback_multiplier = 1.43


## 瞬间结算一次矩形轻攻击，并显示短暂的通用矩形范围。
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
	var body_radius := unit.get_body_radius()
	var attack_reach := get_reach(body_radius)
	var attack_width := get_width(body_radius)
	_spawn_range_visual(unit, slot, attack_direction, attack_reach, attack_width)
	unit.end_skill_action(token)
	_apply_hit(unit, attack_direction, attack_reach, attack_width)
	return true


## 矩形长度 = 施放者体型半径 × 体型范围倍率；供运行时、预览与 AI 共用。
func get_reach(body_radius: float) -> float:
	return maxf(body_radius, 0.0) * maxf(reach_multiplier, 0.0)


## 矩形宽度 = 施放者体型半径 × 体型宽度倍率；供运行时、预览与 AI 共用。
func get_width(body_radius: float) -> float:
	return maxf(body_radius, 0.0) * maxf(width_multiplier, 0.0)


## 生成与命中矩形一致的通用覆盖层；云手没有前摇，生成后直接进入命中高亮。
func _spawn_range_visual(
	unit: Unit, slot: int, attack_direction: Vector2,
	attack_reach: float, attack_width: float
) -> void:
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.shape = SkillTelegraphVisual.Shape.RECT
	visual.rect_length = maxf(attack_reach, 0.0)
	visual.rect_width = maxf(attack_width, 0.0)
	visual.windup_time = 0.0
	visual.impact_duration = maxf(hit_visual_duration, 0.0)
	unit.add_child(visual)
	visual.position = Vector2.ZERO
	visual.rotation = attack_direction.angle()
	visual.begin_impact()


## 对矩形内的敌方角色与炮台各结算一次轻攻击；球最多被击飞一次。
func _apply_hit(
	unit: Unit, attack_direction: Vector2, attack_reach: float, attack_width: float
) -> void:
	var half_width := maxf(attack_width, 0.0) * 0.5
	var skill_damage := maxf(get_damage(unit), 0.0)
	var skill_knockback := maxf(get_knockback_speed(unit), 0.0)
	var skill_ball_speed := maxf(get_ball_kick_speed(unit), 0.0)

	for node in unit.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == unit or target.team == unit.team or target.is_invulnerable():
			continue
		if target.is_frozen_state():
			continue
		var offset := target.global_position - unit.global_position
		if not _point_in_rect(offset, attack_direction, target.get_body_radius(), attack_reach, half_width):
			continue
		target.take_light_hit(skill_damage, attack_direction, skill_knockback, unit)

	for node in unit.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == unit.team or not turret.is_alive():
			continue
		var offset := turret.global_position - unit.global_position
		if not _point_in_rect(offset, attack_direction, turret.get_body_radius(), attack_reach, half_width):
			continue
		turret.take_damage(skill_damage)

	var ball := SkillArea._find_ball_in_region(
		unit, unit.global_position, sqrt(attack_reach * attack_reach + half_width * half_width) + 32.0)
	if ball == null:
		return
	var ball_offset := ball.global_position - unit.global_position
	if not _point_in_rect(ball_offset, attack_direction, BallLike.get_radius(ball), attack_reach, half_width):
		return
	BallLike.redirect(ball, skill_ball_speed, attack_direction, unit)


## 目标圆是否进入从施放者中心向前延伸的矩形；与重拳使用相同的体型边缘容差。
func _point_in_rect(
	offset: Vector2, attack_direction: Vector2, target_radius: float,
	attack_reach: float, half_width: float
) -> bool:
	var forward_distance := offset.dot(attack_direction)
	if forward_distance + target_radius < 0.0 or forward_distance - target_radius > attack_reach:
		return false
	return absf(offset.dot(attack_direction.orthogonal())) - target_radius <= half_width
