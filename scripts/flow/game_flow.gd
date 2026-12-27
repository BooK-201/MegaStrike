extends Node

## 游戏流程骨架：
## 主界面 → 角色选择 → 基地 → 比赛准备 → 比赛 → 结算 → 基地 → …
## 基地含“队伍”与“赛程表”面板：训练队员、查看其他队伍并开赛；止步或夺冠后在赛程表开始新赛事回到角色选择。
##
## 只负责界面切换，以及比赛场景的挂载与回收；比分、结束判定等比赛内规则由 match 负责；
## 奖金结算与训练规则由 run 负责。界面挂在 Main.UILayer，比赛根节点挂在 Main.World。

enum FlowPhase { SCREEN, PREPARE, STARTING, PLAYING, PAUSING, PAUSED, RESUMING, TRAINING_GROUND }

## 最小窗口尺寸：只用于防止窗口被缩到看不见，远小于基准视口；小于基准时画面仍按连续比例缩小。
const MIN_WINDOW_SIZE := Vector2i(320, 240)

## 训练场使用的基础球场 id。
const TRAINING_GROUND_MAP_ID: StringName = &"standard"

const MAIN_SCENE: PackedScene = preload("res://scenes/core/main.tscn")
const MAIN_MENU_SCENE: PackedScene = preload("res://scenes/flow/main_menu.tscn")
const CHARACTER_SELECT_SCENE: PackedScene = preload("res://scenes/flow/character_select.tscn")
const MATCH_PREPARE_SCENE: PackedScene = preload("res://scenes/flow/match_prepare.tscn")
const MATCH_RESULT_SCENE: PackedScene = preload("res://scenes/flow/match_result.tscn")
const CHAMPION_SUMMARY_SCENE: PackedScene = preload("res://scenes/flow/champion_summary.tscn")
const TRAINING_GROUND_SCENE: PackedScene = preload("res://scenes/flow/training_ground.tscn")
const BASE_SCENE: PackedScene = preload("res://scenes/meta/base.tscn")
const PITCH_SCENE: PackedScene = preload("res://scenes/match/pitch.tscn")

## 角色模板表；选角与 Run 生成共用同一份只读数据。
const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")

## 角色池表；开局候选、队友与招募稀有度权重共用。
const CHARACTER_POOL_TABLE: CharacterPoolTable = preload("res://scenes/match/character_pool_table.tres")

## 技能表；基地学习技能时用于校验技能与显示说明。
const SKILL_TABLE: SkillTable = preload("res://scenes/match/skill_table.tres")

## 地图预设表；每场准备前按 Run 种子随机选一张。
const MAP_TABLE: MapTable = preload("res://scenes/match/map_table.tres")

## 地图池表；每轮按 RunState.ROUND_MAP_POOL_IDS 对应的地图池成员与权重选图。
const MAP_POOL_TABLE: MapPoolTable = preload("res://scenes/match/map_pool_table.tres")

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

## 当前场对手的赛事种子序号；0 表示无赛事来源，由 flow 交给 match 解析 AI 能力修正。
var _current_enemy_seed := 0

## 当前场对应的赛事轮次；开赛前记录，用于拒绝重复的赛果回调。
var _current_round_index: int = -1

## 本次结算是否以夺冠结束；为真时结算界面主动作先进入冠军总结页面（D-222）。
var _result_is_champion: bool = false

## 进入比赛前保存的窗口内容缩放设置；离开比赛时还原进入前设置（全局默认 canvas_items + expand）。
var _saved_content_scale_mode := Window.CONTENT_SCALE_MODE_DISABLED
var _saved_content_scale_aspect := Window.CONTENT_SCALE_ASPECT_EXPAND
var _saved_content_scale_size := Vector2i.ZERO
var _saved_content_scale_factor := 1.0
var _match_content_scale_applied := false

## 当前流程阶段；用于锁定转场与只允许正常比赛阶段响应 Esc 暂停。
var _phase: FlowPhase = FlowPhase.SCREEN
## 转场双方完成标记；分别等到 UI、相机与首次开球都完成后再推进阶段。
var _start_ui_done := false
var _start_pitch_done := false
var _pause_ui_done := false
var _pause_camera_done := false
var _resume_ui_done := false
var _resume_camera_done := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_apply_window_scaling()
	_apply_min_window_size()
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	_main.set_shell_visible(false)
	_show_main_menu()


