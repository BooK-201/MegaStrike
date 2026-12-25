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

## 技能图标的占位底色；当前没有图标素材，HUD 用该底色加技能名首字表示技能。
@export var icon_color: Color = Color(0.25, 0.3, 0.38, 1.0)

## 技能词条（标签）：用于分类与按词条检索，可填多个；常用取值见下方 TAG_* 常量。
@export var tags: Array[StringName] = []

## 技能简介：展示给玩家的说明文本，允许为空；不参与释放、AI 或数值计算。
@export_multiline var description: String = ""

@export_group("伤害与击退")
## 技能伤害倍率：技能伤害 = 施放者攻击力 × 该倍率；对角色、炮台与球统一使用。
@export var damage_multiplier: float = 1.0
## 击退倍率：击退初速度 = 技能伤害 × 该倍率。
@export var knockback_multiplier: float = 1.0
## 吸血比例：技能对敌方实际造成伤害后按该比例回复施放者生命；0 表示不吸血。
@export_range(0.0, 1.0, 0.01) var lifesteal_ratio: float = 0.0

## 词条：向瞄准方向发射独立飞行的投射物（飞弹、爆裂飞弹、钩子、连射、蝙蝠群、风弹、闪电冲击）。
const TAG_PROJECTILE: StringName = &"投射物"
## 词条：生成持续存在的召唤物（召唤炮台、史莱姆弹跳、史莱姆弹射）。
const TAG_SUMMON: StringName = &"召唤"
## 词条：生成或跟随自身产生屏障（屏障、盾击）。
const TAG_BARRIER: StringName = &"屏障"
## 词条：提高移动速度（加速、过载加速、蝶舞）。
const TAG_SPEED_UP: StringName = &"加速"
## 词条：施放者自身产生位移（跳跃、史莱姆弹跳、飞踢、火箭冲撞、盾击）；拉拽目标不算。
const TAG_MOVEMENT: StringName = &"位移"
## 词条：在近身范围发动的攻击（重拳、超新星、飞踢、火箭冲撞、重锤挥击、摆锤击、云手、扫堂腿）。
const TAG_MELEE: StringName = &"近战"
## 词条：以拳脚发动的近身攻击（重拳、飞踢、云手、扫堂腿）；可被“减免拳脚词条冷却”的角色特质识别。
const TAG_FISTS_FEET: StringName = &"拳脚"
## 词条：技能包含至少一个对角色造成伤害并击退的重攻击部分；不代表整个技能都是重攻击。
## 重攻击默认对角色与球同时生效。归属：重拳、超新星、爆裂飞弹、钩子、飞踢、重锤挥击、
## 摆锤击、扫堂腿、冰锥、治疗弹、光之刃、激光、闪电冲击；飞弹、连射与云手现为轻攻击。
const TAG_HEAVY_ATTACK: StringName = &"重攻击"
## 词条：技能造成伤害时可按比例回复施放者生命（蝙蝠群）；比例由 Skill.lifesteal_ratio 控制。
const TAG_LIFESTEAL: StringName = &"吸血"


## 是否带有指定词条。
func has_tag(tag: StringName) -> bool:
	return tags.has(tag)


## 本次技能的伤害：施放者攻击力 × damage_multiplier。
func get_damage(caster: Unit) -> float:
	if caster == null:
		return 0.0
	return maxf(caster.attack_power, 0.0) * maxf(damage_multiplier, 0.0)


## 本次技能对球初速：按普通击打规则用施放者攻击力换算。
func get_ball_kick_speed(caster: Unit) -> float:
	if caster == null:
		return 0.0
	return maxf(caster.get_kick_speed(damage_multiplier), 0.0)


## 本次技能的击退初速度：技能伤害 × knockback_multiplier。
func get_knockback_speed(caster: Unit) -> float:
	if caster == null:
		return 0.0
	return maxf(caster.attack_power, 0.0) * maxf(damage_multiplier, 0.0) \
		* maxf(knockback_multiplier, 0.0)


## 产物是否为屏障（供特质按产物类别识别屏障技能，不依赖具体技能名）；基类默认 false。
func produces_barrier() -> bool:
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
