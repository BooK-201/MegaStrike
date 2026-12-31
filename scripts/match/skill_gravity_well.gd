class_name SkillGravityWell
extends Node2D

## 引力井运行时（D-248，词条“偏移”）：先按固定落地时间飞到落点，再短时存在并持续牵引。
## 球与冰冻角色（BallLike）每帧累加指向中心的球牵引加速度；未冰冻的敌方角色按角色牵引速度
## 逐帧位移，位移走 move_and_collide 并受墙体阻挡。不造成伤害，不牵引队友、召唤物与施放者。
## 重新开球、试验场复位与调试替换栏位时由 skill_effects 组清理（dismiss）。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const WELL_CORE_COLOR := Color(0.62, 0.38, 1.0, 0.95)
const WELL_RING_COLOR := Color(0.78, 0.62, 1.0, 0.9)
## 飞行中透视圆球的半径（D-253），2D 不再绘制投掷本体（D-257）。
const THROW_ORB_RADIUS := 5.0

var owner_unit: Unit
var source_slot := -1
var start_position := Vector2.ZERO
var target_position := Vector2.ZERO
var landing_time := 0.45
var radius := 92.0
var duration := 1.8
var ball_pull_acceleration := 260.0
var unit_pull_speed := 55.0
## 3D 投掷物抛物线的峰值视觉高度，单位：逻辑像素；只影响表现（D-260）。
var throw_height := 0.0

var _fall_elapsed := 0.0
var _flight_progress := 0.0
var _active_elapsed := 0.0
var _landed := false
var _dismissed := false
var _anim_time := 0.0


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	PitchDraw.register(self)
	z_index = 1
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return
	var step := maxf(delta, 0.0)
	_anim_time += step
	if not _landed:
		_fall_elapsed += step
		var progress := clampf(_fall_elapsed / maxf(landing_time, 0.001), 0.0, 1.0)
		_flight_progress = progress
		global_position = start_position.lerp(target_position, progress)
		if _fall_elapsed < maxf(landing_time, 0.0):
			queue_redraw()
			return
		_land()
	if _active_elapsed < maxf(duration, 0.0):
		_apply_pull(step)
	_active_elapsed += step
	if _active_elapsed >= maxf(duration, 0.0):
		_finish()
		return
	queue_redraw()


## 抵达落点：引力点固定在该处并开始牵引。
func _land() -> void:
	_landed = true
	global_position = target_position
	_active_elapsed = 0.0
	queue_redraw()


## 本帧牵引：球类目标加速度，未冰冻的敌方角色按速度位移。
func _apply_pull(delta: float) -> void:
	var center := global_position
	var pull_radius := maxf(radius, 0.0)
	if pull_radius <= 0.0:
		return
	var tree := get_tree()
	if tree == null:
		return
	var accel := maxf(ball_pull_acceleration, 0.0)
	if accel > 0.0:
		for ball_like in BallLike.collect(tree):
			var offset := center - ball_like.global_position
			var distance := offset.length()
			if distance <= 0.001:
				continue
			if distance > pull_radius + BallLike.get_radius(ball_like):
				continue
			BallLike.add_velocity(ball_like, offset / distance * accel * delta)

	var speed := maxf(unit_pull_speed, 0.0)
	if speed <= 0.0 or not is_instance_valid(owner_unit):
		return
	for node in tree.get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == owner_unit or target.team == owner_unit.team:
			continue
		if target.is_frozen_state() or target.is_invulnerable() or target.is_queued_for_deletion():
			continue
		var offset := center - target.global_position
		var distance := offset.length()
		if distance <= 0.001:
			continue
		if distance > pull_radius + target.get_body_radius():
			continue
		var move_step := minf(speed * delta, distance)
		if move_step > 0.0:
			target.move_and_collide(offset / distance * move_step)


func _draw() -> void:
	var pull_radius := maxf(radius, 0.0)
	var team := Unit.TEAM_OWN
	if is_instance_valid(owner_unit):
		team = owner_unit.team
	var base := SkillTelegraphVisual.get_team_range_color(team)
	if not _landed:
		var target_local := target_position - global_position
		if pull_radius > 0.0:
			PitchDraw.circle(self, target_local, pull_radius, Color(base, 0.08))
			PitchDraw.arc(self, target_local, pull_radius, 0.0, TAU, 48, Color(base, 0.5), 1.5, true)
		# 飞行中的投掷本体只显示 3D 圆球（D-257），2D 仅保留落点范围提示。
		return
	if pull_radius <= 0.0:
		return
	var life_ratio := clampf((maxf(duration, 0.0) - _active_elapsed) / maxf(duration, 0.001), 0.0, 1.0)
	PitchDraw.circle(self, Vector2.ZERO, pull_radius, Color(WELL_CORE_COLOR, 0.06 + life_ratio * 0.05))
	PitchDraw.arc(
		self, Vector2.ZERO, pull_radius, 0.0, TAU, 48,
		Color(WELL_RING_COLOR, 0.4 + life_ratio * 0.3), 2.0, true)
	# 三圈向内旋转的弧段表现持续牵引。
	for index in range(3):
		var spin := _anim_time * 1.8 + float(index) * TAU / 3.0
		var inner := pull_radius * (0.35 + 0.2 * float(index))
		PitchDraw.arc(
			self, Vector2.ZERO, inner, spin, spin + PI * 0.7, 16,
			Color(WELL_RING_COLOR, 0.45), 1.6, true)
	PitchDraw.circle(self, Vector2.ZERO, maxf(pull_radius * 0.10, 4.0), Color(WELL_CORE_COLOR, 0.85))


func _finish() -> void:
	if _dismissed:
		return
	_dismissed = true
	set_physics_process(false)
	queue_free()


## 重新开球、试验场复位或调试替换栏位时立即清理。
func dismiss() -> void:
	_finish()


## 透视表现只读状态（D-253、D-257）：飞行中的投掷核心以对应颜色的实体圆球显示并按抛物线运动，
## 落地后只保留地面范围反馈。
func get_perspective_visual_state() -> Dictionary:
	var flight_direction := target_position - global_position
	if flight_direction.is_zero_approx():
		flight_direction = target_position - start_position
	flight_direction = flight_direction.normalized() if not flight_direction.is_zero_approx() else Vector2.RIGHT
	return {
		"kind": "orb",
		"radius": THROW_ORB_RADIUS,
		"body_color": WELL_CORE_COLOR,
		"direction": flight_direction,
		"body_visible": not _landed and not _dismissed,
		"flight_progress": _flight_progress,
		"arc_height": maxf(throw_height, 0.0),
	}
