class_name SkillSpringJumpImpact
extends Node2D

## 弹簧跳跃每次落地的攻击可视效果：短暂显示与命中判定同半径的外环、填充与扩散冲击环。
## 只作表现，不参与伤害、击退或击球判定。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const DURATION := 0.28

var owner_unit: Unit
var source_slot := -1
var attack_radius := 44.0

var _age := 0.0
var _finished := false


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	PitchDraw.register(self)
	z_index = 2
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _finished:
		return
	_age += delta
	if _age >= DURATION:
		dismiss()
		return
	queue_redraw()


func dismiss() -> void:
	if _finished:
		return
	_finished = true
	set_physics_process(false)
	queue_free()


func _draw() -> void:
	var radius := maxf(attack_radius, 1.0)
	var ratio := clampf(_age / maxf(DURATION, 0.001), 0.0, 1.0)
	var fade := 1.0 - ratio
	var color := Color(1.0, 0.88, 0.48) if owner_unit == null else owner_unit.get_body_color().lightened(0.3)
	PitchDraw.circle(self, Vector2.ZERO, radius, Color(color, 0.26 * fade))
	PitchDraw.arc(self, Vector2.ZERO, radius, 0.0, TAU, 40,
		Color(color, 0.95 * fade), 2.4, true)
	PitchDraw.arc(self, Vector2.ZERO, radius * (0.35 + ratio * 0.75), 0.0, TAU, 32,
		Color(color.lightened(0.25), 0.9 * fade), 3.8 * fade + 0.8, true)
	PitchDraw.circle(
		self, Vector2.ZERO, radius * 0.18 * fade,
		Color(1.0, 0.97, 0.82, 0.75 * fade))
