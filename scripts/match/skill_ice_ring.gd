class_name SkillIceRing
extends Node2D

## 寒冰环：先飞到指定落点（飞行忽略地形与屏障），之后三段脉冲每一段都对范围内敌人造成轻攻击并施加冰冻，
## 同时把环内的球沿离开环心方向击飞；环存在期间停留在环内的敌人冰冻剩余时间不减少。
## 碰到环边缘即算命中。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
## 已落地且仍存在的冰环加入该组；Unit 推进状态计时时据此暂停环内敌人的冰冻倒计时。
const FREEZE_FIELD_GROUP: StringName = &"ice_ring_freeze_fields"
const THROW_COLOR := Color(0.46, 0.8, 1.0, 0.95)
const RING_COLOR := Color(0.45, 0.8, 1.0, 1.0)
## 飞行中 3D 投掷圆球半径与抛物线视觉参数（只影响透视表现，D-257）。
const THROW_ORB_RADIUS := 6.0

var owner_unit: Unit
var source_slot := -1
var throw_speed := 420.0
var ring_radius := 68.0
var ring_duration := 3.0
var pulse_count := 3
var pulse_interval := 1.0
var landing_damage := 16.0
var landing_knockback_speed := 180.0
var freeze_duration := 2.0
var landing_ball_kick_speed := 220.0
var flight_time := 0.0
## 3D 投掷物抛物线的峰值视觉高度，单位：逻辑像素；只影响表现（D-260）。
var throw_height := 0.0

var _flight_left := 0.0
var _flight_progress := 0.0
var _ring_left := 0.0
var _pulse_timer := 0.0
var _pulses_left := 0
var _pulse_visual := 0.0
var _landed := false
var _dismissed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(Skill.REFLECTABLE_PROJECTILE_GROUP)
	PitchDraw.register(self)
	_flight_left = maxf(flight_time, 0.0)
	_ring_left = maxf(ring_duration, 0.0)
	_pulses_left = maxi(pulse_count, 0)
	if _flight_left <= 0.0:
		_land()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return
	if not _landed:
		_flight_left -= delta
		if _flight_left > 0.0:
			var total_time := maxf(flight_time, 0.001)
			var ratio := clampf(1.0 - _flight_left / total_time, 0.0, 1.0)
			_flight_progress = ratio
			# 飞行轨迹按总位移线性推进；target_position 存在 meta 中，避免每帧访问施放者位置。
			var target: Vector2 = get_meta("landing_position", global_position)
			var origin: Vector2 = get_meta("throw_origin", global_position)
			global_position = origin.lerp(target, ratio)
			queue_redraw()
			return
		_land()
		return
	_ring_left = maxf(_ring_left - delta, 0.0)
	_pulse_timer -= delta
	_pulse_visual = maxf(_pulse_visual - delta, 0.0)
	while _pulses_left > 0 and _pulse_timer <= 0.0:
		_pulse()
		_pulse_timer += maxf(pulse_interval, 0.01)
	if _ring_left <= 0.0:
		_finish()
	queue_redraw()


func _land() -> void:
	_landed = true
	_flight_progress = 1.0
	remove_from_group(Skill.REFLECTABLE_PROJECTILE_GROUP)
	add_to_group(FREEZE_FIELD_GROUP)
	global_position = get_meta("landing_position", global_position)
	_pulse_timer = maxf(pulse_interval, 0.01)
	_pulse_visual = 0.25
	# 落地立即触发第一段带轻攻击与冰冻的脉冲，之后按间隔触发剩余段数。
	_pulse()
	queue_redraw()


func _pulse() -> void:
	if _pulses_left <= 0 or owner_unit == null or not is_instance_valid(owner_unit):
		_pulses_left = 0
		return
	_pulses_left -= 1
	_pulse_visual = 0.25
	if owner_unit.get_tree() == null:
		return
	for node in owner_unit.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target.team == owner_unit.team or target.is_invulnerable():
			continue
		if target.is_frozen_state():
			continue
		if target.global_position.distance_to(global_position) > maxf(ring_radius, 0.0) + target.get_body_radius():
			continue
		var hit_direction := target.global_position - global_position
		if hit_direction.is_zero_approx():
			hit_direction = owner_unit.facing
		target.take_light_hit(
			landing_damage, hit_direction, landing_knockback_speed, owner_unit)
		target.apply_chill(freeze_duration)
	var radius := maxf(ring_radius, 0.0)
	var ball_like := SkillArea._find_ball_in_region(owner_unit, global_position, radius + 32.0)
	if (
		ball_like != null
		and ball_like.global_position.distance_to(global_position)
			<= radius + BallLike.get_radius(ball_like)
	):
		var ball_offset := ball_like.global_position - global_position
		var kick_direction := ball_offset.normalized() if not ball_offset.is_zero_approx() else owner_unit.facing
		if kick_direction.is_zero_approx():
			kick_direction = Vector2.RIGHT
		BallLike.redirect(
			ball_like, maxf(landing_ball_kick_speed, 0.0), kick_direction, owner_unit)


