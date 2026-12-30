class_name RunState
extends RefCounted

## 一次 Run 的数据：随机种子、队伍与赛事。
##
## 随机约定：队友、每场地图、淘汰招募与本届赛事（随机队伍/随机晋级）使用彼此独立的随机流；
## 开局玩家候选人与留空时自动生成的种子走全局随机，不消耗 Run 种子流，
## 这样同一个种子在同一操作顺序下总能得到同一支队伍、招募序列、赛程与地图序列。

## 初始池 id、玩家候选数量与默认开局队友数量（D-208）。
const INITIAL_POOL_ID := &"initial"
const PLAYER_CANDIDATE_COUNT: int = 3
const RECRUIT_OFFER_COUNT: int = 3

## 玩家本人固定占用门将位，队友竞争两个前锋位；开局共三名队友。
const TEAMMATE_COUNT: int = 3
## 每名开局队友在该等级区间内独立取级（D-224）。
const STARTING_TEAMMATE_LEVEL_MIN: int = 2
const STARTING_TEAMMATE_LEVEL_MAX: int = 3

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

## 每场结算时发给全体队员的比赛结束经验：胜利、失败（D-179；胜利经验已下调，D-221）。
const MATCH_WIN_EXPERIENCE: int = 250
const MATCH_LOSS_EXPERIENCE: int = 125

## 失败后选择重新挑战发放的奖金补贴（D-222）。
const RETRY_SUBSIDY: int = 500

## 训练升级花费：1 级基础值与随等级指数增长的倍率（D-174；曲线改为指数增长，D-221）。
const LEVEL_UP_COST_BASE: int = 40
const LEVEL_UP_COST_GROWTH: float = 1.35

## 训练升级的数值成长按 1 级基础数值的比例计算，见 UnitProfile.LEVEL_STAT_GROWTH_PER_LEVEL（D-211）。

## 学习新技能（加入技能库）的固定花费（D-174）。
const LEARN_SKILL_COST: int = 200

## 强化技能花费：基础值低、后期倍率高的指数曲线；4 次升级对应技能 2～5 级（D-212、D-221）。
const SKILL_UPGRADE_COST_BASE: int = 20
const SKILL_UPGRADE_COST_GROWTH: float = 1.9
const MAX_SKILL_ENHANCEMENT_LEVEL: int = UnitProfile.SKILL_MAX_LEVEL - 1

## 每轮比赛使用的地图池 id：第一轮至第四轮依次为 pool_1～pool_4（D-218）。
const ROUND_MAP_POOL_IDS: Array[StringName] = [&"pool_1", &"pool_2", &"pool_3", &"pool_4"]

## 本轮随机种子。
var run_seed: int = 0

## 兜底地图池标签：轮次没有对应地图池时生效，为空时地图抽取退回全部地图。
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

## 独立招募随机流；只在某轮首次生成淘汰招募候选时使用。
var _recruit_rng := RandomNumberGenerator.new()

## 当前届赛事；由 start_tournament() 创建，新 Run 开始时清空。
var tournament: TournamentState

## 本轮已生成候选对应的赛事轮次；-1 表示等待下一次查询时初始化。
var _recruit_offer_round: int = -1

## 当前轮候选是否已经生成；生成后即使为空或已招募也不重复抽取。
var _recruit_offer_generated: bool = false

## 当前轮尚未选择的候选角色 id；选择后清空，不影响已生成状态。
var _recruit_offer_ids: Array[StringName] = []

## 已使用招募机会的赛事轮次；-1 表示尚未在本轮招募。
var _recruit_used_round: int = -1

## 本场结算前的赛事与招募快照；仅失败时保留，供重新挑战恢复本轮（D-222）。
var _round_snapshot: Dictionary = {}
var _recruit_snapshot: Dictionary = {}


## 初始池不可用于开局时返回原因；可开局时返回空字符串。
## 玩家与队友必须是不同模板，因此除玩家候选人外还要能容纳指定数量的队友。
static func get_initial_pool_error(
	pool_table: CharacterPoolTable,
	table: CharacterTable,
	teammate_count: int = TEAMMATE_COUNT
) -> String:
	if table == null:
		return "缺少角色模板表。"
	if pool_table == null:
		return "缺少角色池表，无法读取初始角色池。"
	if pool_table.get_pool(INITIAL_POOL_ID) == null:
		return "角色池表中缺少 initial（初始角色池）。"
	if teammate_count < 0:
		return "队友数量配置不合法。"
	var pool_data := _collect_initial_pool(pool_table, table, [])
	var characters: Array[CharacterTemplate] = pool_data["characters"]
	var required_count := teammate_count + 1
	if characters.size() < required_count:
		return (
			"初始角色池至少需要 %d 个权重为正的不同角色，才能生成玩家与 %d 名不同队友；当前只有 %d 个。"
			% [required_count, teammate_count, characters.size()]
		)
	return ""


