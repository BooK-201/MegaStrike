class_name BarrierSkill
extends Skill

## 屏障：在角色面前生成一道垂直于朝向上的临时屏障；只阻挡球，不阻挡角色。

const BARRIER_SCENE: PackedScene = preload("res://scenes/match/skill_barrier.tscn")

@export_group("屏障")
## 屏障中心位于角色前方多远，单位：像素。
@export var spawn_distance: float = 36.0
## 屏障沿自身高度方向的长度，单位：像素。
@export var barrier_length: float = 80.0
## 屏障的厚度，单位：像素。
@export var barrier_thickness: float = 8.0
## 屏障存在时间，单位：秒。
@export var duration: float = 3.0


## 在面前生成屏障并立即开始冷却。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var facing := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if facing.is_zero_approx():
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
	barrier.duration = unit.query_barrier_duration(maxf(duration, 0.0), self)
	barrier.rotation = facing.angle()

	field.add_child(barrier)
	barrier.global_position = unit.global_position + facing * maxf(spawn_distance, 0.0)
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 产物为屏障，供特质按产物类别识别。
func produces_barrier() -> bool:
	return true