## 环已落地且仍存在时，环内的单位冰冻剩余时间暂停减少；离开环或环消失后继续计时。
func is_freeze_holding(point: Vector2, body_radius: float) -> bool:
	return (
		_landed and not _dismissed and _ring_left > 0.0
		and point.distance_to(global_position) <= maxf(ring_radius, 0.0) + maxf(body_radius, 0.0)
	)


func _finish() -> void:
	if _dismissed:
		return
	_dismissed = true
	remove_from_group(FREEZE_FIELD_GROUP)
	set_physics_process(false)
	queue_free()


## 反射力场判定力场范围时附加的冰环半径。
func get_reflect_radius() -> float:
	return maxf(ring_radius, 0.0)


## 被反射力场反弹（D-250）：仍处于投掷飞行中时沿原路反向飞回，落地后以新施放者队伍结算脉冲；
## 已落地或已结束时不可反射。
func reflect_projectile(new_owner: Unit) -> void:
	if _dismissed or _landed or new_owner == null or not is_instance_valid(new_owner):
		return
	var origin: Vector2 = get_meta("throw_origin", global_position)
	var target: Vector2 = get_meta("landing_position", global_position)
	var travel := target - origin
	if travel.is_zero_approx():
		return
	var total := maxf(flight_time, 0.001)
	var ratio := clampf(1.0 - _flight_left / total, 0.0, 1.0)
	var reverse_direction := -travel.normalized()
	var remaining_distance := travel.length() * clampf(1.0 - ratio, 0.0, 1.0)
	var current := global_position
	var new_landing := current + reverse_direction * remaining_distance
	var remaining_time := maxf(_flight_left, 0.0)
	owner_unit = new_owner
	source_slot = -1
	flight_time = remaining_time
	_flight_left = remaining_time
	_flight_progress = 0.0
	set_meta("throw_origin", current)
	set_meta("landing_position", new_landing)
	queue_redraw()


## 重新开球或调试替换技能栏位时立即清理。
func dismiss() -> void:
	_finish()


func _draw() -> void:
	_draw_ground_feedback()


func _draw_ground_feedback() -> void:
	if not _landed:
		var target: Vector2 = get_meta("landing_position", global_position)
		PitchDraw.dashed_line(
			self, Vector2.ZERO, target - global_position,
			Color(THROW_COLOR, 0.55), 1.5, 8.0, true)
		return
	var radius := maxf(ring_radius, 0.0)
	var life_ratio := clampf(_ring_left / maxf(ring_duration, 0.001), 0.0, 1.0)
	PitchDraw.circle(
		self, Vector2.ZERO, radius,
		Color(RING_COLOR, 0.08 + life_ratio * 0.035))
	PitchDraw.arc(
		self, Vector2.ZERO, radius, 0.0, TAU, 48,
		Color(RING_COLOR, 0.45 + life_ratio * 0.35), 2.0, true)
	PitchDraw.arc(
		self, Vector2.ZERO, maxf(radius - 4.0, 0.0),
		0.0, TAU, 48, Color(RING_COLOR, 0.18), 1.0, true)
	if _pulse_visual > 0.0:
		var pulse_ratio := 1.0 - _pulse_visual / 0.25
		var pulse_radius := radius * (0.45 + pulse_ratio * 0.6)
		PitchDraw.circle(
			self, Vector2.ZERO, pulse_radius,
			Color(RING_COLOR, 0.16 * (1.0 - pulse_ratio)))
		PitchDraw.arc(
			self, Vector2.ZERO, pulse_radius, 0.0, TAU, 48,
			Color(0.85, 0.97, 1.0, 0.85 * (1.0 - pulse_ratio)), 2.8, true)
	for index in range(_pulses_left):
		var angle := -PI * 0.5 + TAU * float(index) / float(maxi(pulse_count, 1))
		PitchDraw.circle(
			self, Vector2(cos(angle), sin(angle)) * (radius + 8.0),
			2.2, Color(RING_COLOR, 0.75))


func get_perspective_visual_state() -> Dictionary:
	var target: Vector2 = get_meta("landing_position", global_position)
	var origin: Vector2 = get_meta("throw_origin", target)
	var flight_direction := target - global_position
	if flight_direction.length_squared() <= 0.0001:
		flight_direction = Vector2.RIGHT
	else:
		flight_direction = flight_direction.normalized()
	return {
		"kind": "orb",
		"radius": THROW_ORB_RADIUS,
		"body_color": THROW_COLOR,
		"direction": flight_direction,
		"body_visible": not _landed,
		"flight_progress": _flight_progress,
		"arc_height": maxf(throw_height, 0.0),
	}