## 开局从初始池加权无放回抽取三名玩家候选；池不合法或不足时返回空数组。
## 候选使用全局随机流，不消耗 Run 种子；确认角色后，队友仍由 Run 种子生成。
static func roll_initial_player_candidates(
	pool_table: CharacterPoolTable,
	table: CharacterTable
) -> Array[CharacterTemplate]:
	var result: Array[CharacterTemplate] = []
	if not get_initial_pool_error(pool_table, table).is_empty():
		return result
	var pool_data := _collect_initial_pool(pool_table, table, [])
	var characters: Array[CharacterTemplate] = pool_data["characters"]
	var weights: Dictionary = pool_data["weights"]
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	return _draw_weighted_without_replacement(characters, weights, rng, PLAYER_CANDIDATE_COUNT)


## 收集初始池中有效、启用且权重为正的角色；同一模板 id 只保留一次。
static func _collect_initial_pool(
	pool_table: CharacterPoolTable,
	table: CharacterTable,
	excluded_ids: Array[StringName]
) -> Dictionary:
	var characters: Array[CharacterTemplate] = []
	var weights: Dictionary = {}
	if pool_table == null or table == null:
		return {"characters": characters, "weights": weights}
	var pool := pool_table.get_pool(INITIAL_POOL_ID)
	if pool == null:
		return {"characters": characters, "weights": weights}

	var seen_ids: Dictionary = {}
	for entry in pool.entries:
		if entry == null or entry.character_id == &"":
			continue
		var character_id := entry.character_id
		if seen_ids.has(character_id) or excluded_ids.has(character_id):
			continue
		var character := table.get_by_id(character_id)
		if character == null:
			continue
		var weight := pool_table.get_entry_weight(entry, character)
		if weight <= 0.0:
			continue
		seen_ids[character_id] = true
		characters.append(character)
		weights[character_id] = weight
	return {"characters": characters, "weights": weights}


## 按绝对权重无放回抽取；每次移除已抽中的角色，后续权重按剩余候选重新归一化。
static func _draw_weighted_without_replacement(
	characters: Array[CharacterTemplate],
	weights_by_id: Dictionary,
	rng: RandomNumberGenerator,
	count: int
) -> Array[CharacterTemplate]:
	var remaining: Array[CharacterTemplate] = characters.duplicate()
	var drawn: Array[CharacterTemplate] = []
	var draw_count := mini(maxi(count, 0), remaining.size())
	for _index in range(draw_count):
		var total_weight := 0.0
		for character in remaining:
			if character == null:
				continue
			var weight_value: Variant = weights_by_id.get(character.id, 1.0)
			if weight_value is int or weight_value is float:
				total_weight += maxf(0.0, float(weight_value))
		if total_weight <= 0.0:
			break

		var roll := rng.randf() * total_weight
		var picked_index := -1
		for index in range(remaining.size()):
			var character := remaining[index]
			if character == null:
				continue
			var weight_value: Variant = weights_by_id.get(character.id, 1.0)
			var weight := maxf(0.0, float(weight_value)) if weight_value is int or weight_value is float else 1.0
			roll -= weight
			if roll < 0.0:
				picked_index = index
				break
		if picked_index < 0:
			picked_index = remaining.size() - 1
		drawn.append(remaining[picked_index])
		remaining.remove_at(picked_index)
	return drawn


