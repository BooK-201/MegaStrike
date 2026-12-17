class_name UnitProfile
extends RefCounted

## Run 内的单个球员个体。
## 英文名沿用 `UnitProfile`（球员 = unit），避免与比赛里的 Player 节点混淆。
## 数值在生成时从角色模板拷贝一份快照；之后调整模板不会回写已有个体。

## Run 内唯一标识；生成时由 RunState 分配。
var id: StringName = &""

## 显示名；来自角色模板的 name。
var display_name: String = ""

## 来源角色模板的 id。
var preset_id: StringName = &""

## 角色特质分类，拷贝自模板。
var tag: StringName = &""

## 移动速度，单位：像素/秒。
var move_speed: float = 0.0

## 攻击力：决定击球初速。
var attack_power: float = 0.0

## 体型倍率：缩放角色外观与碰撞体；攻击范围由体型决定。
var body_scale: float = 1.0

## 击打冷却，单位：秒。
var strike_cooldown: float = 0.0

## 两个技能栏位引用的技能 id 快照；空字符串表示空栏位。
var skill_ids: Array[StringName] = [&"", &""]

## 是否玩家本人；玩家本人在一轮 Run 内只有一个。
var is_user: bool = false


## 从角色模板生成一个个体快照；模板为空时返回空个体。
static func from_template(template: CharacterTemplate, user_owned: bool) -> UnitProfile:
	var profile := UnitProfile.new()
	if template == null:
		return profile

	profile.preset_id = template.id
	profile.display_name = template.name
	profile.tag = template.tag
	profile.move_speed = template.move_speed
	profile.attack_power = template.attack_power
	profile.body_scale = template.body_scale
	profile.strike_cooldown = template.strike_cooldown
	profile.skill_ids = template.skill_ids.duplicate()
	profile.is_user = user_owned
	return profile
