class_name ButterflyDanceSkill
extends Skill

## 蝶舞：以施放者为中心，为范围内同队角色（含施放者）施加一次短时移动加速。
## 目标碰撞边缘接触范围边缘也算命中；重复外部加速不叠加，由加速运行时保留较高收益。

@export_group("蝶舞")
## 以施放者中心为圆心的作用半径，单位：像素。
@export var radius: float = 132.0
## 移动速度倍率。
@export var speed_multiplier: float = 1.35
## 加速持续时间，单位：秒。
@export var duration: float = 1.4
## 命中后范围亮显继续保留的时长，单位：秒。
@export var visual_duration: float = 0.25


## 对范围内所有同队角色施加不绑定技能栏位的外部加速，并显示一次范围亮显。
func activate(caster: Node2D, slot: int, _direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var effect_radius := maxf(radius, 0.0)
	for node in unit.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var ally := node as Unit
		if ally == null or ally.team != unit.team or ally.is_queued_for_deletion():
			continue
		var offset := ally.global_position - unit.global_position
		if offset.length() > effect_radius + ally.get_body_radius():
			continue
		ally.start_external_speed_boost(speed_multiplier, duration)

	unit.start_skill_cooldown(slot, cooldown)
	_spawn_range_visual(unit, slot)
	return true


## 生成与判定范围一致的圆形亮显；没有前摇，生成后直接进入命中阶段。
func _spawn_range_visual(unit: Unit, slot: int) -> void:
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.shape = SkillTelegraphVisual.Shape.CIRCLE
	visual.radius = maxf(radius, 0.0)
	visual.windup_time = 0.0
	visual.impact_duration = maxf(visual_duration, 0.0)
	unit.add_child(visual)
	visual.position = Vector2.ZERO
	visual.begin_impact()