## 开始新 Run：所选玩家必须来自 initial 池，再按种子从同一池抽取三名不同队友（D-208）。
## 返回是否成功；失败时不改变现有队伍、种子与随机流。
func start_new_run(
	seed_value: int,
	player_character_id: StringName,
	table: CharacterTable,
	pool_table: CharacterPoolTable,
	teammate_count: int = TEAMMATE_COUNT
) -> bool:
	var pool_error := get_initial_pool_error(pool_table, table, teammate_count)
	if not pool_error.is_empty():
		push_error("RunState：%s" % pool_error)
		return false

	var player_template := table.get_by_id(player_character_id)
	if player_template == null:
		push_error("RunState：角色模板表中找不到 %s。" % String(player_character_id))
		return false
	var initial_data := _collect_initial_pool(pool_table, table, [])
	var initial_characters: Array[CharacterTemplate] = initial_data["characters"]
	var player_in_pool := false
	for character in initial_characters:
		if character.id == player_character_id:
			player_in_pool = true
			break
	if not player_in_pool:
		push_error("RunState：所选角色 %s 不在初始角色池或权重不为正。" % String(player_character_id))
		return false

	var teammate_data := _collect_initial_pool(pool_table, table, [player_character_id])
	var teammate_templates: Array[CharacterTemplate] = teammate_data["characters"]
	var teammate_weights: Dictionary = teammate_data["weights"]
	if teammate_templates.size() < teammate_count:
		push_error("RunState：初始池排除玩家后不足 %d 名队友。" % teammate_count)
		return false

	# 先在局部变量里生成完整队伍，成功后再整体提交，避免失败留下半成品。
	var new_roster: Array[UnitProfile] = []

	var player_profile := UnitProfile.from_template(player_template, true)
	player_profile.id = _make_profile_id(player_template.id, 1)
	new_roster.append(player_profile)

	var seeded_rng := RandomNumberGenerator.new()
	seeded_rng.seed = seed_value
	var picked_teammates := _draw_weighted_without_replacement(
		teammate_templates, teammate_weights, seeded_rng, teammate_count
	)
	if picked_teammates.size() != teammate_count:
		push_error("RunState：初始池权重不足，无法生成 %d 名队友。" % teammate_count)
		return false

	for teammate_template in picked_teammates:
		var teammate := UnitProfile.from_template(teammate_template, false)
		teammate.id = _make_profile_id(teammate_template.id, new_roster.size() + 1)
		teammate.set_level(seeded_rng.randi_range(
			STARTING_TEAMMATE_LEVEL_MIN, STARTING_TEAMMATE_LEVEL_MAX))
		new_roster.append(teammate)

	roster = new_roster
	lineup = [player_profile.id, &"", &""]
	coins = STARTING_COINS
	last_prize_awarded = 0
	last_experience_awarded = 0
	run_seed = seed_value
	_seed_rng.seed = run_seed
	_map_rng.seed = hash("%d:map" % seed_value)
	_recruit_rng.seed = hash("%d:recruit" % seed_value)
	_reset_recruit_offer()
	_round_snapshot = {}
	_recruit_snapshot = {}
	tournament = null
	return true


## 创建并启动本届 16 队淘汰赛；失败时不改变已有赛事与 Run 状态。
## 赛事队伍抽取与随机晋级使用从 Run 种子派生的独立随机流，不消耗队伍、地图与招募流（D-213）。
func start_tournament(team_table: TeamTable, player_label: String = "你") -> bool:
	if roster.is_empty():
		push_error("RunState：队伍尚未创建，无法创建赛事。")
		return false
	var new_tournament := TournamentState.new()
	var tournament_seed := int(hash("%d:tournament" % run_seed)) | 1
	if not new_tournament.start(team_table, player_label, tournament_seed):
		return false
	tournament = new_tournament
	last_prize_awarded = 0
	last_experience_awarded = 0
	_reset_recruit_offer()
	_round_snapshot = {}
	_recruit_snapshot = {}
	return true


## 记录玩家在 round_index 轮的赛事结果：x 为我方得分，y 为对手得分；先校验再交给赛事推进。
## 返回结算文案；比分非法、轮次不匹配或本场已经结算时不改状态、不发奖励并返回空字符串。
## 结算成功时按胜负与我方进球数一次性发放奖金（D-173），并给全体队员发放结束经验（D-179、D-221）；
## 同时把本场我方上场队员的数据累计到个人全局统计（D-222）；同一场不会重复发放。
## player_stats 为 Pitch.get_match_player_stats() 的返回值，可省略。
func record_tournament_result(
	own_score: int,
	enemy_score: int,
	round_index: int,
	player_stats: Array[Dictionary] = []
) -> String:
	if tournament == null or tournament.is_finished:
		return ""
	if own_score < 0 or enemy_score < 0 or own_score == enemy_score:
		push_error("RunState：赛事比分为平局或负数，无法用于淘汰赛结算。")
		return ""
	var player_won := own_score > enemy_score
	var round_snapshot := tournament.create_snapshot()
	var recruit_snapshot := _capture_recruit_snapshot()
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
	_accumulate_member_match_stats(player_stats, player_won)
	# 下一轮首次打开招募页时按新的淘汰队伍重新生成；赛事结束后始终没有候选。
	_reset_recruit_offer()
	# 失败时保留结算前快照，供重新挑战恢复本轮；胜利时丢弃。
	if player_won:
		_round_snapshot = {}
		_recruit_snapshot = {}
	else:
		_round_snapshot = round_snapshot
		_recruit_snapshot = recruit_snapshot
	return result_text


