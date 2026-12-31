class_name Skill
extends Resource

## 技能定义：独立于角色的只读共享资源。
## 角色模板只保存技能 id，生成球员时按 id 从技能表解析；不同角色可以引用同一个技能。
## 具体技能继承本类并覆盖 activate()；冷却的启动时机由具体技能决定（例如加速在效果结束后才开始冷却）。

## 稳定引用标识；被角色模板引用后不要再改名。
@export var id: StringName = &""

## 技能名；赋值时同步写回 resource_name，方便在编辑器里识别。
@export var name: String = "":
	set(value):
		name = value
		resource_name = value

## 技能冷却，单位：秒；必须大于 0。
@export var cooldown: float = 0.0

## 技能图标的占位底色；没有可用贴图时，HUD 用该底色加技能名首字表示技能。
@export var icon_color: Color = Color(0.25, 0.3, 0.38, 1.0)

## 可选技能图标贴图；为空时尝试按技能 id 读取共享图标目录，仍无贴图则使用占位首字。
@export var icon_texture: Texture2D

var _fallback_icon_texture: Texture2D
var _fallback_icon_checked := false

## 技能词条（标签）：用于分类与按词条检索，可填多个；常用取值见下方 TAG_* 常量。
@export var tags: Array[StringName] = []

## 技能简介：展示给玩家的说明文本，允许为空；不参与释放、AI 或数值计算。
@export_multiline var description: String = ""

## 技能稀有度（评级）：普通、稀有、史诗三档；只用于玩家界面展示与大致强度参考，
## 不参与数值、AI、学习顺序或任何玩法计算。由技能表人工标定。
enum Rarity { COMMON, RARE, EPIC }
const RARITY_NAMES := {
	Rarity.COMMON: "普通",
	Rarity.RARE: "稀有",
	Rarity.EPIC: "史诗",
}
const RARITY_COLORS := {
	Rarity.COMMON: Color(0.62, 0.7, 0.8, 1.0),
	Rarity.RARE: Color(0.36, 0.66, 1.0, 1.0),
	Rarity.EPIC: Color(0.8, 0.52, 1.0, 1.0),
}
@export var rarity: Rarity = Rarity.COMMON

## 基类公共参数的界面显示名；技能特有参数由子类脚本用同名常量 `PARAM_LABELS` 补充，只影响作者工具显示。
const COMMON_PARAM_LABELS := {
	"cooldown": "冷却",
	"base_damage": "基础伤害",
	"damage_multiplier": "伤害倍率",
	"knockback_multiplier": "击退倍率",
	"rarity": "稀有度",
}

@export_group("伤害与击退")
## 技能基础伤害：每个技能独立配置；技能伤害 = 该基础伤害 + 施放者攻击力 × 伤害倍率。
@export var base_damage: float = 0.0
## 技能伤害倍率：每个技能独立配置；与基础伤害相加构成技能伤害，对角色、炮台与球统一使用。
@export var damage_multiplier: float = 1.0
## 击退倍率：击退初速度 = 技能伤害 × 该倍率 × 施放者基础击退参数。
@export var knockback_multiplier: float = 1.0

