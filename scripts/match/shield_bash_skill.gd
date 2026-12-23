class_name ShieldBashSkill
extends Skill

## 盾击：紧贴自身生成一面只挡球的屏障，屏障跟随自身，同时向前突进一小段；突进结束时屏障消失。
## 突进期间不造成伤害，但屏障可挡住来球；盾击本身不免疫击退。

const BARRIER_SCENE: PackedScene = preload("res://scenes/match/skill_barrier.tscn")

@export_group("盾击")
## 突进速度，单位：像素/秒。
@export var dash_speed: float = 180.0
## 突进持续时间，单位：秒。
@export var dash_duration: float = 0.3
## 屏障中心距自身的距离，单位：像素；用于紧贴自身。
@export var barrier_spawn_distance: float = 14.0
## 屏障沿自身高度方向的长度，单位：像素。
@export var barrier_length: float = 48.0
## 屏障的厚度，单位：像素。
@export var barrier_thickness: float = 8.0


## 生成跟随屏障并开始短距离突进；突进结束或被击退打断时屏障立即消失。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var bash_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if bash_direction.is_zero_approx():
		return false
	var field := unit.get_parent()
	if field == null:
		return false

	var barrier := BARRIER_SCENE.instantiate() as SkillBarrier
	if barrier == null:
		return false
	barrier.owner_unit = unit
	barrier.source_slot = slot
	barrier.barrier_size = Vector2(maxf(barrier_thickness, 1.0), maxf(barrier_length, 1.0))
	barrier.duration = unit.query_barrier_duration(maxf(dash_duration, 0.0) + 0.1, self)
	barrier.follow_unit = unit
	barrier.follow_offset = bash_direction * maxf(barrier_spawn_distance, 0.0)
	barrier.dismiss_when_not_dashing = true
	barrier.rotation = bash_direction.angle()

	if not unit.start_dash(bash_direction, maxf(dash_speed, 0.0), maxf(dash_duration, 0.0), slot):
		barrier.free()
		return false

	field.add_child(barrier)
	barrier.global_position = unit.global_position + barrier.follow_offset
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 突进距离；供预览与 AI 判断。
func get_dash_distance() -> float:
	return maxf(dash_speed, 0.0) * maxf(dash_duration, 0.0)


## 产物为屏障，供特质按产物类别识别。
func produces_barrier() -> bool:
	return true