## 当前是否因失败而可以重新挑战本轮。
func can_retry_failed_round() -> bool:
	return (
		tournament != null
		and tournament.is_finished
		and not tournament.is_player_champion()
		and not _round_snapshot.is_empty()
	)


## 重新挑战失败的这一轮：把赛事与招募状态恢复到本场结算前（本轮重开），
## 保留当前经验与奖金，并发放重新挑战奖金补贴（D-222）；不可重试或恢复失败时返回 false 且不改状态。
func retry_failed_round() -> bool:
	if not can_retry_failed_round():
		return false
	if not tournament.restore_snapshot(_round_snapshot):
		return false
	_restore_recruit_snapshot(_recruit_snapshot)
	_round_snapshot = {}
	_recruit_snapshot = {}
	coins += RETRY_SUBSIDY
	return true


## 冠军页展示用：返回全体队员的全局统计，按为队员花费的奖金从高到低排名，花费相同按 roster 顺序（D-222）。
func get_member_global_ranking() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for roster_index in range(roster.size()):
		var profile := roster[roster_index]
		if profile == null:
			continue
		entries.append({
			"roster_index": roster_index,
			"profile_id": profile.id,
			"display_name": profile.display_name,
			"is_user": profile.is_user,
			"level": profile.level,
			"spent_coins": profile.spent_coins,
			"matches_played": profile.matches_played,
			"match_wins": profile.match_wins,
			"mvp_count": profile.mvp_count,
			"total_goal_damage": profile.total_goal_damage,
			"total_ball_hits": profile.total_ball_hits,
			"total_damage_to_players": profile.total_damage_to_players,
			"total_experience_gained": profile.total_experience_gained,
		})
	entries.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		var left_spent := int(left.get("spent_coins", 0))
		var right_spent := int(right.get("spent_coins", 0))
		if left_spent != right_spent:
			return left_spent > right_spent
		return int(left.get("roster_index", 0)) < int(right.get("roster_index", 0))
	)
	for index in range(entries.size()):
		entries[index]["rank"] = index + 1
	return entries


## 把本场我方上场队员的统计数据累计到对应个体；无法对应到 roster 的条目忽略。
func _accumulate_member_match_stats(player_stats: Array[Dictionary], player_won: bool) -> void:
	for entry in player_stats:
		if not bool(entry.get("is_own", false)):
			continue
		var profile_id := StringName(String(entry.get("profile_id", "")))
		var profile := get_profile_by_id(profile_id)
		if profile == null:
			continue
		profile.add_match_statistics(
			int(entry.get("goal_damage", 0)),
			int(entry.get("ball_hits", 0)),
			float(entry.get("damage_to_players", 0.0)),
			bool(entry.get("is_mvp", false)),
			player_won
		)


func _capture_recruit_snapshot() -> Dictionary:
	return {
		"offer_round": _recruit_offer_round,
		"offer_generated": _recruit_offer_generated,
		"offer_ids": _recruit_offer_ids.duplicate(),
		"used_round": _recruit_used_round,
	}


func _restore_recruit_snapshot(snapshot: Dictionary) -> void:
	if snapshot.is_empty():
		return
	_recruit_offer_round = int(snapshot.get("offer_round", -1))
	_recruit_offer_generated = bool(snapshot.get("offer_generated", false))
	_recruit_offer_ids.clear()
	var offer_ids: Variant = snapshot.get("offer_ids", [])
	if offer_ids is Array:
		for id_value in offer_ids:
			_recruit_offer_ids.append(StringName(String(id_value)))
	_recruit_used_round = int(snapshot.get("used_round", -1))


