class_name TournamentState
extends RefCounted

## 单届 16 队单败淘汰赛的唯一可信数据源。
##
## 只有玩家所在的比赛由 match 真实进行；同轮其他对局在玩家比赛结算后随机决出胜者（D-213）。
## 15 个对手席位按“不重复轮次”从预设队伍表抽取：每轮用尽候选后才补齐，界面不显示种子编号；
## 签位仍保留内部种子序号，只作为 D-191 敌方 AI 能力强度与 D-212 敌方技能等级波动的来源。
## 赛事只保存对阵、胜者、当前轮次与玩家终局，不保存金币、球员或比赛内数据。

const ROUND_COUNT: int = 4
const ENTRANT_COUNT: int = 16
const ROUND_NAMES: Array[String] = ["16强赛", "8强赛", "4强赛", "决赛"]
const ROUND_COLUMN_NAMES: Array[String] = ["16强", "8强", "4强", "决赛"]
const ROUND_WIN_TEXT: Array[String] = ["晋级8强", "晋级4强", "晋级决赛", "夺冠"]
const ROUND_LOSS_TEXT: Array[String] = ["止步16强", "止步8强", "止步4强", "亚军"]

## 各轮敌方等级区间（与 ROUND_COUNT 对应，D-224 取代 D-211 的固定等级）。
const ENEMY_LEVEL_MIN_BY_ROUND: Array[int] = [1, 2, 4, 6]
const ENEMY_LEVEL_MAX_BY_ROUND: Array[int] = [1, 3, 6, 10]

## 16 个签位的内部种子序号；首轮相邻两签交手，之后相邻两场胜者合并。
## 玩家固定在首位；序号只用于敌方 AI 能力与技能波动，不决定自动晋级，也不在界面显示（D-213）。
const BRACKET_SEED_ORDER: Array[int] = [1, 16, 8, 9, 5, 12, 4, 13, 6, 11, 3, 14, 7, 10, 2, 15]

## 本届赛事专用随机流：开局抽队伍与同轮其他对局随机晋级共用；由 Run 种子派生，可复现。
var _rng := RandomNumberGenerator.new()


class Entrant extends RefCounted:
	## 签位上的参赛队。玩家席位的 team 为 null。
	var seed: int = 0
	var display_name: String = ""
	var team: TeamPreset
	var is_player: bool = false


## 按对阵表签位顺序排列的 16 支参赛队；entrants[0] 为玩家。
var entrants: Array[Entrant] = []

## 当前待玩家进行的轮次；赛事结束后为 ROUND_COUNT。
var current_round: int = 0

## 玩家是否已经止步或夺冠。
var is_finished: bool = false

## 每轮的比赛数组，每场为 {"a": 签位, "b": 签位, "winner": 签位}；-1 表示待定。
var _matches: Array = []

## 玩家止步时的轮次；夺冠时为 -1。
var _player_exit_round: int = -1

## 冠军签位；决赛未结算时为 -1。
var _champion_slot: int = -1

## 是否已开赛。
var _started: bool = false


## 用预设队伍表创建完整对阵。失败时不改变已有赛事状态。
## player_label 为对阵表中玩家席位的显示名；rng_seed 为本届赛事随机流种子（0 表示随机初始化）。
## 15 个对手席位优先不重复；候选队伍不足时，每用尽一轮再重新补齐，玩家固定在首位签位。
func start(team_table: TeamTable, player_label: String = "你", rng_seed: int = 0) -> bool:
	if team_table == null:
		push_error("TournamentState：缺少预设队伍表。")
		return false
	var candidate_teams: Array[TeamPreset] = []
	for team in team_table.teams:
		if team != null:
			candidate_teams.append(team)
	if candidate_teams.is_empty():
		push_error("TournamentState：预设队伍表为空。")
		return false
	if BRACKET_SEED_ORDER.size() != ENTRANT_COUNT:
		push_error("TournamentState：赛事签位数配置不完整。")
		return false

	var clean_player_label := player_label.strip_edges()
	if clean_player_label.is_empty():
		clean_player_label = "你"

	var rng := RandomNumberGenerator.new()
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()

	# 先在局部变量中构建完整赛事，成功后再整体提交。
	# 每轮不放回抽取；候选不足 15 队时，用尽后重新补齐，让重复尽量晚且分布均匀。
	var remaining_teams: Array[TeamPreset] = []
	var new_entrants: Array[Entrant] = []
	for slot in range(ENTRANT_COUNT):
		var seed_number := BRACKET_SEED_ORDER[slot]
		var entrant := Entrant.new()
		entrant.seed = seed_number
		entrant.is_player = seed_number == 1
		if entrant.is_player:
			entrant.display_name = clean_player_label
		else:
			if remaining_teams.is_empty():
				remaining_teams = candidate_teams.duplicate()
			var team_index := rng.randi_range(0, remaining_teams.size() - 1)
			var team := remaining_teams[team_index]
			remaining_teams.remove_at(team_index)
			entrant.team = team
			entrant.display_name = team.display_name
		new_entrants.append(entrant)

	var new_matches: Array = _build_empty_matches()
	entrants = new_entrants
	_matches = new_matches
	_rng = rng
	current_round = 0
	is_finished = false
	_player_exit_round = -1
	_champion_slot = -1
	_started = true
	return true


