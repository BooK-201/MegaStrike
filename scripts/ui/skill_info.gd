class_name SkillInfo
extends RefCounted

## 玩家界面的技能数值说明：按技能当前参数与查看角色的攻击力实时计算，不把数值写死在文案里。
## 公共必显项：冷却（含强化换算）、伤害（仅有基础伤害的技能显示）；
## 技能特有项由 SKILL_KEY_STATS 按技能 id 列出参数名、中文显示名与格式；未登记时自动回退为挑非默认数值参数。
## 能力范围只读 Skill 与 UnitProfile，不改变玩法、AI 或数值。

## 格式标记：秒、倍率（×1.5）、百分比、角度；其余非空字符串视为数量后缀（如“发”“枚”“次”）。
const UNIT_SECONDS := "sec"
const UNIT_MULTIPLIER := "mult"
const UNIT_PERCENT := "pct"
const UNIT_DEGREE := "deg"

## 每个技能在详情中展示的关键参数：[参数名（可用“嵌套资源.字段”）, 中文显示名, 格式标记]。
const SKILL_KEY_STATS := {
	"missile": [
		["projectile_speed", "飞行速度", ""],
		["max_distance", "射程", ""],
	],
	"heavy_punch": [
		["windup_time", "前摇", UNIT_SECONDS],
		["reach_multiplier", "攻击距离倍率", UNIT_MULTIPLIER],
		["width_multiplier", "攻击宽度倍率", UNIT_MULTIPLIER],
	],
	"speed_boost": [
		["duration", "持续时间", UNIT_SECONDS],
		["speed_multiplier", "移速倍率", UNIT_MULTIPLIER],
	],
	"jump": [
		["cast_range", "跳跃距离", ""],
		["jump_duration", "滞空时间", UNIT_SECONDS],
	],
	"barrier": [
		["duration", "持续时间", UNIT_SECONDS],
		["barrier_length", "屏障长度", ""],
		["barrier_thickness", "屏障厚度", ""],
	],
	"supernova": [
		["charge_time", "蓄力时间", UNIT_SECONDS],
		["min_radius", "最小爆炸半径", ""],
		["max_radius", "最大爆炸半径", ""],
	],
	"burst_missile": [
		["max_distance", "射程", ""],
		["explosion_radius", "爆炸半径", ""],
	],
	"hook": [
		["max_distance", "射程", ""],
		["max_duration", "最长持续时间", UNIT_SECONDS],
	],
	"volley": [
		["shot_count", "连射发数", "发"],
		["shot_interval", "射击间隔", UNIT_SECONDS],
		["max_distance", "射程", ""],
	],
	"flying_kick": [
		["kick_speed", "冲刺速度", ""],
		["kick_duration", "冲刺时长", UNIT_SECONDS],
	],
	"rocket_charge": [
		["windup_time", "前摇", UNIT_SECONDS],
		["charge_speed", "冲锋速度", ""],
		["charge_duration", "冲锋时长", UNIT_SECONDS],
		["wall_slam_stun_duration", "撞墙眩晕", UNIT_SECONDS],
	],
	"hammer_swing": [
		["windup_time", "前摇", UNIT_SECONDS],
		["reach_multiplier", "攻击距离倍率", UNIT_MULTIPLIER],
		["arc_degrees", "扇形角度", UNIT_DEGREE],
	],
	"overdrive": [
		["speed_multiplier", "移速倍率", UNIT_MULTIPLIER],
		["activation_cost", "激活所需热量", ""],
		["max_heat", "热量上限", ""],
		["heat_drain_per_second", "每秒热量消耗", ""],
	],
	"deploy_turret": [
		["max_active_turrets", "炮台上限", "座"],
		["turret_max_health", "炮台生命上限", ""],
		["turret_fire_interval", "炮台射击间隔", UNIT_SECONDS],
		["turret_fire_range", "炮台射程", ""],
	],
	"flail_smash": [
		["windup_time", "前摇", UNIT_SECONDS],
		["offset_multiplier", "攻击距离倍率", UNIT_MULTIPLIER],
		["radius_multiplier", "范围半径倍率", UNIT_MULTIPLIER],
	],
	"shield_bash": [
		["dash_speed", "冲刺速度", ""],
		["dash_duration", "冲刺时长", UNIT_SECONDS],
		["barrier_length", "屏障长度", ""],
	],
	"ice_spike": [
		["charge_time", "蓄力时间", UNIT_SECONDS],
		["spike_count", "冰锥数量", "枚"],
		["freeze_duration", "寒冷时长", UNIT_SECONDS],
	],
	"ice_ring": [
		["cast_range", "施放距离", ""],
		["ring_duration", "圆环持续时间", UNIT_SECONDS],
		["pulse_count", "脉冲次数", "次"],
		["freeze_duration", "寒冷时长", UNIT_SECONDS],
	],
	"wind_blade": [
		["projectile_speed", "飞行速度", ""],
		["max_distance", "射程", ""],
	],
	"heal_bomb": [
		["heal_amount", "治疗量", ""],
		["pulse_radius", "治疗范围", ""],
	],
	"ignite": [
		["max_duration", "最长持续时间", UNIT_SECONDS],
		["burn_duration", "灼伤时长", UNIT_SECONDS],
		["burn_damage", "灼伤伤害", ""],
	],
	"light_blade": [
		["windup_time", "前摇", UNIT_SECONDS],
		["reach", "斩击距离", ""],
	],
	"slime_bounce": [
		["cast_range", "跳跃距离", ""],
		["jump_duration", "滞空时间", UNIT_SECONDS],
		["summon_profile.max_health", "史莱姆生命上限", ""],
	],
	"slime_launch": [
		["max_distance", "射程", ""],
		["summon_profile.max_health", "史莱姆生命上限", ""],
	],
	"festival_balloon": [
		["lifetime", "存在时间", UNIT_SECONDS],
		["max_radius", "最大半径", ""],
		["max_health", "召唤物生命上限", ""],
	],
	"spring_jump": [
		["hop_count", "连跳次数", "次"],
		["cast_range", "跳跃距离", ""],
		["landing_radius_multiplier", "落地范围倍率", UNIT_MULTIPLIER],
		["hop_duration", "单跳滞空时间", UNIT_SECONDS],
	],
	"boomerang_ring": [
		["max_distance", "最远距离", ""],
		["throw_speed", "去程速度", ""],
		["return_speed", "回程速度", ""],
	],
	"rolling_attack": [
		["roll_speed", "滚动速度", ""],
		["roll_duration", "最长滚动时间", UNIT_SECONDS],
		["attack_radius_extension", "攻击范围外扩", ""],
	],
	"tofu_fortress": [
		["barrier_count", "屏障数量", "面"],
		["barrier_radius", "屏障半径", ""],
		["arc_degrees", "扇形角度", UNIT_DEGREE],
		["lifetime", "存在时间", UNIT_SECONDS],
	],
	"cloud_hand": [
		["reach_multiplier", "攻击距离倍率", UNIT_MULTIPLIER],
		["width_multiplier", "攻击宽度倍率", UNIT_MULTIPLIER],
	],
	"sweep_leg": [
		["windup_time", "前摇", UNIT_SECONDS],
		["reach_multiplier", "攻击范围倍率", UNIT_MULTIPLIER],
	],
	"butterfly_dance": [
		["radius", "范围半径", ""],
		["duration", "持续时间", UNIT_SECONDS],
		["speed_multiplier", "移速倍率", UNIT_MULTIPLIER],
	],
	"laser": [
		["windup_time", "前摇", UNIT_SECONDS],
		["reach", "射程", ""],
		["width", "宽度", ""],
	],
	"lightning_strike": [
		["max_distance", "射程", ""],
		["chain_radius", "连锁半径", ""],
		["chain_base_damage", "连锁基础伤害", ""],
	],
	"summon_dog": [
		["windup_time", "前摇", UNIT_SECONDS],
		["max_active_dogs", "数量上限", "只"],
		["dog_max_health", "狗狗生命上限", ""],
		["dog_move_speed", "狗狗移动速度", ""],
	],
	"bat_swarm": [
		["projectile_speed", "飞行速度", ""],
		["lifetime", "存在时间", UNIT_SECONDS],
		["lifesteal_ratio", "吸血比例", UNIT_PERCENT],
	],
	"wind_bomb": [
		["projectile_speed", "飞行速度", ""],
		["max_distance", "射程", ""],
		["explosion_radius", "爆炸半径", ""],
	],
	"star_fall": [
		["launch_speed", "推出初速", ""],
		["max_distance", "减速基准距离", ""],
		["arc_thickness", "弧带厚度", ""],
		["arc_angle_deg", "弧带张角", UNIT_DEGREE],
	],
	"shock_enchant": [
		["kick_speed_multiplier", "击球速度倍率", UNIT_MULTIPLIER],
		["shock_radius", "冲击半径", ""],
	],
	"rolling_log": [
		["charge_time", "蓄满时间", UNIT_SECONDS],
		["min_distance", "最小射程", ""],
		["max_distance", "最大射程", ""],
		["roll_speed", "滚木速度", ""],
	],
	"cotton_bomb": [
		["landing_time", "落地时间", UNIT_SECONDS],
		["explosion_radius", "爆炸半径", ""],
	],
}

