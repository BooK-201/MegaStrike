class_name SkillBoomerangRing
extends CharacterBody2D

## 回旋彩圈的本体：去程按圆形碰撞体检测墙、屏障与球门并折返，
## 回程直线追向施放者当前位置并忽略地形；去程与回程各自重置命中记录。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const WALL_MASK := 9
const RING_COLORS: Array[Color] = [
	Color(1.0, 0.42, 0.54, 0.95),
	Color(1.0, 0.76, 0.3, 0.95),
	Color(0.42, 0.86, 0.72, 0.95),
	Color(0.48, 0.68, 1.0, 0.95),
]

var owner_unit: Unit
var source_slot := -1
var source_skill: Skill
var direction := Vector2.RIGHT
var outbound_speed := 260.0
var return_speed := 320.0
var max_distance := 210.0
var ring_radius := 26.0
var damage := 12.0
var knockback_speed := 130.0
var knockback_duration := 0.16
var ball_kick_speed := 170.0

var _travelled := 0.0
var _returning := false
var _finished := false
var _spin := 0.0
var _outbound_hits := {}
var _return_hits := {}


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	collision_layer = 0
	collision_mask = WALL_MASK
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING
	var shape := CircleShape2D.new()
	shape.radius = maxf(ring_radius, 1.0)
	var shape_node := CollisionShape2D.new()
	shape_node.shape = shape
	add_child(shape_node)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _finished:
		return
	if owner_unit == null or not is_instance_valid(owner_unit):
		dismiss()
		return
	_spin += delta * 7.0
	if not _returning:
		var motion := direction.normalized() * maxf(outbound_speed, 0.0) * delta
		var collision := move_and_collide(motion)
		_travelled += motion.length()
		_apply_hits(direction.normalized(), _outbound_hits)
		if collision != null or _travelled >= max_distance:
			_begin_return()
	else:
		var to_caster := owner_unit.global_position - global_position
		var distance := to_caster.length()
		var travel := maxf(return_speed, 0.0) * delta
		var return_direction := to_caster / distance if distance > 0.001 else -direction.normalized()
		if distance <= maxf(travel, 3.0):
			_apply_hits(return_direction, _return_hits)
			_finish_return()
			return
		global_position += return_direction * travel
		_apply_hits(return_direction, _return_hits)
	queue_redraw()


## 进入回程：清空最近一次命中记录，同一目标可在回程再被命中一次。
func _begin_return() -> void:
	if _returning:
		return
	_returning = true
	_return_hits.clear()


## 对圆形范围内尚未在本次行程中被命中的敌人与球结算轻攻击；攻击方向取运动方向。
func _apply_hits(motion_direction: Vector2, hit_map: Dictionary) -> void:
	if owner_unit == null or not is_instance_valid(owner_unit) or owner_unit.get_tree() == null:
		return
	var attack_direction := motion_direction.normalized()
	if attack_direction.is_zero_approx():
		attack_direction = direction.normalized()
	for node in owner_unit.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target.team == owner_unit.team or target.is_invulnerable():
			continue
		var target_id := target.get_instance_id()
		if hit_map.has(target_id):
			continue
		if target.global_position.distance_to(global_position) > ring_radius + target.get_body_radius():
			continue
		hit_map[target_id] = true
		target.take_light_hit(
			damage, attack_direction, knockback_speed, knockback_duration, owner_unit)
	var ball := owner_unit.get_tree().get_first_node_in_group(Ball.GROUP_NAME) as Ball
	if ball == null or ball.is_attack_protected():
		return
	var ball_id := ball.get_instance_id()
	if hit_map.has(ball_id) or ball.global_position.distance_to(global_position) > ring_radius + ball.get_radius():
		return
	hit_map[ball_id] = true
	ball.redirect(ball_kick_speed, attack_direction, owner_unit)


## 回到施放者：清除来源栏位的生效标记并消失。
func _finish_return() -> void:
	if _finished:
		return
	_finished = true
	if (
		owner_unit != null and is_instance_valid(owner_unit)
		and source_skill != null and source_slot >= 0
		and owner_unit.get_skill(source_slot) == source_skill
	):
		owner_unit.set_skill_active(source_slot, false)
	queue_free()


## 重新开球或调试替换技能栏位时立即清理；生效标记由单位重置或替换流程清除。
func dismiss() -> void:
	if _finished:
		return
	_finished = true
	set_physics_process(false)
	queue_free()


func _draw() -> void:
	var radius := maxf(ring_radius, 1.0)
	# 彩圈由四段偏转的彩色弧段与中间的浅色内环组成，随行程旋转。
	for index in range(RING_COLORS.size()):
		var start_angle := _spin + TAU * float(index) / float(RING_COLORS.size())
		draw_arc(
			Vector2.ZERO, radius, start_angle, start_angle + TAU / float(RING_COLORS.size()) * 0.78,
			18, RING_COLORS[index], 4.2, true)
		var dot_angle := start_angle + PI / float(RING_COLORS.size())
		draw_circle(Vector2(cos(dot_angle), sin(dot_angle)) * radius, 2.6, RING_COLORS[index])
	draw_circle(Vector2.ZERO, radius, Color(1.0, 0.92, 0.76, 0.085))
	draw_arc(Vector2.ZERO, radius * 0.62, 0.0, TAU, 32, Color(1.0, 0.95, 0.8, 0.45), 1.4, true)


func get_perspective_visual_state() -> Dictionary:
	return {
		"kind": "boomerang",
		"radius": maxf(ring_radius, 1.0),
		"spin": _spin,
		"colors": RING_COLORS,
		"body_color": Color(1.0, 0.92, 0.76, 0.085),
		"inner_color": Color(1.0, 0.95, 0.8, 0.45),
	}
