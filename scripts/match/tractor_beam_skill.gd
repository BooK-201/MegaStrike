class_name TractorBeamSkill
extends Skill

## 牵引光束（D-245，词条“偏移”）：按住引导的持续光束，被墙截断、可以穿过屏障
## （明确不属于“穿透”词条）。光束只把束内球（含按 D-244 视为球的冰冻角色）持续向施法者
## 方向施加拉力加速度（吸引型偏移），无伤害、不影响角色与召唤物。
##
## 操作：按住即放出光束并跟随瞄准，松手请求结束；未满 min_duration 松手时光束保底持续到
## min_duration；达到 max_duration 强制结束。引导期间施法者按 move_speed_multiplier 减速，
## 减速行动锁由光束运行时持有；被眩晕/击退等外部打断时取消且不开始冷却。

@export_group("牵引光束")
## 单次引导的保底持续时间与强制结束时间，单位：秒。
@export var min_duration: float = 1.0
@export var max_duration: float = 2.0
## 光束从施放者中心向前的最大长度与束宽，单位：像素。
@export var beam_range: float = 320.0
@export var beam_width: float = 18.0
## 束内球每秒受到的指向施放者的速度增量（拉力加速度），单位：像素/秒²。
@export var pull_acceleration: float = 620.0
## 引导期间的移动速度倍率（0 为站定，1 为不减速）。
@export var move_speed_multiplier: float = 0.45
## AI 引导瞄准时允许的最大转向角速度，单位：弧度/秒；玩家鼠标实时瞄准不受此限。
@export var aim_turn_rate: float = 10.0


## 技能试验场“数值”页的参数中文显示名（D-236）。
const PARAM_LABELS := {
	"min_duration": "最短持续时间",
	"max_duration": "最长持续时间",
	"beam_range": "光束射程",
	"beam_width": "光束宽度",
	"pull_acceleration": "牵引加速度",
	"move_speed_multiplier": "引导移速倍率",
	"aim_turn_rate": "AI转向角速度",
}


func uses_hold() -> bool:
	return true


## 引导期间可被普通攻击打断：取消光束且不开始冷却，本次普攻照常结算（D-252）。
func can_be_interrupted_by_strike() -> bool:
	return true


## AI 蓄力（引导）瞄准的转向角速度；玩家由鼠标直接瞄准，不走该限速。
func get_charge_aim_turn_rate() -> float:
	return maxf(aim_turn_rate, 0.0)


## 按下即放出光束：进入减速行动锁、登记按住状态并创建光束运行时。
func begin_hold(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var aim := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if aim.is_zero_approx():
		return false

	var token := unit.begin_skill_action(slot, clampf(move_speed_multiplier, 0.0, 1.0))
	if token == 0:
		return false

	var beam := SkillTractorBeam.new()
	beam.name = "SkillTractorBeam"
	beam.owner_unit = unit
	beam.source_slot = slot
	beam.skill_ref = self
	beam.direction = aim
	beam.min_duration = maxf(min_duration, 0.0)
	beam.max_duration = maxf(maxf(max_duration, min_duration), beam.min_duration)
	beam.beam_range = maxf(beam_range, 0.0)
	beam.beam_width = maxf(beam_width, 1.0)
	beam.pull_acceleration = maxf(pull_acceleration, 0.0)
	beam.action_token = token
	field.add_child(beam)
	beam.global_position = unit.global_position
	# 设置位置后立刻按墙层求交，避免首帧按最大射程绘制（穿墙）。
	beam.refresh_geometry()

	# charge token 传 0：减速行动锁由光束自持，松开时动作运行时不会提前解除光束的锁。
	unit.start_skill_charge(slot, 0, aim)
	return true


## 松开：通知光束进入结束流程；未满最短持续时间时光束自行保底继续。
func release_hold(caster: Node2D, slot: int, direction: Vector2, _elapsed: float) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var beam := _find_beam(unit, slot)
	if beam == null:
		return false
	beam.request_release(direction)
	return true


## 按住被外部取消（眩晕、击退、重新开球或调试替换栏位）：立即撤掉光束，不开始冷却。
func cancel_hold(caster: Node2D, slot: int) -> void:
	var unit := caster as Unit
	if unit == null:
		return
	var beam := _find_beam(unit, slot)
	if beam != null:
		beam.dismiss()


## 同一单位同一栏位只可能有一束牵引光束。
func _find_beam(unit: Unit, slot: int) -> SkillTractorBeam:
	var tree := unit.get_tree()
	if tree == null:
		return null
	for node in tree.get_nodes_in_group(SkillTractorBeam.EFFECT_GROUP_NAME):
		var beam := node as SkillTractorBeam
		if beam == null or beam.owner_unit != unit or beam.source_slot != slot:
			continue
		return beam
	return null


## 供专属预览与 AI 读取的最大射程。
func get_max_reach() -> float:
	return maxf(beam_range, 0.0)
