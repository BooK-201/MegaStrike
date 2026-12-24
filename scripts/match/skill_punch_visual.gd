class_name HeavyPunchVisual
extends Node2D

## 重拳范围的临时视觉：在施放者身上画一块随朝向旋转的半透明纯色矩形，并随施放者移动。
## 前摇期间显示较淡的覆盖层；命中生效时短暂变为更亮的覆盖层，然后消失。
## 我方蓝色、敌方红色，敌方的不透明度略高。
## 前摇被打断或重新开球时由自身检查或球场的效果清理移除。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"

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
var _impact_elapsed := 0.0
var _dismissed := false


func _ready() -> void:
	PitchDraw.register(self)
	z_index = -1
	add_to_group(EFFECT_GROUP_NAME)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return

	if _impact_started:
		_impact_elapsed += delta
		if _impact_elapsed >= maxf(impact_duration, 0.0):
			dismiss()
		return

	_elapsed += delta
	if _elapsed < windup_time:
		if not _has_valid_action():
			dismiss()
		return

	_impact_started = true
	_impact_elapsed = 0.0
	queue_redraw()
	if maxf(impact_duration, 0.0) <= 0.0:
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
	var team := Unit.TEAM_OWN
	if owner_unit != null and is_instance_valid(owner_unit):
		team = owner_unit.team
	var fill := SkillTelegraphVisual.get_team_range_color(team)
	fill.a = (
		SkillTelegraphVisual.get_impact_fill_alpha(team)
		if _impact_started
		else SkillTelegraphVisual.get_windup_fill_alpha(team)
	)
	var outline := SkillTelegraphVisual.get_team_range_color(team)
	outline.a = SkillTelegraphVisual.get_outline_alpha(team)
	PitchDraw.rect(self, rect, fill)
	PitchDraw.rect(self, rect, outline, false, SkillTelegraphVisual.LINE_WIDTH, true)