## 记录玩家在 round_index 轮的胜负并推进整轮。返回结算文案（晋级、止步、夺冠或亚军）；
## 未开赛、已结束、round_index 不是当前待赛轮次或该轮玩家对局不存在时，
## 返回空字符串且不改状态，避免重复回调把同一场结果算到下一轮。
func record_player_result(player_won: bool, round_index: int) -> String:
	if not _started or is_finished:
		return ""
	if current_round < 0 or current_round >= ROUND_COUNT or round_index != current_round:
		return ""

	var match_index := _find_unplayed_player_match(round_index)
	if match_index < 0:
		return ""
	var bracket_match: Dictionary = _matches[round_index][match_index]
	var opponent_slot := _other_slot(bracket_match, _player_slot())
	if opponent_slot < 0:
		return ""

	bracket_match["winner"] = _player_slot() if player_won else opponent_slot
	_resolve_unplayed_matches(round_index)

	if player_won:
		if round_index == ROUND_COUNT - 1:
			is_finished = true
			_champion_slot = _player_slot()
			_player_exit_round = -1
			current_round = ROUND_COUNT
		else:
			_feed_next_round(round_index)
			current_round = round_index + 1
		return ROUND_WIN_TEXT[round_index]

	# 玩家止步后仍把本届剩余对局全部自动结算，让终局对阵表显示完整冠军路径。
	_feed_next_round(round_index)
	_player_exit_round = round_index
	for later_round in range(round_index + 1, ROUND_COUNT):
		_resolve_unplayed_matches(later_round)
		_feed_next_round(later_round)
	is_finished = true
	current_round = ROUND_COUNT
	_champion_slot = int(_matches[ROUND_COUNT - 1][0]["winner"])
	return ROUND_LOSS_TEXT[round_index]


## 当前轮玩家对手的签位；没有待进行的玩家对局时返回 -1。
func get_player_opponent_slot() -> int:
	if not _started or is_finished or current_round < 0 or current_round >= ROUND_COUNT:
		return -1
	var match_index := _find_unplayed_player_match(current_round)
	if match_index < 0:
		return -1
	var bracket_match: Dictionary = _matches[current_round][match_index]
	return _other_slot(bracket_match, _player_slot())


## 当前轮玩家对手；没有时返回 null。
func get_player_opponent() -> Entrant:
	var slot := get_player_opponent_slot()
	if slot < 0 or slot >= entrants.size():
		return null
	return entrants[slot]


## 当前轮玩家对手的预设队伍；没有时返回 null。
func get_player_opponent_team() -> TeamPreset:
	var opponent := get_player_opponent()
	return opponent.team if opponent != null else null


## 当前轮玩家对手的种子序号；赛事未开赛、已结束或没有对手时返回 0。
## 供 flow 传给 match 作为 AI 能力强度的唯一赛事来源；种子与对阵仍由本状态维护。
func get_player_opponent_seed() -> int:
	var opponent := get_player_opponent()
	return opponent.seed if opponent != null and not opponent.is_player else 0


## 指定轮次的敌方等级区间（x 为最小等级，y 为最大等级）；越界回退 1 级。
func get_enemy_level_range(round_index: int) -> Vector2i:
	if (
		round_index < 0
		or round_index >= ENEMY_LEVEL_MIN_BY_ROUND.size()
		or round_index >= ENEMY_LEVEL_MAX_BY_ROUND.size()
	):
		return Vector2i(1, 1)
	return Vector2i(ENEMY_LEVEL_MIN_BY_ROUND[round_index], ENEMY_LEVEL_MAX_BY_ROUND[round_index])