## 词条：向瞄准方向发射独立飞行的投射物（飞弹、爆裂飞弹、钩子、连射）。
const TAG_PROJECTILE: StringName = &"投射物"
## 词条：生成持续存在的召唤物（召唤炮台、史莱姆弹跳、史莱姆弹射）。
const TAG_SUMMON: StringName = &"召唤"
## 词条：生成或跟随自身产生屏障（屏障、盾击）。
const TAG_BARRIER: StringName = &"屏障"
## 词条：提高移动速度（加速、过载加速、蝶舞）。
const TAG_SPEED_UP: StringName = &"加速"
## 词条：施放者自身产生位移（跳跃、史莱姆弹跳、飞踢、火箭冲撞、盾击）；拉拽目标不算。
const TAG_MOVEMENT: StringName = &"位移"
## 词条：在近身范围发动的攻击（重拳、超新星、飞踢、火箭冲撞、重锤挥击、摆锤击、云手、扫堂腿、弹簧跳跃、吞噬、光之刃、滚动出击等）。
## 近战词条特点（D-258）：攻击范围随施放者体型半径缩放；光之刃长度、超新星半径与位移长度不由体型决定。
const TAG_MELEE: StringName = &"近战"
## 词条：以拳脚发动的近身攻击（重拳、飞踢、云手、扫堂腿）；可被“减免拳脚词条冷却”的角色特质识别。
const TAG_FISTS_FEET: StringName = &"拳脚"
## 词条：技能包含至少一个对角色造成伤害并击退的重攻击部分；不代表整个技能都是重攻击。
## 重攻击默认对角色与球同时生效。归属：重拳、超新星、爆裂飞弹、钩子、飞踢、重锤挥击、
## 摆锤击、扫堂腿、冰锥、治疗弹、光之刃、激光、闪电冲击、星坠、震荡附魔、棉花炸弹；飞弹、连射与云手现为轻攻击。
const TAG_HEAVY_ATTACK: StringName = &"重攻击"
## 词条：技能造成伤害时可按比例回复施放者生命（蝙蝠群）；比例由蝙蝠群自己的 lifesteal_ratio 控制。
const TAG_LIFESTEAL: StringName = &"吸血"
## 词条：回复自身或队友的生命值（治疗弹、替身术）。
const TAG_HEAL: StringName = &"治疗"
## 词条：攻击形态可穿过墙壁或屏障，不被阻挡。
const TAG_PIERCE: StringName = &"穿透"
## 词条：命中或结束时产生范围爆炸。
const TAG_EXPLOSION: StringName = &"爆炸"
## 词条：为自身或队友提供正面强化。
const TAG_BUFF: StringName = &"增益"
## 词条：生成持续存在、不自行移动的造物（炮台等）。
const TAG_CONSTRUCT: StringName = &"创造物"
## 词条：消耗热量换取更强的加速效果。
const TAG_OVERDRIVE: StringName = &"过载"
## 词条：按住期间积攒效果，松开释放，蓄力越久效果越强。
const TAG_CHARGE: StringName = &"蓄力"
## 词条：使被命中的敌人陷入减速、冰冻等负面状态。
const TAG_DEBUFF: StringName = &"减益"
## 词条：弹体会自动寻找目标。
const TAG_TRACKING: StringName = &"追踪"
## 词条：弹体速度快、落点集中，适合远距离瞄准。
const TAG_PRECISE: StringName = &"精准"
## 词条：与进球、破门直接相关的效果。
const TAG_SCORE: StringName = &"得分"
## 词条：持续改变球的运动方向，分吸引（朝来源）与排斥（背离来源），如牵引光束。
const TAG_OFFSET: StringName = &"偏移"
## 词条：把物体抛向指定落点并在落地时触发效果，可越过墙壁与屏障，如棉花炸弹。
const TAG_THROW: StringName = &"投掷"

## 可被反射力场反射的投射物分组名（D-250）；投射物运行时在 _ready 加入该组，
## 并实现 get_reflect_radius() 与 reflect_projectile(new_owner)。
const REFLECTABLE_PROJECTILE_GROUP: StringName = &"reflectable_projectiles"

