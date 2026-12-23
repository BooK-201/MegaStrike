class_name TraitConfig
extends Resource
## 角色特质配置：只读的效果定义，由稳定的效果类型枚举驱动逻辑，并提供该效果所需的强类型参数。
## 角色模板中的特质配置共享只读；生成 Unit 时由 UnitProfile 保存独立副本，运行时不再回写本资源。

enum EffectType {
	NONE = 0,
	GUARDIAN = 1,
	FIGHTER = 2,
	EMPEROR = 3,
	BERSERKER = 4,
	LIGHTER = 5,
	DIAMOND = 6,
}

## 效果类型：唯一决定特质走哪条结算逻辑；CharacterTemplate.tag 仅用于展示与分组。
@export var effect_type: EffectType = EffectType.NONE

# ---- 守护者：延长屏障持续时间 ----
@export_group("守护者")
## 屏障持续时间倍率；仅作用于本次生成的屏障实例。
@export_range(1.0, 5.0, 0.05) var barrier_duration_multiplier: float = 1.0

# ---- 格斗家：缩减拳脚技能冷却 ----
@export_group("格斗家")
## 享受冷却缩减的技能词条；按技能当前词条动态判断，不绑定具体技能。
@export var cooldown_reduction_tag: StringName = &""
## 开始冷却时对命中词条的技能缩减本次冷却的比例。
@export_range(0.0, 0.95, 0.01) var cooldown_reduction_ratio: float = 0.0

# ---- 皇帝：成功使用位移技能后暂时减伤 ----
@export_group("皇帝")
## 持续期间受到的所有生命值伤害的减免比例。
@export_range(0.0, 0.95, 0.01) var movement_damage_reduction_ratio: float = 0.0
## 减伤持续时间，单位：秒；由 Unit 物理处理推进，重复触发刷新时长。
@export_range(0.0, 30.0, 0.05) var movement_damage_reduction_duration: float = 0.0

# ---- 狂战士：失衡时提高移动速度 ----
@export_group("狂战士")
## 失衡期间的移动速度倍率；与其他移动倍率相乘合成。
@export_range(1.0, 5.0, 0.05) var imbalanced_move_speed_multiplier: float = 1.0

# ---- 打火机：轻重攻击命中后附加灼伤 ----
@export_group("打火机")
## 重攻击命中后附加的灼伤时长，单位：秒；不大于 0 表示不施加。
@export_range(0.0, 30.0, 0.05) var heavy_attack_burn_duration: float = 5.0
## 轻攻击命中后附加的灼伤时长，单位：秒；不大于 0 表示不施加。
@export_range(0.0, 30.0, 0.05) var light_attack_burn_duration: float = 5.0
## 灼伤结算间隔，单位：秒；沿用现有灼伤体系默认结算节奏。
@export_range(0.05, 5.0, 0.05) var burn_tick_interval: float = 0.5
## 每次灼伤结算的伤害；沿用现有灼伤体系默认单跳伤害。
@export_range(0.0, 1000.0, 0.1) var burn_tick_damage: float = 1.5

# ---- 钻石：真实击球后减少所有技能当前剩余冷却 ----
@export_group("钻石")
## 每次真实击球减少的技能当前剩余冷却，单位：秒；下限为 0。
@export_range(0.0, 30.0, 0.05) var ball_hit_cooldown_reduction: float = 0.0


func copy() -> TraitConfig:
	var result := TraitConfig.new()
	result.effect_type = effect_type
	result.barrier_duration_multiplier = barrier_duration_multiplier
	result.cooldown_reduction_tag = cooldown_reduction_tag
	result.cooldown_reduction_ratio = cooldown_reduction_ratio
	result.movement_damage_reduction_ratio = movement_damage_reduction_ratio
	result.movement_damage_reduction_duration = movement_damage_reduction_duration
	result.imbalanced_move_speed_multiplier = imbalanced_move_speed_multiplier
	result.heavy_attack_burn_duration = heavy_attack_burn_duration
	result.light_attack_burn_duration = light_attack_burn_duration
	result.burn_tick_interval = burn_tick_interval
	result.burn_tick_damage = burn_tick_damage
	result.ball_hit_cooldown_reduction = ball_hit_cooldown_reduction
	return result


## 旧角色模板特质字段（冷却减免）的迁移入口：生成一份等价格斗家配置。
static func from_legacy_cooldown(tag: StringName, reduction: float) -> TraitConfig:
	var result := TraitConfig.new()
	result.effect_type = EffectType.FIGHTER
	result.cooldown_reduction_tag = tag
	result.cooldown_reduction_ratio = clampf(reduction, 0.0, 0.95)
	return result


static func get_effect_type_name(type: EffectType) -> String:
	match type:
		EffectType.GUARDIAN:
			return "守护者"
		EffectType.FIGHTER:
			return "格斗家"
		EffectType.EMPEROR:
			return "皇帝"
		EffectType.BERSERKER:
			return "狂战士"
		EffectType.LIGHTER:
			return "打火机"
		EffectType.DIAMOND:
			return "钻石"
	return "无"


static func get_all_effect_types() -> Array[EffectType]:
	return [
		EffectType.NONE,
		EffectType.GUARDIAN,
		EffectType.FIGHTER,
		EffectType.EMPEROR,
		EffectType.BERSERKER,
		EffectType.LIGHTER,
		EffectType.DIAMOND,
	]