## 当前待赛轮上一轮的敌方等级区间；未开赛或首轮回退 1 级，供淘汰招募对应等级（D-228）。
func get_previous_round_enemy_level_range() -> Vector2i:
	if not _started or current_round <= 0:
		return Vector2i(1, 1)
	return get_enemy_level_range(current_round - 1)


## 当前待赛轮、指定敌方单位槽位的等级；同一轮、对手与槽位的结果固定，准备预览和实战共用。
## 越界、未开赛或已结束时回退为 1 级（D-224）。
func get_current_enemy_level(unit_slot: int = 0) -> int:
	if (
		not _started
		or is_finished
		or current_round < 0
		or current_round >= ENEMY_LEVEL_MIN_BY_ROUND.size()
		or current_round >= ENEMY_LEVEL_MAX_BY_ROUND.size()
	):
		return 1
	var level_range := get_enemy_level_range(current_round)
	var minimum_level := level_range.x
	var maximum_level := level_range.y
	if maximum_level <= minimum_level:
		return minimum_level
	var salt := "megastrike_enemy_level|%d|%d|%d|%d" % [
		_rng.seed, current_round, get_player_opponent_seed(), maxi(unit_slot, 0)
	]
	var level_span := maximum_level - minimum_level + 1
	return minimum_level + (hash(salt) & 0x7fffffff) % level_span


## 当前待玩家进行的轮次名；赛事结束时返回空字符串。
func get_current_round_name() -> String:
	if not _started or is_finished or current_round < 0 or current_round >= ROUND_COUNT:
		return ""
	return ROUND_NAMES[current_round]


## 当前赛事的冠军签位；尚未产生时返回 -1。
func get_champion_slot() -> int:
	return _champion_slot


## 当前赛事冠军的显示名；尚未产生时返回“待定”。
func get_champion_label() -> String:
	if _champion_slot < 0:
		return "待定"
	return get_entrant_label(_champion_slot)


## 玩家终局标题：“冠军”“亚军”或止步文案；赛事未结束时返回空字符串。
func get_player_outcome_title() -> String:
	if not is_finished:
		return ""
	if is_player_champion():
		return "冠军"
	if _player_exit_round >= 0 and _player_exit_round < ROUND_LOSS_TEXT.size():
		return ROUND_LOSS_TEXT[_player_exit_round]
	return "赛事结束"


## 玩家是否已夺冠；赛事未结束或冠军不是玩家时返回 false。
func is_player_champion() -> bool:
	return is_finished and _champion_slot >= 0 and _champion_slot == _player_slot()


## 记录当前赛事与随机流状态，供失败后重新挑战恢复本轮（D-222）；不改动任何状态。
func create_snapshot() -> Dictionary:
	return {
		"matches": _matches.duplicate(true),
		"current_round": current_round,
		"is_finished": is_finished,
		"player_exit_round": _player_exit_round,
		"champion_slot": _champion_slot,
		"rng_state": _rng.state,
	}


## 用 create_snapshot() 的结果恢复赛事；快照无效时返回 false 且不改状态（D-222）。
func restore_snapshot(snapshot: Dictionary) -> bool:
	if snapshot.is_empty():
		return false
	var matches_value: Variant = snapshot.get("matches", null)
	if not (matches_value is Array):
		return false
	_matches = (matches_value as Array).duplicate(true)
	current_round = int(snapshot.get("current_round", 0))
	is_finished = bool(snapshot.get("is_finished", false))
	_player_exit_round = int(snapshot.get("player_exit_round", -1))
	_champion_slot = int(snapshot.get("champion_slot", -1))
	_rng.state = int(snapshot.get("rng_state", 0))
	return true


## 对阵表顶部的状态文案：进行中显示轮次与对手，结束后显示结果与冠军。
func get_status_text() -> String:
	if not _started:
		return "赛事尚未开始。"
	if not is_finished:
		var opponent_slot := get_player_opponent_slot()
		if opponent_slot < 0:
			return "%s · 对手待定" % ROUND_NAMES[current_round]
		return "%s · 下一场对手：%s" % [ROUND_NAMES[current_round], get_entrant_label(opponent_slot)]
	if _champion_slot == _player_slot():
		return "冠军 · 你赢下了决赛！"
	return "%s · 本届冠军：%s" % [get_player_outcome_title(), get_champion_label()]


