class_name SupernovaSkill
extends Skill

## 超新星：站定蓄力，范围随蓄力时间增大直到极限；松开按键（或 AI 决定释放）时立刻在自身周围炸开。
## 爆炸同时作用于范围内的球与敌方角色；蓄力期间处于行动锁，被击退或重新开球会取消且不开始冷却。

@export_group("超新星")
## 从最小范围蓄到最大范围所需的时间，单位：秒。
@export var charge_time: float = 1.2
## 刚开始蓄力时的爆炸半径，单位：像素。
@export var min_radius: float = 28.0
## 蓄满后的爆炸半径，单位：像素。
@export var max_radius: float = 130.0
## 命中角色时造成的伤害。
@export var damage: float = 25.0
## 重攻击的击退速度，单位：像素/秒。
@export var knockback_speed: float = 280.0
## 重攻击的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.3
## 命中球时赋予球的击飞速度，单位：像素/秒。
@export var ball_kick_speed: float = 300.0
## 爆炸范围视觉的持续时间，单位：秒。
@export var visual_duration: float = 0.25


## 超新星只能通过按住蓄力释放，不响应普通激活。
func activate(_caster: Node2D, _slot: int, _direction: Vector2) -> bool:
	return false


func uses_hold() -> bool:
	return true


## 开始蓄力：进入站定行动锁并登记蓄力时间；此时不开始冷却。
func begin_hold(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var token := unit.begin_skill_action(slot)
	if token == 0:
		return false
	unit.start_skill_charge(slot, token, direction)
	return true


## 松开即爆炸：按已蓄力时间计算半径并结算范围效果，然后开始冷却。
func release_hold(caster: Node2D, slot: int, _direction: Vector2, elapsed: float) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var radius := get_radius(elapsed)
	var field := unit.get_parent()
	if field != null:
		var visual := SkillAreaVisual.new()
		visual.owner_unit = unit
		visual.source_slot = slot
		visual.radius = radius
		visual.duration = maxf(visual_duration, 0.0)
		visual.color = icon_color
		field.add_child(visual)
		visual.global_position = unit.global_position

	SkillArea.apply_blast(
		unit, unit.global_position, radius, damage, knockback_speed, knockback_duration, ball_kick_speed)
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 按已蓄力时间换算当前爆炸半径；未达蓄满时间时线性增长，超过后保持最大半径。
func get_radius(elapsed: float) -> float:
	var low := maxf(min_radius, 0.0)
	var high := maxf(max_radius, low)
	if charge_time <= 0.0:
		return high
	var ratio := clampf(elapsed / charge_time, 0.0, 1.0)
	return lerpf(low, high, ratio)


## 蓄满所需时间；供 AI 与预览计算。
func get_charge_time() -> float:
	return maxf(charge_time, 0.0)
