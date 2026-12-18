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

	var ball := _find_ball_in_blast(caster, center, blast_radius)
	if ball != null:
		var ball_offset := ball.global_position - center
		var kick_direction := ball_offset.normalized() if not ball_offset.is_zero_approx() else fallback_direction
		ball.redirect(maxf(ball_speed, 0.0), kick_direction, caster)
		hits += 1

	return hits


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