## 自动回退挑参数时跳过的基类字段、非关键字段后缀与上限。
const FALLBACK_SKIP_NAMES := [
	"cooldown", "base_damage", "damage_multiplier", "knockback_multiplier",
	"icon_color", "icon_texture", "id", "name", "tags", "description", "rarity",
]
const FALLBACK_SKIP_SUFFIXES := ["_visual_duration", "_duration"]
const FALLBACK_MAX_ROWS := 4


## 强化后的实际冷却（秒）。
static func get_cooldown(skill: Skill, enhancement_level: int) -> float:
	if skill == null:
		return 0.0
	return skill.cooldown * UnitProfile.get_skill_cooldown_multiplier(enhancement_level)


## 强化后的实际技能伤害：与 Unit.get_skill_damage() 同一公式；profile 为空时只计基础伤害部分。
static func get_damage(skill: Skill, profile: UnitProfile, enhancement_level: int) -> float:
	if skill == null:
		return 0.0
	var base_multiplier := UnitProfile.get_skill_base_damage_multiplier(enhancement_level)
	var attack_multiplier := UnitProfile.get_skill_attack_multiplier(enhancement_level)
	var attack_power := profile.attack_power if profile != null else 0.0
	return maxf(skill.base_damage, 0.0) * base_multiplier \
		+ maxf(attack_power, 0.0) * maxf(skill.damage_multiplier, 0.0) * attack_multiplier


