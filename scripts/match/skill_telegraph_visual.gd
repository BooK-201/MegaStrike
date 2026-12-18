class_name SkillTelegraphVisual
extends Node2D

## 带前摇的范围技能占位视觉：支持扇形与指定方向上的圆形。
## 前摇期间显示较淡覆盖层与攻击范围，命中生效时短暂变亮，然后消失。
## 行动锁被打断、重新开球或调试切换时由自身检查或球场效果清理移除。

## 临时技能效果分组；重新开球时由球场统一清理。
const EFFECT_GROUP_NAME: StringName = &"skill_effects"

enum Shape { FAN, CIRCLE }

const WINDUP_ALPHA := 0.22
const IMPACT_ALPHA := 0.46
const OUTLINE_ALPHA := 0.85
const LINE_WIDTH := 1.5

## 施放者与来源栏位；供调试切换技能和球场清理使用。
var owner_unit: Unit
var source_slot := -1
## 用于确认前摇是否仍有效的行动锁信息。
var caster: Unit
var action_token := -1
var shape := Shape.FAN
## 扇形半径、张角（弧度）；只用于 FAN。
var reach := 0.0
var arc_radians := 0.0
## 圆形中心的前向偏移与半径；只用于 CIRCLE。
var offset_distance := 0.0
var radius := 0.0
var windup_time := 0.0
var impact_duration := 0.0
var color := Color(1.0, 0.55, 0.2, 1.0)

var _elapsed := 0.0
var _impact_started := false
var _dismissed := false


func _ready() -> void:
	z_index = 1
	add_to_group(EFFECT_GROUP_NAME)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return

	_elapsed += delta
	if _elapsed < windup_time:
		if not _has_valid_action():
			dismiss()
			return
	elif not _impact_started:
		_impact_started = true
		queue_redraw()

	if _elapsed >= windup_time + maxf(impact_duration, 0.0):
		dismiss()


func _has_valid_action() -> bool:
	return (
		caster != null
		and is_instance_valid(caster)
		and caster.is_skill_action_active(action_token)
	)


## 由球场或调试切换清理：立即停止并消失。
func dismiss() -> void:
	if _dismissed:
		return
	_dismissed = true
	set_physics_process(false)
	queue_free()


func _draw() -> void:
	var alpha := IMPACT_ALPHA if _impact_started else WINDUP_ALPHA
	var fill := color
	fill.a = alpha
	var outline := color
	outline.a = OUTLINE_ALPHA

	if shape == Shape.CIRCLE:
		var center := Vector2(maxf(offset_distance, 0.0), 0.0)
		draw_circle(center, maxf(radius, 0.0), fill)
		draw_arc(center, maxf(radius, 0.0), 0.0, TAU, 36, outline, LINE_WIDTH, true)
		draw_line(center, center + Vector2(maxf(radius, 0.0) * 0.9, 0.0), outline, LINE_WIDTH + 0.5, true)
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(maxf(radius, 0.0) * 0.9 + 8.0, 0.0),
			center + Vector2(maxf(radius, 0.0) * 0.9, -5.0),
			center + Vector2(maxf(radius, 0.0) * 0.9, 5.0),
		]), outline)
		return

	var half_angle := clampf(arc_radians, 0.0, TAU) * 0.5
	var fan_reach := maxf(reach, 0.0)
	if fan_reach <= 0.0 or half_angle <= 0.0:
		return
	var points := PackedVector2Array()
	points.append(Vector2.ZERO)
	var segments := maxi(8, int(ceil(arc_radians / 0.18)))
	for index in range(segments + 1):
		var angle := lerpf(-half_angle, half_angle, float(index) / float(segments))
		points.append(Vector2.RIGHT.rotated(angle) * fan_reach)
	draw_colored_polygon(points, fill)
	var outline_points := PackedVector2Array(points)
	outline_points.append(Vector2.ZERO)
	draw_polyline(outline_points, outline, LINE_WIDTH, true)
