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

## 角色职业分类（原界面称“特质”），拷贝自模板。
var tag: StringName = &""

## AI 性格五轴双极快照（-5..+5，0 中性），拷贝自模板；仅影响 AI 的决策偏好与稳定性，不改变角色数值或玩家输入。
var ai_aggression: float = 0.0
var ai_showmanship: float = 0.0
var ai_teamwork: float = 0.0
var ai_composure: float = 0.0
## 主动性快照：正为主动认领球权/前压/抢二点，负为守位等待、让队友处理。
var ai_initiative: float = 0.0

## 特质配置的独立值快照副本；null 表示没有特质效果。
var trait_config: TraitConfig = null

## 移动速度，单位：像素/秒。
var move_speed: float = 0.0

## 攻击力：决定击球初速。
var attack_power: float = 0.0

## 稳定：即最大生命值，决定单位血量上限；由角色模板 `max_health` 拷贝，锻炼升级可提升。
var max_health: float = Unit.BASE_MAX_HEALTH

## 1 级基础数值：升级成长一律以这三项为基准，不随当前属性变化（D-211）。
var base_move_speed: float = 0.0
var base_attack_power: float = 0.0
var base_max_health: float = Unit.BASE_MAX_HEALTH

## 体型倍率：缩放角色外观与碰撞体；攻击范围由体型决定。
var body_scale: float = 1.0

## 击打冷却，单位：秒；所有角色统一为 0.7 秒（D-072）。
var strike_cooldown: float = 0.7

## 已学会的技能 id 技能库；初始包含模板技能，可拖拽装备到两个技能栏位。
var learned_skill_ids: Array[StringName] = []

## 两个技能栏位引用的技能 id 快照；空字符串表示空栏位。
var skill_ids: Array[StringName] = [&"", &""]

## 每个技能栏位的内部强化等级；0 对应技能 1 级，与 skill_ids 一一对应（D-212）。
var skill_enhancement_levels: Array[int] = [0, 0]

## 技能实际显示等级上限；1 级为未强化，2～5 级各有一次指定强化效果（D-212）。
const SKILL_MAX_LEVEL: int = 5
const SKILL_LEVEL_2_BASE_DAMAGE_BONUS: float = 0.20
const SKILL_LEVEL_3_COOLDOWN_MULTIPLIER: float = 0.70
const SKILL_LEVEL_4_ATTACK_MULTIPLIER: float = 1.25
const SKILL_LEVEL_5_BASE_DAMAGE_BONUS: float = 0.20


## 内部强化等级转界面技能等级：0 → 1，4 → 5。
static func get_skill_display_level(enhancement_level: int) -> int:
	return clampi(enhancement_level, 0, SKILL_MAX_LEVEL - 1) + 1


## 2 级与 5 级分别提高基础伤害，两项加法累计；4 级提高攻击倍率。
static func get_skill_base_damage_multiplier(enhancement_level: int) -> float:
	var level := get_skill_display_level(enhancement_level)
	var multiplier := 1.0
	if level >= 2:
		multiplier += SKILL_LEVEL_2_BASE_DAMAGE_BONUS
	if level >= 5:
		multiplier += SKILL_LEVEL_5_BASE_DAMAGE_BONUS
	return multiplier


static func get_skill_attack_multiplier(enhancement_level: int) -> float:
	return SKILL_LEVEL_4_ATTACK_MULTIPLIER if get_skill_display_level(enhancement_level) >= 4 else 1.0


## 3 级起冷却时间乘以指定比例；不是每级继续递减。
static func get_skill_cooldown_multiplier(enhancement_level: int) -> float:
	return SKILL_LEVEL_3_COOLDOWN_MULTIPLIER if get_skill_display_level(enhancement_level) >= 3 else 1.0


## 敌方技能内部强化等级（0 对应技能 1 级）：以当前轮敌方等级为基准，
## 按 Run 种子、对手种子、等级、单位槽位与技能槽位确定性波动一级并钳制在技能等级范围内（D-212）。
## 只使用字符串散列，不消耗随机流；准备预览与球场生成共用同一结果。
static func get_enemy_skill_enhancement_level(
	run_seed: int, opponent_seed: int, base_level: int, unit_slot: int, skill_slot: int
) -> int:
	var salt := "megastrike_enemy_skill|%d|%d|%d|%d|%d" % [
		run_seed, opponent_seed, base_level, unit_slot, skill_slot
	]
	var jitter := (hash(salt) & 0x7fffffff) % 3 - 1
	var skill_level := clampi(base_level + jitter, 1, SKILL_MAX_LEVEL)
	return skill_level - 1

