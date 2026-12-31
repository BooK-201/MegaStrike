class_name SupernovaSkill
extends Skill

## 超新星：站定蓄力，范围随蓄力时间增大直到极限；松开按键（或 AI 决定释放）时立刻在自身周围炸开。
## 爆炸伤害、击退与对球初速随蓄力比例线性增长，最小蓄力时保留最低比例保底，蓄满时达到最高。
## 爆炸同时作用于范围内的球与敌方角色；蓄力期间处于行动锁，被击退或重新开球会取消且不开始冷却。
## 特别注明：虽带“近战”词条，爆炸半径按固定值，不随施放者体型缩放。

## AI 蓄力超新星时挂在单位身上的范围预览节点名。
const CHARGE_PREVIEW_NAME := "SupernovaChargePreview"
## 最小蓄力（最小半径）时爆炸效果相对满蓄力的最低比例。
const MIN_CHARGE_DAMAGE_RATIO := 0.1

@export_group("超新星")
## 从最小范围蓄到最大范围所需的时间，单位：秒。
@export var charge_time: float = 1.8
## 刚开始蓄力时的爆炸半径，单位：像素；固定值，不随体型缩放。
@export var min_radius: float = 28.0
## 蓄满后的爆炸半径，单位：像素；固定值，不随体型缩放。
@export var max_radius: float = 130.0
## 爆炸范围视觉的持续时间，单位：秒。
@export var visual_duration: float = 0.25


func _init() -> void:
	knockback_multiplier = 5.71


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
	_show_charge_preview(unit, slot, direction)
	return true


## 松开即爆炸：按已蓄力时间计算半径并结算范围效果，然后开始冷却。
func release_hold(caster: Node2D, slot: int, _direction: Vector2, elapsed: float) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	_clear_charge_preview(unit)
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
		unit, unit.global_position, radius,
		maxf(get_damage_at_charge(unit, elapsed), 0.0),
		maxf(get_knockback_speed_at_charge(unit, elapsed), 0.0),
		maxf(get_ball_kick_speed_at_charge(unit, elapsed), 0.0))
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 取消蓄力（被击退、重新开球等）时移除范围预览；不开始冷却。
func cancel_hold(caster: Node2D, _slot: int) -> void:
	var unit := caster as Unit
	if unit != null:
		_clear_charge_preview(unit)


## AI 单位蓄力时显示当前与最大爆炸范围；玩家由 Player 的瞄准预览负责，避免重复绘制。
func _show_charge_preview(unit: Unit, slot: int, direction: Vector2) -> void:
	if unit is Player and (unit as Player).input_enabled:
		return

	var preview := unit.get_node_or_null(CHARGE_PREVIEW_NAME) as SkillPreview
	if preview == null:
		preview = SkillPreview.new()
		preview.name = CHARGE_PREVIEW_NAME
		preview.owner_unit = unit
		unit.add_child(preview)
	preview.follow_charge(self, direction, slot)


## 移除单位身上的蓄力范围预览。
func _clear_charge_preview(unit: Unit) -> void:
	if not is_instance_valid(unit):
		return
	var preview := unit.get_node_or_null(CHARGE_PREVIEW_NAME) as SkillPreview
	if preview == null:
		return
	preview.clear_preview()
	unit.remove_child(preview)
	preview.queue_free()


## 按已蓄力时间换算当前蓄力比例：0 为刚开始蓄力，1 为蓄满；超过蓄满时间保持 1。
func get_charge_ratio(elapsed: float) -> float:
	if charge_time <= 0.0:
		return 1.0
	return clampf(elapsed / charge_time, 0.0, 1.0)


## 按已蓄力时间换算当前爆炸半径；未达蓄满时间时线性增长，超过后保持最大半径；半径固定，不随体型缩放。
func get_radius(elapsed: float) -> float:
	var low := maxf(min_radius, 0.0)
	var high := maxf(max_radius, low)
	return lerpf(low, high, get_charge_ratio(elapsed))


## 当前蓄力比例对应的爆炸效果倍率：最小蓄力保底 MIN_CHARGE_DAMAGE_RATIO，蓄满为 1。
func get_charge_damage_ratio(elapsed: float) -> float:
	return lerpf(MIN_CHARGE_DAMAGE_RATIO, 1.0, get_charge_ratio(elapsed))


## 当前蓄力比例下超新星爆炸对角色/炮台的伤害。
func get_damage_at_charge(caster: Unit, elapsed: float) -> float:
	return maxf(get_damage(caster), 0.0) * get_charge_damage_ratio(elapsed)


## 当前蓄力比例下超新星爆炸的击退初速度。
func get_knockback_speed_at_charge(caster: Unit, elapsed: float) -> float:
	return maxf(get_knockback_speed(caster), 0.0) * get_charge_damage_ratio(elapsed)


## 当前蓄力比例下超新星爆炸对球的击飞初速。
func get_ball_kick_speed_at_charge(caster: Unit, elapsed: float) -> float:
	return maxf(get_ball_kick_speed(caster), 0.0) * get_charge_damage_ratio(elapsed)


## 蓄满所需时间；供 AI 与预览计算。
func get_charge_time() -> float:
	return maxf(charge_time, 0.0)
