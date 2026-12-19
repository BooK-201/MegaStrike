class_name RocketChargeSkill
extends Skill

## 火箭冲撞：短暂前摇后逐渐加速，再沿指定方向高速冲撞；撞墙立刻停止，也可以主动停止。
## 首个撞到的敌方角色会被顶在面前强制随行；目标被撞到墙上时受到伤害并结束冲撞。
## 主动停止、持续时间结束、使用技能或普通攻击都会进入快速减速的惯性阶段。
## 冲撞与惯性阶段不会受到击退影响，但仍正常承受伤害。

## 火箭冲撞前摇预览节点名；前摇期间挂在单位身上显示冲撞范围。
const WINDUP_PREVIEW_NAME := "RocketChargeWindupPreview"

@export_group("火箭冲撞")
## 前摇时长，单位：秒；期间角色站定且无法行动。
@export var windup_time: float = 0.35
## 从静止逐渐加速到最高速度所需的时间，单位：秒；此阶段在满速持续时间之前另计。
@export var acceleration_time: float = 0.5
## 冲锋速度，单位：像素/秒。
@export var charge_speed: float = 325.0
## 达到最高速度后的冲锋持续时间，单位：秒。
@export var charge_duration: float = 3
## 主动停止或自然结束后的惯性减速时长，单位：秒。
@export var stop_time: float = 1.5
## 把顶住的目标撞到墙上时造成的伤害。
@export var wall_slam_damage: float = 80.0
## 提前停止时对被顶住目标的击退持续时间，单位：秒；击退初速度等于冲撞最高速度。
@export var stop_knockback_duration: float = 0.3
## 被顶住的目标撞墙或撞门结算后进入眩晕的持续时间，单位：秒。
@export var wall_slam_stun_duration: float = 0.5
## 撞墙/撞门伤害是轻攻击；目标没有生命值（含这一下打到 0）时的击退初速度，单位：像素/秒。
@export var wall_slam_knockback_speed: float = 220.0
## 轻攻击击退的持续时间，单位：秒。
@export var wall_slam_knockback_duration: float = 0.24
## 撞人判定矩形相对体型直径的倍率；同时放大矩形的宽度与长度。
@export var capture_area_scale: float = 1.2


## 进入前摇并立即开始冷却；前摇结束后沿锁定方向开始冲锋。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var charge_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if charge_direction.is_zero_approx():
		return false

	var token := unit.begin_skill_action(slot)
	if token == 0:
		return false

	unit.start_skill_cooldown(slot, cooldown)
	_show_windup_preview(unit, slot, token, charge_direction)
	_begin_charge_after_windup(unit, token, charge_direction, slot)
	return true


## 前摇期间显示与队伍对应的冲撞范围；行动锁结束或被打断后由预览节点自动隐藏。
func _show_windup_preview(unit: Unit, slot: int, token: int, direction: Vector2) -> void:
	var preview := unit.get_node_or_null(WINDUP_PREVIEW_NAME) as SkillPreview
	if preview == null:
		preview = SkillPreview.new()
		preview.name = WINDUP_PREVIEW_NAME
		preview.owner_unit = unit
		unit.add_child(preview)
	preview.follow_windup(self, direction, slot, token)


## 等待前摇结束；行动锁被击退、重新开球或调试替换取消时不会开始冲锋。
func _begin_charge_after_windup(unit: Unit, token: int, direction: Vector2, slot: int) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(windup_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return
	if unit.is_rocket_charge_decelerating():
		await unit.rocket_charge_deceleration_finished
		if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
			return

	unit.end_skill_action(token)
	var acceleration := maxf(acceleration_time, 0.0)
	var total_duration := acceleration + maxf(charge_duration, 0.0)
	unit.start_rocket_charge(
		direction, maxf(charge_speed, 0.0), total_duration, maxf(stop_time, 0.0), slot,
		acceleration, maxf(wall_slam_damage, 0.0), maxf(capture_area_scale, 0.01),
		maxf(stop_knockback_duration, 0.0), maxf(wall_slam_stun_duration, 0.0),
		maxf(wall_slam_knockback_speed, 0.0), maxf(wall_slam_knockback_duration, 0.0))


## 最大冲撞距离（含逐渐加速阶段，不计惯性）；供 AI 与预览判断。
func get_charge_distance() -> float:
	var acceleration := maxf(acceleration_time, 0.0)
	return maxf(charge_speed, 0.0) * (maxf(charge_duration, 0.0) + acceleration * 0.5)


## 最高速度下的惯性减速距离；供预览与 AI 估算停止位置。
func get_stop_distance() -> float:
	return maxf(charge_speed, 0.0) * maxf(stop_time, 0.0) * 0.5
