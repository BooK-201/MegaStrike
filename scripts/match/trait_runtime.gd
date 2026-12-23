class_name TraitRuntime
extends RefCounted
## 单位本地特质运行时：保存当前特质配置的独立副本与皇帝减伤等临时状态。
## 生命周期与所属 Unit 一致；共享特质配置只读，计时等运行时数据只属于该 Unit。

var _unit_ref: WeakRef = null
var unit: Unit:
	get:
		return _unit_ref.get_ref() as Unit if _unit_ref != null else null

var _config: TraitConfig = null
var _emperor_reduction_time_left: float = 0.0
var _emperor_reduction_ratio: float = 0.0


func bind(owner: Node) -> void:
	if owner == null:
		_unit_ref = null
	else:
		_unit_ref = weakref(owner)


func configure(config: TraitConfig) -> void:
	_config = config.copy() if config != null else null
	reset()


func reset() -> void:
	_emperor_reduction_time_left = 0.0
	_emperor_reduction_ratio = 0.0


func get_config() -> TraitConfig:
	return _config


func get_effect_type() -> TraitConfig.EffectType:
	return _config.effect_type if _config != null else TraitConfig.EffectType.NONE


func has_effect(effect_type: TraitConfig.EffectType) -> bool:
	return _config != null and _config.effect_type == effect_type and effect_type != TraitConfig.EffectType.NONE


## 随 Unit 物理处理节奏推进皇帝减伤剩余时间；暂停或冻结时物理处理停止，计时随之冻结。
func tick(delta: float) -> void:
	if _emperor_reduction_time_left <= 0.0:
		return
	_emperor_reduction_time_left = maxf(_emperor_reduction_time_left - maxf(delta, 0.0), 0.0)
	if _emperor_reduction_time_left <= 0.0:
		_emperor_reduction_ratio = 0.0


func has_temporary_damage_reduction() -> bool:
	return _emperor_reduction_time_left > 0.0 and _emperor_reduction_ratio > 0.0


## 守护者：仅对本次生成、产物为屏障的技能返回延长后的持续时间；不改共享技能定义。
func modify_barrier_duration(base_duration: float, skill: Skill = null) -> float:
	var duration := maxf(base_duration, 0.0)
	if not has_effect(TraitConfig.EffectType.GUARDIAN) or skill == null:
		return duration
	if not (skill.has_tag(Skill.TAG_BARRIER) or skill.produces_barrier()):
		return duration
	return duration * maxf(_config.barrier_duration_multiplier, 1.0)


## 格斗家：在实际开始冷却时缩减本次冷却；按技能当前词条动态判断。
func modify_skill_cooldown(skill: Skill, base_duration: float) -> float:
	var duration := maxf(base_duration, 0.0)
	if duration <= 0.0 or not has_effect(TraitConfig.EffectType.FIGHTER) or skill == null:
		return duration
	var tag: StringName = _config.cooldown_reduction_tag
	if tag == &"" or _config.cooldown_reduction_ratio <= 0.0:
		return duration
	if not skill.has_tag(tag):
		return duration
	return duration * (1.0 - clampf(_config.cooldown_reduction_ratio, 0.0, 0.95))


## 皇帝：成功释放位移技能后触发或刷新临时减伤；重复触发覆盖刷新时长，比例不叠乘。
func notify_skill_released(skill: Skill) -> void:
	if not has_effect(TraitConfig.EffectType.EMPEROR) or skill == null:
		return
	if not skill.has_tag(Skill.TAG_MOVEMENT):
		return
	var duration := maxf(_config.movement_damage_reduction_duration, 0.0)
	var ratio := clampf(_config.movement_damage_reduction_ratio, 0.0, 0.95)
	if duration <= 0.0 or ratio <= 0.0:
		return
	_emperor_reduction_time_left = duration
	_emperor_reduction_ratio = ratio


## 皇帝：受击扣血前统一应用的伤害倍率（默认覆盖持续期间的所有生命值伤害）。
func get_damage_taken_multiplier() -> float:
	if not has_temporary_damage_reduction():
		return 1.0
	return 1.0 - clampf(_emperor_reduction_ratio, 0.0, 0.95)


## 狂战士：失衡期间实时提高移动速度倍率；未失衡时返回中性倍率。
func get_move_speed_multiplier(is_imbalanced: bool) -> float:
	if not is_imbalanced or not has_effect(TraitConfig.EffectType.BERSERKER):
		return 1.0
	return maxf(_config.imbalanced_move_speed_multiplier, 1.0)


## 打火机：攻击者确认轻/重攻击命中后，通过现有 apply_burn() 对目标施加灼伤。
func apply_hit_burn(target: Unit, is_heavy: bool) -> void:
	if not has_effect(TraitConfig.EffectType.LIGHTER) or target == null:
		return
	var attacker := unit
	if attacker == null or attacker == target:
		return
	var duration := _config.heavy_attack_burn_duration if is_heavy else _config.light_attack_burn_duration
	if duration <= 0.0:
		return
	target.apply_burn(
		duration,
		maxf(_config.burn_tick_interval, 0.05),
		maxf(_config.burn_tick_damage, 0.0),
		attacker
	)


## 钻石：有效 Unit 真实击球后减少所有技能栏位的当前剩余冷却。
func notify_ball_attacked() -> void:
	if not has_effect(TraitConfig.EffectType.DIAMOND):
		return
	var reduction := maxf(_config.ball_hit_cooldown_reduction, 0.0)
	if reduction <= 0.0:
		return
	var owner_unit := unit
	if owner_unit == null:
		return
	owner_unit.reduce_skill_cooldowns(reduction)
