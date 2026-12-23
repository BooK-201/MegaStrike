class_name RunState
extends RefCounted

## 一次 Run 的数据：随机种子、队伍与赛事。
##
## 随机约定：只有“明确由随机种子决定”的生成（当前是队友与每场地图）才使用种子随机流；
## 其他随机（例如界面上留空时自动生成种子）走全局随机，不消耗种子流，
## 这样同一个种子在同一操作顺序下总能得到同一支队伍与同一地图序列。

## 默认开局随机队友数量；玩家本人固定占用门将位，四名队友竞争两个前锋位。
const TEAMMATE_COUNT: int = 4

## 上场位置数量：与球场我方 3 个角色重生点槽位一一对应。
const POSITION_COUNT: int = 3

## 上场位置名称；顺序与球场我方重生点槽位（门将、前锋上、前锋下）一致。
const POSITION_NAMES: Array[String] = ["门将", "前锋（上）", "前锋（下）"]

## 开局奖金（D-173）。
const STARTING_COINS: int = 0

## 每场结算的基础奖金：胜利、失败；以及我方每个进球追加的奖金（D-173）。
const MATCH_WIN_PRIZE: int = 1200
const MATCH_LOSS_PRIZE: int = 500
const MATCH_GOAL_PRIZE_BONUS: int = 120

## 每场结算时发给全体队员的比赛结束经验：胜利、失败（D-179）。
const MATCH_WIN_EXPERIENCE: int = 500
const MATCH_LOSS_EXPERIENCE: int = 250

## 训练升级花费：基础值与随当前等级递增的步长（D-174）。
const LEVEL_UP_BASE_COST: int = 120
const LEVEL_UP_COST_STEP: int = 60

## 训练升级带来的永久数值成长：移动速度、攻击力与稳定即最大生命值（D-174、D-179）。
const LEVEL_UP_MOVE_SPEED_GAIN: float = 4.0
const LEVEL_UP_ATTACK_POWER_GAIN: float = 3.0
const LEVEL_UP_MAX_HEALTH_GAIN: float = 10.0

## 学习新技能（加入技能库）的固定花费（D-174）。
const LEARN_SKILL_COST: int = 200

## 强化技能花费：基础值与随当前强化等级递增的步长；强化等级上限（D-175）。
const SKILL_UPGRADE_BASE_COST: int = 100
const SKILL_UPGRADE_COST_STEP: int = 80
const MAX_SKILL_ENHANCEMENT_LEVEL: int = 5

## 本轮随机种子。
var run_seed: int = 0

## 本局使用的地图池标签；为空时地图抽取退回全部地图。
var map_pool_tag: StringName = &""

## 队伍：玩家本人 + 队友，顺序即生成顺序。
var roster: Array[UnitProfile] = []

## 各上场位置的队员 profile id；空字符串表示该位置无人。
## 顺序与 POSITION_NAMES 一致；玩家固定占用门将位，队友只能占用前锋位。
## 同一 profile 最多占用一个位置。
## 比赛结束后不重置，因此下一次准备阶段自动沿用上一场的选择。
var lineup: Array[StringName] = [&"", &"", &""]

## 当前可用奖金；只由比赛结算与锻炼接口改变，不允许为负。
var coins: int = STARTING_COINS

## 最近一次比赛结算发放的奖金；仅供结算界面展示，不参与计算。
var last_prize_awarded: int = 0

## 最近一次比赛结算发给每名队员的结束经验；仅供结算界面展示，不参与计算（D-179）。
var last_experience_awarded: int = 0

## 种子随机流；只允许种子驱动的队友生成使用。
var _seed_rng := RandomNumberGenerator.new()

## 独立地图随机流；每场进入准备阶段时推进一次，不消耗队伍生成流。
var _map_rng := RandomNumberGenerator.new()

## 当前届赛事；由 start_tournament() 创建，新 Run 开始时清空。
var tournament: TournamentState


