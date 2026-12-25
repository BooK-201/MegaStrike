class_name LightBladeSkill
extends Skill

## 光之刃：短暂蓄力，沿前方路径显现一道无视地形的矩形重攻击斩击，
## 同时施放者无视中间墙体瞬移到路径尽头（不超出地图边界）；路径宽度随体型缩放。

## 瞬移落点沿路径回退搜索可站立位置的步长，单位：像素。
const TELEPORT_LANDING_STEP := 4.0

@export_group("光之刃")
## 蓄力与前摇时长；期间施放者站定并显示矩形范围预告。
@export var windup_time: float = 0.35
## 光之刃路径从施放者中心向前延伸的长度。
@export var reach: float = 300.0
## 光之刃命中并结算后，施放者是否瞬移到路径尽头。
@export var teleport_to_path_end: bool = true
## 路径宽度相对施放者体型直径的倍率。
@export var width_scale: float = 0.9
## 路径内敌人和炮台受到的重攻击击退持续时间。
@export var knockback_duration: float = 0.3
## 命中后亮显的时长。
@export var hit_visual_duration: float = 0.16


func _init() -> void:
	knockback_multiplier = 4.43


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
	_spawn_telegraph(unit, slot, token, attack_direction, get_path_length(unit, attack_direction))
	_resolve_after_windup(unit, token, attack_direction)
	return true


func get_path_width(caster: Unit) -> float:
	if caster == null:
		return 0.0
	return caster.get_body_radius() * 2.0 * maxf(width_scale, 0.01)


## 计算瞬移落点：先按射程取路径尽头并约束在地图边界内；若尽头在墙内，
## 仅沿原路径向后寻找最近的可站立点，不因中间墙停下，也不越出边界。
func get_teleport_destination(unit: Unit, direction: Vector2) -> Vector2:
	if unit == null or direction.is_zero_approx():
		return unit.global_position if unit != null else Vector2.ZERO
	var move_direction := direction.normalized()
	var start := unit.global_position
	var terrain := unit.terrain_map
	if terrain == null:
		return start + move_direction * maxf(reach, 0.0)
	var radius := unit.get_body_radius()
	var bounds := terrain.outer_bounds.grow(-radius)
	var max_distance := maxf(reach, 0.0)
	if move_direction.x > 0.0001:
		max_distance = minf(max_distance, (bounds.end.x - start.x) / move_direction.x)
	elif move_direction.x < -0.0001:
		max_distance = minf(max_distance, (bounds.position.x - start.x) / move_direction.x)
	if move_direction.y > 0.0001:
		max_distance = minf(max_distance, (bounds.end.y - start.y) / move_direction.y)
	elif move_direction.y < -0.0001:
		max_distance = minf(max_distance, (bounds.position.y - start.y) / move_direction.y)
	max_distance = maxf(max_distance, 0.0)
	var candidate := start + move_direction * max_distance
	if terrain.is_standable_circle(candidate, radius):
		return candidate
	var probe_distance := max_distance - TELEPORT_LANDING_STEP
	while probe_distance > 0.0:
		candidate = start + move_direction * probe_distance
		if terrain.is_standable_circle(candidate, radius):
			return candidate
		probe_distance -= TELEPORT_LANDING_STEP
	return start


## 本次光之刃从当前位置到实际瞬移落点的路径长度；受地图边界与落点可站立性约束。
func get_path_length(unit: Unit, direction: Vector2) -> float:
	if unit == null:
		return 0.0
	return unit.global_position.distance_to(get_teleport_destination(unit, direction))


func _spawn_telegraph(
	unit: Unit, slot: int, token: int, attack_direction: Vector2, path_length: float
) -> void:
	var visual := SkillTelegraphVisual.new()
	visual.name = "LightBladeTelegraph"
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.caster = unit
	visual.action_token = token
	visual.shape = SkillTelegraphVisual.Shape.RECT
	visual.rect_length = maxf(path_length, 0.0)
	visual.rect_width = get_path_width(unit)
	visual.windup_time = maxf(windup_time, 0.0)
	visual.impact_duration = maxf(hit_visual_duration, 0.0)
	unit.add_child(visual)
	visual.position = Vector2.ZERO
	visual.rotation = attack_direction.angle()


func _resolve_after_windup(unit: Unit, token: int, attack_direction: Vector2) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(windup_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return
	var origin := unit.global_position
	var destination := get_teleport_destination(unit, attack_direction)
	var path_length := origin.distance_to(destination)
	_move_telegraph_to_impact(unit, origin, attack_direction, path_length)
	unit.end_skill_action(token)
	_apply_hit(unit, origin, attack_direction, path_length)
	if teleport_to_path_end:
		unit.global_position = destination
		unit.velocity = Vector2.ZERO
		unit.move_direction = Vector2.ZERO
		unit.facing = attack_direction


## 光之刃前摇高亮原本挂在施放者身上；瞬移前把高亮移回原路径，避免亮显跟着角色跑到落点。
func _move_telegraph_to_impact(
	unit: Unit, origin: Vector2, attack_direction: Vector2, path_length: float
) -> void:
	var visual := unit.get_node_or_null("LightBladeTelegraph") as SkillTelegraphVisual
	var field := unit.get_parent()
	if visual == null or field == null:
		return
	unit.remove_child(visual)
	field.add_child(visual)
	visual.global_position = origin
	visual.rotation = attack_direction.angle()
	visual.rect_length = maxf(path_length, 0.0)
	visual.begin_impact()


func _apply_hit(unit: Unit, origin: Vector2, attack_direction: Vector2, path_length: float) -> void:
	var side := attack_direction.orthogonal()
	var half_width := get_path_width(unit) * 0.5
	var attack_reach := maxf(path_length, 0.0)
	var skill_damage := maxf(get_damage(unit), 0.0)
	var skill_knockback := maxf(get_knockback_speed(unit), 0.0)
	var skill_ball_speed := maxf(get_ball_kick_speed(unit), 0.0)
	for node in unit.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == unit or target.team == unit.team or target.is_invulnerable():
			continue
		var offset := target.global_position - origin
		var radius := target.get_body_radius()
		var forward := offset.dot(attack_direction)
		if forward + radius < 0.0 or forward - radius > attack_reach:
			continue
		if absf(offset.dot(side)) - radius > half_width:
			continue
		target.take_heavy_hit(
			skill_damage, attack_direction, skill_knockback, knockback_duration, unit)
	for node in unit.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == unit.team or not turret.is_alive():
			continue
		var offset := turret.global_position - origin
		var radius := turret.get_body_radius()
		var forward := offset.dot(attack_direction)
		if forward + radius < 0.0 or forward - radius > attack_reach:
			continue
		if absf(offset.dot(side)) - radius > half_width:
			continue
		turret.take_heavy_hit(skill_damage, attack_direction, skill_knockback, knockback_duration)
	var ball: Ball = null
	var field := unit.get_parent()
	if field != null:
		ball = field.get("ball") as Ball
	if ball == null:
		return
	var ball_offset := ball.global_position - origin
	if (
		ball_offset.dot(attack_direction) + ball.get_radius() >= 0.0
		and ball_offset.dot(attack_direction) - ball.get_radius() <= attack_reach
		and absf(ball_offset.dot(side)) - ball.get_radius() <= half_width
	):
		ball.redirect(skill_ball_speed, attack_direction, unit)
