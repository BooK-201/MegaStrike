extends Node

## 作者用 AI 观察场：全 AI 自动对局，可配置地图与双方每个槽位的角色，用于稳定观察 AI 技能决策。
## 只用于开发观察，不参与正式流程；复用同一个 Pitch 及其规则，不写回 Run 或比赛数据。
## 界面：右上角时间控制、右侧实时技能判断、底部最近决策日志与“对局配置”浮层；可隐藏 UI，打开期间随窗口缩放。

const PITCH_SCENE: PackedScene = preload("res://scenes/match/pitch.tscn")
const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")
const MAP_TABLE: MapTable = preload("res://scenes/match/map_table.tres")
const TEAM_TABLE: TeamTable = preload("res://scenes/match/team_table.tres")

## 默认地图、默认我方阵容与默认对手预设队伍。
const DEFAULT_MAP_ID: StringName = &"standard"
const DEFAULT_OPPONENT_TEAM_ID: StringName = &"allround"
const DEFAULT_OWN_IDS: Array[StringName] = [&"alex", &"ben", &"chris"]

## 可切换的时间倍率循环顺序。
const SPEED_OPTIONS: Array[float] = [1.0, 0.5, 0.25, 2.0]
## 事件日志面板显示的最近事件条数。
const EVENT_DISPLAY_COUNT := 9
## 观察面板所在 CanvasLayer 层级（高于球场自带 UI）。
const UI_LAYER := 10

## 球场所在的世界节点；子节点按暂停状态一起停止。
var _world: Node2D
## 观察界面的根控件；隐藏 UI 时一起隐藏。
var _ui_root: Control
## 隐藏 UI 后仍保留的恢复按钮。
var _show_ui_button: Button
## 当前是否隐藏了观察界面与球场 HUD。
var _ui_hidden := false
## 根窗口与进入场景前的内容缩放设置；离开场景时还原。
var _window: Window
var _saved_content_scale_mode := Window.CONTENT_SCALE_MODE_DISABLED
var _saved_content_scale_aspect := Window.CONTENT_SCALE_ASPECT_KEEP
var _saved_content_scale_size := Vector2i.ZERO
var _saved_content_scale_factor := 1.0
## 当前观察用球场；每次重开都会替换。
var _pitch: Pitch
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
## 对手预设下拉当前选择；0 表示“自定义”，其余为 _preset_teams 下标 + 1。
var _opponent_preset_index := 0
## 当前时间倍率在 SPEED_OPTIONS 中的下标。
var _speed_index := 0
## 是否正在执行一次单步推进。
var _stepping := false
## 当前对局是否已结束。
var _match_ended := false
## 是否打开了对局配置浮层。
var _config_open := false
## 打开配置前是否已暂停；关闭配置时还原。
var _config_was_paused := false
## 正在程序化同步配置控件；此时忽略下拉信号，避免预设与槽位互相触发。
var _syncing_config_controls := false
## 未结束时显示的配置摘要。
var _config_text := ""
var _header_label: Label
var _pause_button: Button
var _step_button: Button
var _speed_button: Button
var _restart_button: Button
var _config_button: Button
var _hide_ui_button: Button
var _live_label: Label
var _event_label: Label
var _config_overlay: Control
var _map_option: OptionButton
var _own_slot_buttons: Array[OptionButton] = []
var _opponent_slot_buttons: Array[OptionButton] = []
var _opponent_preset_option: OptionButton


func _ready() -> void:
	# 观察界面需要暂停时继续响应；Pitch 子树单独设为可暂停，避免一起被固定。
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().paused = false
	_apply_content_scale()
	_load_characters()
	_load_maps()
	_init_default_config()
	_world = Node2D.new()
	_world.name = "World"
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	_build_ui()
	_create_pitch()


