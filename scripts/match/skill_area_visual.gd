class_name SkillAreaVisual
extends Node2D

## 范围爆炸的临时视觉：在命中点画一个半透明圆形，并在短时间内淡出。
## 仅表现，不参与判定；重新开球或调试切换时由球场的效果清理移除。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"

## 施放者与来源技能栏位；供调试切换技能与球场清理使用。
var owner_unit: Unit
var source_slot := -1
## 爆炸半径与持续时间。
var radius := 0.0
var duration := 0.2
var color := Color(1.0, 0.55, 0.15, 1.0)

var _elapsed := 0.0
var _dismissed := false


func _ready() -> void:
	PitchDraw.register(self)
	z_index = 1
	add_to_group(EFFECT_GROUP_NAME)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return
	_elapsed += delta
	if _elapsed >= maxf(duration, 0.0):
		dismiss()
		return
	queue_redraw()


## 由球场或调试切换清理：立即停止并消失。
func dismiss() -> void:
	if _dismissed:
		return
	_dismissed = true
	set_physics_process(false)
	queue_free()


func _draw() -> void:
	var fade := 1.0 - clampf(_elapsed / maxf(duration, 0.001), 0.0, 1.0)
	var fill := color
	fill.a = minf(color.a, 0.35) * fade
	var outline := color
	outline.a = minf(color.a, 0.85) * fade
	PitchDraw.circle(self, Vector2.ZERO, maxf(radius, 0.0), fill)
	PitchDraw.arc(self, Vector2.ZERO, maxf(radius, 0.0), 0.0, TAU, 40, outline, 1.5, true)
