class_name SkillArea
extends RefCounted

## 技能范围效果的公共结算：对圆形、扇形与摆锤击复合区域内的敌方角色与球施加一次攻击。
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
		if target.is_frozen_state():
			continue
		var offset := target.global_position - center
		if offset.length() > blast_radius + target.get_body_radius():
			continue
		var knockback_direction := offset.normalized() if not offset.is_zero_approx() else fallback_direction
		if target.take_heavy_hit(damage, knockback_direction, knockback_speed, caster):
			hits += 1

	for node in caster.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == caster.team or not turret.is_alive():
			continue
		var offset := turret.global_position - center
		if offset.length() > blast_radius + turret.get_body_radius():
			continue
		var knockback_direction := offset.normalized() if not offset.is_zero_approx() else fallback_direction
		if turret.take_heavy_hit(damage, knockback_direction, knockback_speed):
			hits += 1

	var ball := _find_ball_in_blast(caster, center, blast_radius)
	if ball != null:
		var ball_offset := ball.global_position - center
		var kick_direction := ball_offset.normalized() if not ball_offset.is_zero_approx() else fallback_direction
		BallLike.redirect(ball, maxf(ball_speed, 0.0), kick_direction, caster)
		hits += 1

	return hits


## 对以施放者为顶点、朝 direction、半径为 reach、张角为 arc_radians 的扇形区域结算重攻击。
## 角色与炮台沿指定的 direction 被击退；命中球时沿扇形顶点（施放者中心）到球的方向击飞。
static func apply_fan(
	caster: Unit,
	direction: Vector2,
	reach: float,
	arc_radians: float,
	damage: float,
	knockback_speed: float,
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
		if target.is_frozen_state():
			continue
		var offset := target.global_position - caster.global_position
		if not _point_in_fan(offset, target.get_body_radius(), fan_reach, fan_direction, half_angle):
			continue
		if target.take_heavy_hit(damage, fan_direction, knockback_speed, caster):
			hits += 1

	for node in caster.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == caster.team or not turret.is_alive():
			continue
		var offset := turret.global_position - caster.global_position
		if not _point_in_fan(offset, turret.get_body_radius(), fan_reach, fan_direction, half_angle):
			continue
		if turret.take_heavy_hit(damage, fan_direction, knockback_speed):
			hits += 1

	var ball := _find_ball_in_region(caster, caster.global_position, fan_reach + 32.0)
	if ball != null:
		var ball_offset := ball.global_position - caster.global_position
		if _point_in_fan(ball_offset, BallLike.get_radius(ball), fan_reach, fan_direction, half_angle):
			var kick_direction := ball_offset.normalized() if not ball_offset.is_zero_approx() else fan_direction
			BallLike.redirect(ball, maxf(ball_speed, 0.0), kick_direction, caster)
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
		if target.is_frozen_state():
			continue
		if target.global_position.distance_to(center) > blast_radius + target.get_body_radius():
			continue
		if target.take_heavy_hit(damage, attack_direction, knockback_speed, caster):
			hits += 1

	for node in caster.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == caster.team or not turret.is_alive():
			continue
		if turret.global_position.distance_to(center) > blast_radius + turret.get_body_radius():
			continue
		if turret.take_heavy_hit(damage, attack_direction, knockback_speed):
			hits += 1

	var ball := _find_ball_in_region(caster, center, blast_radius + 32.0)
	if ball != null and ball.global_position.distance_to(center) <= blast_radius + BallLike.get_radius(ball):
		BallLike.redirect(ball, maxf(ball_speed, 0.0), attack_direction, caster)
		hits += 1
	return hits


## 摆锤击的复合范围：圆形部分沿用定向重攻击（含伤害、击退与球的定向击飞）；
## 从施放者连到圆形中心的长条只造成轻攻击伤害：目标有生命值时不击退，
## 目标没有生命值（含这一下打到 0）时按方向击退；命中球时以较低的球速沿指定方向击飞。
## 同一目标同时落在圆形与长条内时只按圆形结算一次，不会再受长条伤害。
static func apply_directional_flail(
	caster: Unit,
	origin: Vector2,
	direction: Vector2,
	offset: float,
	radius: float,
	strip_width: float,
	damage: float,
	knockback_speed: float,
	ball_speed: float,
	strip_damage: float,
	strip_knockback_speed: float,
	strip_ball_speed: float
) -> int:
	if caster == null or not is_instance_valid(caster):
		return 0
	var attack_direction := direction.normalized() if not direction.is_zero_approx() else caster.facing.normalized()
	if attack_direction.is_zero_approx():
		return 0
	var circle_offset := maxf(offset, 0.0)
	var circle_radius := maxf(radius, 0.0)
	var half_width := maxf(strip_width, 0.0) * 0.5
	if circle_radius <= 0.0 and half_width <= 0.0:
		return 0
	var center := origin + attack_direction * circle_offset

	var hits := 0
	for node in caster.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == caster or target.team == caster.team or target.is_invulnerable():
			continue
		if target.is_frozen_state():
			continue
		var body_radius := target.get_body_radius()
		if circle_radius > 0.0 and target.global_position.distance_to(center) <= circle_radius + body_radius:
			if target.take_heavy_hit(damage, attack_direction, knockback_speed, caster):
				hits += 1
			continue
		if half_width <= 0.0 or strip_damage <= 0.0:
			continue
		if _point_in_strip(target.global_position - origin, body_radius, circle_offset, attack_direction, half_width):
			if target.take_light_hit(
				strip_damage, attack_direction, strip_knockback_speed, caster):
				hits += 1

	for node in caster.get_tree().get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == caster.team or not turret.is_alive():
			continue
		var body_radius := turret.get_body_radius()
		if circle_radius > 0.0 and turret.global_position.distance_to(center) <= circle_radius + body_radius:
			if turret.take_heavy_hit(damage, attack_direction, knockback_speed):
				hits += 1
			continue
		if half_width <= 0.0 or strip_damage <= 0.0:
			continue
		if _point_in_strip(turret.global_position - origin, body_radius, circle_offset, attack_direction, half_width):
			turret.take_damage(strip_damage)
			hits += 1

	var ball := _find_flail_ball(caster, origin, center, circle_radius, circle_offset, attack_direction, half_width)
	if ball != null:
		if circle_radius > 0.0 and ball.global_position.distance_to(center) <= circle_radius + BallLike.get_radius(ball):
			BallLike.redirect(ball, maxf(ball_speed, 0.0), attack_direction, caster)
		else:
			BallLike.redirect(ball, maxf(strip_ball_speed, 0.0), attack_direction, caster)
		hits += 1
	return hits


## 目标圆是否与连接 origin 与圆形中心的长条矩形相交；长条沿 direction、半宽 half_width、长度 length。
static func _point_in_strip(
	offset: Vector2, target_radius: float, length: float, direction: Vector2, half_width: float
) -> bool:
	var lateral_axis := Vector2(-direction.y, direction.x)
	var strip_length := maxf(length, 0.0)
	var half := maxf(half_width, 0.0)
	var forward := clampf(offset.dot(direction), 0.0, strip_length)
	var side := clampf(offset.dot(lateral_axis), -half, half)
	var nearest := direction * forward + lateral_axis * side
	return offset.distance_squared_to(nearest) <= target_radius * target_radius + 0.0001


## 在摆锤击的圆形与长条范围内找球：圆形内的球优先，其次才是只碰到长条的球。
static func _find_flail_ball(
	caster: Unit,
	origin: Vector2,
	center: Vector2,
	circle_radius: float,
	strip_length: float,
	direction: Vector2,
	half_width: float
) -> Node2D:
	var world := caster.get_world_2d()
	if world == null:
		return null
	var query_radius := strip_length + circle_radius + 64.0
	if query_radius <= 0.0:
		return null
	var shape := CircleShape2D.new()
	shape.radius = query_radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, origin)
	query.collision_mask = 2
	query.collide_with_bodies = true

	var circle_ball: Node2D = null
	var circle_distance := INF
	var strip_ball: Node2D = null
	var strip_distance := INF
	for result in world.direct_space_state.intersect_shape(query, 16):
		var ball := BallLike.from_collider(result.get("collider"))
		if ball == null or BallLike.is_attack_protected(ball):
			continue
		var radius := BallLike.get_radius(ball)
		var distance := ball.global_position.distance_to(center)
		if circle_radius > 0.0 and distance <= circle_radius + radius:
			if distance < circle_distance:
				circle_ball = ball
				circle_distance = distance
			continue
		if half_width <= 0.0:
			continue
		var ball_offset := ball.global_position - origin
		if _point_in_strip(ball_offset, radius, strip_length, direction, half_width):
			var lateral_axis := Vector2(-direction.y, direction.x)
			var along := clampf(ball_offset.dot(direction), 0.0, strip_length)
			var lateral := clampf(ball_offset.dot(lateral_axis), -half_width, half_width)
			var strip_offset := ball_offset - direction * along - lateral_axis * lateral
			if strip_offset.length() < strip_distance:
				strip_ball = ball
				strip_distance = strip_offset.length()
	return circle_ball if circle_ball != null else strip_ball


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
static func _find_ball_in_region(caster: Unit, center: Vector2, query_radius: float) -> Node2D:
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

	var best: Node2D = null
	var best_distance := INF
	for result in world.direct_space_state.intersect_shape(query, 16):
		var ball := BallLike.from_collider(result.get("collider"))
		if ball == null or BallLike.is_attack_protected(ball):
			continue
		var distance := ball.global_position.distance_to(center)
		if distance < best_distance:
			best = ball
			best_distance = distance
	return best


## 找出圆形区域内（考虑球半径）的球或冰冻角色；没有时返回 null。
static func _find_ball_in_blast(caster: Unit, center: Vector2, radius: float) -> Node2D:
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

	var best: Node2D = null
	var best_distance := INF
	for result in world.direct_space_state.intersect_shape(query, 16):
		var ball := BallLike.from_collider(result.get("collider"))
		if ball == null or BallLike.is_attack_protected(ball):
			continue
		var distance := ball.global_position.distance_to(center)
		if distance < best_distance:
			best = ball
			best_distance = distance
	return best
