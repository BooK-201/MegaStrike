class_name HeavyPunchVisual
extends Node2D

## 重拳范围的临时视觉：在施放位置画一块随朝向旋转的半透明纯色矩形。
## 前摇期间显示较淡的覆盖层；命中生效时短暂变为更亮的覆盖层，然后消失。
## 前摇被打断或重新开球时由自身检查或球场的效果清理移除。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const WINDUP_FILL := Color(1.0, 0.82, 0.25, 0.22)
const IMPACT_FILL := Color(1.0, 0.92, 0.55, 0.42)

## 施放者与来源栏位；供调试切换技能和球场清理使用。
var owner_unit: Unit
var source_slot := -1
## 用于确认前摇是否仍有效的行动锁信息。
var caster: Unit
var action_token := -1
## 与重拳判定一致的矩形尺寸，以及视觉效果时间。
var punch_length := 0.0
var punch_width := 0.0
var windup_time := 0.0
var impact_duration := 0.0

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

	if _elapsed >= windup_time + impact_duration:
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
	var rect := Rect2(0.0, -punch_width * 0.5, punch_length, punch_width)
	draw_rect(rect, IMPACT_FILL if _impact_started else WINDUP_FILL)
