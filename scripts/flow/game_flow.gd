extends Node

## 游戏流程骨架：
## 主界面 → 角色选择 → 16 队淘汰赛对阵表 → 比赛准备 → 比赛 → 结算 → 对阵表 → …
## 止步或夺冠后本次 Run 结束，点击“开始新赛事”回到角色选择。
##
## 只负责界面切换，以及比赛场景的挂载与回收；比分、结束判定等比赛内规则由 match 负责。
## 界面挂在 Main.UILayer，比赛根节点挂在 Main.World。

const MAIN_SCENE: PackedScene = preload("res://scenes/core/main.tscn")
const MAIN_MENU_SCENE: PackedScene = preload("res://scenes/flow/main_menu.tscn")
const CHARACTER_SELECT_SCENE: PackedScene = preload("res://scenes/flow/character_select.tscn")
const MATCH_PREPARE_SCENE: PackedScene = preload("res://scenes/flow/match_prepare.tscn")
const MATCH_RESULT_SCENE: PackedScene = preload("res://scenes/flow/match_result.tscn")
const TOURNAMENT_BRACKET_SCENE: PackedScene = preload("res://scenes/flow/tournament_bracket.tscn")
const PITCH_SCENE: PackedScene = preload("res://scenes/match/pitch.tscn")

## 角色模板表；选角与 Run 生成共用同一份只读数据。
const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")

## 地图预设表；每场准备前按 Run 种子随机选一张。
const MAP_TABLE: MapTable = preload("res://scenes/match/map_table.tres")

## 预设队伍表；赛事各对手席位从中按预置种子引用队伍。
const TEAM_TABLE: TeamTable = preload("res://scenes/match/team_table.tres")

## 由本流程在运行时实例化的框架外壳。
var _main

## 当前显示的流程界面；同一时刻只保留一个。
var _screen: Node

## 当前运行中的球场；没有比赛时为 null。
var _pitch: Pitch

## 当前 Run 数据；选角确认后创建。
var _run: RunState

## 当前场地图；每次进入准备阶段重新随机选定。
var _current_map: MapPreset

## 当前场对手队伍；由赛事当前轮的对手席位确定。
var _current_enemy_team: TeamPreset

## 当前场对应的赛事轮次；开赛前记录，用于拒绝重复的赛果回调。
var _current_round_index: int = -1

## 进入比赛前保存的窗口内容缩放设置；离开比赛时还原，不影响其他流程界面。
var _saved_content_scale_mode := Window.CONTENT_SCALE_MODE_DISABLED
var _saved_content_scale_aspect := Window.CONTENT_SCALE_ASPECT_KEEP
var _saved_content_scale_size := Vector2i.ZERO
var _saved_content_scale_factor := 1.0
var _match_content_scale_applied := false


func _ready() -> void:
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	_main.set_shell_visible(false)
	_show_main_menu()


func _show_main_menu() -> void:
	_show_screen(MAIN_MENU_SCENE, _on_main_menu_advanced)


func _show_character_select() -> void:
	_show_screen(CHARACTER_SELECT_SCENE, _on_character_select_confirmed, "confirmed")


## 显示当前届赛事对阵表；未结束时进入当前轮准备，结束后按钮开始新赛事。
func _show_tournament_bracket() -> void:
	if _run == null or _run.tournament == null:
		push_error("无法显示对阵表：Run 或赛事尚未创建。")
		return
	_show_screen(TOURNAMENT_BRACKET_SCENE, _on_tournament_bracket_advanced)
	_screen.call("show_tournament", _run.tournament)


func _on_tournament_bracket_advanced() -> void:
	if _run == null or _run.tournament == null:
		return
	if _run.tournament.is_finished:
		_run = null
		_current_map = null
		_current_enemy_team = null
		_current_round_index = -1
		_show_character_select()
		return
	_show_match_prepare()


func _show_match_prepare() -> void:
	if _run == null or _run.tournament == null or _run.tournament.is_finished:
		push_error("无法进入比赛准备：当前没有可进行的赛事对局。")
		return
	_current_map = _roll_next_match_map()
	_current_enemy_team = _run.tournament.get_player_opponent_team()
	_show_screen(MATCH_PREPARE_SCENE, _start_match)
	if _run != null:
		var enemy_text := _describe_tournament_opponent()
		_screen.call("show_run", _run, _current_map, _current_enemy_team, enemy_text)


## 用 Run 的独立地图随机流从指定地图池抽取下一场地图；未指定池时退回全部地图。
## 不消耗队伍生成流。
func _roll_next_match_map() -> MapPreset:
	if _run == null or MAP_TABLE == null or MAP_TABLE.maps.is_empty():
		push_error("无法选择地图：Run 未创建或地图表为空。")
		return null

	var candidates := MAP_TABLE.get_maps_by_tag(_run.map_pool_tag)
	if candidates.is_empty():
		if _run.map_pool_tag == &"":
			push_error("无法选择地图：地图表为空。")
		else:
			push_error("无法选择地图：地图池 %s 为空。" % String(_run.map_pool_tag))
		return null

	var index := _run.roll_next_map_index(candidates.size())
	if index < 0 or index >= candidates.size():
		return null
	return candidates[index]