## 详情卡的关键数值行：[{ "label": 中文标签, "value": 显示文本 }]；冷却与伤害在前，技能特有关键参数在后。
static func get_rows(
	skill: Skill, profile: UnitProfile, enhancement_level: int
) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if skill == null:
		return rows
	rows.append({
		"label": "冷却",
		"value": "%s 秒" % format_number(get_cooldown(skill, enhancement_level)),
	})
	if skill.base_damage > 0.0:
		rows.append({
			"label": "伤害",
			"value": format_number(get_damage(skill, profile, enhancement_level)),
		})
	var entries: Array = SKILL_KEY_STATS.get(String(skill.id), [])
	if entries.is_empty():
		entries = _fallback_key_stats(skill)
	for entry in entries:
		var param_name := String(entry[0])
		var label := String(entry[1])
		var unit := String(entry[2])
		var raw: Variant = get_param_value(skill, param_name)
		if raw == null:
			continue
		var value := format_value(raw, unit)
		if value.is_empty():
			continue
		rows.append({"label": label, "value": value})
	return rows


## 强化预告：显示下一级技能等级对实际数值的变化；满级返回“已达满级”，无变化时如实说明。
static func get_next_enhancement_text(
	skill: Skill, profile: UnitProfile, enhancement_level: int
) -> String:
	var level := UnitProfile.get_skill_display_level(enhancement_level)
	if level >= UnitProfile.SKILL_MAX_LEVEL:
		return "已达满级"
	if skill == null:
		return ""
	var next_level := level + 1
	var parts := PackedStringArray()
	if skill.base_damage > 0.0:
		var damage_before := get_damage(skill, profile, enhancement_level)
		var damage_after := get_damage(skill, profile, enhancement_level + 1)
		if not is_equal_approx(damage_before, damage_after):
			parts.append("伤害 %s → %s" % [
				format_number(damage_before), format_number(damage_after)
			])
	var cooldown_before := get_cooldown(skill, enhancement_level)
	var cooldown_after := get_cooldown(skill, enhancement_level + 1)
	if not is_equal_approx(cooldown_before, cooldown_after):
		parts.append("冷却 %s 秒 → %s 秒" % [
			format_number(cooldown_before), format_number(cooldown_after)
		])
	if parts.is_empty():
		return "下级 Lv.%d：不改变主要数值" % next_level
	return "下级 Lv.%d：%s" % [next_level, "；".join(parts)]


