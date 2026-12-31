class_name IceRingSkill
extends Skill

## 寒冰环：向射程内的指定落点投掷寒冰环，飞行无视地形；三段脉冲每一段都造成轻攻击与冰冻，
## 轻攻击同时把环内的球沿离开环心方向击飞；敌人停留在环内时其冰冻剩余时间暂停减少。

## 技能试验场“数值”页的参数中文显示名；新 @export 参数必须在这里登记（D-236）。
const PARAM_LABELS := {
	"throw_height": "投掷高度（仅视觉）",
}

@export_group("寒冰环")
## 指定落点距离施放者的最大距离，单位：像素。
@export var cast_range: float = 260.0
## 投掷物飞行速度、落点环半径与环存在时间。
@export var throw_speed: float = 420.0
@export var ring_radius: float = 68.0
@export var ring_duration: float = 3.0
## 环存在期间对范围内敌人脉冲的次数与相邻脉冲间隔。
@export var pulse_count: int = 3
@export var pulse_interval: float = 1.0
## 每段脉冲施加的寒冷时长；多段命中时寒冷时长叠加，寒冷减速统一为 35%。
@export var freeze_duration: float = 2.0
## 3D 投掷物抛物线的峰值视觉高度，单位：逻辑像素；只影响视觉表现，不改变飞行路径、落地时间与判定（D-260）。
@export var throw_height: float = 34.0


func _init() -> void:
	knockback_multiplier = 1.43


## 释放时 direction 为施放者指向落点的向量；超出射程时落到射程边缘。
func activate(caster: Node2D, slot: int, direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null or direction.is_zero_approx():
		return false
	var field := unit.get_parent()
	if field == null:
		return false
	var offset := direction.limit_length(maxf(cast_range, 0.0))
	if offset.length() <= 0.5:
		return false
	var landing := unit.global_position + offset
	var ring := SkillIceRing.new()
	ring.name = "SkillIceRing"
	ring.owner_unit = unit
	ring.source_slot = slot
	ring.throw_speed = maxf(throw_speed, 1.0)
	ring.ring_radius = maxf(ring_radius, 0.0)
	ring.ring_duration = maxf(ring_duration, 0.0)
	ring.pulse_count = maxi(pulse_count, 0)
	ring.pulse_interval = maxf(pulse_interval, 0.01)
	ring.landing_damage = maxf(get_damage(unit), 0.0)
	ring.landing_knockback_speed = maxf(get_knockback_speed(unit), 0.0)
	ring.freeze_duration = maxf(freeze_duration, 0.0)
	ring.landing_ball_kick_speed = maxf(get_ball_kick_speed(unit), 0.0)
	ring.flight_time = offset.length() / maxf(throw_speed, 1.0)
	ring.throw_height = maxf(throw_height, 0.0)
	ring.set_meta("landing_position", landing)
	ring.set_meta("throw_origin", unit.global_position)
	field.add_child(ring)
	ring.global_position = unit.global_position
	unit.start_skill_cooldown(slot, cooldown)
	return true