## 词条释义表：玩家界面显示的一句话说明；按词条名查表，新增词条时在这里补释义。
const TAG_GLOSSARY := {
	TAG_PROJECTILE: "向瞄准方向发射独立飞行的弹体，会被屏障阻挡。",
	TAG_PIERCE: "攻击可穿过墙壁或屏障，不被阻挡。",
	TAG_MELEE: "在近身或前方范围内发动的攻击；攻击范围随施放者体型缩放（光之刃长度与超新星半径除外），位移长度不随体型变化。",
	TAG_FISTS_FEET: "以拳脚发动的近身攻击，可被“减免拳脚词条冷却”的角色特质识别。",
	TAG_HEAVY_ATTACK: "技能包含对角色造成伤害并击退的攻击部分，对角色与球同时生效。",
	TAG_LIFESTEAL: "造成伤害时按比例回复施放者生命。",
	TAG_HEAL: "回复自身或队友的生命值。",
	TAG_SUMMON: "生成可持续存在、自主行动的召唤物。",
	TAG_CONSTRUCT: "生成持续存在、不自行移动的造物（如炮台）。",
	TAG_BARRIER: "生成可阻挡球与投射物的屏障类产物。",
	TAG_MOVEMENT: "施放者自身发生位移或冲刺。",
	TAG_SPEED_UP: "提高移动速度。",
	TAG_BUFF: "为自身或队友提供正面强化效果。",
	TAG_OVERDRIVE: "消耗热量换取更强的效果，热量随时间或击球累积。",
	TAG_CHARGE: "按住期间积攒效果，松开才释放，蓄力越久效果越强。",
	TAG_DEBUFF: "命中后使敌人减速、冰冻或灼伤。",
	TAG_EXPLOSION: "命中或结束时产生范围爆炸。",
	TAG_TRACKING: "弹体会自动追踪目标。",
	TAG_PRECISE: "弹体速度快、落点集中，适合远距离瞄准。",
	TAG_SCORE: "与进球、破门直接相关的效果。",
	TAG_OFFSET: "持续改变球的运动方向：吸引把球拉向效果来源，排斥把球推离来源。",
	TAG_THROW: "抛向指定落点并在落地时触发效果，可越过墙壁与屏障。",
}

## 词条释义：优先查释义表，未登记时返回空字符串。
static func get_tag_description(tag: StringName) -> String:
	return String(TAG_GLOSSARY.get(tag, ""))


## 稀有度显示名（普通/稀有/史诗）；未知取值回退为“普通”。
func get_rarity_name() -> String:
	return String(RARITY_NAMES.get(rarity, "普通"))


## 稀有度展示色；未知取值回退为普通档颜色。
func get_rarity_color() -> Color:
	return RARITY_COLORS.get(rarity, RARITY_COLORS[Rarity.COMMON])


## 是否带有指定词条。
func has_tag(tag: StringName) -> bool:
	return tags.has(tag)


## 返回技能图标贴图：优先使用检视面板引用，其次按技能 id 读取约定目录；都没有时返回 null。
func get_icon_texture() -> Texture2D:
	if icon_texture != null:
		return icon_texture
	if not _fallback_icon_checked:
		_fallback_icon_checked = true
		var path := "res://assets/ui/skills/%s.png" % String(id)
		if ResourceLoader.exists(path, "Texture2D"):
			_fallback_icon_texture = load(path) as Texture2D
	return _fallback_icon_texture


## 开发期美术重载：按约定目录直接从磁盘源 PNG 重新生成图标贴图；检视面板引用或读取失败时保留原贴图，返回是否替换。
func reload_fallback_icon_texture() -> bool:
	if icon_texture != null:
		return false
	_fallback_icon_checked = true
	var reloaded := PitchView.load_texture_from_source_image(
		"res://assets/ui/skills/%s.png" % String(id))
	if reloaded == null:
		return false
	_fallback_icon_texture = reloaded
	return true


## 可调参数的界面显示名：优先读取当前技能脚本内的 `PARAM_LABELS` 常量，再退回基类公共参数名；未登记时返回空字符串。
func get_param_label(param_name: String) -> String:
	var label := get_resource_param_label(self, param_name)
	if not label.is_empty():
		return label
	var field_name := param_name.get_slice(".", param_name.get_slice_count(".") - 1)
	return String(COMMON_PARAM_LABELS.get(field_name, ""))


