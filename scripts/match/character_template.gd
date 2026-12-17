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