func _exit_tree() -> void:
	if get_tree() != null:
		get_tree().paused = false


## 运行时显式应用全局连续缩放：若 project.godot 被编辑器或并行任务改回固定比例，仍保持 D-198 的窗口规则。
func _apply_window_scaling() -> void:
	var window := get_window()
	if window == null:
		return
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.content_scale_size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width", 960)),
		int(ProjectSettings.get_setting("display/window/size/viewport_height", 640)))
	window.content_scale_factor = 1.0


## 限制最小窗口尺寸，防止窗口被拖到几乎看不见；不改变内容缩放规则。
func _apply_min_window_size() -> void:
	var window := get_window()
	if window != null:
		window.min_size = MIN_WINDOW_SIZE


## 正式比赛正常进行阶段按 Esc 暂停，暂停只读界面按 Esc 继续；训练场 Esc 由训练场覆盖层接管（打开/关闭设置面板）；其他阶段不响应。
func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return
	if _phase == FlowPhase.PLAYING:
		if _begin_pause():
			get_viewport().set_input_as_handled()
	elif _phase == FlowPhase.PAUSED:
		if _begin_resume():
			get_viewport().set_input_as_handled()


func _show_main_menu() -> void:
	_show_screen(MAIN_MENU_SCENE, _on_main_menu_advanced)


func _show_character_select() -> void:
	_show_screen(CHARACTER_SELECT_SCENE, _on_character_select_confirmed, "confirmed")


## 显示基地界面；由基地请求开始当前轮比赛，或赛事结束后开始新赛事。
func _show_base() -> void:
	if _run == null or _run.tournament == null:
		push_error("无法显示基地：Run 或赛事尚未创建。")
		return
	_clear_screen()
	_screen = BASE_SCENE.instantiate()
	_main.mount_ui(_screen)
	_screen.connect("start_match_requested", _on_base_start_match_requested)
	_screen.connect("new_tournament_requested", _on_base_new_tournament_requested)
	_screen.connect("training_ground_requested", _on_base_training_ground_requested)
	_phase = FlowPhase.SCREEN
	_screen.call("show_run", _run, CHARACTER_TABLE, SKILL_TABLE)


func _on_base_start_match_requested() -> void:
	if _run == null or _run.tournament == null or _run.tournament.is_finished:
		return
	_show_match_prepare()


## 基地训练场：不选人、不进入赛前准备，直接挂载只含玩家与球的基础球场，不改变赛事与地图流。
func _on_base_training_ground_requested() -> void:
	if _run == null:
		return
	_show_training_ground()


func _show_training_ground() -> void:
	if _run == null:
		push_error("无法进入训练场：Run 尚未创建。")
		return
	var map_preset: MapPreset = MAP_TABLE.get_by_id(TRAINING_GROUND_MAP_ID) if MAP_TABLE != null else null
	if map_preset == null:
		push_error("无法进入训练场：地图表中缺少基础球场 %s。" % String(TRAINING_GROUND_MAP_ID))
		_show_base()
		return
	_clear_screen()
	_clear_pitch()
	_apply_match_content_scale()
	_pitch = PITCH_SCENE.instantiate()
	_pitch.configure_training_ground(_run)
	_pitch.configure_map(map_preset)
	_pitch.process_mode = Node.PROCESS_MODE_PAUSABLE
	_main.mount_world(_pitch)
	_show_screen(TRAINING_GROUND_SCENE, _on_training_ground_exit_requested, "exit_requested")
	if _screen != null:
		_screen.connect("infinite_cooldown_changed", _on_training_ground_infinite_cooldown_changed)
	_phase = FlowPhase.TRAINING_GROUND


func _on_training_ground_exit_requested() -> void:
	_leave_training_ground()


func _on_training_ground_infinite_cooldown_changed(enabled: bool) -> void:
	if _pitch == null or not is_instance_valid(_pitch):
		return
	_pitch.set_training_ground_infinite_cooldown(enabled)


## 离开训练场：回收球场、还原窗口内容缩放并回到基地入口；不在训练场阶段时返回 false。
func _leave_training_ground() -> bool:
	if _phase != FlowPhase.TRAINING_GROUND:
		return false
	_clear_pitch()
	_show_base()
	return true


