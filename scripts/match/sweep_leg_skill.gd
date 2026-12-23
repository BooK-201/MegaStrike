class_name SweepLegSkill
extends Skill

## 扫堂腿：短暂前摇后以自身为中心向近身范围低扫一周。
## 瞄准方向只影响动作与范围表现；敌人和球沿离开施放点的方向被击退或击飞。
## 每个目标只结算一次，没有第二段、倒地、眩晕或其他附加状态。

@export_group("扫堂腿")
## 前摇时长，单位：秒；期间角色无法行动，但可按倍率缓慢移动。
@export var windup_time: float = 0.28
## 前摇期间的移动速度倍率；0 表示完全站定。
@export var windup_move_speed_multiplier: float = 0.25
## 自身周围的攻击半径，单位：像素。
@export var reach: float = 66.0
## 每个目标受到的伤害。
@export var damage: float = 24.0
## 重攻击的击退速度，单位：像素/秒。
@export var knockback_speed: float = 260.0
## 重攻击的击退持续时间，单位：秒。
@export var knockback_duration: float = 0.35
## 命中球时赋予球的击飞速度，方向沿离开施放点的径向，单位：像素/秒。
@export var ball_kick_speed: float = 300.0
## 命中生效后范围覆盖层继续显示的时长，单位：秒。
@export var hit_visual_duration: float = 0.12


## 进入前摇并立即开始冷却；前摇结束后结算 360 度圆形重攻击。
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
	_spawn_range_visual(unit, slot, token)
	_resolve_after_windup(unit, token)
	return true


## 生成以施放者为圆心的通用圆形范围；朝向不影响判定。
func _spawn_range_visual(unit: Unit, slot: int, token: int) -> void:
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.caster = unit
	visual.action_token = token
	visual.shape = SkillTelegraphVisual.Shape.CIRCLE
	visual.offset_distance = 0.0
	visual.radius = maxf(reach, 0.0)
	visual.windup_time = maxf(windup_time, 0.0)
	visual.impact_duration = maxf(hit_visual_duration, 0.0)
	unit.add_child(visual)
	visual.position = Vector2.ZERO


## 等待前摇结束；行动锁被打断或重新开球取消时不结算。
func _resolve_after_windup(unit: Unit, token: int) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(windup_time, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return

	unit.end_skill_action(token)
	SkillArea.apply_blast(
		unit, unit.global_position, reach, damage,
		knockback_speed, knockback_duration, ball_kick_speed)
