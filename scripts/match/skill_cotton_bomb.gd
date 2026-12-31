class_name SkillCottonBomb
extends Node2D

## 棉花炸弹飞行体与落地爆炸：由 CottonBombSkill 生成并配置参数。
## 按固定 landing_time 从起点飞向目标落点（越过地形与屏障）；落地时对范围内所有角色
## （不分队伍，含队友与施放者本人）、所有召唤物与球各结算一次重攻击，受击方向为爆心指向目标。
## 重新开球与调试替换栏位时由 skill_effects 组清理（dismiss）。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BOMB_COLOR := Color(0.97, 0.86, 0.92, 0.95)
const BOMB_OUTLINE_COLOR := Color(0.72, 0.45, 0.58, 0.95)
const BLAST_COLOR := Color(1.0, 0.72, 0.86, 0.95)

var owner_unit: Unit
var source_slot := -1
var start_position := Vector2.ZERO
var target_position := Vector2.ZERO
var fallback_direction := Vector2.RIGHT
var landing_time := 0.8
var radius := 14.0
var explosion_radius := 105.0
var damage := 0.0
var knockback_speed := 0.0
var ball_kick_speed := 0.0
var visual_duration := 0.3
## 3D 投掷物抛物线的峰值视觉高度，单位：逻辑像素；只影响表现（D-260）。
var throw_height := 0.0

var _elapsed := 0.0
var _flight_progress := 0.0
var _landed := false
var _dismissed := false


func _ready() -> void:
	PitchDraw.register(self)
	z_index = 1
	add_to_group(EFFECT_GROUP_NAME)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed or _landed:
		return
	var step := maxf(delta, 0.0)
	_elapsed += step
	var progress := clampf(_elapsed / maxf(landing_time, 0.001), 0.0, 1.0)
	_flight_progress = progress
	global_position = start_position.lerp(target_position, progress)
	if _elapsed >= maxf(landing_time, 0.0):
		_explode()
		return
	queue_redraw()


func _draw() -> void:
	if _landed or _dismissed:
		return
	var target_local := target_position - global_position
	var blast_radius := maxf(explosion_radius, 0.0)
	if blast_radius > 0.0:
		var team := Unit.TEAM_ENEMY
		if owner_unit != null and is_instance_valid(owner_unit):
			team = owner_unit.team
		var range_color := SkillTelegraphVisual.get_team_range_color(team)
		PitchDraw.circle(self, target_local, blast_radius, Color(range_color, SkillTelegraphVisual.get_windup_fill_alpha(team)))
		PitchDraw.arc(self, target_local, blast_radius, 0.0, TAU, 40, Color(range_color, SkillTelegraphVisual.get_outline_alpha(team)), 1.5, true)
	# 飞行中的投掷本体只显示 3D 圆球（D-257），2D 仅保留落点爆炸范围提示。


## 在落点结算不分队伍的重攻击爆炸：每个目标只结算一次。
func _explode() -> void:
	if _landed or _dismissed:
		return
	_landed = true
	var center := target_position
	var source := owner_unit if is_instance_valid(owner_unit) else null
	var fallback := fallback_direction if not fallback_direction.is_zero_approx() else Vector2.RIGHT
	var blast_radius := maxf(explosion_radius, 0.0)
	var tree := get_tree()
	if tree != null and blast_radius > 0.0:
		for node in tree.get_nodes_in_group(Unit.GROUP_NAME):
			var target := node as Unit
			if target == null or target.is_invulnerable():
				continue
			if target.is_frozen_state():
				continue
			var offset := target.global_position - center
			if offset.length() > blast_radius + target.get_body_radius():
				continue
			var radial := offset.normalized() if not offset.is_zero_approx() else fallback
			target.take_heavy_hit(damage, radial, knockback_speed, source)

		for node in tree.get_nodes_in_group(SkillTurret.GROUP_NAME):
			var turret := node as SkillTurret
			if turret == null or not turret.is_alive():
				continue
			var turret_offset := turret.global_position - center
			if turret_offset.length() > blast_radius + turret.get_body_radius():
				continue
			var turret_radial := (
				turret_offset.normalized() if not turret_offset.is_zero_approx()
				else fallback)
			turret.take_heavy_hit(damage, turret_radial, knockback_speed)

		for ball in BallLike.collect(tree):
			var ball_offset := ball.global_position - center
			if ball_offset.length() > blast_radius + BallLike.get_radius(ball):
				continue
			var ball_radial := (
				ball_offset.normalized() if not ball_offset.is_zero_approx()
				else fallback)
			BallLike.redirect(ball, maxf(ball_kick_speed, 0.0), ball_radial, source)

	var field := get_parent()
	if field != null and blast_radius > 0.0:
		var visual := SkillAreaVisual.new()
		visual.owner_unit = source
		visual.source_slot = source_slot
		visual.radius = blast_radius
		visual.duration = maxf(visual_duration, 0.0)
		visual.color = BLAST_COLOR
		field.add_child(visual)
		visual.global_position = center

	_dismissed = true
	set_physics_process(false)
	queue_free()


## 重新开球或调试替换技能栏位时立即清理，不触发爆炸。
func dismiss() -> void:
	if _dismissed:
		return
	_dismissed = true
	set_physics_process(false)
	queue_free()


## 透视表现只读状态（D-253、D-257）：飞行中的炸弹以对应颜色的实体圆球显示并按抛物线运动；
## 飞行位置与判定仍以 2D 实体为准。
func get_perspective_visual_state() -> Dictionary:
	var flight_direction := target_position - global_position
	if flight_direction.is_zero_approx():
		flight_direction = fallback_direction
	flight_direction = flight_direction.normalized() if not flight_direction.is_zero_approx() else Vector2.RIGHT
	return {
		"kind": "orb",
		"radius": maxf(radius, 1.0),
		"body_color": BOMB_COLOR,
		"outline_color": BOMB_OUTLINE_COLOR,
		"direction": flight_direction,
		"body_visible": not _landed and not _dismissed,
		"flight_progress": _flight_progress,
		"arc_height": maxf(throw_height, 0.0),
	}
