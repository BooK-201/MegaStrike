class_name SkillHealPulse
extends Node2D

## 治疗弹命中队友后的环形治疗冲击占位视觉：只负责显示扩散圆环，不参与治疗或伤害判定。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const PULSE_COLOR := Color(0.55, 1.0, 0.72, 1.0)

var owner_unit: Unit
var source_slot := -1
var radius := 58.0
var duration := 0.35

var _elapsed := 0.0
var _dismissed := false


func _ready() -> void:
	z_index = -1
	add_to_group(EFFECT_GROUP_NAME)
	PitchDraw.register(self)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return
	_elapsed += delta
	if _elapsed >= maxf(duration, 0.0):
		dismiss()
		return
	queue_redraw()


## 重新开球或调试替换技能栏位时立即清理。
func dismiss() -> void:
	if _dismissed:
		return
	_dismissed = true
	set_physics_process(false)
	queue_free()


func _draw() -> void:
	var ratio := clampf(_elapsed / maxf(duration, 0.001), 0.0, 1.0)
	var current_radius := maxf(radius, 0.0) * (0.35 + 0.65 * ratio)
	var alpha := 1.0 - ratio
	PitchDraw.circle(self, Vector2.ZERO, current_radius, Color(PULSE_COLOR, 0.10 * alpha))
	PitchDraw.arc(self, Vector2.ZERO, current_radius, 0.0, TAU, 40, Color(PULSE_COLOR, 0.9 * alpha), 2.6, true)
	var inner := maxf(current_radius - 7.0, 0.0)
	PitchDraw.arc(self, Vector2.ZERO, inner, 0.0, TAU, 36, Color(PULSE_COLOR, 0.45 * alpha), 1.2, true)
	PitchDraw.line(self, Vector2(-5.0, 0.0), Vector2(5.0, 0.0), Color(PULSE_COLOR, alpha), 2.0, true)
	PitchDraw.line(self, Vector2(0.0, -5.0), Vector2(0.0, 5.0), Color(PULSE_COLOR, alpha), 2.0, true)
