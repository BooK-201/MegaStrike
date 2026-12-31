class_name SkillBalloon
extends SkillTurret

## 礼花气球召唤物：缓慢直线飘行，只在墙、弹力墙与球门上按法线反弹，可穿过屏障。
## 气球随时间变大；自然到时爆炸，爆炸范围等于当前气球大小，伤害/击退/对球初速按当前大小占最大半径的比例缩放，
## 最小为 0%、最大为满额；爆炸时显示与爆裂飞弹同款的范围亮显；不伤害队友。
## 本体不阻挡角色与球，不与其他角色或球发生碰撞；拥有生命值与生命衰减，可被普通击打和技能攻击。
## 头顶血条使用固定宽度，不随气球长大而变宽。

const WALL_MASK := 1
const BALLOON_COLOR := Color(0.95, 0.42, 0.52, 0.92)
const BALLOON_LIGHT_COLOR := Color(1.0, 0.82, 0.42, 0.95)
const OUTLINE_COLOR := Color(0.55, 0.18, 0.32, 0.95)
## 头顶血条宽度，单位：像素；固定值，不随气球当前半径变化。
const HEALTH_BAR_WIDTH := 22.0 / 3.0

var direction := Vector2.RIGHT
var speed := 95.0
var lifetime := 3.2
var start_radius := 10.0
var max_radius := 30.0
## 满额伤害、击退与对球初速（ball_kick_speed 继承自 SkillTurret）；实际爆炸时按当前大小比例缩放。
var damage := 0.0
var knockback_speed := 180.0
var bounce_wall_speed_bonus := 60.0
var explosion_visual_duration := 0.2

var _age := 0.0
var _current_radius := 10.0
var _shape: CircleShape2D
var _wobble := 0.0


func _ready() -> void:
	super._ready()
	collision_layer = 4
	collision_mask = 0
	_shape = body_shape.shape as CircleShape2D
	if _shape == null:
		_shape = CircleShape2D.new()
		body_shape.shape = _shape
	_current_radius = maxf(start_radius, 1.0)
	_shape.radius = _current_radius
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _removed:
		return
	var step := maxf(delta, 0.0)
	_age += step
	_wobble += step
	if health_decay_per_second > 0.0:
		health = maxf(health - health_decay_per_second * step, 0.0)
		if health <= 0.0:
			dismiss()
			return
	var life_ratio := clampf(_age / maxf(lifetime, 0.001), 0.0, 1.0)
	var wanted_radius := lerpf(start_radius, max_radius, life_ratio)
	# 贴近墙面时不继续长大到墙体内部，避免出生或贴墙后卡死；离开墙面后继续长大。
	if wanted_radius > _current_radius and not _circle_hits_wall(global_position, wanted_radius):
		_set_radius(wanted_radius)
	if _age >= lifetime:
		_explode()
		return
	_move_with_wall_bounce(step)
	queue_redraw()


## 在施放者周围按“瞄准方向优先、再向两侧和后方展开”的顺序寻找不与墙重叠的出生点。
func place_at_safe_spawn(origin: Vector2, preferred_direction: Vector2, owner_radius: float) -> void:
	var base_direction := preferred_direction.normalized() if not preferred_direction.is_zero_approx() else Vector2.RIGHT
	var spacing := maxf(owner_radius, 0.0) + _current_radius + 2.0
	var angles: Array[float] = [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 120.0, -120.0, 150.0, -150.0, 180.0]
	for ring in range(1, 4):
		for angle_degrees in angles:
			var probe := origin + base_direction.rotated(deg_to_rad(angle_degrees)) * spacing * float(ring)
			if _circle_hits_wall(probe, _current_radius):
				continue
			global_position = probe
			return
	global_position = origin


func _set_radius(radius: float) -> void:
	_current_radius = maxf(radius, 1.0)
	if _shape != null:
		_shape.radius = _current_radius


## 圆范围内是否碰到墙、弹力墙或球门；屏障（层 8）不在掩码内，球与角色也不会阻挡。
func _circle_hits_wall(position: Vector2, radius: float) -> bool:
	var space := get_world_2d().direct_space_state if is_inside_tree() else null
	if space == null:
		return false
	var query := PhysicsShapeQueryParameters2D.new()
	var shape := CircleShape2D.new()
	shape.radius = maxf(radius, 0.1)
	query.shape = shape
	query.transform = Transform2D(0.0, position)
	query.collision_mask = WALL_MASK
	query.collide_with_bodies = true
	query.exclude = _wall_query_exclude()
	return not space.intersect_shape(query, 1).is_empty()