func _on_base_new_tournament_requested() -> void:
	if _run == null or _run.tournament == null or not _run.tournament.is_finished:
		return
	_clear_pitch()
	_run = null
	_current_map = null
	_current_enemy_team = null
	_current_enemy_seed = 0
	_current_round_index = -1
	_show_character_select()


func _show_match_prepare() -> void:
	if _run == null or _run.tournament == null or _run.tournament.is_finished:
		push_error("无法进入比赛准备：当前没有可进行的赛事对局。")
		return
	_current_map = _roll_next_match_map(_run.tournament.current_round)
	_current_enemy_team = _run.tournament.get_player_opponent_team()
	_current_enemy_seed = _run.tournament.get_player_opponent_seed()
	_clear_screen()
	_clear_pitch()
	# 进入真实球场预览时就启用比赛内容缩放，避免点击开始时整幅画面突然改变尺寸。
	_apply_match_content_scale()
	_current_round_index = -1
	_pitch = PITCH_SCENE.instantiate()
	_pitch.configure_run(_run)
	_pitch.configure_map(_current_map)
	_pitch.configure_opponent_team(_current_enemy_team)
	_pitch.configure_opponent_seed(_current_enemy_seed)
	_pitch.configure_match_preview(true)
	_pitch.process_mode = Node.PROCESS_MODE_PAUSABLE
	_main.mount_world(_pitch)
	_pitch.connect("match_finished", _on_match_finished)
	_pitch.connect("match_started", _on_pitch_match_started)

	_show_screen(MATCH_PREPARE_SCENE, _on_prepare_advanced)
	if _screen != null:
		_screen.connect("start_transition_finished", _on_start_ui_transition_finished)
		_screen.connect("pause_transition_finished", _on_pause_ui_transition_finished)
		_screen.connect("resume_transition_finished", _on_resume_ui_transition_finished)
		var stage_text := _current_stage_name()
		_screen.call("show_run", _run, _current_map, _current_enemy_team, stage_text, _pitch)
	_phase = FlowPhase.PREPARE


## 用 Run 的独立地图随机流按当前赛事轮次抽取下一场地图。
## 每轮使用 RunState.ROUND_MAP_POOL_IDS 指定的显式地图池（第一轮 pool_1 … 第四轮 pool_4），按池条目权重抽取；
## 轮次没有对应池时退回 map_pool_tag 标签池，再为空时退回全部地图；不消耗队伍生成流。
func _roll_next_match_map(round_index: int) -> MapPreset:
	if _run == null or MAP_TABLE == null or MAP_TABLE.maps.is_empty():
		push_error("无法选择地图：Run 未创建或地图表为空。")
		return null

	var pool_id := _run.get_round_map_pool_id(round_index)
	if pool_id != &"":
		if MAP_POOL_TABLE == null or MAP_POOL_TABLE.get_pool(pool_id) == null:
			push_error("无法选择地图：第 %d 轮地图池 %s 不存在。" % [round_index + 1, String(pool_id)])
			return null
		var pool_map := _run.roll_next_map_from_pool(MAP_POOL_TABLE, MAP_TABLE, pool_id)
		if pool_map == null:
			push_error(
				"无法选择地图：第 %d 轮地图池 %s 为空或没有正权重地图。"
				% [round_index + 1, String(pool_id)]
			)
		return pool_map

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


## 准备界面顶栏显示的当前比赛阶段名。
func _current_stage_name() -> String:
	if _run == null or _run.tournament == null:
		return "—"
	return _run.tournament.get_current_round_name()


func _show_match_result(
	experience_entries: Array[Dictionary],
	player_stats: Array[Dictionary],
	match_score: Vector2i,
	tournament_text: String,
	can_retry: bool = false,
	is_champion: bool = false
) -> void:
	_result_is_champion = is_champion
	_show_screen(MATCH_RESULT_SCENE, _on_match_result_advanced)
	if _screen == null:
		return
	if _screen.has_signal("retry_requested"):
		_screen.connect("retry_requested", _on_match_result_retry_requested)
	var next_button_text := "前往基地"
	if is_champion:
		next_button_text = "查看冠军总结"
	elif can_retry:
		next_button_text = "接受失败"
	_screen.call(
		"show_summary", experience_entries, player_stats, match_score.x, match_score.y,
		tournament_text, can_retry, next_button_text
	)


