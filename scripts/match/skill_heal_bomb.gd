class_name SkillHealBomb
extends Area2D

## 治疗弹：追踪指定队友，可直接穿过普通墙体与地形，但会被任何临时屏障挡住。
## 到达队友后回复生命并产生一次环形重攻击冲击；飞行中持续用圆环标出当前追踪目标。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const BODY_COLOR := Color(0.48, 0.95, 0.68, 1.0)
const TRACK_COLOR := Color(0.58, 1.0, 0.78, 0.65)

var owner_unit: Unit
var source_slot := -1
var target_unit: Unit
var direction := Vector2.RIGHT
var speed := 240.0
var turn_radians_per_second := 8.0
var radius := 7.0
var heal_amount := 25.0
var pulse_radius := 58.0
var pulse_damage := 18.0
var pulse_knockback_speed := 220.0
var pulse_knockback_duration := 0.25
var pulse_ball_speed := 240.0
var pulse_visual_duration := 0.35

var _consumed := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	PitchDraw.register(self)
	collision_layer = 0
	collision_mask = 15
	monitoring = true
	var shape_node := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = maxf(radius, 1.0)
	shape_node.shape = circle
	add_child(shape_node)
	body_entered.connect(_on_body_entered)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _consumed:
		return
	if target_unit == null or not is_instance_valid(target_unit) or owner_unit == null or not is_instance_valid(owner_unit):
		_consume()
		return
	var desired := target_unit.global_position - global_position
	if desired.length_squared() <= 0.001:
		_impact()
		return
	direction = direction.normalized() if not direction.is_zero_approx() else desired.normalized()
	var max_step := maxf(turn_radians_per_second, 0.0) * maxf(delta, 0.0)
	var turn := clampf(direction.angle_to(desired.normalized()), -max_step, max_step)
	direction = direction.rotated(turn).normalized()
	global_position += direction * maxf(speed, 0.0) * delta
	if global_position.distance_to(target_unit.global_position) <= target_unit.get_body_radius() + radius + 2.0:
		_impact()
		return
	queue_redraw()


func _on_body_entered(body: Node) -> void:
	if _consumed or body == null:
		return
	if body is SkillBarrier:
		_consume()
		return
	if body == target_unit and body is Unit:
		_impact()
		return
	# 普通墙、球门、球与其他角色都不阻挡治疗弹；只有屏障与到达目标会结算。


func _impact() -> void:
	if _consumed or target_unit == null or not is_instance_valid(target_unit):
		return
	if target_unit.is_queued_for_deletion() or owner_unit == null or not is_instance_valid(owner_unit):
		_consume()
		return
	var impact_position := target_unit.global_position
	target_unit.heal(maxf(heal_amount, 0.0))
	SkillArea.apply_blast(
		owner_unit, impact_position, pulse_radius, pulse_damage,
		pulse_knockback_speed, pulse_knockback_duration, pulse_ball_speed)
	var field := get_parent()
	if field != null:
		var visual := SkillHealPulse.new()
		visual.name = "SkillHealPulse"
		visual.owner_unit = owner_unit
		visual.source_slot = source_slot
		visual.radius = maxf(pulse_radius, 0.0)
		visual.duration = maxf(pulse_visual_duration, 0.0)
		field.add_child(visual)
		visual.global_position = impact_position
	_consume()


func _consume() -> void:
	if _consumed:
		return
	_consumed = true
	set_deferred("monitoring", false)
	queue_free()


## 重新开球或调试替换技能栏位时立即清理。
func dismiss() -> void:
	if _consumed:
		return
	_consumed = true
	set_physics_process(false)
	set_deferred("monitoring", false)
	queue_free()


func _draw() -> void:
	_draw_ground_feedback()
	_draw_body()


func _draw_ground_feedback() -> void:
	if target_unit == null or not is_instance_valid(target_unit):
		return
	var target_local := target_unit.global_position - global_position
	PitchDraw.dashed_line(self, Vector2.ZERO, target_local, Color(TRACK_COLOR, 0.4), 1.5, 7.0, true)
	PitchDraw.arc(
		self, target_local, target_unit.get_body_radius() + 7.0,
		0.0, TAU, 28, TRACK_COLOR, 2.0, true)


func _draw_body() -> void:
	var radius_resolved := maxf(radius, 1.0)
	PitchDraw.circle(self, Vector2.ZERO, radius_resolved, BODY_COLOR)
	PitchDraw.arc(
		self, Vector2.ZERO, radius_resolved + 2.0,
		0.0, TAU, 20, Color(0.9, 1.0, 0.94, 0.9), 1.5, true)
	PitchDraw.line(self, Vector2(-3.5, 0.0), Vector2(3.5, 0.0), Color.WHITE, 1.6, true)
	PitchDraw.line(self, Vector2(0.0, -3.5), Vector2(0.0, 3.5), Color.WHITE, 1.6, true)


func get_perspective_visual_state() -> Dictionary:
	return {
		"kind": "heal_bomb",
		"radius": maxf(radius, 1.0),
		"body_color": BODY_COLOR,
		"outline_color": Color.WHITE,
		"highlight_color": Color.WHITE,
		"direction": direction,
	}
