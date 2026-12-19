class_name OverdriveSkill
extends Skill

## 过载加速：达到热量门槛后进入加速，期间持续消耗该技能栏位自己的热量。
## 热量只属于这个技能，不是角色的普遍属性；未加速时普通击打命中球与随时间经过都会积攒热量，达到上限后不再增加。
## 加速没有固定时长，也不会自动恢复为正常状态；热量耗尽时恢复正常并开始冷却。
## 加速期间不能再次释放或积攒热量；热量不足时释放失败且不进入冷却。

@export_group("过载加速")
## 热量上限。
@export var max_heat: float = 100.0
## 每秒随时间积攒的热量。
@export var heat_gain_per_second: float = 5.0
## 加速期间每秒消耗的热量。
@export var heat_drain_per_second: float = 20.0
## 普通击打命中球时增加的热量。
@export var heat_gain_on_ball_hit: float = 10.0
## 激活所需的最低热量；不会在激活时一次性扣除，而是在加速期间持续消耗。
@export var activation_cost: float = 20.0
## 移动速度倍率。
@export var speed_multiplier: float = 1.55


## 热量达到门槛时开始由热量维持的加速；冷却由 Unit 在热量耗尽时按本技能的 cooldown 启动。
func activate(caster: Node2D, slot: int, _direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	if not can_activate_with_heat(unit, slot):
		return false
	if heat_drain_per_second <= 0.0:
		return false
	return unit.start_overdrive_speed_boost(
		speed_multiplier, heat_drain_per_second, slot, cooldown)


## 当前是否已经攒够释放所需热量。
func can_activate_with_heat(unit: Unit, slot: int) -> bool:
	return unit != null and unit.get_skill_heat(slot) + 0.0001 >= maxf(activation_cost, 0.0)
