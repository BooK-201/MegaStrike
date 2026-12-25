class_name TournamentState
extends RefCounted

## 单届 16 队单败淘汰赛的唯一可信数据源。
##
## 首版只有玩家所在的比赛由 match 真实进行；同轮其他对局在玩家比赛结算后
## 按预置种子强度自动结算（种子序号较小者晋级）。赛事只保存对阵、胜者、当前轮次
## 与玩家终局，不保存金币、球员或比赛内数据。

const ROUND_COUNT: int = 4
const ENTRANT_COUNT: int = 16
const ROUND_NAMES: Array[String] = ["16强赛", "8强赛", "4强赛", "决赛"]
const ROUND_COLUMN_NAMES: Array[String] = ["16强", "8强", "4强", "决赛"]
const ROUND_WIN_TEXT: Array[String] = ["晋级8强", "晋级4强", "晋级决赛", "夺冠"]
const ROUND_LOSS_TEXT: Array[String] = ["止步16强", "止步8强", "止步4强", "亚军"]

## 16 个签位的种子顺序；首轮相邻两签交手，之后相邻两场胜者合并。
## 玩家固定为 1 号种子且在首位，因此其余对局都按种子强度结算时，
## 玩家依次面对 16、8、4、2 号种子。
const BRACKET_SEED_ORDER: Array[int] = [1, 16, 8, 9, 5, 12, 4, 13, 6, 11, 3, 14, 7, 10, 2, 15]

## 种子序号（1 开始）对应的预设队伍资源路径；1 号种子固定是玩家，不读取预设队伍。
## 按资源路径认队而不是按可编辑的 id：在试验场修改队伍 id 不会改变签表，也不会找不到预设队伍。
const SEED_TEAM_PATHS: Array[String] = [
	"", "",
	"res://scenes/match/teams/team_slime.tres",
	"res://scenes/match/teams/team_hammer.tres",
	"res://scenes/match/teams/team_grey_rats.tres",
	"res://scenes/match/teams/team_slime.tres",
	"res://scenes/match/teams/team_hammer.tres",
	"res://scenes/match/teams/team_grey_rats.tres",
	"res://scenes/match/teams/team_circus.tres",
	"res://scenes/match/teams/team_allround.tres",
	"res://scenes/match/teams/team_iron_wall.tres",
	"res://scenes/match/teams/team_gale.tres",
	"res://scenes/match/teams/team_blaze.tres",
	"res://scenes/match/teams/team_allround.tres",
	"res://scenes/match/teams/team_iron_wall.tres",
	"res://scenes/match/teams/team_gale.tres",
	"res://scenes/match/teams/team_gale.tres",
]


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
## player_label 为对阵表中玩家席位的显示名。
func start(team_table: TeamTable, player_label: String = "你") -> bool:
	if team_table == null:
		push_error("TournamentState：缺少预设队伍表。")
		return false
	if team_table.teams.is_empty():
		push_error("TournamentState：预设队伍表为空。")
		return false
	if BRACKET_SEED_ORDER.size() != ENTRANT_COUNT or SEED_TEAM_PATHS.size() != ENTRANT_COUNT + 1:
		push_error("TournamentState：赛事种子配置数量不完整。")
		return false

	var clean_player_label := player_label.strip_edges()
	if clean_player_label.is_empty():
		clean_player_label = "你"

	# 先在局部变量中构建完整赛事，成功后再整体提交。
	var new_entrants: Array[Entrant] = []
	for slot in range(ENTRANT_COUNT):
		var seed_number := BRACKET_SEED_ORDER[slot]
		var entrant := Entrant.new()
		entrant.seed = seed_number
		entrant.is_player = seed_number == 1
		if entrant.is_player:
			entrant.display_name = clean_player_label
		else:
			var team_path := SEED_TEAM_PATHS[seed_number]
			var team := _find_team_by_resource_path(team_table, team_path)
			if team == null:
				push_error("TournamentState：赛事种子 %d 号找不到预设队伍文件 %s。" % [seed_number, team_path])
				return false
			entrant.team = team
			entrant.display_name = team.display_name
		new_entrants.append(entrant)

	var new_matches: Array = _build_empty_matches()
	entrants = new_entrants
	_matches = new_matches
	current_round = 0
	is_finished = false
	_player_exit_round = -1
	_champion_slot = -1
	_started = true
	return true


func _find_team_by_resource_path(team_table: TeamTable, path: String) -> TeamPreset:
	for team in team_table.teams:
		if team != null and team.resource_path == path:
			return team
	return null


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
	if _champion_slot == _player_slot():
		return "冠军"
	if _player_exit_round >= 0 and _player_exit_round < ROUND_LOSS_TEXT.size():
		return ROUND_LOSS_TEXT[_player_exit_round]
	return "赛事结束"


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


## 某个签位在界面上的显示名；越界或尚未产生时返回“待定”。
func get_entrant_label(slot: int) -> String:
	if slot < 0 or slot >= entrants.size():
		return "待定"
	var entrant := entrants[slot]
	if entrant.is_player:
		return entrant.display_name
	return "%d号种子 · %s" % [entrant.seed, entrant.display_name]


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


## 玩家固定占据的签位；赛事以 1 号种子开头，因此为 0。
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
		# 种子序号越小越强；种子在整届赛事中不重复，因此不会出现并列。
		bracket_match["winner"] = slot_a if entrants[slot_a].seed < entrants[slot_b].seed else slot_b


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