## 结算界面主动作：夺冠时先进入冠军总结页面，其余情况（晋级或接受失败）返回基地。
func _on_match_result_advanced() -> void:
	if _result_is_champion:
		_result_is_champion = false
		_show_champion_summary()
		return
	_show_base()


## 失败后选择重新挑战：恢复本轮赛事并发放补贴（D-222），回到基地后可重新准备这一轮。
func _on_match_result_retry_requested() -> void:
	if _run == null or not _run.retry_failed_round():
		push_error("无法重新挑战：当前没有可恢复的失败轮次。")
		return
	_result_is_champion = false
	_show_base()


## 夺冠后的独立冠军总结页面：显示“我们是冠军！”与队员全局统计，按钮返回基地。
func _show_champion_summary() -> void:
	_show_screen(CHAMPION_SUMMARY_SCENE, _show_base)
	if _screen != null:
		_screen.call("show_summary", _run)


## 换屏：清掉上一屏，把新界面挂到 Main.UILayer，并连接它的推进信号。
func _show_screen(scene: PackedScene, handler: Callable, signal_name: StringName = &"advanced") -> void:
	_clear_screen()
	_screen = scene.instantiate()
	_main.mount_ui(_screen)
	_screen.connect(signal_name, handler)
	_phase = FlowPhase.SCREEN


## 点击准备界面的开始/继续按钮：按当前阶段分派，转场期间直接忽略。
func _on_prepare_advanced() -> void:
	if _phase == FlowPhase.PREPARE:
		_start_match()
	elif _phase == FlowPhase.PAUSED:
		_begin_resume()


## 开赛：锁定阵容并让常驻球场开始唯一一次开场倒计时与推近；不重建或释放球场。
func _start_match() -> void:
	if _phase != FlowPhase.PREPARE:
		return
	if _run == null or _run.tournament == null:
		return
	if _pitch == null or not is_instance_valid(_pitch) or _screen == null:
		return
	if not _pitch.start_match_from_preview():
		push_error("无法开始比赛：球场未处于预览模式或已经开赛。")
		return
	_phase = FlowPhase.STARTING
	_start_ui_done = false
	_start_pitch_done = false
	_current_round_index = _run.tournament.current_round
	_screen.call("play_match_start_transition")


func _on_start_ui_transition_finished() -> void:
	if _phase != FlowPhase.STARTING:
		return
	_start_ui_done = true
	_finish_start_transition_if_ready()


func _on_pitch_match_started() -> void:
	if _phase != FlowPhase.STARTING:
		return
	_start_pitch_done = true
	_finish_start_transition_if_ready()


func _finish_start_transition_if_ready() -> void:
	if _start_ui_done and _start_pitch_done:
		_phase = FlowPhase.PLAYING


## 正常比赛阶段按 Esc：先冻结完整模拟，再让相机拉远、赛前 UI 以只读暂停模式滑入。
func _begin_pause() -> bool:
	if _phase != FlowPhase.PLAYING:
		return false
	if _pitch == null or not is_instance_valid(_pitch) or _screen == null:
		return false
	if get_tree() == null or get_tree().paused:
		return false
	if not _pitch.begin_pause_state():
		return false
	_phase = FlowPhase.PAUSING
	_pause_ui_done = false
	_pause_camera_done = false
	get_tree().paused = true
	_screen.call("enter_pause_mode")
	_pitch.play_pause_camera_transition(_on_pause_camera_transition_finished)
	return true


func _on_pause_ui_transition_finished() -> void:
	if _phase != FlowPhase.PAUSING:
		return
	_pause_ui_done = true
	_finish_pause_transition_if_ready()


func _on_pause_camera_transition_finished() -> void:
	if _phase != FlowPhase.PAUSING:
		return
	_pause_camera_done = true
	_finish_pause_transition_if_ready()


func _finish_pause_transition_if_ready() -> void:
	if not (_pause_ui_done and _pause_camera_done):
		return
	_phase = FlowPhase.PAUSED
	if _screen != null:
		_screen.call("finish_pause_transition")