## 开始新 Run：先按所选角色生成玩家本人，再按随机种子抽取队友。
## 返回是否成功；失败时不改变现有队伍、种子与种子随机流。
func start_new_run(
	seed_value: int,
	player_character_id: StringName,
	table: CharacterTable,
	teammate_count: int = TEAMMATE_COUNT
) -> bool:
	if table == null:
		push_error("RunState：缺少角色模板表。")
		return false

	var player_template := table.get_by_id(player_character_id)
	if player_template == null:
		push_error("RunState：角色模板表中找不到 %s。" % String(player_character_id))
		return false

	# 队友池排除玩家所选角色；抽取后从池中移除，保证所有队友与玩家角色都不同。
	var pool: Array[CharacterTemplate] = []
	for character in table.characters:
		if character != null and character.id != player_character_id:
			pool.append(character)

	if teammate_count < 0 or pool.size() < teammate_count:
		push_error("RunState：角色模板不足，无法生成 %d 名队友。" % teammate_count)
		return false

	# 先在局部变量里生成完整队伍，成功后再整体提交，避免失败留下半成品。
	var new_roster: Array[UnitProfile] = []

	var player_profile := UnitProfile.from_template(player_template, true)
	player_profile.id = _make_profile_id(player_template.id, 1)
	new_roster.append(player_profile)

	var seeded_rng := RandomNumberGenerator.new()
	seeded_rng.seed = seed_value

	for _index in range(teammate_count):
		var pick := seeded_rng.randi_range(0, pool.size() - 1)
		var teammate_template: CharacterTemplate = pool[pick]
		pool.remove_at(pick)

		var teammate := UnitProfile.from_template(teammate_template, false)
		teammate.id = _make_profile_id(teammate_template.id, new_roster.size() + 1)
		new_roster.append(teammate)

	roster = new_roster
	lineup = [player_profile.id, &"", &""]
	coins = STARTING_COINS
	last_prize_awarded = 0
	last_experience_awarded = 0
	run_seed = seed_value
	_seed_rng.seed = run_seed
	_map_rng.seed = hash("%d:map" % seed_value)
	tournament = null
	return true


## 创建并启动本届 16 队淘汰赛；失败时不改变已有赛事与 Run 状态。
func start_tournament(team_table: TeamTable, player_label: String = "你") -> bool:
	if roster.is_empty():
		push_error("RunState：队伍尚未创建，无法创建赛事。")
		return false
	var new_tournament := TournamentState.new()
	if not new_tournament.start(team_table, player_label):
		return false
	tournament = new_tournament
	last_prize_awarded = 0
	last_experience_awarded = 0
	return true


## 记录玩家在 round_index 轮的赛事结果：x 为我方得分，y 为对手得分；先校验再交给赛事推进。
## 返回结算文案；比分非法、轮次不匹配或本场已经结算时不改状态、不发奖励并返回空字符串。
## 结算成功时按胜负与我方进球数一次性发放奖金（D-173），并给全体队员发放结束经验（D-179）；同一场不会重复发放。
func record_tournament_result(own_score: int, enemy_score: int, round_index: int) -> String:
	if tournament == null or tournament.is_finished:
		return ""
	if own_score < 0 or enemy_score < 0 or own_score == enemy_score:
		push_error("RunState：赛事比分为平局或负数，无法用于淘汰赛结算。")
		return ""
	var player_won := own_score > enemy_score
	var result_text := tournament.record_player_result(player_won, round_index)
	if result_text.is_empty():
		return ""
	last_prize_awarded = (
		(MATCH_WIN_PRIZE if player_won else MATCH_LOSS_PRIZE) + own_score * MATCH_GOAL_PRIZE_BONUS
	)
	coins += last_prize_awarded
	last_experience_awarded = MATCH_WIN_EXPERIENCE if player_won else MATCH_LOSS_EXPERIENCE
	for profile in roster:
		if profile != null:
			profile.gain_experience(last_experience_awarded)
	return result_text


## 抽取下一场地图索引；每次调用推进独立地图随机流。
## map_count <= 0 时返回 -1。
func roll_next_map_index(map_count: int) -> int:
	if map_count <= 0:
		return -1
	return _map_rng.randi_range(0, map_count - 1)


## 按 id 查找队伍里的队员；找不到或 id 为空时返回 null。
func get_profile_by_id(profile_id: StringName) -> UnitProfile:
	if profile_id == &"":
		return null
	for profile in roster:
		if profile != null and profile.id == profile_id:
			return profile
	return null


## 某位置上场的队员；空位或越界返回 null。
func get_lineup_profile(position: int) -> UnitProfile:
	if position < 0 or position >= POSITION_COUNT:
		return null
	return get_profile_by_id(lineup[position])


## 设置某位置的上场队员；门将位只能且必须由玩家占用，前锋位可传空字符串清空。
## 玩家不能移到前锋位，队友不能占用门将位。
## 同一名队员已占用的其他位置会被清空，保证一人只上一个位置；失败时不改状态。
func set_lineup_slot(position: int, profile_id: StringName) -> bool:
	if position < 0 or position >= POSITION_COUNT:
		return false
	var profile := get_profile_by_id(profile_id)
	if position == 0:
		if profile == null or not profile.is_user:
			return false
		lineup[0] = profile_id
		return true
	if profile_id != &"":
		if profile == null or profile.is_user:
			return false
		for index in range(1, POSITION_COUNT):
			if index != position and lineup[index] == profile_id:
				lineup[index] = &""
	lineup[position] = profile_id
	return true