## 按“嵌套资源.字段”路径读取技能参数；取不到时返回 null。
static func get_param_value(skill: Skill, param_name: String) -> Variant:
	if skill == null:
		return null
	var value: Variant = skill
	for part in param_name.split("."):
		if value == null:
			return null
		if value is Object:
			value = (value as Object).get(part)
		elif value is Dictionary:
			value = (value as Dictionary).get(part)
		else:
			return null
	return value


## 把参数原始值按格式标记转为玩家可读文本。
static func format_value(raw: Variant, unit: String) -> String:
	if raw is bool:
		return "是" if raw else "否"
	if not (raw is int or raw is float):
		return str(raw)
	var number := float(raw)
	match unit:
		UNIT_SECONDS:
			return "%s 秒" % format_number(number)
		UNIT_MULTIPLIER:
			return "×%s" % format_number(number)
		UNIT_PERCENT:
			return "%s%%" % format_number(number * 100.0)
		UNIT_DEGREE:
			return "%s°" % format_number(number)
		_:
			if unit.is_empty():
				return format_number(number)
			return "%d %s" % [int(roundf(number)), unit]


## 数值显示：整数不带小数点，小数最多两位并去掉末尾零。
static func format_number(value: float) -> String:
	if is_equal_approx(value, roundf(value)):
		return str(int(roundf(value)))
	var text := "%.2f" % value
	while text.ends_with("0"):
		text = text.left(text.length() - 1)
	if text.ends_with("."):
		text = text.left(text.length() - 1)
	return text


## 未在 SKILL_KEY_STATS 登记的技能：挑出非零数值导出参数（含嵌套资源），最多 FALLBACK_MAX_ROWS 条。
static func _fallback_key_stats(skill: Skill) -> Array:
	var entries: Array = []
	for entry in skill.get_property_list():
		if entries.size() >= FALLBACK_MAX_ROWS:
			break
		var usage := int(entry.get("usage", 0))
		if (usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0 or (usage & PROPERTY_USAGE_EDITOR) == 0:
			continue
		var prop_type := int(entry.get("type", TYPE_NIL))
		var prop_name := String(entry.get("name", ""))
		if prop_name.is_empty() or FALLBACK_SKIP_NAMES.has(prop_name):
			continue
		if _is_fallback_skip_suffix(prop_name):
			continue
		if prop_type == TYPE_INT or prop_type == TYPE_FLOAT:
			if is_zero_approx(float(skill.get(prop_name))):
				continue
			var label := _fallback_label(skill, prop_name)
			if label.is_empty():
				continue
			entries.append([prop_name, label, UNIT_SECONDS if _looks_like_seconds(prop_name) else ""])
		elif prop_type == TYPE_OBJECT:
			var nested := skill.get(prop_name) as Resource
			if nested == null:
				continue
			for subentry in nested.get_property_list():
				if entries.size() >= FALLBACK_MAX_ROWS:
					break
				var sub_usage := int(subentry.get("usage", 0))
				if (
					(sub_usage & PROPERTY_USAGE_SCRIPT_VARIABLE) == 0
					or (sub_usage & PROPERTY_USAGE_EDITOR) == 0
				):
					continue
				var sub_type := int(subentry.get("type", TYPE_NIL))
				if sub_type != TYPE_INT and sub_type != TYPE_FLOAT:
					continue
				var sub_name := String(subentry.get("name", ""))
				if sub_name.is_empty() or _is_fallback_skip_suffix(sub_name):
					continue
				if is_zero_approx(float(nested.get(sub_name))):
					continue
				var sub_label := Skill.get_resource_param_label(nested, sub_name)
				if sub_label.is_empty():
					continue
				entries.append([
					"%s.%s" % [prop_name, sub_name], sub_label,
					UNIT_SECONDS if _looks_like_seconds(sub_name) else "",
				])
	return entries


static func _fallback_label(skill: Skill, param_name: String) -> String:
	return skill.get_param_label(param_name)


static func _is_fallback_skip_suffix(prop_name: String) -> bool:
	for suffix in FALLBACK_SKIP_SUFFIXES:
		if prop_name.ends_with(suffix):
			return true
	return false


static func _looks_like_seconds(prop_name: String) -> bool:
	return prop_name.ends_with("_time") or prop_name == "duration" \
		or prop_name.ends_with("_duration") or prop_name.ends_with("_interval") \
		or prop_name == "lifetime"
