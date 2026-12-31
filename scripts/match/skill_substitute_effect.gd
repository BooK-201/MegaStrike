class_name SkillSubstituteEffect
extends Node2D

## 替身术（D-254）的换位持续效果：计时到点后把双方对调回当时所在位置并恢复职责；
## 重新开球、试验场复位或替换来源栏位时只恢复职责，不搬动位置。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const LINK_COLOR := Color(0.85, 0.72, 1.0, 0.9)

var owner_unit: Unit
var target_unit: Unit
var source_slot := -1
var duration := 0.0
## 交换前双方的职责与职责基准站位，供到时或清理时恢复。
var owner_role_before := 1
var target_role_before := 0
var owner_home_before := Vector2.ZERO
var target_home_before := Vector2.ZERO

var _remaining := 0.0
var _resolved := false


func _ready() -> void:
	z_index = -1
	add_to_group(EFFECT_GROUP_NAME)
	PitchDraw.register(self)
	_remaining = maxf(duration, 0.0)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _resolved:
		return
	_remaining = maxf(_remaining - maxf(delta, 0.0), 0.0)
	if _remaining <= 0.0:
		_resolve_timeout()
		return
	queue_redraw()


## 到时：双方都存活且未被吞噬时对调回当时所在位置，再恢复职责与基准站位；否则只恢复职责。
func _resolve_timeout() -> void:
	if _resolved:
		return
	_resolved = true
	set_physics_process(false)
	var owner_valid := is_instance_valid(owner_unit) and owner_unit.is_inside_tree()
	var target_valid := is_instance_valid(target_unit) and target_unit.is_inside_tree()
	if (
		owner_valid
		and target_valid
		and owner_unit.get_health() > 0.0
		and target_unit.get_health() > 0.0
		and not owner_unit.is_devour_held()
		and not target_unit.is_devour_held()
	):
		var owner_position := owner_unit.global_position
		var target_position := target_unit.global_position
		owner_unit.clear_motion_for_swap()
		target_unit.clear_motion_for_swap()
		owner_unit.global_position = target_position
		target_unit.global_position = owner_position
	_restore_roles(owner_valid, target_valid)
	queue_free()


## 重新开球、试验场复位或替换来源栏位：不搬动位置，只把双方职责与基准站位恢复原样。
func dismiss() -> void:
	if _resolved:
		return
	_resolved = true
	set_physics_process(false)
	var owner_valid := is_instance_valid(owner_unit) and owner_unit.is_inside_tree()
	var target_valid := is_instance_valid(target_unit) and target_unit.is_inside_tree()
	_restore_roles(owner_valid, target_valid)
	queue_free()


func _restore_roles(owner_valid: bool, target_valid: bool) -> void:
	var pitch := get_parent()
	if pitch == null or not pitch.has_method("set_unit_role") or not pitch.has_method("set_unit_home"):
		return
	if owner_valid:
		pitch.call("set_unit_home", owner_unit, owner_home_before)
		pitch.call("set_unit_role", owner_unit, owner_role_before)
	if target_valid:
		pitch.call("set_unit_home", target_unit, target_home_before)
		pitch.call("set_unit_role", target_unit, target_role_before)


func _draw() -> void:
	var owner_valid := is_instance_valid(owner_unit) and owner_unit.is_inside_tree()
	var target_valid := is_instance_valid(target_unit) and target_unit.is_inside_tree()
	var pulse := 0.75 + 0.25 * sin(_remaining * 6.0)
	var color := Color(LINK_COLOR, LINK_COLOR.a * pulse)
	if owner_valid:
		var point := to_local(owner_unit.global_position)
		var radius := owner_unit.get_body_radius() + 6.0
		PitchDraw.arc(self, point, radius, 0.0, TAU, 28, color, 2.0, true)
	if target_valid:
		var point := to_local(target_unit.global_position)
		var radius := target_unit.get_body_radius() + 6.0
		PitchDraw.arc(self, point, radius, 0.0, TAU, 28, color, 2.0, true)
	if owner_valid and target_valid:
		PitchDraw.line(
			self,
			to_local(owner_unit.global_position),
			to_local(target_unit.global_position),
			Color(LINK_COLOR, LINK_COLOR.a * 0.45), 1.6, true)