## 让观察界面与球场 HUD 随窗口一起缩放；只改本场景打开期间的窗口设置，离开时还原。
func _apply_content_scale() -> void:
	_window = get_window()
	if _window == null:
		return
	_saved_content_scale_mode = _window.content_scale_mode
	_saved_content_scale_aspect = _window.content_scale_aspect
	_saved_content_scale_size = _window.content_scale_size
	_saved_content_scale_factor = _window.content_scale_factor
	_window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	# 铺满窗口的可用区域并保持宽高比：窗口比例变化时内容等比缩放，多出的一边留空，不压扁或拉长。
	_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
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
	_refresh_panels()


## 离开场景树时解除暂停并还原窗口缩放设置，避免影响随后运行的场景。
func _exit_tree() -> void:
	var tree := get_tree()
	if tree != null:
		tree.paused = false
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


## 初始化默认阵容：我方固定角色组合，对手使用默认预设队伍。
func _init_default_config() -> void:
	_own_ids.clear()
	_own_ids.assign(DEFAULT_OWN_IDS)
	_opponent_ids.clear()
	_opponent_preset_index = 0
	var preset_index := _find_preset_index(DEFAULT_OPPONENT_TEAM_ID)
	if preset_index >= 0:
		_opponent_ids.assign(_preset_teams[preset_index].character_ids)
		_opponent_preset_index = preset_index + 1
	elif not _preset_teams.is_empty():
		_opponent_ids.assign(_preset_teams[0].character_ids)
		_opponent_preset_index = 1
	else:
		_opponent_ids.assign([&"david", &"ivy", &"alex"])


func _find_preset_index(team_id: StringName) -> int:
	for index in range(_preset_teams.size()):
		if _preset_teams[index].id == team_id:
			return index
	return -1


func _find_map_index(map_id: StringName) -> int:
	for index in range(_maps.size()):
		if _maps[index].id == map_id:
			return index
	return -1


