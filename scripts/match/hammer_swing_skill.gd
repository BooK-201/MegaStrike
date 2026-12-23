class_name HammerSwingSkill
extends Skill

## 重锤挥击：短暂前摇后，朝指定方向释放扇形重攻击。
## 前摇期间显示扇形攻击范围并按倍率缓慢移动；命中敌方角色与炮台时造成伤害并沿指定方向击退，命中球时沿施放者中心到球的方向击飞。

@export_group("重锤挥击")
## 前摇时长，单位：秒；期间角色无法行动，但可按 windup_move_speed_multiplier 缓慢移动。
@export var windup_time: float = 0.3
## 前摇期间的移动速度倍率；0 表示完全站定。
@export var windup_move_speed_multiplier: float = 0.25
## 扇形半径，单位：像素。
@export var reach: float = 82.0
## 扇形张角，单位：度；以瞄准方向为中线向两侧展开。
@export var arc_degrees: float = 120.0
## 命中角色或炮台造成的伤害。
@export var damage: float = 28.0
## 重攻击的击退速度，单位：像素/秒。
@export var knockback_speed: float = 340.0
## 重攻击的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.45
## 命中球时赋予球的击飞速度，单位：像素/秒。
@export var ball_kick_speed: float = 310.0
## 命中生效后范围覆盖层继续显示的时长，单位：秒。
@export var hit_visual_duration: float = 0.14


## 进入前摇并立即开始冷却；前摇结束后结算扇形重攻击。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false

	var attack_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if attack_direction.is_zero_approx():
		return false

	var token := unit.begin_skill_action(slot, windup_move_speed_multiplier)
	if token == 0:
		return false

	unit.start_skill_cooldown(slot, cooldown)
	_spawn_range_visual(unit, slot, token, attack_direction)
	_resolve_after_windup(unit, token, attack_direction)
	return true


## 生成挂在施放者身上的前摇扇形范围覆盖；范围与命中判定一致并随角色移动，行动锁失效时自动消失。
func _spawn_range_visual(unit: Unit, slot: int, token: int, attack_direction: Vector2) -> void:
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.caster = unit
	visual.action_token = token
	visual.shape = SkillTelegraphVisual.Shape.FAN
	visual.reach = maxf(reach, 0.0)
	visual.arc_radians = deg_to_rad(clampf(arc_degrees, 0.0, 360.0))
	visual.windup_time = maxf(windup_time, 0.0)
	visual.impact_duration = maxf(hit_visual_duration, 0.0)
	unit.add_child(visual)
	visual.position = Vector2.ZERO
	visual.rotation = attack_direction.angle()


## 等待前摇结束；行动锁被打断或重新开球取消时不结算。
func _resolve_after_windup(unit: Unit, token: int, attack_direction: Vector2) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(windup_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return

	unit.end_skill_action(token)
	SkillArea.apply_fan(
		unit, attack_direction, reach, deg_to_rad(arc_degrees), damage,
		knockback_speed, knockback_duration, ball_kick_speed)


## 扇形半角；供 AI 预估命中。
func get_half_angle() -> float:
	return deg_to_rad(clampf(arc_degrees, 0.0, 360.0)) * 0.5