## 交换两个前锋位置的队员；前锋位可为空，门将位不参与交换，失败时不改状态。
func swap_lineup_slots(slot_a: int, slot_b: int) -> bool:
	if slot_a <= 0 or slot_a >= POSITION_COUNT or slot_b <= 0 or slot_b >= POSITION_COUNT:
		return false
	if slot_a == slot_b:
		return true
	for slot in [slot_a, slot_b]:
		if lineup[slot] == &"":
			continue
		var profile := get_profile_by_id(lineup[slot])
		if profile == null or profile.is_user:
			return false
	var swapped := lineup[slot_a]
	lineup[slot_a] = lineup[slot_b]
	lineup[slot_b] = swapped
	return true


## 训练升级的当前花费；找不到队员时返回 -1。
func get_level_up_cost(profile_id: StringName) -> int:
	var profile := get_profile_by_id(profile_id)
	if profile == null:
		return -1
	return LEVEL_UP_BASE_COST + LEVEL_UP_COST_STEP * maxi(profile.level - UnitProfile.INITIAL_LEVEL, 0)


## 强化某栏位技能的当前花费；队员、栏位、技能无效或已达上限时返回 -1。
func get_skill_upgrade_cost(profile_id: StringName, slot: int) -> int:
	var profile := get_profile_by_id(profile_id)
	if profile == null or slot < 0 or slot >= profile.skill_ids.size():
		return -1
	if slot >= profile.skill_enhancement_levels.size():
		return -1
	if profile.skill_ids[slot] == &"" or profile.skill_enhancement_levels[slot] >= MAX_SKILL_ENHANCEMENT_LEVEL:
		return -1
	return SKILL_UPGRADE_BASE_COST + SKILL_UPGRADE_COST_STEP * profile.skill_enhancement_levels[slot]


## 训练升级校验：需要经验达到当前升级阈值且奖金足够（D-179）；可执行时返回空字符串。
func get_level_up_block_reason(profile_id: StringName) -> String:
	var profile := get_profile_by_id(profile_id)
	if profile == null:
		return "找不到该队员。"
	var needed := profile.get_experience_to_next_level()
	if profile.experience < needed:
		return "经验不足：需要 %d，当前 %d。" % [needed, profile.experience]
	var cost := get_level_up_cost(profile_id)
	if coins < cost:
		return "奖金不足：需要 %d，当前 %d。" % [cost, coins]
	return ""


## 学习新技能校验：把技能加入技能库（D-179）；可执行时返回空字符串。
func get_learn_skill_block_reason(
	profile_id: StringName, skill_id: StringName, skill_table: SkillTable
) -> String:
	var profile := get_profile_by_id(profile_id)
	if profile == null:
		return "找不到该队员。"
	if skill_table == null or skill_id == &"" or skill_table.get_by_id(skill_id) == null:
		return "技能不存在。"
	if profile.learned_skill_ids.has(skill_id):
		return "已经学会该技能。"
	if coins < LEARN_SKILL_COST:
		return "奖金不足：需要 %d，当前 %d。" % [LEARN_SKILL_COST, coins]
	return ""


## 装备技能校验：技能必须已学会，目标栏位必须存在；可执行时返回空字符串（D-179）。
func get_equip_skill_block_reason(profile_id: StringName, skill_id: StringName, slot: int) -> String:
	var profile := get_profile_by_id(profile_id)
	if profile == null:
		return "找不到该队员。"
	if slot < 0 or slot >= profile.skill_ids.size():
		return "技能栏位不存在。"
	if skill_id == &"" or not profile.learned_skill_ids.has(skill_id):
		return "尚未学会该技能。"
	if profile.skill_ids[slot] == skill_id:
		return "该技能已装备在此栏位。"
	return ""


## 卸下技能校验：栏位必须存在且已装备技能；可执行时返回空字符串（D-179）。
func get_unequip_skill_block_reason(profile_id: StringName, slot: int) -> String:
	var profile := get_profile_by_id(profile_id)
	if profile == null:
		return "找不到该队员。"
	if slot < 0 or slot >= profile.skill_ids.size():
		return "技能栏位不存在。"
	if profile.skill_ids[slot] == &"":
		return "该栏位没有技能。"
	return ""