## 当前待赛轮次是否已经使用过招募机会；赛事结束或首轮之前均为 false。
func has_recruited_this_round() -> bool:
	return (
		tournament != null
		and not tournament.is_finished
		and tournament.current_round > 0
		and _recruit_used_round == tournament.current_round
	)


## 读取当前轮的淘汰招募候选 id。首次读取时从已淘汰队伍生成并固定本轮候选；
## 已招募、候选为空或赛事不可招募时返回空数组，不会在同一轮重复刷新。
func get_recruit_offer(table: CharacterTable, pool_table: CharacterPoolTable) -> Array[StringName]:
	var result: Array[StringName] = []
	if tournament == null or tournament.is_finished or tournament.current_round <= 0:
		return result
	if table == null or pool_table == null:
		push_error("RunState：读取招募候选需要角色表与角色池表。")
		return result

	if _recruit_offer_round != tournament.current_round:
		_recruit_offer_round = tournament.current_round
		_recruit_offer_generated = false
		_recruit_offer_ids.clear()
	if not _recruit_offer_generated:
		_generate_recruit_offer(table, pool_table)
	return _recruit_offer_ids.duplicate()


## 当前轮招募候选的等级：对应上一轮敌方等级区间，按 Run 种子、当前轮次与角色模板 id
## 确定性派生，不推进随机流；不可招募或无效角色回退 1 级（D-228）。
func get_recruit_character_level(character_id: StringName) -> int:
	if (
		tournament == null
		or tournament.is_finished
		or tournament.current_round <= 0
		or character_id == &""
	):
		return UnitProfile.INITIAL_LEVEL
	var level_range := tournament.get_previous_round_enemy_level_range()
	var minimum_level := level_range.x
	var maximum_level := level_range.y
	if maximum_level <= minimum_level:
		return minimum_level
	var salt := "megastrike_recruit_level|%d|%d|%s" % [
		run_seed, tournament.current_round, String(character_id)
	]
	var level_span := maximum_level - minimum_level + 1
	return minimum_level + (hash(salt) & 0x7fffffff) % level_span


## 免费招募一名当前轮候选；按模板 id 排除已拥有角色，按上一轮敌方等级区间设置等级并套用成长，
## 成功后只加入 roster，不自动调整 lineup。无效候选、已拥有或本轮已招募时返回 null，
## 不扣金币、不新增队员。
func recruit_character(
	character_id: StringName,
	table: CharacterTable,
	pool_table: CharacterPoolTable
) -> UnitProfile:
	var offer := get_recruit_offer(table, pool_table)
	if character_id == &"" or not offer.has(character_id) or has_recruited_this_round():
		return null
	var template := table.get_by_id(character_id)
	if template == null or _owns_character_template(character_id):
		return null

	var profile := UnitProfile.from_template(template, false)
	profile.id = _allocate_profile_id(template.id)
	profile.set_level(get_recruit_character_level(character_id))
	roster.append(profile)
	_recruit_offer_ids.clear()
	_recruit_offer_generated = true
	_recruit_used_round = tournament.current_round
	return profile


## 汇总所有已淘汰队伍中尚未拥有的角色，按稀有度默认权重无放回抽取至多三人。
func _generate_recruit_offer(table: CharacterTable, pool_table: CharacterPoolTable) -> void:
	_recruit_offer_generated = true
	_recruit_offer_ids.clear()
	var candidates: Array[CharacterTemplate] = []
	var weights: Dictionary = {}
	var seen_ids: Dictionary = {}
	for team in tournament.get_eliminated_teams():
		if team == null:
			continue
		for character_id in team.character_ids:
			if character_id == &"" or seen_ids.has(character_id) or _owns_character_template(character_id):
				continue
			var character := table.get_by_id(character_id)
			if character == null:
				continue
			var weight := pool_table.get_rarity_weight(character.rarity)
			if weight <= 0.0:
				continue
			seen_ids[character_id] = true
			candidates.append(character)
			weights[character_id] = weight

	var picked := _draw_weighted_without_replacement(candidates, weights, _recruit_rng, RECRUIT_OFFER_COUNT)
	for character in picked:
		_recruit_offer_ids.append(character.id)


func _owns_character_template(character_id: StringName) -> bool:
	for profile in roster:
		if profile != null and profile.preset_id == character_id:
			return true
	return false


