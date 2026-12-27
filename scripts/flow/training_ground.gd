extends Control

## 训练场覆盖层：顶部操作教程、右上角返回基地按钮与 Esc 打开的设置面板。
## 设置面板可改键位（键盘按键或鼠标按键，冲突时与另一动作交换）、恢复默认并返回基地；
## 面板打开时暂停场景树，关闭后恢复；未打开面板时 Esc 只打开面板，不退出训练场。
## 键位改动只写入运行时 InputMap，不落盘。

signal exit_requested
signal infinite_cooldown_changed(enabled: bool)

const BINDABLE_ACTIONS: Array[StringName] = [
	&"player_move_up",
	&"player_move_down",
	&"player_move_left",
	&"player_move_right",
	&"player_strike",
	&"player_skill_1",
	&"player_skill_2",
	&"player_skill_cancel",
]

const ACTION_LABELS := {
	&"player_move_up": "向上移动",
	&"player_move_down": "向下移动",
	&"player_move_left": "向左移动",
	&"player_move_right": "向右移动",
	&"player_strike": "踢球",
	&"player_skill_1": "技能一",
	&"player_skill_2": "技能二",
	&"player_skill_cancel": "取消技能瞄准",
}

const MOUSE_WHEEL_BUTTONS: Array[MouseButton] = [
	MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT,
]

const COLOR_PANEL_BG := Color(0.075, 0.09, 0.125, 0.98)
const COLOR_PANEL_BORDER := Color(0.18, 0.22, 0.3, 1.0)
const COLOR_TITLE := Color(0.95, 0.97, 1.0, 1.0)
const COLOR_TEXT := Color(0.88, 0.92, 0.98, 1.0)
const COLOR_DIM := Color(0.58, 0.65, 0.76, 1.0)

## 首次进入训练场时记录的工程默认键位；同一次运行内重复进入和“恢复默认”共用该快照。
static var _default_bindings := {}

@onready var back_button: Button = %BackButton
@onready var tutorial_label: Label = %TutorialLabel

var _settings_root: Control
var _settings_open := false
## 正在等待改键的动作；空表示没有在捕获输入。
var _capture_action: StringName = &""
var _binding_buttons := {}
var _infinite_cooldown_enabled := false
var _infinite_cooldown_button: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_capture_default_bindings()
	_build_settings_panel()
	back_button.pressed.connect(_on_back_button_pressed)
	_refresh_binding_ui()


func _exit_tree() -> void:
	if _settings_open and get_tree() != null:
		get_tree().paused = false


## 面板未打开时按 Esc 打开面板；面板打开时按 Esc 关闭面板；改键中按 Esc 先取消改键。
func _input(event: InputEvent) -> void:
	if _capture_action != &"":
		_handle_capture_event(event)
		get_viewport().set_input_as_handled()
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	if _settings_open:
		_close_settings()
	else:
		_open_settings()
	get_viewport().set_input_as_handled()


func _capture_default_bindings() -> void:
	if not _default_bindings.is_empty():
		return
	for action in BINDABLE_ACTIONS:
		var events: Array[InputEvent] = []
		for event in InputMap.action_get_events(action):
			events.append(event.duplicate() as InputEvent)
		_default_bindings[action] = events