## 强化技能校验；栏位必须有技能且未达强化上限。可执行时返回空字符串。
func get_skill_upgrade_block_reason(profile_id: StringName, slot: int) -> String:
	var profile := get_profile_by_id(profile_id)
	if profile == null:
		return "找不到该队员。"
	if slot < 0 or slot >= profile.skill_ids.size():
		return "技能栏位不存在。"
	if profile.skill_ids[slot] == &"":
		return "该栏位没有技能。"
	if slot < profile.skill_enhancement_levels.size() and (
		profile.skill_enhancement_levels[slot] >= MAX_SKILL_ENHANCEMENT_LEVEL
	):
		return "该技能已达强化上限。"
	var cost := get_skill_upgrade_cost(profile_id, slot)
	if coins < cost:
		return "奖金不足：需要 %d，当前 %d。" % [cost, coins]
	return ""


## 花费经验与奖金让队员训练升级：扣除当前升级阈值经验（溢出保留），等级 +1，
## 并永久提升移动速度、攻击力与稳定即最大生命值（D-174、D-179）；失败时不改状态。
func train_level_up(profile_id: StringName) -> bool:
	if not get_level_up_block_reason(profile_id).is_empty():
		return false
	var profile := get_profile_by_id(profile_id)
	var cost := get_level_up_cost(profile_id)
	profile.experience -= profile.get_experience_to_next_level()
	profile.level += 1
	profile.move_speed += LEVEL_UP_MOVE_SPEED_GAIN
	profile.attack_power += LEVEL_UP_ATTACK_POWER_GAIN
	profile.max_health += LEVEL_UP_MAX_HEALTH_GAIN
	coins -= cost
	return true


## 花费奖金让队员学习新技能：加入技能库，不自动装备（D-174、D-179）；失败时不改状态。
func train_learn_skill(
	profile_id: StringName, skill_id: StringName, skill_table: SkillTable
) -> bool:
	if not get_learn_skill_block_reason(profile_id, skill_id, skill_table).is_empty():
		return false
	var profile := get_profile_by_id(profile_id)
	profile.learned_skill_ids.append(skill_id)
	coins -= LEARN_SKILL_COST
	return true


## 把已学会的技能装备到指定栏位：若该技能已装备在另一栏则交换两栏技能与强化等级；
## 否则写入目标栏并清零该栏强化等级（D-179）；失败时不改状态。
func train_equip_skill(profile_id: StringName, skill_id: StringName, slot: int) -> bool:
	if not get_equip_skill_block_reason(profile_id, skill_id, slot).is_empty():
		return false
	var profile := get_profile_by_id(profile_id)
	var other_slot := -1
	for index in range(profile.skill_ids.size()):
		if profile.skill_ids[index] == skill_id:
			other_slot = index
			break
	if other_slot >= 0:
		var swapped_skill := profile.skill_ids[slot]
		profile.skill_ids[slot] = skill_id
		profile.skill_ids[other_slot] = swapped_skill
		if (
			slot < profile.skill_enhancement_levels.size()
			and other_slot < profile.skill_enhancement_levels.size()
		):
			var swapped_level := profile.skill_enhancement_levels[slot]
			profile.skill_enhancement_levels[slot] = profile.skill_enhancement_levels[other_slot]
			profile.skill_enhancement_levels[other_slot] = swapped_level
		return true
	profile.skill_ids[slot] = skill_id
	if slot < profile.skill_enhancement_levels.size():
		profile.skill_enhancement_levels[slot] = 0
	return true


## 把指定栏位的技能卸回技能库：清空该栏并清零该栏强化等级（D-179）；失败时不改状态。
func train_unequip_skill(profile_id: StringName, slot: int) -> bool:
	if not get_unequip_skill_block_reason(profile_id, slot).is_empty():
		return false
	var profile := get_profile_by_id(profile_id)
	profile.skill_ids[slot] = &""
	if slot < profile.skill_enhancement_levels.size():
		profile.skill_enhancement_levels[slot] = 0
	return true


## 花费奖金强化队员指定栏位的技能：强化等级 +1（D-175）；失败时不改状态。
func train_upgrade_skill(profile_id: StringName, slot: int) -> bool:
	if not get_skill_upgrade_block_reason(profile_id, slot).is_empty():
		return false
	var profile := get_profile_by_id(profile_id)
	var cost := get_skill_upgrade_cost(profile_id, slot)
	profile.skill_enhancement_levels[slot] += 1
	coins -= cost
	return true


## Run 内唯一 id：模板 id + 生成序号。
func _make_profile_id(preset_id: StringName, ordinal: int) -> StringName:
	return StringName("%s_%d" % [String(preset_id), ordinal])