## 是否玩家本人；玩家本人在一轮 Run 内只有一个。
var is_user: bool = false

## 初始等级；玩家与队友从 1 级开始。
const INITIAL_LEVEL: int = 1

## 每升一级，移动速度、攻击力与最大生命值按 1 级基础数值增加的比例（D-211）。
const LEVEL_STAT_GROWTH_PER_LEVEL: float = 0.1

## 1 级升到 2 级所需经验（D-070；曲线改为指数增长，D-221）。
const BASE_EXPERIENCE_TO_LEVEL: int = 50

## 每升一级所需经验相对上一级的倍率；阈值按 BASE_EXPERIENCE_TO_LEVEL * 该值^(等级-1) 取整（D-221）。
const EXPERIENCE_GROWTH_RATE: float = 1.5

## 当前等级；升级后保留多余经验，等级只增不减。
var level: int = INITIAL_LEVEL

## 当前累计经验；达到升级阈值后保留溢出、不自动升级，升级时手动扣除阈值。
var experience: int = 0

## 本 Run 内为这名队员累计花费的奖金（升级、学习技能与强化技能）；冠军页按它排名（D-222）。
var spent_coins: int = 0

## 跨比赛累计的全局统计，供冠军页展示（D-222）。
var matches_played: int = 0
var match_wins: int = 0
var mvp_count: int = 0
var total_goal_damage: int = 0
var total_ball_hits: int = 0
var total_damage_to_players: float = 0.0
var total_experience_gained: int = 0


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
	profile.ai_initiative = template.ai_initiative
	profile.trait_config = template.get_resolved_trait_config()
	profile.base_move_speed = template.move_speed
	profile.base_attack_power = template.attack_power
	profile.base_max_health = template.max_health
	profile.move_speed = template.move_speed
	profile.attack_power = template.attack_power
	profile.max_health = template.max_health
	profile.body_scale = template.body_scale
	profile.strike_cooldown = template.strike_cooldown
	profile.skill_ids = template.skill_ids.duplicate()
	profile.learned_skill_ids.clear()
	for skill_id in template.skill_ids:
		if skill_id != &"" and not profile.learned_skill_ids.has(skill_id):
			profile.learned_skill_ids.append(skill_id)
	profile.skill_enhancement_levels.clear()
	for _slot in range(profile.skill_ids.size()):
		profile.skill_enhancement_levels.append(0)
	profile.is_user = user_owned
	return profile


## 当前等级升级到下一级所需经验：按 1 级基础值与倍率指数增长（D-221）。
func get_experience_to_next_level() -> int:
	return roundi(float(BASE_EXPERIENCE_TO_LEVEL) * pow(EXPERIENCE_GROWTH_RATE, float(maxi(level - 1, 0))))


## 增加经验；只累加、不自动升级，超过当前等级阈值的溢出经验全部保留。
## 负数或零不生效；同时累计该队员的全局经验统计。
func gain_experience(amount: int) -> void:
	if amount <= 0:
		return
	experience += amount
	total_experience_gained += amount


## 记入一场上场比赛的个人统计；胜负按本场我方结果累计。
func add_match_statistics(
	goal_damage: int,
	ball_hits: int,
	damage_to_players: float,
	is_mvp: bool,
	won: bool
) -> void:
	matches_played += 1
	if won:
		match_wins += 1
	if is_mvp:
		mvp_count += 1
	total_goal_damage += maxi(goal_damage, 0)
	total_ball_hits += maxi(ball_hits, 0)
	total_damage_to_players += maxf(damage_to_players, 0.0)


## 当前等级相对 1 级基础数值的属性倍率：每升一级线性增加，不按当前属性复利（D-211）。
func get_level_stat_multiplier() -> float:
	return 1.0 + LEVEL_STAT_GROWTH_PER_LEVEL * float(maxi(level - INITIAL_LEVEL, 0))


## 按当前等级与 1 级基础数值重算移动速度、攻击力与最大生命值。
func apply_level_stats() -> void:
	var multiplier := get_level_stat_multiplier()
	move_speed = base_move_speed * multiplier
	attack_power = base_attack_power * multiplier
	max_health = base_max_health * multiplier


## 设置等级并按 1 级基础数值重算属性；敌方按赛事轮次等级使用，玩家升级走 RunState.train_level_up()。
func set_level(new_level: int) -> void:
	level = maxi(new_level, INITIAL_LEVEL)
	apply_level_stats()
