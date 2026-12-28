extends Node

## 作者用 AI 观察场：全 AI 自动对局，可配置地图与双方每个槽位的角色，用于稳定观察 AI 决策。
## 只用于开发观察，不参与正式流程；复用同一个 Pitch 及其规则，不写回 Run 或比赛数据。
## 界面：开局先选对局配置再开始；右侧为“全员数据/单人数据”切换面板，球场自动收进面板左侧，避免被遮住。

const PITCH_SCENE: PackedScene = preload("res://scenes/match/pitch.tscn")
const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")
const MAP_TABLE: MapTable = preload("res://scenes/match/map_table.tres")
const TEAM_TABLE: TeamTable = preload("res://scenes/match/team_table.tres")

## 默认地图、默认对手预设队伍的资源路径；按路径而非可改的 id 认队，改 id 后默认项仍指向同一支队。
const DEFAULT_MAP_ID: StringName = &"standard"
const DEFAULT_OPPONENT_TEAM_PATH := "res://scenes/match/teams/team_allround.tres"

## 可切换的时间倍率循环顺序。
const SPEED_OPTIONS: Array[float] = [1.0, 0.5, 0.25, 2.0]
## 观察面板所在 CanvasLayer 层级（高于球场自带 UI）。
const UI_LAYER := 10
## 右侧观察面板宽度；球场画面只占用其余区域。
const SIDEBAR_WIDTH := 252.0
## 观察视角缩放范围与单步倍率：1.0 为默认取景，向上滚轮拉近，向下滚轮回到默认。
const OBSERVATION_VIEW_ZOOM_MIN := 1.0
const OBSERVATION_VIEW_ZOOM_MAX := 4.0
const OBSERVATION_VIEW_ZOOM_STEP := 1.15
## 右侧数据面板的三种模式。
const DATA_MODE_ALL := 0
const DATA_MODE_SINGLE := 1
const DATA_MODE_PERF := 2
## 性能页低频刷新，避免文本构造本身成为主要开销。
const PERF_REFRESH_INTERVAL_MS := 250
## 自动性能采样的活动 AI 帧数与播放速度；只用于作者命令行采样。
const AUTO_PERF_TICKS := 1800
const AUTO_PERF_SPEED := 2.0
## 技能压力测试使用的中性基础角色（无特质）；找不到时退回角色表首项。
const STRESS_BASE_CHARACTER_ID: StringName = &"chris"
## 单人页性格滑块：与角色模板及 AiController 同一组五轴；范围取控制器的双极上下限，步长固定 0.1。
const PERSONALITY_AXIS_FIELDS := [
	{"key": "aggression", "label": "好斗"},
	{"key": "showmanship", "label": "表现欲"},
	{"key": "teamwork", "label": "团队意识"},
	{"key": "composure", "label": "冷静"},
	{"key": "initiative", "label": "主动性"},
]
const PERSONALITY_STEP := 0.1
## 性格区三列（标签 / 滑块 / 数值）的固定列宽；滑块列吃掉剩余宽度，保证每行长度一致。
const PERSONALITY_LABEL_WIDTH := 56.0
const PERSONALITY_VALUE_WIDTH := 34.0

## 球场所在的世界节点；子节点按暂停状态一起停止。
var _world: Node2D
## 观察界面的根控件；隐藏 UI 时一起隐藏（不隐藏球场自带 HUD）。
var _ui_root: Control
## 隐藏 UI 后仍保留的恢复按钮。
var _show_ui_button: Button
## 当前是否隐藏了观察界面。
var _ui_hidden := false
## 根窗口与进入场景前的内容缩放设置；离开场景时还原。
var _window: Window
var _saved_content_scale_mode := Window.CONTENT_SCALE_MODE_DISABLED
var _saved_content_scale_aspect := Window.CONTENT_SCALE_ASPECT_EXPAND
var _saved_content_scale_size := Vector2i.ZERO
var _saved_content_scale_factor := 1.0
## 观察视角缩放（1.0 为默认取景）与逻辑平面平移偏移；独立于球场存续，重开、隐藏 UI 与窗口尺寸变化后保持。
var _view_zoom := 1.0
var _view_pan := Vector2.ZERO
## 是否正在用 Alt+左键拖动平移视角，以及上一次光标位置。
var _view_panning := false
var _view_pan_last_screen := Vector2.ZERO
## 当前观察用球场；每次重开都会替换。
var _pitch: Pitch
## 是否已经点过“开始”创建第一张球场。
var _started := false
## 角色模板列表；配置界面用它填充槽位选项。
var _characters: Array[CharacterTemplate] = []
## 可用于地图下拉的地图预设列表（非空项，顺序同地图表）。
var _maps: Array[MapPreset] = []
## 当前选定的地图 id；默认标准球场，应用配置或重开时使用。
var _map_id: StringName = DEFAULT_MAP_ID
## 可用于对手预设下拉的队伍列表（非空项）。
var _preset_teams: Array[TeamPreset] = []
## 当前我方三个槽位的角色 id；顺序为门将/玩家位、前锋1、前锋2。
var _own_ids: Array[StringName] = []
## 当前对手三个槽位的角色 id。
var _opponent_ids: Array[StringName] = []
## 我方预设下拉当前选择；0 表示“自定义”，其余为 _preset_teams 下标 + 1。
var _own_preset_index := 0
## 对手预设下拉当前选择；0 表示“自定义”，其余为 _preset_teams 下标 + 1。
var _opponent_preset_index := 0
## 当前时间倍率在 SPEED_OPTIONS 中的下标。
var _speed_index := 0
## 是否正在执行一次单步推进。
var _stepping := false
## 当前对局是否已结束。
var _match_ended := false
## 是否打开了对局配置浮层；初始开局也通过它开始。
var _config_open := false
## 打开配置前是否已暂停；关闭配置时还原。
var _config_was_paused := false
## 正在程序化同步配置控件；此时忽略下拉信号，避免预设与槽位互相触发。
var _syncing_config_controls := false
## 未结束时显示的配置摘要。
var _config_text := ""
## 右侧当前数据模式。
var _data_mode := DATA_MODE_ALL
## 单人模式下当前选中的单位下标。
var _single_index := 0
## 单人下拉当前条目签名；变化时重建条目。
var _single_selector_signature := ""
## 是否在本局启用性能采样；进入性能页或自动采样后保持开启，便于 A/B 观察面板开销。
var _perf_sampling_enabled := false
var _perf_detail_enabled := false
var _last_perf_refresh_ms := 0
var _last_process_us := 0
## 命令行自动采样状态；不参与手动观察流程。
var _auto_perf := false
var _auto_perf_finished := false
var _auto_perf_scenario := "baseline"
var _auto_perf_ui := "perf"
var _auto_perf_ticks := AUTO_PERF_TICKS
## 命令行技能压力测试：单技能（6 个单位都带同一技能）或技能包（最多 12 个栏位分配多个技能）。
var _auto_perf_skill_id := ""
var _auto_perf_skill_pack: Array[StringName] = []
var _stress_character_table: CharacterTable = null
var _header_label: Label
var _pause_button: Button
var _step_button: Button
var _speed_button: Button
var _restart_button: Button
var _config_button: Button
var _hide_ui_button: Button
var _all_mode_button: Button
var _single_mode_button: Button
var _perf_mode_button: Button
var _single_selector: OptionButton
var _perf_tool_row: HBoxContainer
var _copy_report_button: Button
var _perf_detail_button: Button
var _data_label: Label
## 单人页性格滑块区：只在单人数据模式且有选中 AI 时显示。
var _personality_section: VBoxContainer
var _personality_sliders: Dictionary = {}
var _personality_value_labels: Dictionary = {}
## 当前选中 AI 的五轴值；滑块改动后作为一整组写回该控制器，避免拖动时读取整份观测快照。
var _personality_values: Dictionary = {}
var _config_overlay: Control
var _config_title: Label
var _config_note: Label
var _config_apply_button: Button
var _config_cancel_button: Button
var _map_option: OptionButton
var _own_slot_buttons: Array[OptionButton] = []
var _opponent_slot_buttons: Array[OptionButton] = []
var _own_preset_option: OptionButton
var _opponent_preset_option: OptionButton