## 设置面板：半透明遮罩 + 居中面板，列出可改键动作、当前键位与恢复默认/返回基地/关闭按钮。
func _build_settings_panel() -> void:
	_settings_root = Control.new()
	_settings_root.name = "SettingsPanel"
	_settings_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_settings_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_root.visible = false
	add_child(_settings_root)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_settings_root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_settings_root.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_PANEL_BG
	style.border_color = COLOR_PANEL_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	panel.add_child(root)

	var title := Label.new()
	title.text = "设置"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", COLOR_TITLE)
	root.add_child(title)

	var hint := Label.new()
	hint.text = "点击动作右侧按键后，按下新的键盘按键或鼠标按键；Esc 取消改键或关闭面板。"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", COLOR_DIM)
	root.add_child(hint)

	for action in BINDABLE_ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		root.add_child(row)

		var name_label := Label.new()
		name_label.text = String(ACTION_LABELS.get(action, String(action)))
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.add_theme_font_size_override("font_size", 15)
		name_label.add_theme_color_override("font_color", COLOR_TEXT)
		row.add_child(name_label)

		var binding_button := _make_panel_button("")
		binding_button.custom_minimum_size = Vector2(150, 34)
		binding_button.pressed.connect(_on_binding_button_pressed.bind(action))
		row.add_child(binding_button)
		_binding_buttons[action] = binding_button

	var cooldown_row := HBoxContainer.new()
	cooldown_row.add_theme_constant_override("separation", 12)
	root.add_child(cooldown_row)

	var cooldown_label := Label.new()
	cooldown_label.text = "无限冷却（踢球与技能无冷却）"
	cooldown_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cooldown_label.add_theme_font_size_override("font_size", 15)
	cooldown_label.add_theme_color_override("font_color", COLOR_TEXT)
	cooldown_row.add_child(cooldown_label)

	_infinite_cooldown_button = _make_panel_button("关")
	_infinite_cooldown_button.custom_minimum_size = Vector2(150, 34)
	_infinite_cooldown_button.pressed.connect(_on_infinite_cooldown_pressed)
	cooldown_row.add_child(_infinite_cooldown_button)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	root.add_child(footer)

	var reset_button := _make_panel_button("恢复默认")
	reset_button.pressed.connect(_on_reset_defaults_pressed)
	footer.add_child(reset_button)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(spacer)

	var base_button := _make_panel_button("返回基地")
	base_button.pressed.connect(_on_back_button_pressed)
	footer.add_child(base_button)

	var close_button := _make_panel_button("关闭")
	close_button.pressed.connect(_close_settings)
	footer.add_child(close_button)


func _make_panel_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(92, 34)
	button.focus_mode = Control.FOCUS_NONE
	return button


func _open_settings() -> void:
	if _settings_open:
		return
	_settings_open = true
	_settings_root.visible = true
	_refresh_binding_ui()
	if get_tree() != null:
		get_tree().paused = true


func _close_settings() -> void:
	if not _settings_open:
		return
	_capture_action = &""
	_settings_open = false
	_settings_root.visible = false
	if get_tree() != null:
		get_tree().paused = false
	_refresh_binding_ui()


func _on_binding_button_pressed(action: StringName) -> void:
	if not _settings_open:
		return
	_capture_action = action
	_refresh_binding_ui()


## 改键捕获期间的事件：忽略松开与滚轮，Esc 取消，按键或鼠标键按下后写入键位。
func _handle_capture_event(event: InputEvent) -> void:
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if not key_event.pressed or key_event.echo:
			return
		if key_event.keycode == KEY_ESCAPE or key_event.physical_keycode == KEY_ESCAPE:
			_cancel_capture()
			return
		var new_key := InputEventKey.new()
		new_key.device = -1
		if key_event.physical_keycode != 0:
			new_key.physical_keycode = key_event.physical_keycode
		else:
			new_key.keycode = key_event.keycode
		_assign_binding(_capture_action, new_key)
		return
	if event is InputEventMouseButton:
		var mouse_event := event as InputEventMouseButton
		if not mouse_event.pressed:
			return
		if MOUSE_WHEEL_BUTTONS.has(mouse_event.button_index):
			return
		var new_mouse := InputEventMouseButton.new()
		new_mouse.device = -1
		new_mouse.button_index = mouse_event.button_index
		_assign_binding(_capture_action, new_mouse)


func _cancel_capture() -> void:
	if _capture_action == &"":
		return
	_capture_action = &""
	_refresh_binding_ui()


## 写入新键位：与原键位相同则不处理；与另一动作冲突时把当前动作的旧键位换给另一动作。
func _assign_binding(action: StringName, new_event: InputEvent) -> void:
	_capture_action = &""
	var previous := _get_primary_event(action)
	if previous != null and _events_equal(previous, new_event):
		_refresh_binding_ui()
		return
	var previous_copy: InputEvent = previous.duplicate() as InputEvent if previous != null else null
	for other in BINDABLE_ACTIONS:
		if other == action:
			continue
		if _action_has_event(other, new_event):
			_replace_binding(other, previous_copy)
			break
	_replace_binding(action, new_event)
	_refresh_binding_ui()


