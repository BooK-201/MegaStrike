class_name SkillStarFall
extends Node2D

## 星坠的弧形本体：以推出点为圆心、沿推出方向向外飞行的等角弧带；越远越宽，速度随已飞距离线性变慢。
## 纯逻辑节点，本体通过共享投影画在地面上；命中靠几何判定、不建碰撞体，因此不与墙壁、地形或屏障碰撞。
## 每帧按“上一帧内缘到当前外缘”的扫掠区间判定，沿途每个敌方角色、敌方召唤物与球只结算一次：
## 敌方角色与召唤物受到重攻击，球沿推出方向击飞一次；队友、己方召唤物与跳跃空中角色不受影响。
## 速度降到释放结束阈值时解除施放者的行动锁，降到停止阈值时消失。

## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"
## 弧带轮廓每侧弧线的分段数；张角固定且较小，少量分段即可显得平滑。
const ARC_SEGMENTS := 10
const FILL_ALPHA := 0.24
const OUTLINE_ALPHA := 0.9
const OUTLINE_WIDTH := 2.0
const INNER_OUTLINE_ALPHA := 0.5
const INNER_OUTLINE_WIDTH := 1.2
## 释放结束后的滞留阶段里本体透明度的下限比例；完全停止时消失。
const LINGER_ALPHA_SCALE := 0.5

## 施放者与来源技能栏位；用于跳过自身命中以及调试切换技能时按栏位清理。
var owner_unit: Unit
var source_slot := -1
## 施放者站定行动锁的 token；释放结束时用它解除行动锁。
var action_token := 0
## 推出方向（单位向量）；弧带以节点位置为圆心、沿该方向对称张开。
var direction := Vector2.RIGHT
var half_angle := 0.13
## 弧带的径向厚度与内缘的起始半径，单位：像素。
var thickness := 28.0
var start_radius := 0.0
## 初速（像素/秒）与速度线性下降的基准距离（像素）。
var launch_speed := 0.0
var distance_scale := 1.0
## 释放结束与停止两个速度阈值，均为初速的比例。
var release_speed_ratio := 0.25
var stop_speed_ratio := 0.05
var damage := 0.0
var knockback_speed := 0.0
var ball_kick_speed := 0.0
var body_color := Color(0.98, 0.86, 0.45, 1.0)

## 剩余速度比：1 为刚推出，随时间衰减到停止阈值。
var _remaining := 1.0
var _released := false
var _consumed := false
var _hit_targets := {}


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	PitchDraw.register(self)
	z_index = 1
	rotation = direction.angle()
	# 初速或基准距离无效时弧带推不出去：按已停止处理，下一物理帧直接解除行动锁并消失。
	if launch_speed <= 0.0 or distance_scale <= 0.0:
		_remaining = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _consumed:
		return
	if _remaining <= 0.0:
		# 初速或基准距离无效、弧带推不出去：只结算推出瞬间的位置，随即解除行动锁并消失。
		_sweep(_inner_radius(), _outer_radius(), 0.0)
		_consume()
		return
	var inner_before := _inner_radius()
	# 速度 = 初速 × 剩余速度比，且速度随已飞距离线性下降；剩余速度比因此随时间指数衰减。
	# 用闭式解推进，飞行结果不受帧长影响。
	_remaining *= exp(-launch_speed * maxf(delta, 0.0) / distance_scale)
	_sweep(inner_before, _outer_radius(), maxf(delta, 0.0))
	if not _released and _remaining <= release_speed_ratio:
		_release_caster()
	if _remaining <= stop_speed_ratio:
		_consume()
		return
	queue_redraw()


## 当前弧带内缘与外缘的半径，单位：像素。
func _inner_radius() -> float:
	return start_radius + _travelled()


func _outer_radius() -> float:
	return _inner_radius() + thickness


func _travelled() -> float:
	return distance_scale * (1.0 - _remaining)


## 在 [inner_radius, outer_radius] 的径向区间内结算本次扫掠到的目标；每个目标只结算一次。
func _sweep(inner_radius: float, outer_radius: float, delta: float) -> void:
	if owner_unit == null or not is_instance_valid(owner_unit):
		_consume()
		return
	var tree := get_tree()
	for node in tree.get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == owner_unit:
			continue
		if target.team == owner_unit.team or target.is_invulnerable():
			continue
		if target.is_frozen_state():
			continue
		if _hit_targets.has(target.get_instance_id()):
			continue
		if not _touches(
			target.global_position, target.velocity, delta, target.get_body_radius(),
			inner_radius, outer_radius
		):
			continue
		_hit_targets[target.get_instance_id()] = true
		target.take_heavy_hit(damage, direction, knockback_speed, owner_unit)

	for node in tree.get_nodes_in_group(SkillTurret.GROUP_NAME):
		var turret := node as SkillTurret
		if turret == null or turret.team == owner_unit.team or not turret.is_alive():
			continue
		if _hit_targets.has(turret.get_instance_id()):
			continue
		if not _touches(
			turret.global_position, Vector2.ZERO, delta, turret.get_body_radius(),
			inner_radius, outer_radius
		):
			continue
		_hit_targets[turret.get_instance_id()] = true
		turret.take_heavy_hit(damage, direction, knockback_speed)

	for ball in BallLike.collect(tree):
		if _hit_targets.has(ball.get_instance_id()):
			continue
		if not _touches(
			ball.global_position, BallLike.get_velocity(ball), delta, BallLike.get_radius(ball),
			inner_radius, outer_radius
		):
			continue
		_hit_targets[ball.get_instance_id()] = true
		BallLike.redirect(ball, ball_kick_speed, direction, owner_unit)