func _ready() -> void:
	# 观察界面需要暂停时继续响应；Pitch 子树单独设为可暂停，避免一起被固定。
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	_apply_content_scale()
	_load_characters()
	_load_maps()
	_init_default_config()
	_parse_auto_perf_args()
	_world = Node2D.new()
	_world.name = "World"
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	_build_ui()
	var viewport := get_viewport()
	if viewport != null:
		viewport.size_changed.connect(_on_viewport_size_changed)
	# 开局先停在配置浮层，点“开始”后才创建第一张球场；自动采样参数会直接开局。
	_open_config(true)
	if _auto_perf:
		_start_auto_perf()


## 观察界面与球场 HUD 随窗口缩放；保持与全局一致的连续缩放规则（canvas_items + expand），离开时还原。
func _apply_content_scale() -> void:
	_window = get_window()
	if _window == null:
		return
	_saved_content_scale_mode = _window.content_scale_mode
	_saved_content_scale_aspect = _window.content_scale_aspect
	_saved_content_scale_size = _window.content_scale_size
	_saved_content_scale_factor = _window.content_scale_factor
	_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	# 只拉宽/拉高时 UI 与文字大小不变，仅扩展可见范围；整体按基准视口连续缩放。
	_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	_window.content_scale_size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width")),
		int(ProjectSettings.get_setting("display/window/size/viewport_height")))
	_window.content_scale_factor = 1.0


## 还原进入观察场前的窗口内容缩放设置。
func _restore_content_scale() -> void:
	if _window == null or not is_instance_valid(_window):
		return
	_window.content_scale_mode = _saved_content_scale_mode
	_window.content_scale_aspect = _saved_content_scale_aspect
	_window.content_scale_size = _saved_content_scale_size
	_window.content_scale_factor = _saved_content_scale_factor


func _process(_delta: float) -> void:
	var now_us := Time.get_ticks_usec()
	var frame_interval_us := now_us - _last_process_us if _last_process_us > 0 else 0
	_last_process_us = now_us
	var sampler := _get_perf_sampler()
	if (
		sampler != null and _started and not _match_ended
		and not get_tree().paused and not _config_open and frame_interval_us > 0
	):
		sampler.record_frame(frame_interval_us)

	if _auto_perf and not _auto_perf_finished and _started and sampler != null:
		if sampler.get_tick_count() >= _auto_perf_ticks:
			_finish_auto_perf()
			return

	if _ui_hidden or _config_open or not _started:
		return
	if _data_mode == DATA_MODE_PERF:
		var now_ms := Time.get_ticks_msec()
		if now_ms - _last_perf_refresh_ms < PERF_REFRESH_INTERVAL_MS:
			return
		_last_perf_refresh_ms = now_ms

	var panel_started_us := Time.get_ticks_usec() if sampler != null else 0
	_refresh_panels()
	if sampler != null:
		sampler.record_external("observation_panel", Time.get_ticks_usec() - panel_started_us)


## 窗口失去焦点时结束视角拖动，避免松键事件丢失后仍停留在拖动状态。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_end_view_pan()


## 离开场景树时解除暂停并还原窗口缩放设置，避免影响随后运行的场景。
func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null:
		tree.paused = false
	var viewport := get_viewport()
	if viewport != null and viewport.size_changed.is_connected(_on_viewport_size_changed):
		viewport.size_changed.disconnect(_on_viewport_size_changed)
	_restore_content_scale()
	Engine.time_scale = 1.0


## 读取角色模板表与对手预设队伍列表。
func _load_characters() -> void:
	_characters.clear()
	for character in CHARACTER_TABLE.characters:
		if character != null:
			_characters.append(character)
	_preset_teams.clear()
	for team in TEAM_TABLE.teams:
		if team != null:
			_preset_teams.append(team)


## 读取地图预设表，并保证当前地图 id 能在下拉中选中；默认地图缺失时退回第一张地图。
func _load_maps() -> void:
	_maps.clear()
	for map in MAP_TABLE.maps:
		if map != null:
			_maps.append(map)
	if _find_map_index(_map_id) < 0 and not _maps.is_empty():
		_map_id = _maps[0].id


## 初始化默认阵容：我方取角色表前三项，对手使用默认预设队伍；都不依赖可能被改名的 id。
func _init_default_config() -> void:
	_own_ids.clear()
	for index in range(mini(3, _characters.size())):
		_own_ids.append(_characters[index].id)
	_own_preset_index = _find_matching_preset_index(_own_ids)
	_opponent_ids.clear()
	_opponent_preset_index = 0
	var preset_index := _find_preset_index_by_path(DEFAULT_OPPONENT_TEAM_PATH)
	if preset_index >= 0:
		_opponent_ids.assign(_preset_teams[preset_index].character_ids)
		_opponent_preset_index = preset_index + 1
	elif not _preset_teams.is_empty():
		_opponent_ids.assign(_preset_teams[0].character_ids)
		_opponent_preset_index = 1
	else:
		for index in range(mini(3, _characters.size())):
			_opponent_ids.append(_characters[index].id)


func _find_preset_index_by_path(path: String) -> int:
	for index in range(_preset_teams.size()):
		if _preset_teams[index].resource_path == path:
			return index
	return -1


## 查找与当前三个槽位完全一致的预设队伍；没有则返回 0（自定义）。
func _find_matching_preset_index(ids: Array[StringName]) -> int:
	for index in range(_preset_teams.size()):
		var team := _preset_teams[index]
		if team.character_ids.size() != ids.size():
			continue
		var same := true
		for slot in range(ids.size()):
			if team.character_ids[slot] != ids[slot]:
				same = false
				break
		if same:
			return index + 1
	return 0


func _find_map_index(map_id: StringName) -> int:
	for index in range(_maps.size()):
		if _maps[index].id == map_id:
			return index
	return -1


## 创建观察界面：右侧固定面板（控制、数据模式与数据内容）与对局配置浮层。
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "ObservationUI"
	layer.layer = UI_LAYER
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)

	var ui_root := Control.new()
	ui_root.name = "Root"
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui_root)
	ui_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ui_root = ui_root

	# 右侧面板；球场画面由 Pitch 收进左侧剩余区域，不在球场上方叠加。
	var sidebar := PanelContainer.new()
	sidebar.name = "Sidebar"
	sidebar.anchor_left = 1.0
	sidebar.anchor_right = 1.0
	sidebar.anchor_bottom = 1.0
	sidebar.offset_left = -SIDEBAR_WIDTH + 4.0
	sidebar.offset_right = -4.0
	sidebar.offset_top = 4.0
	sidebar.offset_bottom = -4.0
	ui_root.add_child(sidebar)

	var sidebar_box := VBoxContainer.new()
	sidebar.add_child(sidebar_box)

	var title := Label.new()
	title.text = "AI 观测"
	title.add_theme_font_size_override("font_size", 13)
	sidebar_box.add_child(title)

	_header_label = Label.new()
	_header_label.add_theme_font_size_override("font_size", 10)
	_header_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sidebar_box.add_child(_header_label)

	# 控制区：两行三列。
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar_box.add_child(grid)

	_pause_button = _make_button("暂停", _on_pause_pressed)
	grid.add_child(_pause_button)
	_step_button = _make_button("单步", _on_step_pressed)
	grid.add_child(_step_button)
	_speed_button = _make_button("速度 1.0x", _on_speed_pressed)
	grid.add_child(_speed_button)
	_restart_button = _make_button("重开", _on_restart_pressed)
	grid.add_child(_restart_button)
	_config_button = _make_button("对局配置", _on_config_pressed)
	grid.add_child(_config_button)
	_hide_ui_button = _make_button("隐藏 UI", _on_hide_ui_pressed)
	grid.add_child(_hide_ui_button)

	# 数据模式切换：全员 / 单人。
	var mode_row := HBoxContainer.new()
	sidebar_box.add_child(mode_row)
	var mode_group := ButtonGroup.new()
	_all_mode_button = _make_button("全员数据", _on_all_mode_pressed)
	_all_mode_button.toggle_mode = true
	_all_mode_button.button_group = mode_group
	_all_mode_button.button_pressed = true
	mode_row.add_child(_all_mode_button)
	_single_mode_button = _make_button("单人数据", _on_single_mode_pressed)
	_single_mode_button.toggle_mode = true
	_single_mode_button.button_group = mode_group
	mode_row.add_child(_single_mode_button)
	_perf_mode_button = _make_button("性能", _on_perf_mode_pressed)
	_perf_mode_button.toggle_mode = true
	_perf_mode_button.button_group = mode_group
	mode_row.add_child(_perf_mode_button)

	_single_selector = OptionButton.new()
	_single_selector.focus_mode = Control.FOCUS_NONE
	_single_selector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_single_selector.visible = false
	_single_selector.item_selected.connect(_on_single_selected)
	sidebar_box.add_child(_single_selector)

	_build_personality_controls(sidebar_box)

	_perf_tool_row = HBoxContainer.new()
	_perf_tool_row.visible = false
	sidebar_box.add_child(_perf_tool_row)
	_copy_report_button = _make_button("复制报告", _on_copy_report_pressed)
	_copy_report_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_perf_tool_row.add_child(_copy_report_button)
	_perf_detail_button = _make_button("技能细分: 关", _on_perf_detail_pressed)
	_perf_detail_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_perf_tool_row.add_child(_perf_detail_button)

	var data_scroll := ScrollContainer.new()
	data_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	data_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar_box.add_child(data_scroll)

	_data_label = Label.new()
	_data_label.add_theme_font_size_override("font_size", 10)
	_data_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_data_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_data_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	data_scroll.add_child(_data_label)

	_build_config_overlay(ui_root)

	# 隐藏 UI 后只保留右上角这个恢复按钮。
	_show_ui_button = _make_button("显示 UI", _on_show_ui_pressed)
	_show_ui_button.name = "ShowUI"
	_show_ui_button.anchor_left = 1.0
	_show_ui_button.anchor_right = 1.0
	_show_ui_button.offset_left = -96.0
	_show_ui_button.offset_right = -8.0
	_show_ui_button.offset_top = 8.0
	_show_ui_button.offset_bottom = 40.0
	_show_ui_button.visible = false
	layer.add_child(_show_ui_button)


