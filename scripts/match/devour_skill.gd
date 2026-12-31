class_name DevourSkill
extends Skill

## 吞噬（D-255）：前摇后向前短距离冲刺，吞掉碰到的第一个敌人或球；冲刺被地形与屏障阻挡，命中后停下。
## 碰到球时包住球并临时放大体型（碰撞半径与攻击范围同步增大），按史莱姆召唤物相同的包裹时长与选向逻辑吐出后恢复；
## 敌人体型不大于自己时吞下并放大，持续损失生命，受重攻击或生命归零时吐向空中随机落点；体型更大的敌人只受轻攻击。
## 词条：位移、近战、增益。

## 技能试验场“数值”页的参数中文显示名（D-236）。
const PARAM_LABELS := {
	"windup_time": "前摇时间",
	"dash_speed": "冲刺速度",
	"dash_duration": "冲刺时长",
	"size_scale": "吞噬体型倍率",
	"enemy_attack_drain_multiplier": "吞敌掉血攻击系数",
	"spit_range": "吐出距离",
	"spit_duration": "吐出滞空时间",
}

@export_group("吞噬")
## 前摇时长，单位：秒；期间站定，被击退或眩晕打断则取消且不进入冷却。
@export var windup_time: float = 0.35
## 冲刺速度，单位：像素/秒。
@export var dash_speed: float = 560.0
## 冲刺持续时间，单位：秒。
@export var dash_duration: float = 0.16
## 包住球或吞下敌人时体型与攻击范围的放大倍率。
@export var size_scale: float = 1.25
## 吞下敌人期间每秒损失生命值的固定口径系数：每秒流失 = 被吞敌人攻击力 × 该系数。
@export var enemy_attack_drain_multiplier: float = 0.2
## 吐出敌人时随机落点相对施放者的最大距离，单位：像素。
@export var spit_range: float = 110.0
## 吐出敌人的空中滞空时间，单位：秒。
@export var spit_duration: float = 0.45
## 与史莱姆弹跳/弹射共用的召唤物定义；提供包住球的包裹时长与吐出球速，未指定时使用默认定义。
@export var summon_profile: SlimeSummonProfile


func _init() -> void:
	if summon_profile == null:
		summon_profile = SlimeSummonProfile.new()


## 进入前摇行动锁；前摇结束后开始冲刺并启动冷却，冲刺开始失败时不进冷却。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null or not unit.is_inside_tree():
		return false
	if unit.is_devour_busy():
		return false
	var dash_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if dash_direction.is_zero_approx():
		return false
	if maxf(dash_speed, 0.0) <= 0.0 or maxf(dash_duration, 0.0) <= 0.0:
		return false
	var token := unit.begin_skill_action(slot)
	if token == 0:
		return false
	var wait := maxf(windup_time, 0.0)
	if wait <= 0.0:
		if not unit.is_skill_action_active(token):
			return false
		unit.end_skill_action(token)
		return _start_dash(unit, slot, dash_direction)
	_spawn_windup_visual(unit, slot, token, dash_direction, wait)
	_resolve_after_windup(unit, slot, token, dash_direction, wait)
	return true


## 前摇期间显示沿冲刺方向的矩形提示；前摇结束自动进入亮显并由运行时接管冲刺。
func _spawn_windup_visual(
	unit: Unit, slot: int, token: int, dash_direction: Vector2, wait: float
) -> void:
	var visual := SkillTelegraphVisual.new()
	visual.owner_unit = unit
	visual.source_slot = slot
	visual.caster = unit
	visual.action_token = token
	visual.shape = SkillTelegraphVisual.Shape.RECT
	visual.rect_length = get_dash_distance()
	visual.rect_width = unit.get_body_radius() * 2.0
	visual.windup_time = wait
	visual.impact_duration = 0.1
	unit.add_child(visual)
	visual.position = Vector2.ZERO
	visual.rotation = dash_direction.angle()


## 等待前摇结束；行动锁失效、被击退/眩晕打断或重新开球时取消本次冲刺且不开始冷却。
func _resolve_after_windup(
	unit: Unit, slot: int, token: int, dash_direction: Vector2, wait: float
) -> void:
	var tree := unit.get_tree()
	if tree == null:
		return
	await tree.create_timer(maxf(wait, 0.0)).timeout
	if not is_instance_valid(unit) or not unit.is_skill_action_active(token):
		return
	unit.end_skill_action(token)
	_start_dash(unit, slot, dash_direction)


## 前摇结束：启动冲刺并立即开始冷却；冲刺未能开始时返回 false。
func _start_dash(unit: Unit, slot: int, dash_direction: Vector2) -> bool:
	var profile: SlimeSummonProfile = summon_profile if summon_profile != null else SlimeSummonProfile.new()
	var started := unit.start_devour(
		dash_direction, maxf(dash_speed, 0.0), maxf(dash_duration, 0.0), slot,
		maxf(get_damage(unit), 0.0), maxf(get_knockback_speed(unit), 0.0),
		maxf(size_scale, 1.0), maxf(enemy_attack_drain_multiplier, 0.0),
		maxf(spit_range, 0.0), maxf(spit_duration, 0.0),
		maxf(profile.hold_duration, 0.0), maxf(profile.shot_speed, 0.0),
		maxf(profile.pass_speed, 0.0), maxf(profile.clear_speed, 0.0))
	if not started:
		return false
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 冲刺距离；供预览与 AI 判断。
func get_dash_distance() -> float:
	return maxf(dash_speed, 0.0) * maxf(dash_duration, 0.0)
