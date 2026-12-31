class_name SkillBlizzard
extends Node2D

## 暴风雪运行时（D-251，词条“减益”）：跟随施放者的圆形范围，持续期间按间隔施加寒冷。
## 每次结算对范围内敌方角色（不含队友与召唤物）与施放者自己调用 apply_chill；
## 不造成伤害、不击退、不影响球。重新开球、试验场复位与调试替换栏位时由 skill_effects 组清理（dismiss）。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
## 仍存在的暴风雪加入该组；Unit 推进寒冷计时时据此暂停范围内角色的寒冷自然下降。
const BLIZZARD_FIELD_GROUP: StringName = &"blizzard_fields"
const BLIZZARD_FILL_COLOR := Color(0.72, 0.9, 1.0, 0.1)
const BLIZZARD_RING_COLOR := Color(0.85, 0.96, 1.0, 0.7)
const SNOW_COLOR := Color(0.92, 0.98, 1.0, 0.85)

var owner_unit: Unit
var source_slot := -1
var radius := 170.0
var duration := 3.0
var tick_interval := 0.5
var chill_per_tick := 0.8

var _remaining := 0.0
var _tick_timer := 0.0
var _dismissed := false
var _anim_time := 0.0


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	add_to_group(BLIZZARD_FIELD_GROUP)
	PitchDraw.register(self)
	z_index = 1
	_remaining = maxf(duration, 0.0)
	_tick_timer = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _dismissed:
		return
	if owner_unit == null or not is_instance_valid(owner_unit):
		_finish()
		return
	var step := maxf(delta, 0.0)
	global_position = owner_unit.global_position
	_anim_time += step
	_remaining -= step
	var interval := maxf(tick_interval, 0.05)
	_tick_timer -= step
	# 落地当帧即结算一次，之后按间隔继续。
	while _tick_timer <= 0.0:
		_apply_chill_tick()
		_tick_timer += interval
	if _remaining <= 0.0:
		_finish()
		return
	queue_redraw()


## 对范围内所有敌方角色与施放者自己施加一次寒冷。
func _apply_chill_tick() -> void:
	if not is_instance_valid(owner_unit):
		return
	var chill := maxf(chill_per_tick, 0.0)
	if chill <= 0.0:
		return
	var tree := get_tree()
	if tree == null:
		return
	var center := owner_unit.global_position
	var effect_radius := maxf(radius, 0.0)
	for node in tree.get_nodes_in_group(Unit.GROUP_NAME):
		var target := node as Unit
		if target == null or target == owner_unit or target.team == owner_unit.team:
			continue
		if target.is_queued_for_deletion():
			continue
		if target.global_position.distance_to(center) > effect_radius + target.get_body_radius():
			continue
		target.apply_chill(chill)
	owner_unit.apply_chill(chill)


## 暴风雪仍存在且笼罩该点时，范围内角色的寒冷值不会自然下降；离开范围或暴风雪结束后恢复下降。
func is_chill_holding(point: Vector2, body_radius: float) -> bool:
	return (
		not _dismissed and _remaining > 0.0
		and point.distance_to(global_position)
			<= maxf(radius, 0.0) + maxf(body_radius, 0.0)
	)


func _finish() -> void:
	if _dismissed:
		return
	_dismissed = true
	remove_from_group(BLIZZARD_FIELD_GROUP)
	set_physics_process(false)
	queue_free()


## 重新开球、试验场复位或调试替换栏位时立即清理。
func dismiss() -> void:
	_finish()


func _draw() -> void:
	var effect_radius := maxf(radius, 0.0)
	if effect_radius <= 0.0:
		return
	var life_ratio := clampf(_remaining / maxf(duration, 0.001), 0.0, 1.0)
	PitchDraw.circle(
		self, Vector2.ZERO, effect_radius,
		Color(BLIZZARD_FILL_COLOR, BLIZZARD_FILL_COLOR.a * (0.55 + life_ratio * 0.45)))
	PitchDraw.arc(
		self, Vector2.ZERO, effect_radius, 0.0, TAU, 48,
		Color(BLIZZARD_RING_COLOR, 0.3 + life_ratio * 0.35), 2.0, true)
	PitchDraw.arc(
		self, Vector2.ZERO, effect_radius * 0.72,
		_anim_time * 0.9, _anim_time * 0.9 + PI * 0.9, 24,
		Color(BLIZZARD_RING_COLOR, 0.3), 1.4, true)
	PitchDraw.arc(
		self, Vector2.ZERO, effect_radius * 0.46,
		-_anim_time * 1.1 + PI * 0.5, -_anim_time * 1.1 + PI * 1.4, 20,
		Color(BLIZZARD_RING_COLOR, 0.3), 1.4, true)
	# 随风旋转的雪点。
	for index in range(14):
		var angle := float(index) * TAU / 14.0 + _anim_time * (0.35 + 0.12 * float(index % 3))
		var radial := effect_radius * (0.25 + 0.7 * fmod(float(index) * 0.37 + _anim_time * 0.08, 1.0))
		PitchDraw.circle(self, Vector2(cos(angle), sin(angle)) * radial, 1.8, SNOW_COLOR)