## 创建观察界面：右上角控制区、右侧实时判断面板、底部事件日志与对局配置浮层。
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

	# 右上：配置摘要 + 两行按钮。
	var controls := PanelContainer.new()
	controls.name = "Controls"
	controls.anchor_left = 1.0
	controls.anchor_right = 1.0
	controls.offset_left = -236.0
	controls.offset_right = -8.0
	controls.offset_top = 8.0
	controls.offset_bottom = 112.0
	ui_root.add_child(controls)

	var controls_box := VBoxContainer.new()
	controls.add_child(controls_box)

	_header_label = Label.new()
	_header_label.add_theme_font_size_override("font_size", 10)
	_header_label.clip_text = true
	controls_box.add_child(_header_label)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls_box.add_child(grid)

	_pause_button = _make_button("暂停", _on_pause_pressed)
	grid.add_child(_pause_button)
	_step_button = _make_button("单步", _on_step_pressed)
	grid.add_child(_step_button)
	_speed_button = _make_button("速度 1.0x", _on_speed_pressed)
	grid.add_child(_speed_button)
	_restart_button = _make_button("重开", _on_restart_pressed)
	grid.add_child(_restart_button)

	# 右侧：带技能 AI 的实时技能判断，可滚动查看较多 AI。
	var live_panel := PanelContainer.new()
	live_panel.name = "LivePanel"
	live_panel.anchor_left = 1.0
	live_panel.anchor_right = 1.0
	live_panel.anchor_bottom = 1.0
	live_panel.offset_left = -236.0
	live_panel.offset_right = -8.0
	live_panel.offset_top = 118.0
	live_panel.offset_bottom = -196.0
	ui_root.add_child(live_panel)

	var live_box := VBoxContainer.new()
	live_panel.add_child(live_box)

	var live_title := Label.new()
	live_title.text = "AI 技能判断"
	live_title.add_theme_font_size_override("font_size", 12)
	live_box.add_child(live_title)

	var live_scroll := ScrollContainer.new()
	live_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	live_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	live_box.add_child(live_scroll)

	_live_label = Label.new()
	_live_label.add_theme_font_size_override("font_size", 11)
	_live_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_live_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_live_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	live_scroll.add_child(_live_label)

	# 底部：最近技能决策事件与对局配置入口。
	var event_panel := PanelContainer.new()
	event_panel.name = "EventPanel"
	event_panel.anchor_right = 1.0
	event_panel.anchor_top = 1.0
	event_panel.anchor_bottom = 1.0
	event_panel.offset_left = 8.0
	event_panel.offset_right = -8.0
	event_panel.offset_top = -196.0
	event_panel.offset_bottom = -8.0
	ui_root.add_child(event_panel)

	var event_box := VBoxContainer.new()
	event_panel.add_child(event_box)

	var event_header := HBoxContainer.new()
	event_box.add_child(event_header)

	var event_title := Label.new()
	event_title.text = "AI 技能决策日志（最近 %d 条）" % EVENT_DISPLAY_COUNT
	event_title.add_theme_font_size_override("font_size", 12)
	event_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	event_header.add_child(event_title)

	_config_button = _make_button("对局配置", _on_config_pressed)
	_config_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	event_header.add_child(_config_button)

	_hide_ui_button = _make_button("隐藏 UI", _on_hide_ui_pressed)
	_hide_ui_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	event_header.add_child(_hide_ui_button)

	_event_label = Label.new()
	_event_label.add_theme_font_size_override("font_size", 10)
	_event_label.clip_text = true
	_event_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	event_box.add_child(_event_label)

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
	panel.offset_top = -178.0
	panel.offset_bottom = 178.0
	_config_overlay.add_child(panel)

	var box := VBoxContainer.new()
	panel.add_child(box)

	var title := Label.new()
	title.text = "对局配置"
	title.add_theme_font_size_override("font_size", 14)
	box.add_child(title)

	var note := Label.new()
	note.text = "可选定地图与双方阵容；槽位顺序：门将/玩家位、前锋1、前锋2。可重复选择角色；应用后按新地图与新阵容重开。"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 10)
	box.add_child(note)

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

	var own_row := HBoxContainer.new()
	box.add_child(own_row)
	var own_label := Label.new()
	own_label.text = "我方"
	own_label.custom_minimum_size = Vector2(70.0, 0.0)
	own_row.add_child(own_label)
	for slot in range(3):
		var option := _make_character_option()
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
	var apply_button := Button.new()
	apply_button.text = "应用并重开"
	apply_button.focus_mode = Control.FOCUS_NONE
	apply_button.pressed.connect(_on_config_apply_pressed)
	actions.add_child(apply_button)
	var cancel_button := Button.new()
	cancel_button.text = "取消"
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.pressed.connect(_on_config_cancel_pressed)
	actions.add_child(cancel_button)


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


## 按当前地图与阵容创建一张新的观察用球场；保留当前暂停状态与时间倍率选择。
func _create_pitch() -> void:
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

	_pitch.ai_control_player = true
	_pitch.ai_debug_enabled = false
	_pitch.configure_observation_own_team(own_team)
	_pitch.configure_map(map_preset)
	_pitch.configure_opponent_team(opponent_team)
	# 观察界面始终响应，球场及其单位在暂停时停止。
	_pitch.process_mode = Node.PROCESS_MODE_PAUSABLE
	_world.add_child(_pitch)
	_pitch.set_observation_hud_visible(not _ui_hidden)
	_pitch.set_observation_time_scale(_current_speed())
	_pitch.match_finished.connect(_on_match_finished)

	_match_ended = false
	_config_text = "全 AI · %s · 对手 %s" % [
		map_preset.display_name if map_preset != null else "—",
		opponent_team.display_name if opponent_team != null else "—"]
	_refresh_header()
	_event_label.text = ""
	_refresh_controls()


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


## 刷新控制区上方文字：正常时显示配置摘要，结束后提示重开。
func _refresh_header() -> void:
	if _header_label == null:
		return
	_header_label.text = "对局结束 · 点重开继续" if _match_ended else _config_text