## 某个签位在界面上的显示名；越界或尚未产生时返回“待定”。界面不显示种子编号（D-213）。
func get_entrant_label(slot: int) -> String:
	if slot < 0 or slot >= entrants.size():
		return "待定"
	return entrants[slot].display_name


## 某轮的比赛场数；越界时返回 0。
func get_match_count(round_index: int) -> int:
	if round_index < 0 or round_index >= _matches.size():
		return 0
	return _matches[round_index].size()


## 某轮某场的只读副本；越界时返回双方均待定的空对局。
func get_match(round_index: int, match_index: int) -> Dictionary:
	if round_index < 0 or round_index >= _matches.size():
		return {"a": -1, "b": -1, "winner": -1}
	var round_matches: Array = _matches[round_index]
	if match_index < 0 or match_index >= round_matches.size():
		return {"a": -1, "b": -1, "winner": -1}
	return (round_matches[match_index] as Dictionary).duplicate()


## 所有已结算对局中的负方预设队伍；跳过玩家、空队伍并合并重复的同一队伍资源。
## 每支被淘汰的队伍只会在其最后一场失利中成为负方，因此不会把仍在晋级的队伍计入。
func get_eliminated_teams() -> Array[TeamPreset]:
	var teams: Array[TeamPreset] = []
	for round_index in range(_matches.size()):
		for bracket_match in _matches[round_index]:
			var winner := int(bracket_match.get("winner", -1))
			if winner < 0:
				continue
			var a := int(bracket_match.get("a", -1))
			var b := int(bracket_match.get("b", -1))
			var loser := -1
			if winner == a:
				loser = b
			elif winner == b:
				loser = a
			else:
				continue
			if loser < 0 or loser >= entrants.size():
				continue
			var entrant := entrants[loser]
			if entrant == null or entrant.is_player or entrant.team == null:
				continue
			if not teams.has(entrant.team):
				teams.append(entrant.team)
	return teams


## 玩家固定占据的签位；赛事首位签位为玩家，因此为 0。
func _player_slot() -> int:
	for slot in range(entrants.size()):
		if entrants[slot].is_player:
			return slot
	return -1


func _build_empty_matches() -> Array:
	var new_matches: Array = []
	for round_index in range(ROUND_COUNT):
		var match_count := ENTRANT_COUNT >> (round_index + 1)
		var round_matches: Array = []
		for match_index in range(match_count):
			var bracket_match := {"a": -1, "b": -1, "winner": -1}
			if round_index == 0:
				bracket_match["a"] = match_index * 2
				bracket_match["b"] = match_index * 2 + 1
			round_matches.append(bracket_match)
		new_matches.append(round_matches)
	return new_matches


func _find_unplayed_player_match(round_index: int) -> int:
	if round_index < 0 or round_index >= _matches.size():
		return -1
	var player_slot := _player_slot()
	var round_matches: Array = _matches[round_index]
	for match_index in range(round_matches.size()):
		var bracket_match: Dictionary = round_matches[match_index]
		if int(bracket_match["winner"]) >= 0:
			continue
		if int(bracket_match["a"]) == player_slot or int(bracket_match["b"]) == player_slot:
			return match_index
	return -1


func _other_slot(bracket_match: Dictionary, slot: int) -> int:
	if int(bracket_match["a"]) == slot:
		return int(bracket_match["b"])
	if int(bracket_match["b"]) == slot:
		return int(bracket_match["a"])
	return -1


func _resolve_unplayed_matches(round_index: int) -> void:
	var round_matches: Array = _matches[round_index]
	for bracket_match in round_matches:
		if int(bracket_match["winner"]) >= 0:
			continue
		var slot_a := int(bracket_match["a"])
		var slot_b := int(bracket_match["b"])
		if slot_a < 0 or slot_b < 0:
			continue
		# 其他对局随机决出胜者，不再按种子强度（D-213）。
		bracket_match["winner"] = slot_a if _rng.randi_range(0, 1) == 0 else slot_b


func _feed_next_round(round_index: int) -> void:
	if round_index < 0 or round_index >= ROUND_COUNT - 1:
		return
	var current_matches: Array = _matches[round_index]
	var next_matches: Array = _matches[round_index + 1]
	for match_index in range(next_matches.size()):
		var next_match: Dictionary = next_matches[match_index]
		next_match["a"] = int(current_matches[match_index * 2]["winner"])
		next_match["b"] = int(current_matches[match_index * 2 + 1]["winner"])
		next_match["winner"] = -1
