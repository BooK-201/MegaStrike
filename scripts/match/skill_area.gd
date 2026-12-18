class_name SkillArea
extends RefCounted

## 技能范围效果的公共结算：对圆形区域内的敌方角色与球施加一次重攻击。
## 供超新星与爆裂飞弹的爆炸复用；队友、施放者与跳跃空中的角色不受影响。


## 对 center 为中心、radius 为半径的区域结算效果。
## 角色按“区域边缘到体型边缘”判断命中并按远离中心方向击退；球被沿远离中心方向击飞。
## 返回本次命中的目标数量（角色与球分别计数）。
static func apply_blast(
	caster: Unit,
	center: Vector2,
	radius: float,
	damage: float,
	knockback_speed: float,
	knockback_duration: float,
	ball_speed: float
) -> int:
	if caster == null or not is_instance_valid(caster):
		return 0
	var blast_radius := maxf(radius, 0.0)
	if blast_radius <= 0.0:
		return 0

	var hits := 0
	var fallback_direction := caster.facing.normalized() if not caster.facing.is_zero_approx() else Vector2.RIGHT

	for node in caster.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == caster or target.team == caster.team or target.is_invulnerable():
			continue
		var offset := target.global_position - center
		if offset.length() > blast_radius + target.get_body_radius():
			continue
		var knockback_direction := offset.normalized() if not offset.is_zero_approx() else fallback_direction
		if target.take_heavy_hit(damage, knockback_direction, knockback_speed, knockback_duration):
			hits += 1

	for node in caster.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == caster.team or not turret.is_alive():
			continue
		var offset := turret.global_position - center
		if offset.length() > blast_radius + turret.get_body_radius():
			continue
		var knockback_direction := offset.normalized() if not offset.is_zero_approx() else fallback_direction
		if turret.take_heavy_hit(damage, knockback_direction, knockback_speed, knockback_duration):
			hits += 1

	var ball := _find_ball_in_blast(caster, center, blast_radius)
	if ball != null:
		var ball_offset := ball.global_position - center
		var kick_direction := ball_offset.normalized() if not ball_offset.is_zero_approx() else fallback_direction
		ball.redirect(maxf(ball_speed, 0.0), kick_direction, caster)
		hits += 1

	return hits


## 对以施放者为顶点、朝 direction、半径为 reach、张角为 arc_radians 的扇形区域结算重攻击。
## 角色、炮台与球都沿指定的 attack_direction 被击退或击飞，而不是沿离开扇形顶点的方向。
static func apply_fan(
	caster: Unit,
	direction: Vector2,
	reach: float,
	arc_radians: float,
	damage: float,
	knockback_speed: float,
	knockback_duration: float,
	ball_speed: float
) -> int:
	if caster == null or not is_instance_valid(caster):
		return 0
	var fan_direction := direction.normalized() if not direction.is_zero_approx() else caster.facing.normalized()
	if fan_direction.is_zero_approx():
		return 0
	var fan_reach := maxf(reach, 0.0)
	var half_angle := clampf(arc_radians, 0.0, TAU) * 0.5
	if fan_reach <= 0.0 or half_angle <= 0.0:
		return 0

	var hits := 0
	for node in caster.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == caster or target.team == caster.team or target.is_invulnerable():
			continue
		var offset := target.global_position - caster.global_position
		if not _point_in_fan(offset, target.get_body_radius(), fan_reach, fan_direction, half_angle):
			continue
		if target.take_heavy_hit(damage, fan_direction, knockback_speed, knockback_duration):
			hits += 1

	for node in caster.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == caster.team or not turret.is_alive():
			continue
		var offset := turret.global_position - caster.global_position
		if not _point_in_fan(offset, turret.get_body_radius(), fan_reach, fan_direction, half_angle):
			continue
		if turret.take_heavy_hit(damage, fan_direction, knockback_speed, knockback_duration):
			hits += 1

	var ball := _find_ball_in_region(caster, caster.global_position, fan_reach + 32.0)
	if ball != null:
		var ball_offset := ball.global_position - caster.global_position
		if _point_in_fan(ball_offset, ball.get_radius(), fan_reach, fan_direction, half_angle):
			ball.redirect(maxf(ball_speed, 0.0), fan_direction, caster)
			hits += 1
	return hits


