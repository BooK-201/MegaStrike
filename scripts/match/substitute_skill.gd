class_name SubstituteSkill
extends Skill

## 替身术（D-254）：守门员选择己方前锋队友、前锋选择己方守门员队友，立即交换双方位置与职责；
## 双方回复部分最大生命值并获得独立的短时加速，经过一段时间后按时间对调回双方当时所在位置与职责。
## 目标选择基准为瞄准点：玩家传入指向鼠标的向量，AI 传入指向所选队友的向量。

## 与 AiController.Role 枚举取值一致的职责常量，避免技能脚本反向引用控制器类。
const ROLE_GOALKEEPER := 0
const ROLE_FORWARD := 1

## 技能试验场“数值”页的参数中文显示名（D-236）。
const PARAM_LABELS := {
	"heal_ratio": "生命回复比例",
	"speed_multiplier": "加速倍率",
	"boost_duration": "加速时长",
	"swap_duration": "换回时间",
}

@export_group("替身术")
## 回复最大生命值的比例；双方各自按自身最大生命值回复。
@export var heal_ratio: float = 0.5
## 独立加速效果的移动速度倍率。
@export var speed_multiplier: float = 1.4
## 独立加速效果的持续时间，单位：秒。
@export var boost_duration: float = 5.0
## 交换后经过多少秒按时间对调回双方当时所在位置与职责。
@export var swap_duration: float = 15.0


## 选择职责相对的同队队友，立即交换位置与职责，双方回复生命并获得独立加速，并创建按时的换回效果。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null or not unit.is_inside_tree():
		return false
	var pitch := unit.get_parent()
	if pitch == null or not pitch.has_method("get_unit_role") or not pitch.has_method("swap_unit_roles"):
		return false
	var role := int(pitch.call("get_unit_role", unit))
	var aim_point := unit.global_position + direction
	var target := find_target(unit, pitch, role, aim_point)
	if target == null:
		return false

	var owner_role_before := role
	var target_role_before := get_unit_role(pitch, target)
	var owner_home_before: Vector2 = pitch.call("get_unit_home", unit)
	var target_home_before: Vector2 = pitch.call("get_unit_home", target)

	_swap_places(unit, target, pitch)

	var heal_fraction := maxf(heal_ratio, 0.0)
	if heal_fraction > 0.0:
		unit.heal(unit.max_health * heal_fraction)
		target.heal(target.max_health * heal_fraction)
	if speed_multiplier > 1.0 and boost_duration > 0.0:
		unit.start_external_speed_boost(speed_multiplier, boost_duration)
		target.start_external_speed_boost(speed_multiplier, boost_duration)

	unit.start_skill_cooldown(slot, cooldown)

	var duration := maxf(swap_duration, 0.0)
	var effect := SkillSubstituteEffect.new()
	effect.name = "SkillSubstituteEffect"
	effect.owner_unit = unit
	effect.source_slot = slot
	effect.target_unit = target
	effect.duration = duration
	effect.owner_role_before = owner_role_before
	effect.target_role_before = target_role_before
	effect.owner_home_before = owner_home_before
	effect.target_home_before = target_home_before
	pitch.add_child(effect)
	effect.global_position = Vector2.ZERO
	return true


## 在己方存活队友中寻找职责相对、离瞄准点最近的一名；没有时返回 null。
func find_target(caster: Unit, pitch: Node, caster_role: int, aim_point: Vector2) -> Unit:
	if caster == null or pitch == null or caster.get_tree() == null:
		return null
	var wanted_role := ROLE_FORWARD if caster_role == ROLE_GOALKEEPER else ROLE_GOALKEEPER
	var best: Unit = null
	var best_distance := INF
	for node in caster.get_tree().get_nodes_in_group(Unit.GROUP_NAME):
		var ally := node as Unit
		if ally == null or ally == caster or ally.team != caster.team or ally.is_queued_for_deletion():
			continue
		if ally.get_health() <= 0.0 or ally.is_devour_held():
			continue
		if get_unit_role(pitch, ally) != wanted_role:
			continue
		var distance := ally.global_position.distance_squared_to(aim_point)
		if distance < best_distance:
			best_distance = distance
			best = ally
	return best


## 读取单位当前职责；场地不支持时回退为前锋。
static func get_unit_role(pitch: Node, unit: Unit) -> int:
	if pitch == null or unit == null or not pitch.has_method("get_unit_role"):
		return ROLE_FORWARD
	return int(pitch.call("get_unit_role", unit))


## 交换双方即时位置与职责；交换前清理双方残余动作与位移，避免带着击退或前摇换位。
func _swap_places(first: Unit, second: Unit, pitch: Node) -> void:
	if first == null or second == null:
		return
	var first_position := first.global_position
	var second_position := second.global_position
	first.clear_motion_for_swap()
	second.clear_motion_for_swap()
	first.global_position = second_position
	second.global_position = first_position
	pitch.call("swap_unit_roles", first, second)