## 暂停中点击“继续比赛”或再次按 Esc：侧栏滑出、相机回到正常取景，转场完成后直接解除暂停。
func _begin_resume() -> bool:
	if _phase != FlowPhase.PAUSED:
		return false
	if _pitch == null or not is_instance_valid(_pitch) or _screen == null:
		return false
	if get_tree() == null or not get_tree().paused:
		return false
	_phase = FlowPhase.RESUMING
	_resume_ui_done = false
	_resume_camera_done = false
	_screen.call("play_resume_transition")
	_pitch.resume_from_pause(_on_resume_camera_transition_finished)
	return true


func _on_resume_ui_transition_finished() -> void:
	if _phase != FlowPhase.RESUMING:
		return
	_resume_ui_done = true
	_finish_resume_transition_if_ready()


func _on_resume_camera_transition_finished() -> void:
	if _phase != FlowPhase.RESUMING:
		return
	_resume_camera_done = true
	_finish_resume_transition_if_ready()


func _finish_resume_transition_if_ready() -> void:
	if not (_resume_ui_done and _resume_camera_done):
		return
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.finish_resume_from_pause()
	if get_tree() != null:
		get_tree().paused = false
	_phase = FlowPhase.PLAYING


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
	var can_retry := false
	var is_champion := false
	if _run != null and _run.tournament != null:
		tournament_text = _run.record_tournament_result(
			match_score.x, match_score.y, _current_round_index, player_stats
		)
		if not tournament_text.is_empty():
			# 结束经验已并入队员资料：重新读取摘要以带上最终经验进度，并标记结束经验供结算界面合计。
			if _pitch != null and is_instance_valid(_pitch):
				experience_entries = _pitch.get_match_experience_summary()
			var team_experience := 0
			for entry in experience_entries:
				entry["end_experience"] = _run.last_experience_awarded
				team_experience += (
					int(entry.get("experience_gained", 0))
					+ int(_run.last_experience_awarded)
				)
			tournament_text += "\n奖金+%d，全队经验+%d" % [
				_run.last_prize_awarded, team_experience
			]
			is_champion = _run.tournament.is_player_champion()
			can_retry = _run.can_retry_failed_round()
	_clear_pitch()
	_phase = FlowPhase.SCREEN
	_show_match_result(
		experience_entries, player_stats, match_score, tournament_text, can_retry, is_champion
	)


func _on_main_menu_advanced() -> void:
	_show_character_select()


## 选角确认：按种子创建 Run，生成玩家本人与三名初始池队友，创建 16 队赛事并进入基地。
func _on_character_select_confirmed(character_id: StringName, seed_text: String) -> void:
	var run := RunState.new()
	if not run.start_new_run(
		_resolve_seed(seed_text), character_id, CHARACTER_TABLE, CHARACTER_POOL_TABLE
	):
		push_error("无法创建 Run：角色或初始池不合法。")
		if _screen != null and is_instance_valid(_screen) and _screen.has_method("show_error"):
			_screen.call("show_error", "无法创建 Run：请检查初始角色池成员、权重与角色模板引用。")
		return
	var player_label := "玩家队"
	if not run.roster.is_empty() and not run.roster[0].display_name.strip_edges().is_empty():
		player_label = "%s队" % run.roster[0].display_name.strip_edges()
	if not run.start_tournament(TEAM_TABLE, player_label):
		push_error("无法创建赛事：预设队伍表为空或签位配置不合法。")
		return

	_run = run
	_show_base()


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
	if get_tree() != null and get_tree().paused:
		get_tree().paused = false
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.queue_free()
	_pitch = null
	_restore_match_content_scale()


## 比赛期间按基准视口连续缩放整幅画面：整体变大时球场与 HUD 一起放大，只拉宽/拉高时保留原 UI 大小并扩展可见范围。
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
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.content_scale_size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width")),
		int(ProjectSettings.get_setting("display/window/size/viewport_height")))
	window.content_scale_factor = 1.0
	_match_content_scale_applied = true
	_notify_pitch_view_mapping_changed()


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
	_notify_pitch_view_mapping_changed()


## 窗口内容缩放变化后通知当前球场刷新投影映射；镜头仍由 Pitch 自主调度。
func _notify_pitch_view_mapping_changed() -> void:
	if _pitch == null or not is_instance_valid(_pitch):
		return
	if _pitch.is_queued_for_deletion() or not _pitch.is_node_ready():
		return
	if _pitch.has_method("notify_view_mapping_changed"):
		_pitch.call("notify_view_mapping_changed")