## 准备界面显示的对手摘要：当前轮次、种子序号、队伍名 + 按槽位顺序的成员角色名。
func _describe_tournament_opponent() -> String:
	if _run == null or _run.tournament == null:
		return "—"
	var opponent := _run.tournament.get_player_opponent()
	if opponent == null or opponent.team == null:
		return "—"

	var names := PackedStringArray()
	for character_id in opponent.team.character_ids:
		var template := CHARACTER_TABLE.get_by_id(character_id)
		names.append(template.name if template != null else String(character_id))
	return "%s · %d号种子 %s（%s）" % [
		_run.tournament.get_current_round_name(),
		opponent.seed,
		opponent.display_name,
		"、".join(names),
	]


func _show_match_result(
	experience_entries: Array[Dictionary],
	player_stats: Array[Dictionary],
	match_score: Vector2i,
	tournament_text: String
) -> void:
	_show_screen(MATCH_RESULT_SCENE, _show_tournament_bracket)
	_screen.call(
		"show_summary", experience_entries, player_stats, match_score.x, match_score.y, tournament_text
	)


## 换屏：清掉上一屏，把新界面挂到 Main.UILayer，并连接它的推进信号。
func _show_screen(scene: PackedScene, handler: Callable, signal_name: StringName = &"advanced") -> void:
	_clear_screen()
	_screen = scene.instantiate()
	_main.mount_ui(_screen)
	_screen.connect(signal_name, handler)


## 开新一场：先清掉上一场，再实例化全新球场，比分从零开始。
func _start_match() -> void:
	_clear_screen()
	_clear_pitch()
	_apply_match_content_scale()
	_current_round_index = _run.tournament.current_round
	_pitch = PITCH_SCENE.instantiate()
	# 挂载前把本轮 Run 与当前场地图交给球场，让重生点与地形按配置生成。
	_pitch.configure_run(_run)
	_pitch.configure_map(_current_map)
	_pitch.configure_opponent_team(_current_enemy_team)
	_main.mount_world(_pitch)
	_pitch.connect("match_finished", _on_match_finished)


func _on_match_finished() -> void:
	# 先读取本场经验、选手数据与比分，再释放球场；结算界面只展示本场结果。
	var experience_entries: Array[Dictionary] = []
	var player_stats: Array[Dictionary] = []
	var match_score := Vector2i.ZERO
	if _pitch != null and is_instance_valid(_pitch):
		experience_entries = _pitch.get_match_experience_summary()
		player_stats = _pitch.get_match_player_stats()
		match_score = _pitch.get_match_score()
	var tournament_text := ""
	if _run != null and _run.tournament != null:
		tournament_text = _run.record_tournament_result(
			match_score.x, match_score.y, _current_round_index
		)
	_clear_pitch()
	_show_match_result(experience_entries, player_stats, match_score, tournament_text)


func _on_main_menu_advanced() -> void:
	_show_character_select()


## 选角确认：按种子创建 Run，生成玩家本人与四名随机队友，创建 16 队赛事并显示对阵表。
func _on_character_select_confirmed(character_id: StringName, seed_text: String) -> void:
	var run := RunState.new()
	if not run.start_new_run(_resolve_seed(seed_text), character_id, CHARACTER_TABLE):
		push_error("无法创建 Run：角色或角色池不合法。")
		return
	var player_label := "你"
	if not run.roster.is_empty():
		player_label = "你（%s）" % run.roster[0].display_name
	if not run.start_tournament(TEAM_TABLE, player_label):
		push_error("无法创建赛事：预设队伍不足或种子配置不合法。")
		return

	_run = run
	_show_tournament_bracket()


## 种子文本转整数：留空时用全局随机生成；数字直接使用；其他文本按哈希固定映射。
func _resolve_seed(seed_text: String) -> int:
	if seed_text.is_empty():
		return randi()
	if seed_text.is_valid_int():
		return seed_text.to_int()
	return int(seed_text.hash())


func _clear_screen() -> void:
	if _screen == null:
		return

	if is_instance_valid(_screen):
		var parent: Node = _screen.get_parent()
		if parent != null:
			parent.remove_child(_screen)
		_screen.queue_free()
	_screen = null


func _clear_pitch() -> void:
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.queue_free()
	_pitch = null
	_restore_match_content_scale()


## 比赛期间按基准视口等比缩放整幅画面：窗口拉大时球场与 HUD 一起放大，比例不符时留边。
func _apply_match_content_scale() -> void:
	if _match_content_scale_applied:
		return
	var window := get_window()
	if window == null:
		return
	_saved_content_scale_mode = window.content_scale_mode
	_saved_content_scale_aspect = window.content_scale_aspect
	_saved_content_scale_size = window.content_scale_size
	_saved_content_scale_factor = window.content_scale_factor
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	window.content_scale_size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width")),
		int(ProjectSettings.get_setting("display/window/size/viewport_height")))
	window.content_scale_factor = 1.0
	_match_content_scale_applied = true


## 离开比赛时还原进入比赛前的窗口内容缩放设置。
func _restore_match_content_scale() -> void:
	if not _match_content_scale_applied:
		return
	_match_content_scale_applied = false
	var window := get_window()
	if window == null or not is_instance_valid(window):
		return
	window.content_scale_mode = _saved_content_scale_mode
	window.content_scale_aspect = _saved_content_scale_aspect
	window.content_scale_size = _saved_content_scale_size
	window.content_scale_factor = _saved_content_scale_factor
