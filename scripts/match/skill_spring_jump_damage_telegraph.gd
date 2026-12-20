class_name SkillSpringJumpDamageTelegraph
extends Node2D

## 弹簧跳跃的落点伤害范围提示：只用于不由玩家本人操控的施放者（AI 队友、敌人，
## 以及作者观察场中交给 AI 接管的玩家单位）。
## 在当前这一跳的落点显示与落地轻攻击判定同半径的圆形范围，不显示最大跳跃距离、轨迹或下一跳预测。
## 只作表现，不参与判定；每次起跳替换旧提示，落地、连跳被打断或重新开球时清理。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const CIRCLE_SEGMENTS := 40

var owner_unit: Unit
var source_slot := -1
var attack_radius := 44.0
var duration := 0.27

var _left := 0.0
var _finished := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(SkillSpringJumpPreview.GROUP_NAME)
	_left = maxf(duration, 0.0)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _finished:
		return
	if (
		owner_unit == null or not is_instance_valid(owner_unit)
		or not owner_unit.is_chained_jump_active()
	):
		dismiss()
		return
	_left -= delta
	if _left <= 0.0:
		dismiss()


func dismiss() -> void:
	if _finished:
		return
	_finished = true
	set_physics_process(false)
	queue_free()


func _draw() -> void:
	if owner_unit == null or not is_instance_valid(owner_unit):
		return
	# 与其它技能的范围提示一致：我方蓝色、敌方红色，使用前摇阶段的填充与描边透明度。
	var team := owner_unit.team
	var color := SkillTelegraphVisual.get_team_range_color(team)
	var fill := Color(color, SkillTelegraphVisual.get_windup_fill_alpha(team))
	var outline := Color(color, SkillTelegraphVisual.get_outline_alpha(team))
	var radius := maxf(attack_radius, 1.0)
	draw_circle(Vector2.ZERO, radius, fill)
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, CIRCLE_SEGMENTS, outline, SkillTelegraphVisual.LINE_WIDTH, true)
