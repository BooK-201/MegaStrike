class_name ShockEnchantSkill
extends Skill

## 震荡附魔：立即强化施放者的下一次普通击球。
## 强化击球的球速更快；击球时以球为圆心产生一次重攻击冲击（这次冲击不算球的震荡冲击），
## 并使球获得一层震荡状态；球的震荡状态在撞墙反弹或被普通击球时消耗一层并产生重攻击冲击。
## 施放后在强化被下一次命中球的普通击球消耗前，该技能栏位保持生效；冷却在施放时立即开始。

## 技能试验场“数值”页的参数中文显示名；与 @export 变量一一对应，只影响界面显示。
const PARAM_LABELS := {
	"kick_speed_multiplier": "击球速度倍率",
	"shock_radius": "冲击半径",
	"visual_duration": "冲击特效时长",
}

@export_group("震荡附魔")
## 强化击球的球速倍率；作用于普通击打换算出的击球初速。
@export var kick_speed_multiplier: float = 1.45
## 重攻击冲击的半径，单位：像素。
@export var shock_radius: float = 62.0
## 冲击视觉的持续时间，单位：秒。
@export var visual_duration: float = 0.28


func _init() -> void:
	knockback_multiplier = 1.6


## 给自己施加下一次普通击球强化；栏位无效或已有强化时返回 false，不开始冷却。
## 冲击参数按施放者当前数值固定下来，之后由强化击球与球的震荡层沿用。
func activate(caster: Node2D, slot: int, _direction: Vector2) -> bool:
	var unit := caster as Unit
	if unit == null:
		return false
	var applied := unit.start_strike_enchant(
		slot, kick_speed_multiplier, maxf(shock_radius, 0.0),
		maxf(get_damage(unit), 0.0), maxf(get_knockback_speed(unit), 0.0),
		maxf(visual_duration, 0.0))
	if not applied:
		return false
	unit.start_skill_cooldown(slot, cooldown)
	return true
