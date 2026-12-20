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

## AI 性格四轴快照，拷贝自模板；仅影响 AI 的决策偏好与稳定性，不改变角色数值或玩家输入。
var ai_aggression: float = 0.5
var ai_showmanship: float = 0.5
var ai_teamwork: float = 0.5
var ai_composure: float = 0.5
## 动态球权认领的主动性倍率快照。
var ai_chase_priority: float = 1.0

## 特质冷却减免的快照：带指定词条的技能按比例缩减冷启动冷却。
var trait_cooldown_tag: StringName = &""
var trait_cooldown_reduction: float = 0.0

## 移动速度，单位：像素/秒。
var move_speed: float = 0.0

## 攻击力：决定击球初速。
var attack_power: float = 0.0

## 体型倍率：缩放角色外观与碰撞体；攻击范围由体型决定。
var body_scale: float = 1.0

## 击打冷却，单位：秒；所有角色统一为 0.7 秒（D-072）。
var strike_cooldown: float = 0.7

## 两个技能栏位引用的技能 id 快照；空字符串表示空栏位。
var skill_ids: Array[StringName] = [&"", &""]

## 是否玩家本人；玩家本人在一轮 Run 内只有一个。
var is_user: bool = false

## 初始等级；玩家与队友从 1 级开始。
const INITIAL_LEVEL: int = 1

## 1 级升到 2 级所需经验（D-070）。
const BASE_EXPERIENCE_TO_LEVEL: int = 100

## 从 2 级开始，每升一级所需经验比上一级额外增加的量（D-070）。
const EXPERIENCE_STEP_PER_LEVEL: int = 50

## 当前等级；升级后保留多余经验，等级只增不减。
var level: int = INITIAL_LEVEL

## 当前等级内已累积的经验；达到升级所需经验后扣除并提升等级。
var experience: int = 0


## 从角色模板生成一个个体快照；模板为空时返回空个体。
static func from_template(template: CharacterTemplate, user_owned: bool) -> UnitProfile:
	var profile := UnitProfile.new()
	if template == null:
		return profile

	profile.preset_id = template.id
	profile.display_name = template.name
	profile.tag = template.tag
	profile.ai_aggression = template.ai_aggression
	profile.ai_showmanship = template.ai_showmanship
	profile.ai_teamwork = template.ai_teamwork
	profile.ai_composure = template.ai_composure
	profile.ai_chase_priority = template.ai_chase_priority
	profile.trait_cooldown_tag = template.trait_cooldown_tag
	profile.trait_cooldown_reduction = template.trait_cooldown_reduction
	profile.move_speed = template.move_speed
	profile.attack_power = template.attack_power
	profile.body_scale = template.body_scale
	profile.strike_cooldown = template.strike_cooldown
	profile.skill_ids = template.skill_ids.duplicate()
	profile.is_user = user_owned
	return profile


## 当前等级升级到下一级所需经验：1 级为 100，从 2 级开始每级比上一级多 50（D-070）。
func get_experience_to_next_level() -> int:
	return BASE_EXPERIENCE_TO_LEVEL + EXPERIENCE_STEP_PER_LEVEL * maxi(level - 1, 0)


## 增加经验并处理连续升级；返回本次提升的等级数。
## 负数或零不生效；升级后保留超过阈值的经验，不修改球员数值。
func gain_experience(amount: int) -> int:
	if amount <= 0:
		return 0

	experience += amount
	var levels_gained := 0
	while experience >= get_experience_to_next_level():
		experience -= get_experience_to_next_level()
		level += 1
		levels_gained += 1
	return levels_gained