## 对局配置浮层：地图下拉、双方各三个槽位的角色下拉，对手可套用预设队伍。
func _build_config_overlay(parent: Control) -> void:
	_config_overlay = Control.new()
	_config_overlay.name = "ConfigOverlay"
	_config_overlay.visible = false
	_config_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(_config_overlay)
	_config_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_config_overlay.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -270.0
	panel.offset_right = 270.0
	panel.offset_top = -208.0
	panel.offset_bottom = 208.0
	_config_overlay.add_child(panel)

	var box := VBoxContainer.new()
	panel.add_child(box)

	_config_title = Label.new()
	_config_title.text = "对局配置"
	_config_title.add_theme_font_size_override("font_size", 14)
	box.add_child(_config_title)

	_config_note = Label.new()
	_config_note.text = "可选定地图与双方阵容；双方都可套用预设队伍后再逐槽修改。槽位顺序：门将/玩家位、前锋1、前锋2；可重复选择角色。"
	_config_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_config_note.add_theme_font_size_override("font_size", 10)
	box.add_child(_config_note)

	var map_row := HBoxContainer.new()
	box.add_child(map_row)
	var map_label := Label.new()
	map_label.text = "地图"
	map_label.custom_minimum_size = Vector2(70.0, 0.0)
	map_row.add_child(map_label)
	_map_option = OptionButton.new()
	_map_option.focus_mode = Control.FOCUS_NONE
	_map_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for map in _maps:
		var map_name := map.display_name if not map.display_name.is_empty() else String(map.id)
		_map_option.add_item(map_name)
	map_row.add_child(_map_option)

	var own_preset_row := HBoxContainer.new()
	box.add_child(own_preset_row)
	var own_preset_label := Label.new()
	own_preset_label.text = "我方预设"
	own_preset_label.custom_minimum_size = Vector2(70.0, 0.0)
	own_preset_row.add_child(own_preset_label)
	_own_preset_option = OptionButton.new()
	_own_preset_option.focus_mode = Control.FOCUS_NONE
	_own_preset_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_own_preset_option.add_item("自定义")
	for team in _preset_teams:
		var team_name := team.display_name if not team.display_name.is_empty() else String(team.id)
		_own_preset_option.add_item(team_name)
	_own_preset_option.item_selected.connect(_on_own_preset_selected)
	own_preset_row.add_child(_own_preset_option)

	var own_row := HBoxContainer.new()
	box.add_child(own_row)
	var own_label := Label.new()
	own_label.text = "我方"
	own_label.custom_minimum_size = Vector2(70.0, 0.0)
	own_row.add_child(own_label)
	for slot in range(3):
		var option := _make_character_option()
		option.item_selected.connect(_on_own_slot_selected.bind(slot))
		own_row.add_child(option)
		_own_slot_buttons.append(option)

	var preset_row := HBoxContainer.new()
	box.add_child(preset_row)
	var preset_label := Label.new()
	preset_label.text = "对手预设"
	preset_label.custom_minimum_size = Vector2(70.0, 0.0)
	preset_row.add_child(preset_label)
	_opponent_preset_option = OptionButton.new()
	_opponent_preset_option.focus_mode = Control.FOCUS_NONE
	_opponent_preset_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opponent_preset_option.add_item("自定义")
	for team in _preset_teams:
		var team_name := team.display_name if not team.display_name.is_empty() else String(team.id)
		_opponent_preset_option.add_item(team_name)
	_opponent_preset_option.item_selected.connect(_on_opponent_preset_selected)
	preset_row.add_child(_opponent_preset_option)

	var enemy_row := HBoxContainer.new()
	box.add_child(enemy_row)
	var enemy_label := Label.new()
	enemy_label.text = "对手"
	enemy_label.custom_minimum_size = Vector2(70.0, 0.0)
	enemy_row.add_child(enemy_label)
	for slot in range(3):
		var option := _make_character_option()
		option.item_selected.connect(_on_opponent_slot_selected.bind(slot))
		enemy_row.add_child(option)
		_opponent_slot_buttons.append(option)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(actions)
	_config_apply_button = Button.new()
	_config_apply_button.text = "应用并重开"
	_config_apply_button.focus_mode = Control.FOCUS_NONE
	_config_apply_button.pressed.connect(_on_config_apply_pressed)
	actions.add_child(_config_apply_button)
	_config_cancel_button = Button.new()
	_config_cancel_button.text = "取消"
	_config_cancel_button.focus_mode = Control.FOCUS_NONE
	_config_cancel_button.pressed.connect(_on_config_cancel_pressed)
	actions.add_child(_config_cancel_button)


## 创建一个列出全部角色的下拉按钮。
func _make_character_option() -> OptionButton:
	var option := OptionButton.new()
	option.focus_mode = Control.FOCUS_NONE
	option.custom_minimum_size = Vector2(112.0, 0.0)
	for character in _characters:
		var character_name := character.name if not character.name.is_empty() else String(character.id)
		option.add_item(character_name)
	return option