## 从技能或嵌套资源脚本的 `PARAM_LABELS` 常量读取参数显示名；没有该方法或未登记时返回空字符串。
static func get_resource_param_label(resource: Object, param_name: String) -> String:
	if resource == null:
		return ""
	var field_name := param_name.get_slice(".", param_name.get_slice_count(".") - 1)
	var script: Script = resource.get_script() as Script
	if script == null:
		return ""
	var constants: Dictionary = script.get_script_constant_map()
	var labels: Variant = constants.get("PARAM_LABELS", null)
	if labels is Dictionary:
		return String((labels as Dictionary).get(field_name, ""))
	return ""


## 本次技能的伤害：base_damage + 施放者攻击力 × damage_multiplier。
func get_damage(caster: Unit) -> float:
	if caster == null:
		return 0.0
	return caster.get_skill_damage(base_damage, damage_multiplier, caster.find_skill_slot(self))


## 本次技能对球初速：以“技能基础伤害 + 攻击力 × 技能伤害倍率”作为有效攻击力，走与普通击打相同的换算规则。
func get_ball_kick_speed(caster: Unit) -> float:
	if caster == null:
		return 0.0
	return caster.get_skill_ball_kick_speed(
		base_damage, damage_multiplier, caster.find_skill_slot(self))


## 本次技能的击退初速度：技能伤害 × knockback_multiplier × 施放者基础击退参数。
func get_knockback_speed(caster: Unit) -> float:
	if caster == null:
		return 0.0
	return caster.get_skill_knockback_speed(
		base_damage, damage_multiplier, knockback_multiplier, caster.find_skill_slot(self))


## 产物是否为屏障（供特质按产物类别识别屏障技能，不依赖具体技能名）；基类默认 false。
func produces_barrier() -> bool:
	return false


## 按住引导/蓄力期间是否可被普通攻击打断（D-252）；基类默认 false。
func can_be_interrupted_by_strike() -> bool:
	return false


## 词条拼接为显示文本（默认用顿号分隔）；没有词条时返回空字符串。
func get_tags_text(separator: String = "、") -> String:
	var parts := PackedStringArray()
	for tag in tags:
		parts.append(String(tag))
	return separator.join(parts)


## 界面用显示文本：技能名后附词条（如“飞弹（投射物）”）；没有词条时只返回技能名。
func get_display_text() -> String:
	var tag_text := get_tags_text()
	if tag_text.is_empty():
		return name
	return "%s（%s）" % [name, tag_text]


## 释放技能；由 Unit.try_use_skill() 在通过栏位、冷却与行动状态检查后调用。
## caster 是释放者，slot 是技能栏位索引；direction 是瞄准方向，或指向落点的相对向量，
## 具体由技能解释（零向量已由调用方替换为朝向）。
## 返回是否成功释放；具体技能负责调用 Unit.start_skill_cooldown() 或把冷却推迟到效果结束。
## 基类视为无法释放。
func activate(_caster: Node2D, _slot: int, _direction: Vector2) -> bool:
	return false


## 是否需要“按下开始蓄力、松开才释放”的按住语义；基类默认不需要。
func uses_hold() -> bool:
	return false


## 蓄力期间 AI 瞄准目标方向时允许的最大转向角速度（弧度/秒）；0 表示保持开始蓄力时的方向。
## 只约束 AI 的蓄力瞄准，不改变玩家用鼠标实时瞄准或松开时的方向结算。
func get_charge_aim_turn_rate() -> float:
	return 0.0


## 开始按住蓄力；由 Unit.begin_skill_hold() 在通过硬门槛后调用。
## 返回是否成功开始；开始后技能负责让单位进入行动锁并调用 Unit.start_skill_charge()。
func begin_hold(_caster: Node2D, _slot: int, _direction: Vector2) -> bool:
	return false


## 松开释放；由 Unit.release_skill_hold() 在确认仍处于蓄力状态后调用。
## elapsed 是本次蓄力已持续的时间，单位：秒。
func release_hold(_caster: Node2D, _slot: int, _direction: Vector2, _elapsed: float) -> bool:
	return false


## 取消按住蓄力（被击退、重新开球或调试替换时调用）；基类无事可做。
func cancel_hold(_caster: Node2D, _slot: int) -> void:
	pass
