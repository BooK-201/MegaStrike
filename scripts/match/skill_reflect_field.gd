class_name SkillReflectField
extends Node2D

## 反射力场运行时（D-250，词条“屏障”）：以施放者为中心的短时圆形力场，随施放者移动。
## 每帧检测进入力场的敌方投射物（在 Skill.REFLECTABLE_PROJECTILE_GROUP 分组中并实现
## reflect_projectile 的投射物），调用 reflect_projectile(owner_unit) 让投射物沿原路反向并改为我方。
## 不阻挡球、角色与其他效果；重新开球、试验场复位与调试替换栏位时由 skill_effects 组清理（dismiss）。

const EFFECT_GROUP_NAME: StringName = &"skill_effects"
const FIELD_FILL_COLOR := Color(0.55, 0.82, 1.0, 0.1)
const FIELD_RING_COLOR := Color(0.7, 0.92, 1.0, 0.75)

var owner_unit: Unit
var source_slot := -1
var radius := 85.0
var duration := 1.6

var _remaining := 0.0
var _dismissed := false
var _anim_time := 0.0


func _ready() -> void:
	add_to_group(EFFECT_GROUP_NAME)
	PitchDraw.register(self)
	z_index = 1
	_remaining = maxf(duration, 0.0)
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
	_reflect_hostile_projectiles()
	if _remaining <= 0.0:
		_finish()
		return
	queue_redraw()


## 把进入力场的敌方投射物反转为施放者的投射物。
func _reflect_hostile_projectiles() -> void:
	var reflect_radius := maxf(radius, 0.0)
	if reflect_radius <= 0.0 or not is_instance_valid(owner_unit):
		return
	var tree := get_tree()
	if tree == null:
		return
	for node in tree.get_nodes_in_group(Skill.REFLECTABLE_PROJECTILE_GROUP):
		var projectile := node as Node2D
		if projectile == null or not is_instance_valid(projectile) or projectile.is_queued_for_deletion():
			continue
		if not projectile.has_method("reflect_projectile"):
			continue
		if _get_projectile_team(projectile) == owner_unit.team:
			continue
		var reach := reflect_radius
		if projectile.has_method("get_reflect_radius"):
			reach += maxf(float(projectile.call("get_reflect_radius")), 0.0)
		if projectile.global_position.distance_to(global_position) > reach:
			continue
		projectile.call("reflect_projectile", owner_unit)


## 投射物所属队伍：优先读取 owner_unit，缺失时回退读取 team 属性；无法判断时返回 -1。
func _get_projectile_team(projectile: Node) -> int:
	var owner_value: Variant = projectile.get("owner_unit")
	if owner_value is Unit and is_instance_valid(owner_value):
		return (owner_value as Unit).team
	var team_value: Variant = projectile.get("team")
	if team_value is int:
		return int(team_value)
	return -1


func _finish() -> void:
	if _dismissed:
		return
	_dismissed = true
	set_physics_process(false)
	queue_free()


## 重新开球、试验场复位或调试替换栏位时立即清理。
func dismiss() -> void:
	_finish()


func _draw() -> void:
	var reflect_radius := maxf(radius, 0.0)
	if reflect_radius <= 0.0:
		return
	var life_ratio := clampf(_remaining / maxf(duration, 0.001), 0.0, 1.0)
	PitchDraw.circle(
		self, Vector2.ZERO, reflect_radius,
		Color(FIELD_FILL_COLOR, FIELD_FILL_COLOR.a * (0.5 + life_ratio * 0.5)))
	PitchDraw.arc(
		self, Vector2.ZERO, reflect_radius, 0.0, TAU, 48,
		Color(FIELD_RING_COLOR, 0.35 + life_ratio * 0.4), 2.2, true)
	PitchDraw.arc(
		self, Vector2.ZERO, reflect_radius * 0.72,
		_anim_time * 1.4, _anim_time * 1.4 + PI * 1.1, 24,
		Color(FIELD_RING_COLOR, 0.35), 1.4, true)
	PitchDraw.arc(
		self, Vector2.ZERO, reflect_radius * 0.72,
		-_anim_time * 1.4 + PI, -_anim_time * 1.4 + PI * 2.1, 24,
		Color(FIELD_RING_COLOR, 0.35), 1.4, true)
