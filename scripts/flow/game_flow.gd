extends Node

## 游戏流程骨架：
## 主界面 → 角色选择 → 比赛准备 → 比赛 → 结算 → 下一场准备 → …
##
## 只负责界面切换，以及比赛场景的挂载与回收；比分、结束判定等比赛内规则由 match 负责。
## 界面挂在 Main.UILayer，比赛根节点挂在 Main.World。

const MAIN_SCENE: PackedScene = preload("res://scenes/core/main.tscn")
const MAIN_MENU_SCENE: PackedScene = preload("res://scenes/flow/main_menu.tscn")
const CHARACTER_SELECT_SCENE: PackedScene = preload("res://scenes/flow/character_select.tscn")
const MATCH_PREPARE_SCENE: PackedScene = preload("res://scenes/flow/match_prepare.tscn")
const MATCH_RESULT_SCENE: PackedScene = preload("res://scenes/flow/match_result.tscn")
const PITCH_SCENE: PackedScene = preload("res://scenes/match/pitch.tscn")

## 角色模板表；选角与 Run 生成共用同一份只读数据。
const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")

## 地图预设表；每场准备前按 Run 种子随机选一张。
const MAP_TABLE: MapTable = preload("res://scenes/match/map_table.tres")

## 预设队伍表；每场准备前按 Run 种子随机选一支作为对手。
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

## 当前场对手队伍；每次进入准备阶段重新随机选定。
var _current_enemy_team: TeamPreset


func _ready() -> void:
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	_main.set_shell_visible(false)
	_show_main_menu()


func _show_main_menu() -> void:
	_show_screen(MAIN_MENU_SCENE, _on_main_menu_advanced)


func _show_character_select() -> void:
	_show_screen(CHARACTER_SELECT_SCENE, _on_character_select_confirmed, "confirmed")


func _show_match_prepare() -> void:
	_current_map = _roll_next_match_map()
	_current_enemy_team = _roll_next_opponent_team()
	_show_screen(MATCH_PREPARE_SCENE, _start_match)
	if _run != null:
		var enemy_text := _describe_opponent_team(_current_enemy_team)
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


## 用 Run 的独立对手队伍随机流抽取下一场对手；不消耗地图或队伍生成流。
func _roll_next_opponent_team() -> TeamPreset:
	if _run == null or TEAM_TABLE == null or TEAM_TABLE.teams.is_empty():
		push_error("无法选择对手队伍：Run 未创建或队伍表为空。")
		return null
	var index := _run.roll_next_opponent_index(TEAM_TABLE.teams.size())
	if index < 0 or index >= TEAM_TABLE.teams.size():
		return null
	return TEAM_TABLE.teams[index]


## 准备界面显示的对手摘要：队伍名 + 按槽位顺序的成员角色名。
func _describe_opponent_team(team: TeamPreset) -> String:
	if team == null:
		return "—"

	var names := PackedStringArray()
	for character_id in team.character_ids:
		var template := CHARACTER_TABLE.get_by_id(character_id)
		names.append(template.name if template != null else String(character_id))
	return "%s（%s）" % [team.display_name, "、".join(names)]


func _show_match_result(experience_entries: Array[Dictionary]) -> void:
	_show_screen(MATCH_RESULT_SCENE, _show_match_prepare)
	_screen.call("show_summary", experience_entries)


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
	_pitch = PITCH_SCENE.instantiate()
	# 挂载前把本轮 Run 与当前场地图交给球场，让重生点与地形按配置生成。
	_pitch.configure_run(_run)
	_pitch.configure_map(_current_map)
	_pitch.configure_opponent_team(_current_enemy_team)
	_main.mount_world(_pitch)
	_pitch.connect("match_finished", _on_match_finished)


func _on_match_finished() -> void:
	# 先读取本场经验摘要，再释放球场；经验与等级已写回 Run，结算界面只展示本场结果。
	var experience_entries: Array[Dictionary] = []
	if _pitch != null and is_instance_valid(_pitch):
		experience_entries = _pitch.get_match_experience_summary()
	_clear_pitch()
	_show_match_result(experience_entries)


func _on_main_menu_advanced() -> void:
	_show_character_select()


## 选角确认：按种子创建 Run，生成玩家本人与四名随机队友，再进入比赛准备。
func _on_character_select_confirmed(character_id: StringName, seed_text: String) -> void:
	var run := RunState.new()
	if not run.start_new_run(_resolve_seed(seed_text), character_id, CHARACTER_TABLE):
		push_error("无法创建 Run：角色或角色池不合法。")
		return

	_run = run
	_show_match_prepare()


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
