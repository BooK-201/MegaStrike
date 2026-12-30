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

## 角色职业（原界面称“特质”）；不等同于角色池成员关系或 trait_config 特质效果。
@export var tag: StringName = &""

## 稀有度 id；默认抽取权重在角色池表中配置，空字符串表示尚未设置。
@export var rarity: StringName = &""

## 角色描述：展示给玩家的角色说明文本；允许为空，空字符串表示暂无描述。
@export_multiline var description: String = ""

## 可选角色头像；为空时尝试按角色 id 读取共享头像目录，仍无贴图则使用首字占位。
@export var portrait_texture: Texture2D

var _fallback_portrait_texture: Texture2D
var _fallback_portrait_checked := false

@export_group("特质配置")
## 角色特质配置：效果类型枚举 + 该效果所需参数；留空或类型为“无”表示没有特质效果。
## 生成 UnitProfile 时复制为独立快照，运行时不会回写本资源。
@export var trait_config: TraitConfig = null

@export_group("特质效果（旧版迁移入口）")
## 旧版冷却减免所针对的技能词条；仅在未配置 trait_config 时作为迁移入口转为格斗家配置。
@export var trait_cooldown_tag: StringName = &""
## 旧版冷却缩减比例（0..0.95）；仅在未配置 trait_config 时作为迁移入口生效。
@export_range(0.0, 0.95, 0.01) var trait_cooldown_reduction: float = 0.0

## 返回当前生效的特质配置副本：优先 trait_config，未配置时把旧版冷却字段迁移为格斗家配置。
func get_resolved_trait_config() -> TraitConfig:
	if trait_config != null and trait_config.effect_type != TraitConfig.EffectType.NONE:
		return trait_config.copy()
	if trait_cooldown_tag != &"" and trait_cooldown_reduction > 0.0:
		return TraitConfig.from_legacy_cooldown(trait_cooldown_tag, trait_cooldown_reduction)
	return null

## AI 性格：五轴双极刻度 -5..+5、0 中性，仅影响 AI 决策偏好与稳定性，不改变角色数值、判定或玩家操作。
## 好斗：正为打伤害、打失衡、争抢与压制，负为避战让位；表现欲：正为射门、范围爆发与使用技能，负为务实；
## 团队意识：正为保护球门、解围、接应与让队友击球，负为独狼；冷静：正为稳定，负为上头；
## 主动性：正为主动认领球权、前压与抢二点，负为守位等待、让队友处理。
@export_group("AI 性格")
@export_range(-5.0, 5.0, 0.1) var ai_aggression: float = 0.0
@export_range(-5.0, 5.0, 0.1) var ai_showmanship: float = 0.0
@export_range(-5.0, 5.0, 0.1) var ai_teamwork: float = 0.0
@export_range(-5.0, 5.0, 0.1) var ai_composure: float = 0.0
## 主动性双极轴：并入原追球主动性，影响认领球权、前插/抢二点/回收倾向与路线偏好。
@export_range(-5.0, 5.0, 0.1) var ai_initiative: float = 0.0

@export_group("基础属性")
## 移动速度，单位：像素/秒。
@export var move_speed: float = 90.0

## 攻击力：决定击球初速，数值越大球速越快。
@export var attack_power: float = 50.0

## 血量（最大生命值）：角色初始与上限生命值；锻炼升级可在个体快照上继续提升。
@export var max_health: float = 250.0

## 体型倍率：缩放角色外观与碰撞体；攻击范围由体型决定，随体型同步。
@export var body_scale: float = 1.0

## 击打冷却，单位：秒。
@export var strike_cooldown: float = 0.7

## 两个技能栏位引用的技能 id；空字符串表示该栏位为空。
## 技能定义在独立的技能表中，不同角色可以填同一个 id。
@export var skill_ids: Array[StringName] = [&"", &""]


## 返回角色头像：优先使用检视面板引用，其次按角色 id 读取约定目录；都没有时返回 null。
func get_portrait_texture() -> Texture2D:
	if portrait_texture != null:
		return portrait_texture
	if not _fallback_portrait_checked:
		_fallback_portrait_checked = true
		var path := "res://assets/ui/portraits/%s.png" % String(id)
		if ResourceLoader.exists(path, "Texture2D"):
			_fallback_portrait_texture = load(path) as Texture2D
	return _fallback_portrait_texture


## 开发期美术重载：按约定目录直接从磁盘源 PNG 重新生成头像贴图；检视面板引用或读取失败时保留原贴图，返回是否替换。
func reload_fallback_portrait_texture() -> bool:
	if portrait_texture != null:
		return false
	_fallback_portrait_checked = true
	var reloaded := PitchView.load_texture_from_source_image(
		"res://assets/ui/portraits/%s.png" % String(id))
	if reloaded == null:
		return false
	_fallback_portrait_texture = reloaded
	return true
