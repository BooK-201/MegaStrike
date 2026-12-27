extends Control

## 基地界面（meta）：多个子界面的入口。顶栏显示奖金与赛事状态；
## 入口页提供“训练场”“升级”“招募”“比赛”四个入口；“训练场”转发给流程层进入训练场（见 flow），
## “升级”“招募”“比赛”为子界面按钮，子界面返回后回到入口。
## 升级：队员头像列表、3D 角色正面站立预览与队员详情/技能训练（原训练子界面，见 training.gd）；
## 招募：候选三选一（见 recruit.gd）；比赛：赛程表与进入准备/开始新赛事（见 schedule.gd）。
## 只保存 Run 与只读表的引用并转发子界面请求，不缓存金币与阵容副本；每次子界面操作后重新从 Run 读取并刷新顶栏。

signal start_match_requested
signal new_tournament_requested
signal training_ground_requested

const TRAINING_SCENE: PackedScene = preload("res://scenes/meta/training.tscn")
const RECRUIT_SCENE: PackedScene = preload("res://scenes/meta/recruit.tscn")
const SCHEDULE_SCENE: PackedScene = preload("res://scenes/meta/schedule.tscn")

enum SubView { ENTRY, TRAINING, RECRUIT, SCHEDULE }

const COLOR_TITLE := Color(0.95, 0.97, 1.0, 1.0)
const COLOR_DIM := Color(0.58, 0.65, 0.76, 1.0)
const COLOR_WINNER := Color(1.0, 0.84, 0.35, 1.0)

var _run: RunState
var _character_table: CharacterTable
var _skill_table: SkillTable

## 当前显示的子界面；界面本地状态，不保存任何 Run 数据副本。
var _active_view: SubView = SubView.ENTRY
var _locked: bool = false

var _coins_label: Label
var _status_label: Label
var _entry_view: CenterContainer
var _entry_buttons: Array[Button] = []
var _training_view: Control
var _recruit_view: Control
var _schedule_view: Control


func _ready() -> void:
	_build_ui()
	_show_entry()


## 由流程层在挂载后调用；只保存 Run 与只读表的引用，界面数据每次都从 Run 重新读取。
func show_run(run: RunState, character_table: CharacterTable, skill_table: SkillTable) -> void:
	_run = run
	_character_table = character_table
	_skill_table = skill_table
	_locked = false
	_show_entry()


func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = Color(0.047, 0.055, 0.078, 1.0)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	margin.add_child(root)

	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", 10)
	root.add_child(top_bar)

	var title := Label.new()
	title.text = "基地"
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", COLOR_TITLE)
	top_bar.add_child(title)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_bar.add_child(top_spacer)

	_coins_label = Label.new()
	_coins_label.add_theme_font_size_override("font_size", 18)
	_coins_label.add_theme_color_override("font_color", COLOR_WINNER)
	top_bar.add_child(_coins_label)

	_status_label = Label.new()
	_status_label.add_theme_font_size_override("font_size", 13)
	_status_label.add_theme_color_override("font_color", COLOR_DIM)
	root.add_child(_status_label)

	var content := Control.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(content)

	_build_entry_view(content)
	_build_subviews(content)


## 入口页：训练场、升级、招募、比赛四个入口居中排列。
func _build_entry_view(parent: Control) -> void:
	_entry_view = CenterContainer.new()
	_entry_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	parent.add_child(_entry_view)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 14)
	_entry_view.add_child(buttons)

	_add_request_button(buttons, "训练场", _on_training_ground_pressed)
	_add_entry_button(buttons, "升级", SubView.TRAINING)
	_add_entry_button(buttons, "招募", SubView.RECRUIT)
	_add_entry_button(buttons, "比赛", SubView.SCHEDULE)


func _add_entry_button(parent: VBoxContainer, text: String, view: SubView) -> void:
	var button := _create_entry_button(parent, text)
	button.pressed.connect(_open_view.bind(view))


func _add_request_button(parent: VBoxContainer, text: String, callback: Callable) -> void:
	var button := _create_entry_button(parent, text)
	button.pressed.connect(callback)


func _create_entry_button(parent: VBoxContainer, text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(260, 56)
	button.add_theme_font_size_override("font_size", 20)
	parent.add_child(button)
	_entry_buttons.append(button)
	return button


func _build_subviews(parent: Control) -> void:
	_training_view = TRAINING_SCENE.instantiate()
	_configure_subview(_training_view, parent)
	_training_view.connect("back_requested", _on_subview_back_requested)
	_training_view.connect("run_changed", _on_training_run_changed)

	_recruit_view = RECRUIT_SCENE.instantiate()
	_configure_subview(_recruit_view, parent)
	_recruit_view.connect("back_requested", _on_subview_back_requested)
	_recruit_view.connect("run_changed", _on_training_run_changed)

	_schedule_view = SCHEDULE_SCENE.instantiate()
	_configure_subview(_schedule_view, parent)
	_schedule_view.connect("back_requested", _on_subview_back_requested)
	_schedule_view.connect("start_match_requested", _on_schedule_start_match_requested)
	_schedule_view.connect("new_tournament_requested", _on_schedule_new_tournament_requested)


func _configure_subview(view: Control, parent: Control) -> void:
	parent.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	view.visible = false


func _open_view(view: SubView) -> void:
	if _locked:
		return
	match view:
		SubView.TRAINING:
			_training_view.call("show_run", _run, _character_table, _skill_table)
		SubView.RECRUIT:
			_recruit_view.call("show_run", _run, _character_table, _skill_table)
		SubView.SCHEDULE:
			_schedule_view.call("show_run", _run, _character_table, _skill_table)
		_:
			return
	_active_view = view
	_apply_view_visibility()
	_refresh_header()


func _show_entry() -> void:
	if _locked:
		return
	_active_view = SubView.ENTRY
	_apply_view_visibility()
	_refresh_header()


func _apply_view_visibility() -> void:
	_entry_view.visible = _active_view == SubView.ENTRY
	_training_view.visible = _active_view == SubView.TRAINING
	_recruit_view.visible = _active_view == SubView.RECRUIT
	_schedule_view.visible = _active_view == SubView.SCHEDULE


func _refresh_header() -> void:
	if _run == null:
		_coins_label.text = "奖金：—"
		_status_label.text = "尚未创建 Run。"
	else:
		_coins_label.text = "奖金：%d" % _run.coins
		if _run.tournament == null:
			_status_label.text = "尚未创建赛事。"
		else:
			_status_label.text = _run.tournament.get_status_text()
	for button in _entry_buttons:
		button.disabled = _locked


func _on_subview_back_requested() -> void:
	_show_entry()


func _on_training_run_changed() -> void:
	_refresh_header()


func _on_schedule_start_match_requested() -> void:
	if _locked or _run == null or _run.tournament == null:
		return
	_locked = true
	_refresh_header()
	start_match_requested.emit()


func _on_schedule_new_tournament_requested() -> void:
	if _locked or _run == null or _run.tournament == null:
		return
	_locked = true
	_refresh_header()
	new_tournament_requested.emit()


## 训练场：转发给流程层挂载基础球场；流程切屏后本界面会被释放。
func _on_training_ground_pressed() -> void:
	if _locked or _run == null:
		return
	_locked = true
	_refresh_header()
	training_ground_requested.emit()