## 目标圆是否落在本次扫掠区间内；快速目标可能在相邻两帧之间穿过弧带，所以同时检查当前位置
## 与按速度回推的上一帧位置。
func _touches(
	position: Vector2, velocity: Vector2, delta: float, target_radius: float,
	inner_radius: float, outer_radius: float
) -> bool:
	if circle_intersects_arc(
		global_position, direction, half_angle, inner_radius, outer_radius, position, target_radius
	):
		return true
	var previous := position - velocity * delta
	if previous.is_equal_approx(position):
		return false
	return circle_intersects_arc(
		global_position, direction, half_angle, inner_radius, outer_radius, previous, target_radius
	)


## 解除施放者的站定行动锁；行动锁已被打断或换成了别的行动时 token 失效，这里不做任何事。
func _release_caster() -> void:
	_released = true
	if owner_unit != null and is_instance_valid(owner_unit):
		owner_unit.end_skill_action(action_token)


func _consume() -> void:
	if _consumed:
		return
	_consumed = true
	_release_caster()
	set_physics_process(false)
	queue_free()


## 由球场在重新开球、试验场复位或调试替换技能栏位时调用：立即消失，并解除本次释放的行动锁。
func dismiss() -> void:
	_consume()


func _draw() -> void:
	var inner := _inner_radius()
	var outer := _outer_radius()
	# 释放结束后的滞留阶段逐渐变淡，完全停止时消失。
	var alpha_scale := 1.0
	if _released:
		var linger := clampf(_remaining / maxf(release_speed_ratio, 0.0001), 0.0, 1.0)
		alpha_scale = lerpf(LINGER_ALPHA_SCALE, 1.0, linger)
	PitchDraw.colored_polygon(
		self, build_arc_polygon(half_angle, inner, outer),
		Color(body_color, body_color.a * FILL_ALPHA * alpha_scale))
	PitchDraw.arc(
		self, Vector2.ZERO, outer, -half_angle, half_angle, ARC_SEGMENTS,
		Color(body_color.lightened(0.4), OUTLINE_ALPHA * alpha_scale), OUTLINE_WIDTH, true)
	if inner > 0.5:
		PitchDraw.arc(
			self, Vector2.ZERO, inner, -half_angle, half_angle, ARC_SEGMENTS,
			Color(body_color, INNER_OUTLINE_ALPHA * alpha_scale), INNER_OUTLINE_WIDTH, true)


## 弧带轮廓多边形：在节点局部坐标里沿 +x 对称张开 half_angle，径向范围 [inner_radius, outer_radius]，
## 点序为先外弧、后内弧。
static func build_arc_polygon(
	half_angle: float, inner_radius: float, outer_radius: float
) -> PackedVector2Array:
	var inner := maxf(inner_radius, 0.0)
	var outer := maxf(outer_radius, inner)
	var points := PackedVector2Array()
	for index in range(ARC_SEGMENTS + 1):
		var angle := lerpf(-half_angle, half_angle, float(index) / float(ARC_SEGMENTS))
		points.append(Vector2.RIGHT.rotated(angle) * outer)
	if inner <= 0.0:
		points.append(Vector2.ZERO)
		return points
	for index in range(ARC_SEGMENTS, -1, -1):
		var angle := lerpf(-half_angle, half_angle, float(index) / float(ARC_SEGMENTS))
		points.append(Vector2.RIGHT.rotated(angle) * inner)
	return points


## 目标圆是否与弧带相交（边缘接触即算）：弧带以 origin 为圆心、沿 direction 对称张开 half_angle，
## 径向范围 [inner_radius, outer_radius]；目标圆心为 position、半径为 target_radius。
## 运行时命中与 AI 预估共用这一个判定。
static func circle_intersects_arc(
	origin: Vector2, direction: Vector2, half_angle: float,
	inner_radius: float, outer_radius: float, position: Vector2, target_radius: float
) -> bool:
	if half_angle <= 0.0:
		return false
	# 换到弧带坐标：+x 为推出方向；y 取绝对值后只需处理上半侧。
	var local := (position - origin).rotated(-direction.angle())
	local.y = absf(local.y)
	var radius := maxf(target_radius, 0.0)
	var inner := maxf(inner_radius, 0.0)
	var outer := maxf(outer_radius, inner)
	var cos_half := cos(half_angle)
	var sin_half := sin(half_angle)
	var distance := local.length()
	if local.x >= distance * cos_half:
		# 圆心在张角以内：只看它到内外两道弧的径向距离。
		return distance + radius >= inner and distance - radius <= outer
	# 圆心在张角以外：最近的接触点只可能在外弧端点、内弧端点或连接两者的径向直边上。
	var corner_inner := Vector2(inner * cos_half, inner * sin_half)
	var corner_outer := Vector2(outer * cos_half, outer * sin_half)
	var nearest := minf(local.distance_to(corner_inner), local.distance_to(corner_outer))
	nearest = minf(nearest, _distance_to_segment(local, corner_inner, corner_outer))
	return nearest <= radius


static func _distance_to_segment(point: Vector2, from: Vector2, to: Vector2) -> float:
	var segment := to - from
	var length_squared := segment.length_squared()
	if length_squared <= 0.000001:
		return point.distance_to(from)
	var weight := clampf((point - from).dot(segment) / length_squared, 0.0, 1.0)
	return point.distance_to(from + segment * weight)
