class_name RollingLogSkill
extends Skill

## 滚木：按住蓄力期间原地站定，松开时在身前扔出一根滚木；蓄力中方向可改变。
## 射程随蓄力时间线性增加，匀速段随之变长但有上限；滚木先匀速前进，再匀减速到停止。
## 不被屏障阻挡，碰到墙立即停止并消失；沿途对碰到的敌方角色、敌方炮台与球造成重攻击，
## 同一目标在重复命中冷却内只结算一次（可以多次命中，但不会每帧连击）。
## 蓄力被击退、眩晕或重置打断时取消且不开始冷却；冷却在松开释放时开始。

const CHARGE_PREVIEW_NAME := "RollingLogChargePreview"

## 技能试验场“数值”页的参数中文显示名；与 @export 变量一一对应，只影响界面显示。
const PARAM_LABELS := {
	"charge_time": "蓄满时间",
	"min_distance": "最小射程",
	"max_distance": "最大射程",
	"min_constant_distance": "最小匀速段射程",
	"max_constant_distance": "最大匀速段射程",
	"roll_speed": "滚木速度",
	"log_radius": "滚木判定半径",
	"log_length": "滚木长度",
	"rehit_interval": "重复命中间隔",
	"max_turn_radians_per_second": "最大转向角速度",
}

@export_group("滚木")
## 从最小射程蓄到最大射程所需的时间，单位：秒；超过后保持上限。
@export var charge_time: float = 1.2
## 刚蓄力与蓄满时的总射程，单位：像素；射程随蓄力时间线性增加，有上限。
@export var min_distance: float = 110.0
@export var max_distance: float = 400.0
## 刚蓄力与蓄满时匀速阶段占用的射程，单位：像素；线性增长且不超过总射程。
@export var min_constant_distance: float = 40.0
@export var max_constant_distance: float = 280.0
## 匀速阶段速度，单位：像素/秒；进入减速段后线性减到 0。
@export var roll_speed: float = 220.0
## 滚木判定半径与视觉长度，单位：像素。
@export var log_radius: float = 16.0
@export var log_length: float = 48.0
## 同一目标两次命中的最短间隔，单位：秒；防止同一根滚木每帧连击。
@export var rehit_interval: float = 0.45
## 蓄力期间 AI 逐步转向的最大角速度，单位：弧度/秒。
@export var max_turn_radians_per_second: float = 3.0


## 滚木只能通过按住蓄力释放，不响应普通激活。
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


## 松开释放：按已蓄力时间换算射程与匀速段，在身前生成滚木并开始冷却。
func release_hold(caster: Node2D, slot: int, direction: Vector2, elapsed: float) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	_clear_charge_preview(unit)
	var launch_direction := direction.normalized() if not direction.is_zero_approx() else unit.facing.normalized()
	if launch_direction.is_zero_approx():
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var log := SkillRollingLog.new()
	log.name = "SkillRollingLog"
	log.owner_unit = unit
	log.source_slot = slot
	log.direction = launch_direction
	log.total_distance = get_total_distance(elapsed)
	log.constant_distance = get_constant_distance(elapsed)
	log.roll_speed = maxf(roll_speed, 0.0)
	log.log_radius = maxf(log_radius, 1.0)
	log.log_length = maxf(log_length, 2.0)
	log.rehit_interval = maxf(rehit_interval, 0.0)
	log.damage = maxf(get_damage(unit), 0.0)
	log.knockback_speed = maxf(get_knockback_speed(unit), 0.0)
	log.ball_kick_speed = maxf(get_ball_kick_speed(unit), 0.0)
	log.body_color = icon_color
	field.add_child(log)
	log.global_position = unit.global_position + launch_direction * (
		unit.get_body_radius() + log.log_radius + 2.0)
	unit.start_skill_cooldown(slot, cooldown)
	return true


## 蓄力被打断时只清除预览；不发射、不开始冷却。
func cancel_hold(caster: Node2D, _slot: int) -> void:
	var unit := caster as Unit
	if unit != null:
		_clear_charge_preview(unit)


## AI 单位蓄力时显示当前射程与匀速段；玩家由 Player 的瞄准预览负责，避免重复绘制。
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


func _clear_charge_preview(unit: Unit) -> void:
	if not is_instance_valid(unit):
		return
	var preview := unit.get_node_or_null(CHARGE_PREVIEW_NAME) as SkillPreview
	if preview == null:
		return
	preview.clear_preview()
	unit.remove_child(preview)
	preview.queue_free()


## AI 蓄力瞄准的最大角速度：蓄力时按允许角速度逐步转向，不瞬转。
func get_charge_aim_turn_rate() -> float:
	return maxf(max_turn_radians_per_second, 0.0)


## 蓄满所需时间；供 AI 与预览计算。
func get_charge_time() -> float:
	return maxf(charge_time, 0.0)


## 已蓄力 elapsed 秒时的蓄力比例：0 为刚按下，1 为蓄满；超过蓄满时间保持 1。
func get_charge_ratio(elapsed: float) -> float:
	if charge_time <= 0.0:
		return 1.0
	return clampf(elapsed / charge_time, 0.0, 1.0)


## 当前蓄力比例下的总射程：随蓄力时间线性增加，蓄满后保持上限。
func get_total_distance(elapsed: float) -> float:
	var low := maxf(min_distance, 0.0)
	var high := maxf(max_distance, low)
	return lerpf(low, high, get_charge_ratio(elapsed))


## 当前蓄力比例下匀速阶段占用的射程：随蓄力线性变长，但不超过总射程。
func get_constant_distance(elapsed: float) -> float:
	var total := get_total_distance(elapsed)
	var low := clampf(min_constant_distance, 0.0, total)
	var high := clampf(max_constant_distance, low, total)
	return lerpf(low, high, get_charge_ratio(elapsed))


## 滚木从身前出发走过 travel_distance 的用时，单位：秒；超出射程返回 -1。
## 匀速段按速度推进，减速段以恒定减速度线性减到 0。
func get_travel_time(travel_distance: float, elapsed: float) -> float:
	var total := get_total_distance(elapsed)
	var constant := get_constant_distance(elapsed)
	var speed := maxf(roll_speed, 0.001)
	var distance := maxf(travel_distance, 0.0)
	if distance > total + 0.0001:
		return -1.0
	if distance <= constant:
		return distance / speed
	var decel_distance := total - constant
	if decel_distance <= 0.0001:
		return constant / speed
	var fraction := clampf((distance - constant) / decel_distance, 0.0, 1.0)
	return constant / speed + (2.0 * decel_distance / speed) * (1.0 - sqrt(1.0 - fraction))
