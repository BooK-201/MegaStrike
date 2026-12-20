class_name IceRingSkill
extends Skill

## 寒冰环：向射程内的指定落点投掷寒冰环，飞行无视地形；落地脉冲造成轻攻击与冰冻，
## 轻攻击同时把环内的球沿离开环心方向击飞；敌人停留在环内时其冰冻剩余时间暂停减少。
## 后续脉冲只保留视觉效果。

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
## 落地脉冲的轻攻击伤害，以及目标无生命值时的击退参数。
@export var landing_damage: float = 16.0
@export var landing_knockback_speed: float = 180.0
@export var landing_knockback_duration: float = 0.2
## 落地脉冲施加的一层冰冻时长与减速比例；后续脉冲不施加冰冻。
@export var freeze_duration: float = 2.0
@export var freeze_slow: float = 0.25
## 轻攻击落地脉冲命中球时赋予球的击飞速度，方向离开环心，单位：像素/秒。
@export var landing_ball_kick_speed: float = 50.0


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
	ring.landing_damage = maxf(landing_damage, 0.0)
	ring.landing_knockback_speed = maxf(landing_knockback_speed, 0.0)
	ring.landing_knockback_duration = maxf(landing_knockback_duration, 0.0)
	ring.freeze_duration = maxf(freeze_duration, 0.0)
	ring.freeze_slow = clampf(freeze_slow, 0.0, 0.9)
	ring.landing_ball_kick_speed = maxf(landing_ball_kick_speed, 0.0)
	ring.flight_time = offset.length() / maxf(throw_speed, 1.0)
	ring.set_meta("landing_position", landing)
	ring.set_meta("throw_origin", unit.global_position)
	field.add_child(ring)
	ring.global_position = unit.global_position
	unit.start_skill_cooldown(slot, cooldown)
	return true
