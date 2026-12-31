class_name SkillSpringJumpPreview
extends Node2D

## 弹簧跳跃的玩家跳跃预览：只用于玩家本人操控的角色（Player 且 input_enabled）。
## 显示下一跳的落点范围——以当前这一跳的落点（origin_position）为圆心的最大距离圈、
## 按此刻鼠标实时计算的下一落点与落地轻攻击范围（含落点伤害范围）；不绘制轨迹虚线（D-242）。
## 其他施放者不会使用本预览，改由 SkillSpringJumpDamageTelegraph 只显示落点伤害范围。
## 只作表现，不参与判定；本次跳跃落地、整条连跳结束或重新开球时清理。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
## 连跳预览专用分组：每次起跳替换同一单位同一栏位的旧预览。
const GROUP_NAME: StringName = &"spring_jump_previews"
## 玩家预览统一使用我方蓝色（D-242）。
const PREVIEW_COLOR := SkillTelegraphVisual.OWN_RANGE_COLOR
const PREVIEW_FILL_ALPHA := 0.16
const PREVIEW_LINE_ALPHA := 0.8

var owner_unit: Unit
var source_slot := -1
var hop_range := 0.0
var attack_radius := 0.0
## 当前这一跳的落点（世界坐标）：下一跳从这里起跳，预览圈也画在这里。
var origin_position := Vector2.ZERO
## 下一跳的预计落点（世界坐标）。
var landing_position := Vector2.ZERO
## 下一跳瞄准为零向量时沿用的当前这一跳位移，与 JumpRuntime 的兜底一致。
var fallback_offset := Vector2.ZERO
var duration := 0.27

var _left := 0.0
var _finished := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(GROUP_NAME)
	_left = maxf(duration, 0.0)
	_update_landing()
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
		return
	_update_landing()
	queue_redraw()


func dismiss() -> void:
	if _finished:
		return
	_finished = true
	set_physics_process(false)
	queue_free()


## 按此刻的瞄准预览下一跳落点：落点向量限制在单跳射程内，并经过与 JumpRuntime 相同的地形落点调整。
func _update_landing() -> void:
	landing_position = origin_position
	if owner_unit == null or not is_instance_valid(owner_unit) or hop_range <= 0.0:
		return
	var offset := owner_unit.get_chained_jump_preview_offset(origin_position).limit_length(hop_range)
	if offset.is_zero_approx():
		offset = fallback_offset.limit_length(hop_range)
	if offset.is_zero_approx():
		return
	var jump_distance := offset.length()
	var landing := origin_position + offset
	if owner_unit.terrain_map != null:
		landing = owner_unit.terrain_map.find_jump_landing(
			origin_position, offset / jump_distance, jump_distance,
			owner_unit.get_body_radius(), hop_range)
	landing_position = landing


func _draw() -> void:
	if owner_unit == null or not is_instance_valid(owner_unit) or hop_range <= 0.0:
		return
	var color := PREVIEW_COLOR
	var fill := Color(color, PREVIEW_FILL_ALPHA)
	var outline := Color(color.lightened(0.35), PREVIEW_LINE_ALPHA)
	var landing := landing_position - origin_position
	draw_arc(Vector2.ZERO, hop_range, 0.0, TAU, 48, Color(outline, 0.55), 1.5, true)
	draw_circle(landing, maxf(attack_radius, 1.0), fill)
	draw_arc(landing, maxf(attack_radius, 1.0), 0.0, TAU, 40, outline, 1.8, true)
	draw_circle(landing, maxf(owner_unit.get_body_radius(), 3.0), Color(outline, 0.55))
