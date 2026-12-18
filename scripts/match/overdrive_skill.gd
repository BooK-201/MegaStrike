class_name OverdriveSkill
extends Skill

## 过载加速：消耗该技能栏位自己的热量，获得一段持续时间的移动速度增益。
## 热量只属于这个技能，不是角色的普遍属性；普通击打命中球与随时间经过都会积攒热量，达到上限后不再增加。
## 增益期间不能再次释放，效果结束后才开始冷却；热量不足时释放失败且不进入冷却。

@export_group("过载加速")
## 热量上限。
@export var max_heat: float = 100.0
## 每秒随时间积攒的热量。
@export var heat_gain_per_second: float = 7.0
## 普通击打命中球时增加的热量。
@export var heat_gain_on_ball_hit: float = 18.0
## 释放一次消耗的热量。
@export var activation_cost: float = 50.0
## 移动速度倍率。
@export var speed_multiplier: float = 1.55
## 增益持续时间，单位：秒。
@export var duration: float = 3.0


## 热量足够时消耗热量并开始加速；冷却由 Unit 在效果结束时按本技能的 cooldown 启动。
func activate(caster: Node2D, slot: int, _direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	if unit.get_skill_heat(slot) + 0.0001 < maxf(activation_cost, 0.0):
		return false
	if not unit.start_speed_boost(speed_multiplier, duration, slot, cooldown):
		return false
	unit.consume_skill_heat(slot, maxf(activation_cost, 0.0))
	return true


## 当前是否已经攒够释放所需热量。
func can_activate_with_heat(unit: Unit, slot: int) -> bool:
	return unit != null and unit.get_skill_heat(slot) + 0.0001 >= maxf(activation_cost, 0.0)
