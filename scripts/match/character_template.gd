class_name CharacterTemplate
extends Resource

## 角色模板：一个具体角色的只读定义。
## 所有角色模板集中在一份角色模板表里；比赛生成球员时把数值拷贝到 Unit，
## 运行时不再回写模板，因此调整模板不会影响本轮已经生成的角色。

## 每个角色的技能栏位数：第一、第二技能。
const SKILL_SLOT_COUNT: int = 2

## 稳定引用标识；被重生点或角色池引用后不要再改名。
@export var id: StringName = &""

## 角色名；这是角色身份的一部分，不是球员人名。
## 赋值时同步写回 resource_name，编辑器里的资源槽与数组行会直接显示这个名字。
@export var name: String = "":
	set(value):
		name = value
		resource_name = value

## 角色特质分类，用于角色池筛选与分组。
@export var tag: StringName = &""

## 角色描述：展示给玩家的角色说明文本；允许为空，空字符串表示暂无描述。
@export_multiline var description: String = ""

@export_group("特质效果")
## 特质减免冷却所针对的技能词条；与 tag 一起描述“某特质对某词条生效”，不绑定具体技能或角色 id。
@export var trait_cooldown_tag: StringName = &""
## 对带有 trait_cooldown_tag 词条的已装备技能，冷却缩减的比例（0..0.95）；0 表示没有此效果。
@export_range(0.0, 0.95, 0.01) var trait_cooldown_reduction: float = 0.0

## AI 性格：四轴取值 0..1，仅影响 AI 决策偏好与稳定性，不改变角色数值、判定或玩家操作。
## 好斗：越倾向打伤害、打失衡、争抢与压制；表现欲：越倾向射门、范围爆发与使用技能；
## 团队意识：越倾向保护球门、解围、接应与让队友击球；冷静：数值越高决策温度越低、越稳定。
@export_group("AI 性格")
@export_range(0.0, 1.0, 0.01) var ai_aggression: float = 0.5
@export_range(0.0, 1.0, 0.01) var ai_showmanship: float = 0.5
@export_range(0.0, 1.0, 0.01) var ai_teamwork: float = 0.5
@export_range(0.0, 1.0, 0.01) var ai_composure: float = 0.5
## 动态球权认领的主动性倍率；越低越不愿追球，默认 1 保持原有认领比较。
@export_range(0.05, 1.0, 0.01) var ai_chase_priority: float = 1.0

@export_group("基础属性")
## 移动速度，单位：像素/秒。
@export var move_speed: float = 90.0

## 攻击力：决定击球初速，数值越大球速越快。
@export var attack_power: float = 50.0

## 体型倍率：缩放角色外观与碰撞体；攻击范围由体型决定，随体型同步。
@export var body_scale: float = 1.0

## 击打冷却，单位：秒。
@export var strike_cooldown: float = 0.7

## 两个技能栏位引用的技能 id；空字符串表示该栏位为空。
## 技能定义在独立的技能表中，不同角色可以填同一个 id。
@export var skill_ids: Array[StringName] = [&"", &""]
