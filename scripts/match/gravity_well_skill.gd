class_name GravityWellSkill
extends Skill

## 引力井（D-248，词条“偏移”）：向射程内的指定落点投下引力点，飞行越过地形与屏障。
## 落地后短时存在，持续把范围内的球与敌方角色缓慢拉向中心；不造成伤害，不影响队友与施放者。

## 技能试验场“数值”页的参数中文显示名（D-236）。
const PARAM_LABELS := {
	"cast_range": "施放距离",
	"landing_time": "落地时间",
	"radius": "引力范围",
	"duration": "引力持续时间",
	"ball_pull_acceleration": "球牵引加速度",
	"unit_pull_speed": "角色牵引速度",
	"throw_height": "投掷高度（仅视觉）",
}

@export_group("引力井")
## 指定落点距施放者的最大距离，单位：像素。
@export var cast_range: float = 240.0
## 从投出到引力点落地的固定时间，单位：秒。
@export var landing_time: float = 0.45
## 引力点的作用半径，单位：像素。
@export var radius: float = 92.0
## 引力点落地后的存在时间，单位：秒。
@export var duration: float = 1.8
## 范围内球每秒受到的指向中心的加速度，单位：像素/秒²。
@export var ball_pull_acceleration: float = 260.0
## 范围内敌方角色每秒被拉向中心的位移速度，单位：像素/秒。
@export var unit_pull_speed: float = 55.0
## 3D 投掷物抛物线的峰值视觉高度，单位：逻辑像素；只影响视觉表现，不改变飞行路径、落地时间与判定（D-260）。
@export var throw_height: float = 30.0


## 释放时 direction 为施放者指向落点的向量；超出射程时落到射程边缘，并钳制在球场范围内。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null or direction.is_zero_approx():
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var aim_offset := direction.limit_length(maxf(cast_range, 0.0))
	if aim_offset.length() <= 0.5:
		return false
	var field_bounds := Rect2()
	var bounds_value: Variant = field.get("field_bounds")
	if bounds_value is Rect2:
		field_bounds = bounds_value
	var start_position := unit.global_position
	var target := resolve_target_position(start_position, aim_offset, field_bounds)

	var well := SkillGravityWell.new()
	well.name = "SkillGravityWell"
	well.owner_unit = unit
	well.source_slot = slot
	well.start_position = start_position
	well.target_position = target
	well.landing_time = maxf(landing_time, 0.0)
	well.radius = maxf(radius, 0.0)
	well.duration = maxf(duration, 0.0)
	well.ball_pull_acceleration = maxf(ball_pull_acceleration, 0.0)
	well.unit_pull_speed = maxf(unit_pull_speed, 0.0)
	well.throw_height = maxf(throw_height, 0.0)
	field.add_child(well)
	well.global_position = start_position
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 把施放者位置加瞄准偏移解析为球场范围内的落点；预览、AI 与运行时共用。
static func resolve_target_position(origin: Vector2, offset: Vector2, field_bounds: Rect2) -> Vector2:
	var target := origin + offset
	if field_bounds.size.x > 0.0 and field_bounds.size.y > 0.0:
		target.x = clampf(target.x, field_bounds.position.x, field_bounds.end.x)
		target.y = clampf(target.y, field_bounds.position.y, field_bounds.end.y)
	return target


## 供 AI 与预览读取的引力半径。
func get_radius() -> float:
	return maxf(radius, 0.0)


## 供 AI 读取的固定落地时间。
func get_landing_time() -> float:
	return maxf(landing_time, 0.0)