func _reset_recruit_offer() -> void:
	_recruit_offer_round = -1
	_recruit_offer_generated = false
	_recruit_offer_ids.clear()
	_recruit_used_round = -1


## 抽取下一场地图索引；每次调用推进独立地图随机流。
## map_count <= 0 时返回 -1。
func roll_next_map_index(map_count: int) -> int:
	if map_count <= 0:
		return -1
	return _map_rng.randi_range(0, map_count - 1)


## 返回指定轮次（从 0 开始）对应的地图池 id；越界返回空。
func get_round_map_pool_id(round_index: int) -> StringName:
	if round_index < 0 or round_index >= ROUND_MAP_POOL_IDS.size():
		return &""
	return ROUND_MAP_POOL_IDS[round_index]


## 按轮次对应的地图池加权抽取下一场地图；每次调用推进独立地图随机流。
## 轮次没有对应池、池不存在、没有有效成员或没有正权重地图时返回 null。
func roll_next_round_map(pool_table: MapPoolTable, map_table: MapTable, round_index: int) -> MapPreset:
	return roll_next_map_from_pool(pool_table, map_table, get_round_map_pool_id(round_index))


## 从指定地图池加权抽取下一场地图；每次调用推进独立地图随机流。
## 池内同一地图 id 只取首次出现的条目；权重为 0 或负数的条目不参与抽取。
## 池 id 为空、池不存在、没有有效成员或没有正权重地图时返回 null。
func roll_next_map_from_pool(
	pool_table: MapPoolTable, map_table: MapTable, pool_id: StringName
) -> MapPreset:
	if pool_table == null or map_table == null or pool_id == &"":
		return null
	var pool := pool_table.get_pool(pool_id)
	if pool == null:
		return null
	var candidates: Array[MapPreset] = []
	var weights := PackedFloat32Array()
	var seen_map_ids := {}
	for entry in pool.entries:
		if entry == null or entry.map_id == &"" or seen_map_ids.has(entry.map_id):
			continue
		var map := map_table.get_by_id(entry.map_id)
		if map == null:
			continue
		var weight := pool_table.get_entry_weight(entry)
		if weight <= 0.0:
			continue
		seen_map_ids[entry.map_id] = true
		candidates.append(map)
		weights.append(weight)
	if candidates.is_empty():
		return null
	var index := roll_next_map_pool_index(weights)
	if index < 0 or index >= candidates.size():
		return null
	return candidates[index]


## 按绝对权重从地图随机流抽取一个候选索引；权重不大于 0 的候选不会被抽中，全部非正时返回 -1。
func roll_next_map_pool_index(weights: PackedFloat32Array) -> int:
	var total_weight := 0.0
	for weight in weights:
		total_weight += maxf(weight, 0.0)
	if total_weight <= 0.0:
		return -1
	var roll := _map_rng.randf() * total_weight
	var last_positive_index := -1
	for index in range(weights.size()):
		var weight := maxf(weights[index], 0.0)
		if weight <= 0.0:
			continue
		last_positive_index = index
		roll -= weight
		if roll < 0.0:
			return index
	return last_positive_index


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


## 训练升级的当前花费：按当前等级指数增长；找不到队员时返回 -1（D-221）。
func get_level_up_cost(profile_id: StringName) -> int:
	var profile := get_profile_by_id(profile_id)
	if profile == null:
		return -1
	return roundi(float(LEVEL_UP_COST_BASE) * pow(LEVEL_UP_COST_GROWTH, float(maxi(profile.level - UnitProfile.INITIAL_LEVEL, 0))))


## 强化某栏位技能的当前花费：按当前强化等级指数增长，前期低后期高；无效或已达上限时返回 -1（D-221）。
func get_skill_upgrade_cost(profile_id: StringName, slot: int) -> int:
	var profile := get_profile_by_id(profile_id)
	if profile == null or slot < 0 or slot >= profile.skill_ids.size():
		return -1
	if slot >= profile.skill_enhancement_levels.size():
		return -1
	if profile.skill_ids[slot] == &"" or profile.skill_enhancement_levels[slot] >= MAX_SKILL_ENHANCEMENT_LEVEL:
		return -1
	return roundi(float(SKILL_UPGRADE_COST_BASE) * pow(SKILL_UPGRADE_COST_GROWTH, float(profile.skill_enhancement_levels[slot])))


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