func _replace_binding(action: StringName, event: InputEvent) -> void:
	InputMap.action_erase_events(action)
	if event != null:
		InputMap.action_add_event(action, event)


func _get_primary_event(action: StringName) -> InputEvent:
	var events := InputMap.action_get_events(action)
	if events.is_empty():
		return null
	return events[0]


func _action_has_event(action: StringName, target: InputEvent) -> bool:
	for event in InputMap.action_get_events(action):
		if _events_equal(event, target):
			return true
	return false


func _events_equal(left: InputEvent, right: InputEvent) -> bool:
	if left is InputEventKey and right is InputEventKey:
		return _key_identity(left as InputEventKey) == _key_identity(right as InputEventKey)
	if left is InputEventMouseButton and right is InputEventMouseButton:
		return (
			(left as InputEventMouseButton).button_index
			== (right as InputEventMouseButton).button_index)
	return false


func _key_identity(event: InputEventKey) -> int:
	return event.physical_keycode if event.physical_keycode != 0 else event.keycode


func _refresh_binding_ui() -> void:
	for action in BINDABLE_ACTIONS:
		var button: Button = _binding_buttons.get(action)
		if button == null:
			continue
		if action == _capture_action:
			button.text = "请按键…"
		else:
			button.text = _binding_label(action)
	if _infinite_cooldown_button != null:
		_infinite_cooldown_button.text = "开" if _infinite_cooldown_enabled else "关"
	_refresh_tutorial()


func _on_infinite_cooldown_pressed() -> void:
	if not _settings_open:
		return
	_infinite_cooldown_enabled = not _infinite_cooldown_enabled
	_refresh_binding_ui()
	infinite_cooldown_changed.emit(_infinite_cooldown_enabled)


## 顶部操作教程：按当前运行时键位显示移动、踢球与两个技能按键。
func _refresh_tutorial() -> void:
	if tutorial_label == null:
		return
	var up := _binding_label(&"player_move_up")
	var left := _binding_label(&"player_move_left")
	var down := _binding_label(&"player_move_down")
	var right := _binding_label(&"player_move_right")
	var movement := "%s/%s/%s/%s" % [up, left, down, right]
	if up == "W" and left == "A" and down == "S" and right == "D":
		movement = "WASD"
	tutorial_label.text = "%s 移动，鼠标瞄准，%s 踢球，%s/%s 释放技能，用球击破对方的球门得分" % [
		movement,
		_binding_label(&"player_strike"),
		_binding_label(&"player_skill_1"),
		_binding_label(&"player_skill_2"),
	]


func _binding_label(action: StringName) -> String:
	var event := _get_primary_event(action)
	if event == null:
		return "未绑定"
	if event is InputEventKey:
		var key_code := _key_identity(event as InputEventKey)
		var key_name := OS.get_keycode_string(key_code)
		return key_name if not key_name.is_empty() else "未绑定"
	if event is InputEventMouseButton:
		match (event as InputEventMouseButton).button_index:
			MOUSE_BUTTON_LEFT:
				return "左键"
			MOUSE_BUTTON_RIGHT:
				return "右键"
			MOUSE_BUTTON_MIDDLE:
				return "中键"
			MOUSE_BUTTON_XBUTTON1:
				return "鼠标侧键1"
			MOUSE_BUTTON_XBUTTON2:
				return "鼠标侧键2"
			var other:
				return "鼠标键%d" % int(other)
	return "未绑定"


func _on_reset_defaults_pressed() -> void:
	_capture_action = &""
	for action in BINDABLE_ACTIONS:
		InputMap.action_erase_events(action)
		var events: Array = _default_bindings.get(action, [])
		for event in events:
			if event is InputEvent:
				InputMap.action_add_event(action, (event as InputEvent).duplicate() as InputEvent)
	_refresh_binding_ui()


func _on_back_button_pressed() -> void:
	_close_settings()
	exit_requested.emit()
