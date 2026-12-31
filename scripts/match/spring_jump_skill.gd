class_name SpringJumpSkill
extends Skill

## 弹簧跳跃：连续短跳三次，每次起跳后空中免伤、可越过墙体；
## 后续两跳在上一跳落地时重新读取瞄准（玩家为鼠标位置，AI 为当帧给出的目标），每跳射程相同。
## 每次正常落地造成一次以落点为中心的小范围轻攻击，可同时击球，并显示落地攻击范围与爆闪。
## 带“近战”词条：落地攻击范围随施放者体型半径缩放；跳跃位移长度（cast_range）不由体型决定。

@export_group("弹簧跳跃")
## 单跳最大距离、单跳滞空时间与连续跳跃次数；跳跃距离为位移长度，不随体型缩放。
@export var cast_range: float = 78.0
@export var hop_duration: float = 0.27
@export var hop_count: int = 3
## 每次落地轻攻击的范围相对施放者体型半径的倍率。
@export var landing_radius_multiplier: float = 2.4


func _init() -> void:
	knockback_multiplier = 2.0


## direction 是施放者指向首次落点的向量；之后每一跳在上一跳落地时重新读取，均限制在 cast_range 内。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null or cast_range <= 0.0 or hop_duration <= 0.0 or hop_count <= 0:
		return false
	var target_offset := direction if not direction.is_zero_approx() else unit.facing.normalized() * cast_range
	# 跳跃距离是位移长度，直接使用 cast_range，不随体型缩放。
	if target_offset.is_zero_approx():
		return false
	if not unit.start_spring_jump(target_offset, cast_range, hop_duration, hop_count, slot, self):
		return false
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 落地攻击范围 = 施放者体型半径 × 体型范围倍率；供运行时、预览与 AI 共用。
func get_landing_radius(body_radius: float) -> float:
	return maxf(body_radius, 0.0) * maxf(landing_radius_multiplier, 0.0)


## 由 JumpRuntime 在每次落地时刻调用：读取下一跳的瞄准向量。
func choose_next_hop_offset(
	unit: Unit, _slot: int, hops_left: int, cast_range: float
) -> Vector2:
	if unit == null or not is_instance_valid(unit):
		return Vector2.ZERO
	return unit.get_chained_jump_hop_offset(hops_left, cast_range)


## 每次起跳后的飞行范围视觉分为两层：
## 玩家本人施放时显示下一跳的完整跳跃预览（单跳最大距离圈、落点轨迹、落点与落地轻攻击范围），
## 最后一跳没有下一落点，不再生成预览；其他施放者只显示当前这一跳落点的伤害范围提示。
func on_hop_started(
	unit: Unit, slot: int, target: Vector2, origin: Vector2,
	cast_range: float, duration: float, step_offset: Vector2 = Vector2.ZERO
) -> void:
	if unit == null or not is_instance_valid(unit):
		return
	# 每次起跳先清掉上一跳的范围视觉，避免玩家预览与伤害范围提示互相残留。
	_dismiss_previews_for(unit, slot)
	var field := unit.get_parent()
	if field == null:
		return
	var landing_radius := get_landing_radius(unit.get_body_radius())
	if _uses_player_preview(unit):
		# 玩家自己的跳跃规划预览：最后一跳没有下一落点，不再生成。
		if unit.get_chained_jump_hops_left() <= 0:
			return
		var preview := SkillSpringJumpPreview.new()
		preview.owner_unit = unit
		preview.source_slot = slot
		preview.hop_range = maxf(cast_range, 0.0)
		preview.attack_radius = maxf(landing_radius, 0.0)
		preview.origin_position = target
		preview.fallback_offset = step_offset
		preview.duration = maxf(duration, 0.01)
		field.add_child(preview)
		preview.global_position = target
		return
	# 其他施放者：只给玩家看这一跳落点的伤害范围，不显示跳跃距离、轨迹或下一跳预测。
	var telegraph := SkillSpringJumpDamageTelegraph.new()
	telegraph.owner_unit = unit
	telegraph.source_slot = slot
	telegraph.attack_radius = maxf(landing_radius, 0.0)
	telegraph.duration = maxf(duration, 0.01)
	field.add_child(telegraph)
	telegraph.global_position = target


## 是否由玩家本人瞄准并释放；作者观察场把玩家单位交给 AI 时按“其他施放者”处理。
func _uses_player_preview(unit: Unit) -> bool:
	return unit is Player and (unit as Player).input_enabled


## 替换旧的范围视觉：同一单位同一栏位只保留当前这一跳的玩家预览或落点伤害范围提示。
func _dismiss_previews_for(unit: Unit, slot: int) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(SkillSpringJumpPreview.GROUP_NAME):
		if not (node is SkillSpringJumpPreview or node is SkillSpringJumpDamageTelegraph):
			continue
		if node.owner_unit != unit or node.source_slot != slot:
			continue
		node.dismiss()


## 由 JumpRuntime 在每次正常落地时调用：对落点周围的敌人与球结算一次轻攻击。
func on_hop_landed(unit: Unit, slot: int) -> void:
	if unit == null or not is_instance_valid(unit) or unit.get_tree() == null:
		return
	var center := unit.global_position
	var landing_radius := get_landing_radius(unit.get_body_radius())
	var skill_damage := maxf(get_damage(unit), 0.0)
	var skill_knockback := maxf(get_knockback_speed(unit), 0.0)
	var skill_ball_speed := maxf(get_ball_kick_speed(unit), 0.0)
	for node in unit.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target.team == unit.team or target.is_invulnerable():
			continue
		if target.is_frozen_state():
			continue
		if target.global_position.distance_to(center) > landing_radius + target.get_body_radius():
			continue
		var knock_direction := target.global_position - center
		if knock_direction.is_zero_approx():
			knock_direction = unit.facing
		target.take_light_hit(skill_damage, knock_direction, skill_knockback, unit)
	for ball in BallLike.collect(unit.get_tree()):
		if ball.global_position.distance_to(center) > landing_radius + BallLike.get_radius(ball):
			continue
		var kick_direction := ball.global_position - center
		if kick_direction.is_zero_approx():
			kick_direction = unit.facing
		BallLike.redirect(ball, skill_ball_speed, kick_direction, unit)
	var field := unit.get_parent()
	if field != null:
		var impact := SkillSpringJumpImpact.new()
		impact.owner_unit = unit
		impact.source_slot = slot
		impact.attack_radius = maxf(landing_radius, 0.0)
		field.add_child(impact)
		impact.global_position = center
