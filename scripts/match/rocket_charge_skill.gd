class_name RocketChargeSkill
extends Skill

## 火箭冲锋：短暂前摇后沿指定方向高速冲锋；撞墙立刻停止，也可以主动停止。
## 主动停止、持续时间结束、使用技能或普通攻击都会进入快速减速的惯性阶段。
## 冲锋与惯性阶段不会受到击退影响，但仍正常承受伤害。

@export_group("火箭冲锋")
## 前摇时长，单位：秒；期间角色站定且无法行动。
@export var windup_time: float = 0.28
## 冲锋速度，单位：像素/秒。
@export var charge_speed: float = 470.0
## 冲锋持续时间，单位：秒。
@export var charge_duration: float = 0.55
## 主动停止或自然结束后的惯性减速时长，单位：秒。
@export var stop_time: float = 0.22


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
	_begin_charge_after_windup(unit, token, charge_direction, slot)
	return true


## 等待前摇结束；行动锁被重攻击、重新开球或调试替换取消时不会开始冲锋。
func _begin_charge_after_windup(unit: Unit, token: int, direction: Vector2, slot: int) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(windup_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return

	unit.end_skill_action(token)
	unit.start_rocket_charge(
		direction, maxf(charge_speed, 0.0), maxf(charge_duration, 0.0), maxf(stop_time, 0.0), slot)


## 最大冲锋距离（不计惯性）；供 AI 与预览判断。
func get_charge_distance() -> float:
	return maxf(charge_speed, 0.0) * maxf(charge_duration, 0.0)


## 惯性减速距离；供预览与 AI 估算停止位置。
func get_stop_distance() -> float:
	return maxf(charge_speed, 0.0) * maxf(stop_time, 0.0) * 0.5