## 向前推进；只用实体层 1 做圆形扫掠（墙、弹力墙与球门），因此可越过屏障，球与角色也不会让它反弹。
## 碰到球门时按法线反弹但不扣球门生命；碰到弹力墙时按法线反弹并增加固定速度，与球撞弹力墙的规则一致。
func _move_with_wall_bounce(delta: float) -> void:
	var motion := direction * maxf(speed, 0.0) * delta
	if motion.is_zero_approx():
		return
	var space := get_world_2d().direct_space_state
	if space == null:
		global_position += motion
		return
	var shape := CircleShape2D.new()
	shape.radius = maxf(_current_radius, 0.1)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, global_position)
	query.motion = motion
	query.collision_mask = WALL_MASK
	query.collide_with_bodies = true
	query.exclude = _wall_query_exclude()
	var cast := space.cast_motion(query)
	if cast.size() < 2 or cast[0] >= 0.99999:
		global_position += motion
		return
	var safe_fraction := clampf(cast[0], 0.0, 1.0)
	query.transform = Transform2D(0.0, global_position)
	query.motion = motion
	var rest := space.get_rest_info(query)
	global_position += motion * safe_fraction
	if rest.is_empty():
		return
	var normal: Vector2 = rest.get("normal", Vector2.ZERO)
	if normal.length_squared() > 0.0001:
		direction = direction.bounce(normal).normalized()
	var collider: Object = instance_from_id(int(rest.get("collider_id", 0)))
	if (
		collider != null and collider.has_meta("bounce_wall")
		and bool(collider.get_meta("bounce_wall"))
	):
		speed += maxf(bounce_wall_speed_bonus, 0.0)


## 墙面查询只排除自身；球门与墙同层，作为可反弹表面参与扫掠。
func _wall_query_exclude() -> Array[RID]:
	var excluded: Array[RID] = [get_rid()]
	return excluded


## 当前气球大小占最大半径的比例：最小半径（初始大小）为 0，最大半径为 1。
func get_size_ratio() -> float:
	var span := max_radius - start_radius
	if span <= 0.0001:
		return 1.0 if _current_radius >= max_radius else 0.0
	return clampf((_current_radius - start_radius) / span, 0.0, 1.0)


## 自然到时爆炸：范围等于当前气球大小，对敌人轻攻击并把球从爆心向外击飞。
## 伤害、击退与对球初速按当前大小比例缩放；最小大小（0%）不造成伤害、击退或击球。
func _explode() -> void:
	if _removed:
		return
	var radius := maxf(_current_radius, 1.0)
	var size_ratio := get_size_ratio()
	var hit_damage := damage * size_ratio
	var hit_knockback := knockback_speed * size_ratio
	var hit_ball_kick := ball_kick_speed * size_ratio
	if owner_unit != null and is_instance_valid(owner_unit) and owner_unit.get_tree() != null:
		if size_ratio > 0.0:
			for node in owner_unit.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
				var target := node as Unit
				if target == null or target.team == owner_unit.team or target.is_invulnerable():
					continue
				if target.is_frozen_state():
					continue
				if target.global_position.distance_to(global_position) > radius + target.get_body_radius():
					continue
				var knock_direction := target.global_position - global_position
				if knock_direction.is_zero_approx():
					knock_direction = direction
				target.take_light_hit(hit_damage, knock_direction, hit_knockback, owner_unit)
			for ball in BallLike.collect(owner_unit.get_tree()):
				if ball.global_position.distance_to(global_position) > radius + BallLike.get_radius(ball):
					continue
				var kick_direction := ball.global_position - global_position
				if kick_direction.is_zero_approx():
					kick_direction = direction
				BallLike.redirect(ball, hit_ball_kick, kick_direction, owner_unit)
		_spawn_explosion_visual(radius)
	dismiss()


## 爆炸范围亮显：参考爆裂飞弹的 SkillAreaVisual，以爆心为圆心显示当前气球大小并淡出。
func _spawn_explosion_visual(radius: float) -> void:
	if explosion_visual_duration <= 0.0 or radius <= 0.0:
		return
	var field := get_parent()
	if field == null:
		return
	var visual := SkillAreaVisual.new()
	visual.owner_unit = owner_unit
	visual.source_slot = source_slot
	visual.radius = radius
	visual.duration = explosion_visual_duration
	visual.color = BALLOON_COLOR
	field.add_child(visual)
	visual.global_position = global_position


func _draw() -> void:
	_draw_status_bars()


func _draw_status_bars() -> void:
	if _removed:
		return
	var radius := maxf(_current_radius, 1.0)
	# 与炮台 / 史莱姆一致的召唤物血条：显示剩余生命，随本体颜色变化；不受旋转影响。
	var width := HEALTH_BAR_WIDTH
	var bar := Rect2(Vector2(-width * 0.5, -radius - 13.0), Vector2(width, 4.0))
	PitchDraw.rect(self, bar.grow(1.0), Color(0.02, 0.03, 0.05, 0.9))
	PitchDraw.rect(self, bar, HEALTH_BAR_BACK_COLOR)
	var ratio := clampf(health / maxf(max_health, 0.001), 0.0, 1.0)
	if ratio > 0.0:
		PitchDraw.rect(self, Rect2(bar.position, Vector2(bar.size.x * ratio, bar.size.y)), body_color)


## 供透视表现层只读取样；半径与摆动不参与碰撞、移动或伤害。
func get_turret_visual_state() -> Dictionary:
	var radius := maxf(_current_radius, 1.0)
	var pulse := 1.0 + sin(_wobble * 5.0) * 0.025
	return {
		"kind": "balloon",
		"radius": radius * pulse,
		"bar_center": Vector2(0.0, -radius - 11.0),
		"bar_gap": 11.0,
		"body_color": BALLOON_COLOR,
		"inner_color": Color(BALLOON_LIGHT_COLOR, 0.8),
		"outline_color": OUTLINE_COLOR,
		"bar_color": body_color,
		"aim_angle": 0.0,
		"removed": _removed,
	}