## 刷新控制按钮的文字与可用状态。
func _refresh_controls() -> void:
	if _pause_button == null:
		return
	var paused := get_tree().paused
	var locked := _stepping or _config_open
	_pause_button.text = "继续" if paused else "暂停"
	_pause_button.disabled = locked
	_step_button.disabled = not paused or locked
	_speed_button.disabled = locked
	_restart_button.disabled = locked
	_config_button.disabled = locked
	_hide_ui_button.disabled = locked
	_speed_button.text = "速度 %sx" % str(_current_speed())


## 刷新右侧实时判断与底部事件日志；暂停期间也会持续读取最近状态。
func _refresh_panels() -> void:
	if _live_label == null:
		return
	if _pitch == null or not is_instance_valid(_pitch):
		_live_label.text = ""
		_event_label.text = ""
		return
	_live_label.text = "\n".join(_pitch.get_ai_skill_observation_lines())

	var events := _pitch.get_ai_skill_events()
	var lines := PackedStringArray()
	var start := maxi(0, events.size() - EVENT_DISPLAY_COUNT)
	for index in range(start, events.size()):
		lines.append(_format_event(events[index]))
	_event_label.text = "\n".join(lines)


## 把一条技能决策事件格式化为单行日志。
func _format_event(event: Dictionary) -> String:
	var team_text := "我" if int(event.get("team", 0)) == AiController.Team.OWN else "敌"
	var role_text := "门将" if int(event.get("role", 0)) == AiController.Role.GOALKEEPER else "前锋"
	var time := float(event.get("time", 0.0))
	var unit_name := String(event.get("unit", ""))
	var skill_name := String(event.get("skill", ""))
	if bool(event.get("fired", false)):
		return "[%.1fs] %s%s %s · %s→%s · 已发 %.2f" % [
			time, team_text, role_text, unit_name, skill_name,
			String(event.get("target", "")), float(event.get("score", 0.0))]
	return "[%.1fs] %s%s %s · %s · 未发 %s" % [
		time, team_text, role_text, unit_name, skill_name,
		String(event.get("reason_text", ""))]


## 设置某个角色下拉的选中项；未知角色回退到第一项。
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
	_opponent_preset_option.select(_opponent_preset_index)
	_syncing_config_controls = false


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
	_opponent_preset_index = maxi(_opponent_preset_option.selected, 0)


func _on_config_pressed() -> void:
	if _stepping or _config_open:
		return
	_config_open = true
	_config_was_paused = get_tree().paused
	get_tree().paused = true
	_sync_config_controls()
	_config_overlay.visible = true
	_refresh_controls()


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


func _on_hide_ui_pressed() -> void:
	if _stepping or _config_open:
		return
	_set_ui_hidden(true)


func _on_show_ui_pressed() -> void:
	_set_ui_hidden(false)


## 隐藏或恢复观察界面与球场自带 HUD；隐藏后只保留“显示 UI”按钮。
func _set_ui_hidden(hidden: bool) -> void:
	_ui_hidden = hidden
	if _ui_root != null:
		_ui_root.visible = not hidden
	if _show_ui_button != null:
		_show_ui_button.visible = hidden
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.set_observation_hud_visible(not hidden)
	_refresh_controls()


func _on_pause_pressed() -> void:
	if _stepping or _config_open:
		return
	get_tree().paused = not get_tree().paused
	_refresh_controls()


## 暂停时只推进一个物理帧：短暂解除暂停并在下一物理帧开始前重新暂停。
func _on_step_pressed() -> void:
	if _stepping or _config_open or not get_tree().paused:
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
	if _stepping or _config_open:
		return
	_speed_index = (_speed_index + 1) % SPEED_OPTIONS.size()
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.set_observation_time_scale(_current_speed())
	_refresh_controls()


func _on_restart_pressed() -> void:
	if _stepping or _config_open:
		return
	_create_pitch()


func _on_match_finished() -> void:
	_match_ended = true
	_refresh_header()
	_refresh_controls()