## 创建一个小按钮并绑定点击回调；不占用键盘焦点。
func _make_button(text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	return button


## 单人页的性格区：五个双极轴统一为“固定宽标签 + 等长滑块 + 固定宽数值”三列，只在单人数据模式显示。
func _build_personality_controls(parent: VBoxContainer) -> void:
	_personality_section = VBoxContainer.new()
	_personality_section.visible = false
	_personality_section.add_theme_constant_override("separation", 2)
	parent.add_child(_personality_section)

	var heading := Label.new()
	heading.text = "性格（拖动即时生效）"
	heading.add_theme_font_size_override("font_size", 10)
	_personality_section.add_child(heading)

	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 2)
	_personality_section.add_child(grid)

	for info in PERSONALITY_AXIS_FIELDS:
		var key := String(info["key"])
		var axis_label := Label.new()
		axis_label.text = String(info["label"])
		axis_label.custom_minimum_size = Vector2(PERSONALITY_LABEL_WIDTH, 0.0)
		axis_label.add_theme_font_size_override("font_size", 10)
		grid.add_child(axis_label)

		var slider := HSlider.new()
		slider.min_value = AiController.PERSONALITY_MIN
		slider.max_value = AiController.PERSONALITY_MAX
		slider.step = PERSONALITY_STEP
		slider.value = 0.0
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.focus_mode = Control.FOCUS_NONE
		slider.scrollable = false
		slider.value_changed.connect(_on_personality_slider_changed.bind(key))
		grid.add_child(slider)

		var value_label := Label.new()
		value_label.text = _signed_text(0.0, 1)
		value_label.custom_minimum_size = Vector2(PERSONALITY_VALUE_WIDTH, 0.0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.add_theme_font_size_override("font_size", 10)
		grid.add_child(value_label)

		_personality_sliders[key] = slider
		_personality_value_labels[key] = value_label
		_personality_values[key] = 0.0


## 把观测快照里的五轴值同步到滑块与数值标签；程序化设值不触发写回。
func _sync_personality_controls(personality: Dictionary) -> void:
	for info in PERSONALITY_AXIS_FIELDS:
		var key := String(info["key"])
		var value := float(personality.get(key, 0.0))
		_personality_values[key] = value
		var slider: HSlider = _personality_sliders[key]
		if not is_equal_approx(slider.value, value):
			slider.set_value_no_signal(value)
		var value_label: Label = _personality_value_labels[key]
		value_label.text = _signed_text(value, 1)


## 拖动任一性格滑块：数值按 0.1 步长更新，并立即写回当前选中 AI 的控制器（仅本次观察场内）。
func _on_personality_slider_changed(value: float, key: String) -> void:
	_personality_values[key] = value
	if _personality_value_labels.has(key):
		var value_label: Label = _personality_value_labels[key]
		value_label.text = _signed_text(value, 1)
	if _pitch == null or not is_instance_valid(_pitch) or _data_mode != DATA_MODE_SINGLE:
		return
	_pitch.set_ai_observation_personality(
		_single_index,
		float(_personality_values.get("aggression", 0.0)),
		float(_personality_values.get("showmanship", 0.0)),
		float(_personality_values.get("teamwork", 0.0)),
		float(_personality_values.get("composure", 0.0)),
		float(_personality_values.get("initiative", 0.0)))


## 按当前地图与阵容创建一张新的观察用球场；保留当前暂停状态、时间倍率选择与观察视角。
func _create_pitch() -> void:
	_end_view_pan()
	if _pitch != null and is_instance_valid(_pitch):
		_world.remove_child(_pitch)
		_pitch.queue_free()
		_pitch = null

	var map_preset := MAP_TABLE.get_by_id(_map_id)
	if map_preset == null:
		push_error("AI 观察场：找不到地图 %s。" % String(_map_id))

	var own_team := _make_team_preset(&"observation_own", "观察我方", _own_ids)
	var opponent_team := _make_team_preset(&"observation_enemy", _opponent_label(), _opponent_ids)

	_pitch = PITCH_SCENE.instantiate() as Pitch
	if _pitch == null:
		push_error("AI 观察场：pitch_scene 根节点不是 Pitch。")
		return
	if _stress_character_table != null:
		_pitch.enemy_table = _stress_character_table

	_pitch.ai_control_player = true
	_pitch.debug_cheats_enabled = false
	if _perf_sampling_enabled:
		_pitch.set_ai_perf_sampling_enabled(true, _perf_detail_enabled)
		var sampler := _pitch.get_ai_perf_sampler()
		if sampler != null:
			sampler.scenario = "%s|ui=%s|detail=%s" % [
				_auto_perf_scenario_label() if _auto_perf else "manual",
				_auto_perf_ui if _auto_perf else str(_data_mode),
				str(_perf_detail_enabled)]
	_pitch.configure_observation_own_team(own_team)
	_pitch.configure_map(map_preset)
	_pitch.configure_opponent_team(opponent_team)
	# 观察界面始终响应，球场及其单位在暂停时停止。
	_pitch.process_mode = Node.PROCESS_MODE_PAUSABLE
	_world.add_child(_pitch)
	# 观察场不显示左上角我方成员的头像与血条；记分板与倒计时仍保留。
	_pitch.set_observation_team_list_visible(false)
	_pitch.set_observation_time_scale(_current_speed())
	_pitch.match_finished.connect(_on_match_finished)
	_apply_observation_view()

	_started = true
	_match_ended = false
	_single_index = 0
	_single_selector_signature = ""
	_config_text = "全 AI · %s · 对手 %s" % [
		map_preset.display_name if map_preset != null else "—",
		opponent_team.display_name if opponent_team != null else "—"]
	_refresh_header()
	_refresh_controls()
	_refresh_panels()


## 观察场可用区域：隐藏 UI 时为整个视口，否则避开右侧观察面板；也用于判断滚轮与 Alt+左键是否落在球场区域。
func _observation_view_area() -> Rect2:
	var viewport_size := get_viewport().get_visible_rect().size
	var area := Rect2(Vector2.ZERO, viewport_size)
	if not _ui_hidden:
		area.size.x = maxf(viewport_size.x - SIDEBAR_WIDTH, 1.0)
	return area


func _on_viewport_size_changed() -> void:
	_apply_observation_view()


## 把观察视角缩放、平移与可用区域一起应用到球场取景；重建球场或窗口尺寸变化时保留视角状态。
func _apply_observation_view() -> void:
	if _pitch == null or not is_instance_valid(_pitch) or not _pitch.is_inside_tree():
		return
	_pitch.set_observation_view_zoom(_view_zoom)
	_pitch.set_observation_view_pan_offset(_view_pan)
	_pitch.set_observation_view_area(_observation_view_area())


## 构造一个内存中的队伍资源，只供观察场生成单位使用。
func _make_team_preset(team_id: StringName, team_name: String, ids: Array[StringName]) -> TeamPreset:
	var team := TeamPreset.new()
	team.id = team_id
	team.display_name = team_name
	team.character_ids.assign(ids)
	return team


## 当前对手配置的显示名：套用预设时用预设名，否则显示“自定义”。
func _opponent_label() -> String:
	if _opponent_preset_index > 0 and _opponent_preset_index <= _preset_teams.size():
		var team := _preset_teams[_opponent_preset_index - 1]
		return team.display_name if not team.display_name.is_empty() else String(team.id)
	return "自定义"


## 当前选择的时间倍率。
func _current_speed() -> float:
	return SPEED_OPTIONS[_speed_index]


## 刷新控制区上方文字：开局配置、正常时配置摘要或结束后提示重开。
func _refresh_header() -> void:
	if _header_label == null:
		return
	if not _started:
		_header_label.text = "先选对局配置，再开始对局。"
	elif _match_ended:
		_header_label.text = "对局结束 · 点重开继续"
	else:
		_header_label.text = _config_text


## 刷新控制按钮的文字与可用状态。
func _refresh_controls() -> void:
	if _pause_button == null:
		return
	var paused := get_tree().paused
	var locked := _stepping or _config_open or not _started
	_pause_button.text = "继续" if paused else "暂停"
	_pause_button.disabled = locked
	_step_button.disabled = not paused or locked
	_speed_button.disabled = locked
	_restart_button.disabled = locked
	_config_button.disabled = locked
	_hide_ui_button.disabled = locked
	_speed_button.text = "速度 %sx" % str(_current_speed())


## 刷新右侧数据面板；性能页低频刷新，全员/单人模式保留原有实时观察。
func _refresh_panels() -> void:
	if _data_label == null or _ui_hidden:
		return
	if _perf_tool_row != null:
		_perf_tool_row.visible = false
	if _personality_section != null:
		_personality_section.visible = false
	if _data_mode == DATA_MODE_PERF:
		if _single_selector != null:
			_single_selector.visible = false
		if _pitch == null or not is_instance_valid(_pitch) or not _started:
			_data_label.text = "请先选择对局配置并开始。"
			return
		var sampler := _get_perf_sampler()
		if sampler == null:
			_data_label.text = "性能采样未开启。"
			return
		_perf_tool_row.visible = true
		_data_label.text = sampler.get_panel_text()
		return

	if _pitch == null or not is_instance_valid(_pitch) or not _started:
		_data_label.text = "请先选择对局配置并开始。"
		if _single_selector != null:
			_single_selector.visible = false
		return
	var entries := _pitch.get_ai_observation_entries()
	if entries.is_empty():
		_data_label.text = "当前没有 AI 单位。"
		if _single_selector != null:
			_single_selector.visible = false
		return

	_sync_single_selector(entries)
	_single_selector.visible = _data_mode == DATA_MODE_SINGLE
	if _data_mode == DATA_MODE_ALL:
		var lines := PackedStringArray()
		for entry in entries:
			lines.append(_format_all_entry(entry))
		_data_label.text = "\n".join(lines)
		return
	_single_index = clampi(_single_index, 0, entries.size() - 1)
	if _data_mode == DATA_MODE_SINGLE:
		_sync_personality_controls(entries[_single_index]["personality"])
		_personality_section.visible = true
	_data_label.text = _format_single_entry(entries[_single_index])


## 同步单人下拉条目；单位顺序或名字变化时重建，保持当前选中下标。
func _sync_single_selector(entries: Array[Dictionary]) -> void:
	var signature := ""
	for entry in entries:
		signature += "%s|%d|%d;" % [String(entry["name"]), int(entry["team"]), int(entry["role"])]
	_single_index = clampi(_single_index, 0, entries.size() - 1)
	var signature_changed := signature != _single_selector_signature
	if signature_changed:
		_single_selector_signature = signature
		_single_selector.clear()
		for entry in entries:
			_single_selector.add_item(_entry_label(entry))
	if signature_changed or _single_selector.selected != _single_index:
		_single_selector.select(_single_index)


## 单位标题：队伍、职责与名称。
func _entry_label(entry: Dictionary) -> String:
	return "[%s]%s %s" % [
		_team_text(int(entry["team"])), _role_text(int(entry["role"])), String(entry["name"])]


func _team_text(team: int) -> String:
	return "我" if team == AiController.Team.OWN else "敌"


func _role_text(role: int) -> String:
	return "门将" if role == AiController.Role.GOALKEEPER else "前锋"


## 全员模式：名称 + 决定决策的动态属性变量。
func _format_all_entry(entry: Dictionary) -> String:
	var attributes: Dictionary = entry["attributes"]
	var abilities: Dictionary = entry["abilities"]
	var estimate: Dictionary = entry["decision_estimate"]
	var primary := " · 主追" if bool(entry["primary_chaser"]) else ""
	var target: Vector2 = entry["target_position"]
	var path: Dictionary = entry.get("path", {})
	return "%s · 血 %.0f/%.0f · %s%s\n  技能 %s · 温度 %.2f · 意愿 %s · 还手 %.1fs\n  能力 反应%.2f 预判%.2f 决策%.2f 执行%.2f · 决策σ%.2f 估计偏差%s%%\n  %s · 目标(%.0f, %.0f)\n  路径 %s" % [
		_entry_label(entry), float(attributes["health"]), float(attributes["max_health"]),
		_format_status(entry), primary,
		_format_skills_compact(entry), float(entry["decision_temperature"]),
		_format_intent(entry), float(entry["retaliation_left"]),
		float(abilities["reaction_speed"]), float(abilities["observation"]),
		float(abilities["decision"]), float(abilities["execution_stability"]),
		float(estimate["sigma"]), _signed_text(float(estimate["error_ratio"]) * 100.0, 0),
		String(entry["state"]), target.x, target.y,
		_format_path_summary(path)]


## 单人模式：详细属性、性格、能力、技能栏位与当前决策。
func _format_single_entry(entry: Dictionary) -> String:
	var attributes: Dictionary = entry["attributes"]
	var flags: Dictionary = entry["flags"]
	var abilities: Dictionary = entry["abilities"]
	var modifiers: Dictionary = entry["ability_modifiers"]
	var effects: Dictionary = entry["ability_effects"]
	var estimate: Dictionary = entry["decision_estimate"]
	var target: Vector2 = entry["target_position"]
	var lines := PackedStringArray()
	lines.append(_entry_label(entry))
	lines.append("生命 %.0f / %.0f" % [
		float(attributes["health"]), float(attributes["max_health"])])
	lines.append("状态 %s · 普通击打%s · 球在攻击范围%s" % [
		_format_status(entry),
		"就绪" if bool(flags["strike_ready"]) else "冷却 %.2fs" % float(attributes["strike_cooldown_left"]),
		"是" if bool(flags["ball_in_range"]) else "否"])
	lines.append("移动 %.1f · 攻击 %.1f · 体型 %.2f" % [
		float(attributes["move_speed"]), float(attributes["attack_power"]),
		float(attributes["body_scale"])])
	lines.append("击打冷却 %.2fs · 体型半径 %.1f · 攻击半径 %.1f" % [
		float(attributes["strike_cooldown"]), float(attributes["body_radius"]),
		float(attributes["attack_radius"])])
	lines.append("决策温度 %.2f · 意愿 %s · 还手 %.1fs" % [
		float(entry["decision_temperature"]), _format_intent(entry),
		float(entry["retaliation_left"])])
	lines.append("能力 反应 %.2f · 预判 %.2f · 决策 %.2f · 执行 %.2f" % [
		float(abilities["reaction_speed"]), float(abilities["observation"]),
		float(abilities["decision"]), float(abilities["execution_stability"])])
	lines.append("赛事 对手种子 %s · 本单位修正种子 %s" % [
		_format_seed(int(entry["opponent_seed"])), _format_seed(int(modifiers["opponent_seed"]))])
	lines.append("赛事修正 反应%s 预判%s 决策%s 执行%s" % [
		_signed_text(float(modifiers["seed_modifier"]["reaction_speed"])),
		_signed_text(float(modifiers["seed_modifier"]["observation"])),
		_signed_text(float(modifiers["seed_modifier"]["decision"])),
		_signed_text(float(modifiers["seed_modifier"]["execution_stability"]))])
	lines.append("个体差异 反应%s 预判%s 决策%s 执行%s" % [
		_signed_text(float(modifiers["individual_offset"]["reaction_speed"])),
		_signed_text(float(modifiers["individual_offset"]["observation"])),
		_signed_text(float(modifiers["individual_offset"]["decision"])),
		_signed_text(float(modifiers["individual_offset"]["execution_stability"]))])
	lines.append("能力结果 个人反应 %.3fs · 预测误差 %.2f · 瞄准误差 %.3f · 触球误差倍率 %.2f" % [
		float(effects["personal_reaction_delay"]), float(effects["prediction_error"]),
		float(effects["aim_error_radians"]), float(effects["contact_error_scale"])])
	lines.append("决策估计 σ %.2f · 本帧偏差 %s%% · 基础 %.2f → 估计 %.2f · 加权 %.2f" % [
		float(estimate["sigma"]), _signed_text(float(estimate["error_ratio"]) * 100.0, 0),
		float(estimate["base_score"]), float(estimate["estimated_score"]),
		float(estimate["weighted_score"])])
	lines.append("目标(%.0f, %.0f) · 主追 %s" % [
		target.x, target.y, "是" if bool(entry["primary_chaser"]) else "否"])
	lines.append("当前状态：%s" % String(entry["state"]))
	var path: Dictionary = entry.get("path", {})
	lines.append("路径跟随：%s" % _format_path_summary(path))
	if not path.is_empty():
		var path_target: Vector2 = path.get("target", Vector2.ZERO)
		var path_goal: Vector2 = path.get("goal", Vector2.ZERO)
		lines.append("  半径 %.1f · 目标 %s · 实际终点 %s" % [
			float(path.get("radius", -1.0)), _format_point(path_target), _format_point(path_goal)])
		if bool(path.get("projected", false)):
			lines.append("  目标投影：%s" % _format_point(path.get("projected_goal", Vector2.ZERO)))
		else:
			lines.append("  目标投影：无")
		lines.append("  原始路径：%s" % _format_path_points(path.get("raw_path", PackedVector2Array())))
		lines.append("  平滑路径：%s" % _format_path_points(path.get("smooth_path", PackedVector2Array())))
		var smooth: PackedVector2Array = path.get("smooth_path", PackedVector2Array())
		if smooth.is_empty():
			lines.append("  当前路点：—")
		else:
			var waypoint_index := clampi(
				int(path.get("waypoint_index", 0)), 0, smooth.size() - 1)
			lines.append("  当前路点：#%d/%d %s" % [
				waypoint_index + 1, smooth.size(),
				_format_point(path.get("waypoint", smooth[waypoint_index]))])
		var reason_code := String(path.get("unreachable_reason", ""))
		if reason_code.is_empty():
			lines.append("  不可达原因：无")
		else:
			lines.append("  不可达原因：%s（%s）" % [
				String(path.get("unreachable_text", reason_code)), reason_code])
		var progress_text := "恢复中" if bool(path.get("no_progress_active", false)) else "正常"
		lines.append("  无进展：%s · 计时 %.2fs · 恢复次数 %d" % [
			progress_text, float(path.get("no_progress_time", 0.0)),
			int(path.get("no_progress_recoveries", 0))])
	lines.append("当前技能：%s" % String(entry["skill_state"]))
	var decision := String(entry["skill_decision"])
	lines.append("当前决策：%s" % (decision if not decision.is_empty() else "—"))
	var action := String(entry["skill_action"])
	lines.append("上次技能：%s" % (action if not action.is_empty() else "—"))
	lines.append("技能栏位：")
	var skills: Array = entry["skills"]
	for skill in skills:
		lines.append("  %s" % _format_skill_detail(skill))
	return "\n".join(lines)


## 动态状态摘要：眩晕、失衡、行动锁、技能锁、无敌与冲撞。
func _format_status(entry: Dictionary) -> String:
	var flags: Dictionary = entry["flags"]
	var parts := PackedStringArray()
	if bool(flags["stunned"]):
		parts.append("眩晕")
	if bool(flags["imbalanced"]):
		parts.append("失衡")
	if bool(flags["action_locked"]):
		parts.append("行动锁")
	if bool(flags["skill_use_blocked"]):
		parts.append("技能锁")
	if bool(flags["invulnerable"]):
		parts.append("无敌")
	if bool(flags["rocket_charge_active"]):
		parts.append("冲撞")
	if parts.is_empty():
		return "正常"
	return "·".join(parts)


## 短期意愿摘要；没有意愿时显示“无”。
func _format_intent(entry: Dictionary) -> String:
	var hold := float(entry["intent_hold_left"])
	if hold <= 0.0:
		return "无"
	return "%s %.1fs" % [String(entry["intent_purpose"]), hold]


## 路径调试摘要：状态、体型半径、路点数、投影、不可达原因与无进展记录。
func _format_path_summary(path: Dictionary) -> String:
	if path.is_empty():
		return "无路径状态"
	var parts := PackedStringArray()
	var status := String(path.get("status_text", "空闲"))
	if bool(path.get("holding", false)):
		status += "·保持"
	parts.append(status)
	parts.append("半径%.1f" % float(path.get("radius", -1.0)))
	var smooth: PackedVector2Array = path.get("smooth_path", PackedVector2Array())
	if not smooth.is_empty():
		parts.append("路点%d/%d" % [
			clampi(int(path.get("waypoint_index", 0)), 0, smooth.size() - 1) + 1,
			smooth.size()])
	if bool(path.get("projected", false)):
		parts.append("投影%s" % _format_point(path.get("projected_goal", Vector2.ZERO)))
	if bool(path.get("no_progress_active", false)):
		parts.append("无进展恢复中(%.2fs/恢复%d)" % [
			float(path.get("no_progress_time", 0.0)),
			int(path.get("no_progress_recoveries", 0))])
	elif int(path.get("no_progress_recoveries", 0)) > 0:
		parts.append("无进展恢复%d" % int(path.get("no_progress_recoveries", 0)))
	if String(path.get("status", "")) == "unreachable":
		parts.append("原因 %s" % String(path.get(
			"unreachable_text", path.get("unreachable_reason", ""))))
	return " · ".join(parts)


func _format_path_points(points: Variant) -> String:
	var path: PackedVector2Array = points
	if path.is_empty():
		return "—"
	var parts := PackedStringArray()
	for point in path:
		parts.append(_format_point(point))
	return " → ".join(parts)


func _format_point(point: Vector2) -> String:
	return "(%.0f, %.0f)" % [point.x, point.y]


## 带符号小数文本；正数与零显示 +，负数显示 -。
func _signed_text(value: float, decimals: int = 2) -> String:
	var spec := "%." + str(decimals) + "f"
	var text := spec % absf(value)
	return ("+" if value >= 0.0 else "-") + text


## 种子编号的显示文本；0 表示无赛事种子。
func _format_seed(seed_number: int) -> String:
	return "无（中性）" if seed_number <= 0 else "%d号" % seed_number


## 技能栏位紧凑摘要：技能名后跟当前状态与热量。
func _format_skills_compact(entry: Dictionary) -> String:
	var parts := PackedStringArray()
	var skills: Array = entry["skills"]
	for skill in skills:
		if String(skill["id"]).is_empty():
			continue
		parts.append("%s(%s)" % [String(skill["name"]), _skill_state_text(skill)])
	if parts.is_empty():
		return "无技能"
	return " / ".join(parts)


## 单个技能栏位的详细摘要。
func _format_skill_detail(skill: Dictionary) -> String:
	if String(skill["id"]).is_empty():
		return "%d. 空栏位" % int(skill["slot"])
	var heat := ""
	if float(skill["max_heat"]) > 0.0:
		heat = " · 热量 %.1f/%.1f" % [float(skill["heat"]), float(skill["max_heat"])]
	return "%d. %s · %s · 冷却 %.1fs%s" % [
		int(skill["slot"]), String(skill["name"]), _skill_state_text(skill),
		float(skill["cooldown_left"]), heat]


## 技能当前状态文字：生效、蓄力、冷却或就绪。
func _skill_state_text(skill: Dictionary) -> String:
	if bool(skill["active"]):
		return "生效中"
	if bool(skill["charging"]):
		return "蓄力 %.1fs" % float(skill["charge_elapsed"])
	if float(skill["cooldown_left"]) > 0.0:
		return "冷却 %.1fs" % float(skill["cooldown_left"])
	return "就绪"


## 把配置浮层的选择写回观察场状态。
func _read_config_controls() -> void:
	var selected_map_id := _selected_map_id()
	if selected_map_id != &"":
		_map_id = selected_map_id
	_own_ids.clear()
	for option in _own_slot_buttons:
		_own_ids.append(_selected_character_id(option))
	_opponent_ids.clear()
	for option in _opponent_slot_buttons:
		_opponent_ids.append(_selected_character_id(option))
	_own_preset_index = maxi(_own_preset_option.selected, 0)
	_opponent_preset_index = maxi(_opponent_preset_option.selected, 0)


## 打开对局配置浮层；开局首次打开时只显示“开始”，之后再打开显示“应用并重开”。
func _open_config(initial: bool) -> void:
	if _stepping or _config_open:
		return
	_end_view_pan()
	_config_open = true
	_config_was_paused = get_tree().paused
	get_tree().paused = true
	_sync_config_controls()
	_config_apply_button.text = "开始" if initial else "应用并重开"
	_config_cancel_button.visible = not initial
	_config_note.text = (
		"先选定地图与双方阵容，再点“开始”。双方都可套用预设队伍后逐槽修改；槽位顺序：门将/玩家位、前锋1、前锋2。"
		if initial else
		"可选定地图与双方阵容；双方都可套用预设队伍后逐槽修改；槽位顺序：门将/玩家位、前锋1、前锋2。应用后按新地图与新阵容重开。")
	_config_overlay.visible = true
	_refresh_controls()


func _on_config_pressed() -> void:
	if _stepping or _config_open or not _started:
		return
	_open_config(false)


func _on_config_cancel_pressed() -> void:
	_close_config(false)


func _on_config_apply_pressed() -> void:
	_read_config_controls()
	_close_config(true)


## 关闭配置浮层；应用时按新地图与新阵容重开，并还原打开前的暂停状态。
func _close_config(apply: bool) -> void:
	if not _config_open:
		return
	_config_overlay.visible = false
	_config_open = false
	if apply:
		_create_pitch()
	get_tree().paused = _config_was_paused
	_refresh_controls()


## 选择我方预设时，用它填充我方三个槽位；选择“自定义”时不改动槽位。
func _on_own_preset_selected(index: int) -> void:
	if _syncing_config_controls or index <= 0:
		return
	var preset_index := index - 1
	if preset_index < 0 or preset_index >= _preset_teams.size():
		return
	var team := _preset_teams[preset_index]
	_syncing_config_controls = true
	for slot in range(_own_slot_buttons.size()):
		var character_id: StringName = team.character_ids[slot] if slot < team.character_ids.size() else &""
		_select_character(_own_slot_buttons[slot], character_id)
	_syncing_config_controls = false


## 手动改我方槽位后，预设下拉回到“自定义”。
func _on_own_slot_selected(_index: int, _slot: int) -> void:
	if _syncing_config_controls:
		return
	_own_preset_option.select(0)


## 选择对手预设时，用它填充对手三个槽位；选择“自定义”时不改动槽位。
func _on_opponent_preset_selected(index: int) -> void:
	if _syncing_config_controls or index <= 0:
		return
	var preset_index := index - 1
	if preset_index < 0 or preset_index >= _preset_teams.size():
		return
	var team := _preset_teams[preset_index]
	_syncing_config_controls = true
	for slot in range(_opponent_slot_buttons.size()):
		var character_id: StringName = team.character_ids[slot] if slot < team.character_ids.size() else &""
		_select_character(_opponent_slot_buttons[slot], character_id)
	_syncing_config_controls = false


## 手动改对手槽位后，预设下拉回到“自定义”。
func _on_opponent_slot_selected(_index: int, _slot: int) -> void:
	if _syncing_config_controls:
		return
	_opponent_preset_option.select(0)


## 把某个角色下拉的选中项设为指定角色；未知角色回退到第一项。
func _select_character(option: OptionButton, character_id: StringName) -> void:
	if option.item_count == 0:
		return
	for index in range(_characters.size()):
		if _characters[index].id == character_id:
			option.select(index)
			return
	option.select(0)


## 读取某个角色下拉当前选中的角色 id。
func _selected_character_id(option: OptionButton) -> StringName:
	var index := option.selected
	if index < 0 or index >= _characters.size():
		return &""
	return _characters[index].id


## 设置地图下拉的选中项；未知地图回退到第一项。
func _select_map(map_id: StringName) -> void:
	if _map_option == null or _map_option.item_count == 0:
		return
	var index := _find_map_index(map_id)
	_map_option.select(index if index >= 0 else 0)


## 读取地图下拉当前选中的地图 id。
func _selected_map_id() -> StringName:
	if _map_option == null:
		return &""
	var index := _map_option.selected
	if index < 0 or index >= _maps.size():
		return &""
	return _maps[index].id


## 用当前已保存的地图与阵容刷新配置浮层控件。
func _sync_config_controls() -> void:
	_syncing_config_controls = true
	_select_map(_map_id)
	for slot in range(_own_slot_buttons.size()):
		var own_id: StringName = _own_ids[slot] if slot < _own_ids.size() else &""
		_select_character(_own_slot_buttons[slot], own_id)
	for slot in range(_opponent_slot_buttons.size()):
		var opponent_id: StringName = _opponent_ids[slot] if slot < _opponent_ids.size() else &""
		_select_character(_opponent_slot_buttons[slot], opponent_id)
	_own_preset_option.select(_own_preset_index)
	_opponent_preset_option.select(_opponent_preset_index)
	_syncing_config_controls = false


func _on_all_mode_pressed() -> void:
	_data_mode = DATA_MODE_ALL
	_refresh_panels()


func _on_single_mode_pressed() -> void:
	_data_mode = DATA_MODE_SINGLE
	_refresh_panels()


func _on_single_selected(index: int) -> void:
	_single_index = index
	_refresh_panels()


## 性能页：首次进入时创建采样器；之后切到全员/单人也继续采样，用于比较观察面板开销。
func _on_perf_mode_pressed() -> void:
	_data_mode = DATA_MODE_PERF
	_perf_sampling_enabled = true
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.set_ai_perf_sampling_enabled(true, _perf_detail_enabled)
		var sampler := _pitch.get_ai_perf_sampler()
		if sampler != null:
			sampler.scenario = "manual|ui=perf|detail=%s" % str(_perf_detail_enabled)
	_last_perf_refresh_ms = 0
	_update_perf_detail_button()
	_refresh_panels()


func _on_perf_detail_pressed() -> void:
	_perf_detail_enabled = not _perf_detail_enabled
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.set_ai_perf_sampling_enabled(true, _perf_detail_enabled)
	_update_perf_detail_button()
	_last_perf_refresh_ms = 0
	_refresh_panels()


func _on_copy_report_pressed() -> void:
	var sampler := _get_perf_sampler()
	if sampler == null:
		return
	DisplayServer.clipboard_set(sampler.get_report_text())
	_copy_report_button.text = "已复制"


func _update_perf_detail_button() -> void:
	if _perf_detail_button != null:
		_perf_detail_button.text = "技能细分: 开" if _perf_detail_enabled else "技能细分: 关"


func _get_perf_sampler() -> AiPerfSampler:
	if _pitch == null or not is_instance_valid(_pitch):
		return null
	return _pitch.get_ai_perf_sampler()


func _sync_mode_buttons() -> void:
	if _all_mode_button != null:
		_all_mode_button.button_pressed = _data_mode == DATA_MODE_ALL
	if _single_mode_button != null:
		_single_mode_button.button_pressed = _data_mode == DATA_MODE_SINGLE
	if _perf_mode_button != null:
		_perf_mode_button.button_pressed = _data_mode == DATA_MODE_PERF


func _on_hide_ui_pressed() -> void:
	if _stepping or _config_open or not _started:
		return
	_set_ui_hidden(true)


func _on_show_ui_pressed() -> void:
	_set_ui_hidden(false)


## 隐藏或恢复观察界面；只隐藏观察场特有的界面，保留球场自带 HUD。
func _set_ui_hidden(hidden: bool) -> void:
	_ui_hidden = hidden
	if _ui_root != null:
		_ui_root.visible = not hidden
	if _show_ui_button != null:
		_show_ui_button.visible = hidden
	_apply_observation_view()
	_refresh_controls()
	if not hidden:
		_last_perf_refresh_ms = 0
		_refresh_panels()


## 鼠标在球场区域滚动滚轮缩放视角、Alt+左键拖动平移视角（只移动不旋转）；右侧面板、配置浮层与 UI 控件上的操作不拦截。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var button_event := event as InputEventMouseButton
		if _handle_view_pan_button(button_event):
			get_viewport().set_input_as_handled()
			return
		if _handle_view_zoom_input(button_event):
			get_viewport().set_input_as_handled()
			return
	elif event is InputEventMouseMotion and _handle_view_pan_motion(event as InputEventMouseMotion):
		get_viewport().set_input_as_handled()
		return


func _can_handle_view_input(event_position: Vector2) -> bool:
	if _config_open or not _started:
		return false
	if _pitch == null or not is_instance_valid(_pitch) or not _pitch.is_inside_tree():
		return false
	if not _observation_view_area().has_point(event_position):
		return false
	return get_viewport().gui_get_hovered_control() == null


## 鼠标在球场区域滚动滚轮缩放视角：上滚拉近、下滚回到默认取景；右侧面板、配置浮层与 UI 控件上的滚轮不处理。
func _handle_view_zoom_input(event: InputEventMouseButton) -> bool:
	if not event.pressed:
		return false
	var direction := 0
	if event.button_index == MOUSE_BUTTON_WHEEL_UP:
		direction = 1
	elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		direction = -1
	else:
		return false
	if not _can_handle_view_input(event.position):
		return false
	var step := OBSERVATION_VIEW_ZOOM_STEP if direction > 0 else 1.0 / OBSERVATION_VIEW_ZOOM_STEP
	var next_zoom := clampf(_view_zoom * step, OBSERVATION_VIEW_ZOOM_MIN, OBSERVATION_VIEW_ZOOM_MAX)
	if is_equal_approx(next_zoom, _view_zoom):
		return true
	_view_zoom = next_zoom
	_apply_observation_view()
	return true


## Alt+左键在球场区域按下开始拖动平移视角，松开结束；右侧面板与 UI 控件上的按下不拦截。
func _handle_view_pan_button(event: InputEventMouseButton) -> bool:
	if event.button_index != MOUSE_BUTTON_LEFT:
		return false
	if not event.pressed:
		if not _view_panning:
			return false
		_end_view_pan()
		return true
	if _view_panning:
		_view_pan_last_screen = event.position
		return true
	if not event.alt_pressed:
		return false
	if not _can_handle_view_input(event.position):
		return false
	_view_panning = true
	_view_pan_last_screen = event.position
	return true


## Alt+左键拖动中按前后光标下的逻辑平面位移平移观察视角，保持抓取的地面点跟随光标；只移动不旋转。
func _handle_view_pan_motion(event: InputEventMouseMotion) -> bool:
	if not _view_panning:
		return false
	if (event.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
		_end_view_pan()
		return false
	if _pitch == null or not is_instance_valid(_pitch) or not _pitch.is_inside_tree():
		_end_view_pan()
		return false
	var from_plane: Variant = _pitch.screen_to_plane(_view_pan_last_screen, PitchProjection.CoordinateSpace.UI)
	var to_plane: Variant = _pitch.screen_to_plane(event.position, PitchProjection.CoordinateSpace.UI)
	_view_pan_last_screen = event.position
	if not (from_plane is Vector2 and to_plane is Vector2):
		return true
	_view_pan += (from_plane as Vector2) - (to_plane as Vector2)
	_pitch.set_observation_view_pan_offset(_view_pan)
	return true


func _end_view_pan() -> void:
	_view_panning = false


func _on_pause_pressed() -> void:
	if _stepping or _config_open or not _started:
		return
	get_tree().paused = not get_tree().paused
	_refresh_controls()


## 暂停时只推进一个物理帧：短暂解除暂停并在下一物理帧开始前重新暂停。
func _on_step_pressed() -> void:
	if _stepping or _config_open or not _started or not get_tree().paused:
		return
	_stepping = true
	_refresh_controls()
	get_tree().paused = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	get_tree().paused = true
	_stepping = false
	_refresh_controls()


func _on_speed_pressed() -> void:
	if _stepping or _config_open or not _started:
		return
	_speed_index = (_speed_index + 1) % SPEED_OPTIONS.size()
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.set_observation_time_scale(_current_speed())
	_refresh_controls()


func _on_restart_pressed() -> void:
	if _stepping or _config_open or not _started:
		return
	_create_pitch()


## 解析仅用于作者测试的命令行参数；必须放在 Godot 用户参数 `--` 之后。
## 例：-- --ai-perf-auto --ai-perf-scenario=heavy --ai-perf-detail
func _parse_auto_perf_args() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--ai-perf-auto"):
		return
	_auto_perf = true
	_perf_sampling_enabled = true
	_perf_detail_enabled = args.has("--ai-perf-detail")
	for arg in args:
		if arg.begins_with("--ai-perf-scenario="):
			_auto_perf_scenario = arg.trim_prefix("--ai-perf-scenario=")
		elif arg.begins_with("--ai-perf-ui="):
			_auto_perf_ui = arg.trim_prefix("--ai-perf-ui=")
		elif arg.begins_with("--ai-perf-ticks="):
			_auto_perf_ticks = maxi(int(arg.trim_prefix("--ai-perf-ticks=")), 1)
		elif arg.begins_with("--ai-perf-skill="):
			_auto_perf_skill_id = arg.trim_prefix("--ai-perf-skill=").strip_edges()
		elif arg.begins_with("--ai-perf-skill-pack="):
			_auto_perf_skill_pack.clear()
			for part in arg.trim_prefix("--ai-perf-skill-pack=").split(",", false):
				var skill_id := StringName(part.strip_edges())
				if skill_id != &"":
					_auto_perf_skill_pack.append(skill_id)
	_apply_auto_perf_scenario()
	if _auto_perf_ui == "all":
		_data_mode = DATA_MODE_ALL
	else:
		_data_mode = DATA_MODE_PERF


## 自动场景只复用已有地图和角色：baseline/walls/barriers 与任意地图 id 使用同一支预设队伍，heavy 双方使用杜布。
func _apply_auto_perf_scenario() -> void:
	var map_id := &"standard"
	var heavy := _auto_perf_scenario == "heavy"
	if _auto_perf_scenario == "walls":
		map_id = &"central_walls"
	elif _auto_perf_scenario == "barriers":
		map_id = &"barrier_lanes"
	elif _auto_perf_scenario == "heavy":
		map_id = &"standard"
	elif _auto_perf_scenario != "baseline":
		var requested_map_id := StringName(_auto_perf_scenario)
		if _find_map_index(requested_map_id) >= 0:
			map_id = requested_map_id
		else:
			push_warning("AI 性能采样：未知场景或地图 %s，回退 baseline。" % _auto_perf_scenario)
			_auto_perf_scenario = "baseline"
	if _find_map_index(map_id) >= 0:
		_map_id = map_id

	if _has_auto_perf_skill_stress():
		_apply_auto_perf_skill_stress()
		return

	if heavy:
		_own_ids.assign([&"dubu", &"dubu", &"dubu"])
		_opponent_ids.assign([&"dubu", &"dubu", &"dubu"])
	else:
		var allround_ids: Array[StringName] = []
		var preset_index := _find_preset_index_by_path(DEFAULT_OPPONENT_TEAM_PATH)
		if preset_index >= 0:
			allround_ids.assign(_preset_teams[preset_index].character_ids)
		if allround_ids.is_empty():
			allround_ids.assign(_opponent_ids)
		_own_ids.assign(allround_ids)
		_opponent_ids.assign(allround_ids)
	_own_preset_index = _find_matching_preset_index(_own_ids)
	_opponent_preset_index = _find_matching_preset_index(_opponent_ids)


func _has_auto_perf_skill_stress() -> bool:
	return not _auto_perf_skill_id.is_empty() or not _auto_perf_skill_pack.is_empty()


## 技能压力测试：生成仅存在于本进程内的角色模板副本，按指定技能覆盖栏位，不改写角色表资源。
func _apply_auto_perf_skill_stress() -> void:
	var base := CHARACTER_TABLE.get_by_id(STRESS_BASE_CHARACTER_ID)
	if base == null and not _characters.is_empty():
		base = _characters[0]
	if base == null:
		push_error("AI 性能采样：找不到技能压力测试基础角色。")
		return
	_stress_character_table = CharacterTable.new()
	var own_ids: Array[StringName] = []
	var opponent_ids: Array[StringName] = []
	for unit_index in range(6):
		var slot_ids: Array[StringName] = [&"", &""]
		if not _auto_perf_skill_id.is_empty():
			slot_ids[0] = StringName(_auto_perf_skill_id)
		else:
			for slot in range(2):
				var index := unit_index * 2 + slot
				if index < _auto_perf_skill_pack.size():
					slot_ids[slot] = _auto_perf_skill_pack[index]
		var template_id := StringName("stress_%d" % unit_index)
		var template := base.duplicate() as CharacterTemplate
		template.id = template_id
		template.name = "压力测试 %d" % (unit_index + 1)
		template.skill_ids = slot_ids
		_stress_character_table.characters.append(template)
		if unit_index < 3:
			own_ids.append(template_id)
		else:
			opponent_ids.append(template_id)
	_own_ids.assign(own_ids)
	_opponent_ids.assign(opponent_ids)
	_own_preset_index = 0
	_opponent_preset_index = 0


## 性能报告中的场景标签：技能压力测试把技能名单写进 scenario 字段，便于对照报告。
func _auto_perf_scenario_label() -> String:
	if not _auto_perf_skill_id.is_empty():
		return "skill=%s" % _auto_perf_skill_id
	if not _auto_perf_skill_pack.is_empty():
		var parts := PackedStringArray()
		for skill_id in _auto_perf_skill_pack:
			parts.append(String(skill_id))
		return "skillpack=%s" % ",".join(parts)
	return _auto_perf_scenario


func _start_auto_perf() -> void:
	_speed_index = maxi(SPEED_OPTIONS.find(AUTO_PERF_SPEED), 0)
	_sync_mode_buttons()
	_update_perf_detail_button()
	_close_config(true)
	if _pitch == null or not is_instance_valid(_pitch):
		push_error("AI 性能采样：球场创建失败。")
		get_tree().quit(1)
		return
	if _auto_perf_ui == "hidden":
		_set_ui_hidden(true)


func _finish_auto_perf() -> void:
	if _auto_perf_finished:
		return
	_auto_perf_finished = true
	var report := "AI 性能采样没有产生数据。"
	var sampler := _get_perf_sampler()
	if sampler != null:
		report = sampler.get_report_text()
	print("[AI_PERF_REPORT_BEGIN]")
	print(report)
	print("[AI_PERF_REPORT_END]")
	get_tree().quit()


func _on_match_finished() -> void:
	_match_ended = true
	_refresh_header()
	_refresh_controls()
	if _auto_perf:
		_finish_auto_perf()
