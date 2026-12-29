class_name SkillShockPulse
extends Node2D

## 震荡重攻击冲击的短暂地面视觉：只显示扩散圆环与短刻线，不参与判定。
## 重新开球、试验场复位或调试替换技能栏位时由球场的临时效果清理移除。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"

## 施加者与来源技能栏位；供调试切换技能与球场清理使用。
var owner_unit: Unit
var source_slot := -1
## 冲击半径与视觉持续时间。
var radius := 0.0
var duration := 0.28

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


## 由球场或调试切换清理：立即停止并消失。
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
	var color := ShockStatus.SHOCK_COLOR
	PitchDraw.circle(self, Vector2.ZERO, current_radius, Color(color, 0.12 * alpha))
	PitchDraw.arc(self, Vector2.ZERO, current_radius, 0.0, TAU, 40, Color(color, 0.9 * alpha), 2.4, true)
	var inner := maxf(current_radius - 6.0, 0.0)
	PitchDraw.arc(self, Vector2.ZERO, inner, 0.0, TAU, 36, Color(color, 0.45 * alpha), 1.2, true)
	for index in range(4):
		var angle := TAU * float(index) / 4.0
		var dir := Vector2(cos(angle), sin(angle))
		PitchDraw.line(
			self, dir * maxf(current_radius - 4.0, 0.0), dir * (current_radius + 3.0),
			Color(color, 0.8 * alpha), 1.6, true)
