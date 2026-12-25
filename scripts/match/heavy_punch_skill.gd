class_name HeavyPunchSkill
extends Skill

## 重拳：角色站定进入前摇，前摇结束后对前方矩形区域内的敌方角色造成重攻击，
## 同时把矩形内的球沿施放方向击飞。重攻击默认对角色与球都生效。
## 前摇期间被击退（受到重攻击）时打断，但不会重置已经开始的冷却。
## 范围用半透明纯色矩形覆盖显示，前摇为较淡的预告，命中时短暂变亮。

@export_group("重拳")
## 前摇时长，单位：秒；期间角色站定且无法行动。
@export var windup_time: float = 0.25
## 矩形从角色中心向前延伸的长度，单位：像素。
@export var reach: float = 72.0
## 矩形垂直于攻击方向的宽度，单位：像素。
@export var width: float = 46.0
## 重攻击的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.3
## 命中生效后范围覆盖层继续显示的时长，单位：秒。
@export var hit_visual_duration: float = 0.12


func _init() -> void:
	knockback_multiplier = 4.29


## 进入站定前摇并开始冷却；前摇结束时由延迟回调结算命中。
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


## 在施放者身上生成与判定矩形一致的半透明范围覆盖；作为子节点随角色移动，
## 并绑定本次行动锁以便打断时同步消失。
func _spawn_range_visual(unit: Unit, slot: int, token: int, attack_direction: Vector2) -> void:
	var visual := HeavyPunchVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.caster = unit
	visual.action_token = token
	visual.punch_length = maxf(reach, 0.0)
	visual.punch_width = maxf(width, 0.0)
	visual.windup_time = maxf(windup_time, 0.0)
	visual.impact_duration = maxf(hit_visual_duration, 0.0)
	unit.add_child(visual)
	visual.position = Vector2.ZERO
	visual.rotation = attack_direction.angle()


## 等待前摇结束；若角色失效、行动锁定被打断或已被重新开球取消，则不会结算命中。
func _resolve_after_windup(unit: Unit, token: int, attack_direction: Vector2) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(windup_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return

	unit.end_skill_action(token)
	_apply_hit(unit, attack_direction)


## 对前方矩形内的敌方目标（除施放者、队友与跳跃空中目标外）施加伤害与击退，
## 并把矩形内的球沿施放方向击飞。
func _apply_hit(unit: Unit, attack_direction: Vector2) -> void:
	var side := attack_direction.orthogonal()
	var half_width := maxf(width, 0.0) * 0.5
	var attack_reach := maxf(reach, 0.0)
	var skill_damage := maxf(get_damage(unit), 0.0)
	var skill_knockback := maxf(get_knockback_speed(unit), 0.0)
	var skill_ball_speed := maxf(get_ball_kick_speed(unit), 0.0)

	for node in unit.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == unit or target.team == unit.team or target.is_invulnerable():
			continue

		var offset := target.global_position - unit.global_position
		var forward_distance := offset.dot(attack_direction)
		var radius := target.get_body_radius()
		if forward_distance + radius < 0.0 or forward_distance - radius > attack_reach:
			continue
		if absf(offset.dot(side)) - radius > half_width:
			continue

		target.take_heavy_hit(skill_damage, attack_direction, skill_knockback, knockback_duration, unit)

	for node in unit.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == unit.team or not turret.is_alive():
			continue
		var turret_offset := turret.global_position - unit.global_position
		var turret_forward := turret_offset.dot(attack_direction)
		var turret_radius := turret.get_body_radius()
		if turret_forward + turret_radius < 0.0 or turret_forward - turret_radius > attack_reach:
			continue
		if absf(turret_offset.dot(side)) - turret_radius > half_width:
			continue
		turret.take_heavy_hit(skill_damage, attack_direction, skill_knockback, knockback_duration)

	var ball := SkillArea._find_ball_in_region(
		unit, unit.global_position, sqrt(attack_reach * attack_reach + half_width * half_width) + 32.0)
	if ball == null:
		return
	var ball_offset := ball.global_position - unit.global_position
	var ball_radius := ball.get_radius()
	var ball_forward := ball_offset.dot(attack_direction)
	if ball_forward + ball_radius < 0.0 or ball_forward - ball_radius > attack_reach:
		return
	if absf(ball_offset.dot(side)) - ball_radius > half_width:
		return
	ball.redirect(skill_ball_speed, attack_direction, unit)