## 对以 center 为圆心、radius 为半径的圆形区域结算定向重攻击。
## 圆形只决定命中范围；角色、炮台与球都沿 direction 被击退或击飞，而不是从圆心向外。
static func apply_directional_circle(
	caster: Unit,
	center: Vector2,
	radius: float,
	direction: Vector2,
	damage: float,
	knockback_speed: float,
	knockback_duration: float,
	ball_speed: float
) -> int:
	if caster == null or not is_instance_valid(caster):
		return 0
	var attack_direction := direction.normalized() if not direction.is_zero_approx() else caster.facing.normalized()
	if attack_direction.is_zero_approx():
		return 0
	var blast_radius := maxf(radius, 0.0)
	if blast_radius <= 0.0:
		return 0

	var hits := 0
	for node in caster.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == caster or target.team == caster.team or target.is_invulnerable():
			continue
		if target.global_position.distance_to(center) > blast_radius + target.get_body_radius():
			continue
		if target.take_heavy_hit(damage, attack_direction, knockback_speed, knockback_duration):
			hits += 1

	for node in caster.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == caster.team or not turret.is_alive():
			continue
		if turret.global_position.distance_to(center) > blast_radius + turret.get_body_radius():
			continue
		if turret.take_heavy_hit(damage, attack_direction, knockback_speed, knockback_duration):
			hits += 1

	var ball := _find_ball_in_region(caster, center, blast_radius + 32.0)
	if ball != null and ball.global_position.distance_to(center) <= blast_radius + ball.get_radius():
		ball.redirect(maxf(ball_speed, 0.0), attack_direction, caster)
		hits += 1
	return hits


## 目标圆是否完全或部分落在扇形内；用于新重攻击的命中判定与 AI 预估。
static func _point_in_fan(
	offset: Vector2, target_radius: float, reach: float, direction: Vector2, half_angle: float
) -> bool:
	var distance := offset.length()
	if distance - maxf(target_radius, 0.0) > reach:
		return false
	if distance <= maxf(target_radius, 0.0) + 0.001:
		return true
	if half_angle >= PI:
		return true
	var angular_margin := asin(clampf(maxf(target_radius, 0.0) / distance, 0.0, 1.0))
	return offset.dot(direction) / distance >= cos(half_angle + angular_margin)


## 在圆形查询范围内找离中心最近的球；查询范围比判定区域略大，用于覆盖球的半径。
static func _find_ball_in_region(caster: Unit, center: Vector2, query_radius: float) -> Ball:
	var world := caster.get_world_2d()
	if world == null or query_radius <= 0.0:
		return null
	var shape := CircleShape2D.new()
	shape.radius = query_radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, center)
	query.collision_mask = 2
	query.collide_with_bodies = true

	var best: Ball = null
	var best_distance := INF
	for result in world.direct_space_state.intersect_shape(query, 16):
		var ball := result.get("collider") as Ball
		if ball == null:
			continue
		var distance := ball.global_position.distance_to(center)
		if distance < best_distance:
			best = ball
			best_distance = distance
	return best


## 找出圆形区域内（考虑球半径）的球；没有时返回 null。
static func _find_ball_in_blast(caster: Unit, center: Vector2, radius: float) -> Ball:
	var world := caster.get_world_2d()
	if world == null:
		return null
	var shape := CircleShape2D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, center)
	query.collision_mask = 2
	query.collide_with_bodies = true

	var best: Ball = null
	var best_distance := INF
	for result in world.direct_space_state.intersect_shape(query, 16):
		var ball := result.get("collider") as Ball
		if ball == null:
			continue
		var distance := ball.global_position.distance_to(center)
		if distance < best_distance:
			best = ball
			best_distance = distance
	return best