## 某队员在当前 Run 种子下固定的技能学习顺序中，下一个尚未学会的技能；无可学技能时返回空字符串。
## 顺序由 run_seed 与角色模板 id 对技能表每个技能做确定性散列排序得到，不消耗任何随机流（D-211）。
func get_next_learnable_skill(profile_id: StringName, skill_table: SkillTable) -> StringName:
	var profile := get_profile_by_id(profile_id)
	if profile == null or skill_table == null:
		return &""
	for skill_id in _get_seeded_skill_order(profile, skill_table):
		if not profile.learned_skill_ids.has(skill_id):
			return skill_id
	return &""


## 当前固定学习顺序中，下一个可学技能之后最多 count 个尚未学会的技能（不含下一个本身）；纯展示用，不消耗随机流。
func get_upcoming_learnable_skills(
	profile_id: StringName, skill_table: SkillTable, count: int = 2
) -> Array[StringName]:
	var result: Array[StringName] = []
	var profile := get_profile_by_id(profile_id)
	if profile == null or skill_table == null or count <= 0:
		return result
	var skipped_next := false
	for skill_id in _get_seeded_skill_order(profile, skill_table):
		if profile.learned_skill_ids.has(skill_id):
			continue
		if not skipped_next:
			skipped_next = true
			continue
		result.append(skill_id)
		if result.size() >= count:
			break
	return result


func _get_seeded_skill_order(profile: UnitProfile, skill_table: SkillTable) -> Array[StringName]:
	var ordered: Array[StringName] = []
	var sort_keys: Dictionary = {}
	var character_key := String(profile.preset_id) if profile.preset_id != &"" else String(profile.id)
	for skill in skill_table.skills:
		if skill == null or skill.id == &"" or sort_keys.has(skill.id):
			continue
		ordered.append(skill.id)
		sort_keys[skill.id] = hash("%d:learn:%s:%s" % [run_seed, character_key, String(skill.id)])
	ordered.sort_custom(func(left: StringName, right: StringName) -> bool:
		var left_key := int(sort_keys[left])
		var right_key := int(sort_keys[right])
		if left_key != right_key:
			return left_key < right_key
		return String(left) < String(right)
	)
	return ordered


## 学习新技能校验：只能学习当前固定的下一个技能（D-211）；可执行时返回空字符串。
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
	var next_skill := get_next_learnable_skill(profile_id, skill_table)
	if next_skill == &"":
		return "已学会全部技能。"
	if skill_id != next_skill:
		var next_definition := skill_table.get_by_id(next_skill)
		var next_name := (
			next_definition.name
			if next_definition != null and not next_definition.name.is_empty()
			else String(next_skill)
		)
		return "只能学习下一个技能：%s。" % next_name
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
## 并按 1 级基础数值重算移动速度、攻击力与最大生命值（D-179、D-211）；失败时不改状态。
func train_level_up(profile_id: StringName) -> bool:
	if not get_level_up_block_reason(profile_id).is_empty():
		return false
	var profile := get_profile_by_id(profile_id)
	var cost := get_level_up_cost(profile_id)
	profile.experience -= profile.get_experience_to_next_level()
	profile.level += 1
	profile.apply_level_stats()
	profile.spent_coins += cost
	coins -= cost
	return true


## 花费奖金让队员学习当前固定的下一个技能：加入技能库，不自动装备（D-174、D-179、D-211）；失败时不改状态。
func train_learn_skill(
	profile_id: StringName, skill_id: StringName, skill_table: SkillTable
) -> bool:
	if not get_learn_skill_block_reason(profile_id, skill_id, skill_table).is_empty():
		return false
	var profile := get_profile_by_id(profile_id)
	profile.learned_skill_ids.append(skill_id)
	profile.spent_coins += LEARN_SKILL_COST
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
	profile.spent_coins += cost
	coins -= cost
	return true


## 为后续加入的个体分配尚未被 roster 占用的 profile id。
func _allocate_profile_id(preset_id: StringName) -> StringName:
	var ordinal := 1
	var profile_id := _make_profile_id(preset_id, ordinal)
	while get_profile_by_id(profile_id) != null:
		ordinal += 1
		profile_id = _make_profile_id(preset_id, ordinal)
	return profile_id


## Run 内唯一 id：模板 id + 生成序号。
func _make_profile_id(preset_id: StringName, ordinal: int) -> StringName:
	return StringName("%s_%d" % [String(preset_id), ordinal])
