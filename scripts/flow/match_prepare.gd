extends Control

## 比赛准备：
## 左栏只显示队伍全部队员的头像与名字，队友可拖到地图上的我方前锋重生点；
## 队友也可从地图拖动换位或拖到空白处下场；玩家固定为门将，不能拖动；
## 中栏真实球场上的交互层显示可点击的双方重生点与角色名，并高亮当前查看详情的角色；
## 右栏预览选中的球员（含对方），名字下方显示等级与经验条（敌方仅显示等级）。
## 左栏每行右侧固定显示两个技能图标，已上场队员的名字变灰；左栏宽度不随名字长短变化。
## 右栏两个技能各占一行：方形图标加技能全称；默认查看第一个技能，点击图标或文字切换详情，
## 当前查看的技能图标带一圈高亮。
## 位置选择直接写入 RunState.lineup，下一场准备阶段自动沿用上一场的选人。

signal advanced
signal start_transition_finished
signal pause_transition_finished
signal resume_transition_finished

## 准备界面与暂停界面共用的面板滑出/滑入、标签淡出与底部栏过渡时长，单位：秒。
@export var panel_transition_duration: float = 0.35

enum ScreenMode { PREPARE, PAUSE, INACTIVE }

const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")
const SKILL_TABLE: SkillTable = preload("res://scenes/match/skill_table.tres")
const PLAYER_AVATAR_COLOR := Color(0.35, 1.0, 0.55, 1.0)
const TEAMMATE_AVATAR_COLOR := Color(0.35, 0.65, 1.0, 1.0)


## 左栏队员行：点击预览；非玩家行可拖动，拖到地图的我方前锋位完成上场。
class PrepareMemberRow extends Button:
	const DRAG_AVATAR := preload("res://scripts/flow/prepare_drag_avatar.gd")
	const ON_FIELD_NAME_COLOR := Color(0.45, 0.48, 0.54, 1.0)

	var profile_id: StringName = &""
	var drag_display_name := ""
	var avatar_color := Color.WHITE
	var draggable := false
	var name_label: Label

	## 已上场（在 RunState.lineup 中）的名字变灰，未上场恢复主题默认颜色。
	func set_on_field(on_field: bool) -> void:
		if name_label == null:
			return
		if on_field:
			name_label.add_theme_color_override("font_color", ON_FIELD_NAME_COLOR)
		else:
			name_label.remove_theme_color_override("font_color")

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if not draggable or profile_id == &"":
			return null
		set_drag_preview(DRAG_AVATAR.create(drag_display_name, avatar_color))
		return {"kind": &"prepare_member", "profile_id": profile_id, "from_slot": -1}


## 技能图标：沿用 HUD 的占位样式（技能底色加技能名首字），只负责显示；点击由所在行处理。
class SkillIcon extends ColorRect:
	const EMPTY_COLOR := Color(0.14, 0.17, 0.22, 0.95)
	const HIGHLIGHT_COLOR := Color(0.95, 0.85, 0.45, 1.0)

	var caption: Label
	var highlight: Panel
	var current_skill: Skill

	func _init(icon_size: float) -> void:
		custom_minimum_size = Vector2(icon_size, icon_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		color = EMPTY_COLOR
		caption = Label.new()
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		caption.add_theme_color_override("font_color", Color.WHITE)
		caption.add_theme_color_override("font_outline_color", Color.BLACK)
		caption.add_theme_constant_override("outline_size", 2)
		caption.add_theme_font_size_override("font_size", int(icon_size * 0.5))
		add_child(caption)
		caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		highlight = Panel.new()
		highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var highlight_style := StyleBoxFlat.new()
		highlight_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
		highlight_style.border_color = HIGHLIGHT_COLOR
		highlight_style.set_border_width_all(2)
		highlight_style.set_corner_radius_all(5)
		highlight.add_theme_stylebox_override("panel", highlight_style)
		add_child(highlight)
		highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		highlight.offset_left = -3.0
		highlight.offset_top = -3.0
		highlight.offset_right = 3.0
		highlight.offset_bottom = 3.0
		highlight.visible = false
		show_skill(null)

	func set_highlighted(highlighted: bool) -> void:
		highlight.visible = highlighted

	func show_skill(new_skill: Skill) -> void:
		current_skill = new_skill
		if new_skill == null:
			color = EMPTY_COLOR
			caption.text = "—"
			return
		color = new_skill.icon_color
		caption.text = _skill_initial(new_skill)

	func _skill_initial(skill: Skill) -> String:
		if not skill.name.is_empty():
			return skill.name.substr(0, 1)
		var skill_id := String(skill.id)
		return skill_id.substr(0, 1).to_upper() if not skill_id.is_empty() else "—"


const SKILL_ICON_SIZE := 40.0
const MEMBER_SKILL_ICON_SIZE := 24.0

@onready var background: ColorRect = $Background
@onready var margin: MarginContainer = $Margin
@onready var root_box: VBoxContainer = $Margin/Root
@onready var title_label: Label = $Margin/Root/Title
@onready var info_row: HBoxContainer = $Margin/Root/InfoRow
@onready var columns: HBoxContainer = $Margin/Root/Columns
@onready var left_panel: PanelContainer = $Margin/Root/Columns/LeftPanel
@onready var center_panel: PanelContainer = $Margin/Root/Columns/CenterPanel
@onready var center_margin: MarginContainer = $Margin/Root/Columns/CenterPanel/CenterMargin
@onready var center_content: VBoxContainer = $Margin/Root/Columns/CenterPanel/CenterMargin/CenterContent
@onready var map_legend: Label = $Margin/Root/Columns/CenterPanel/CenterMargin/CenterContent/MapLegend
@onready var right_panel: PanelContainer = $Margin/Root/Columns/RightPanel
@onready var bottom_bar: HBoxContainer = $Margin/Root/BottomBar
@onready var bottom_spacer: Control = $Margin/Root/BottomBar/BottomSpacer
@onready var stage_label: Label = %StageLabel
@onready var map_label: Label = %MapLabel
@onready var member_list: VBoxContainer = %MemberList
@onready var map_preview: MapPreview = %MapPreview
@onready var detail_name: Label = %DetailName
@onready var experience_row: HBoxContainer = %ExperienceRow
@onready var detail_level: Label = %DetailLevel
@onready var experience_bar: ProgressBar = %ExperienceBar
@onready var experience_value: Label = %ExperienceValue
@onready var detail_stats: Label = %DetailStats
@onready var detail_skills: VBoxContainer = %DetailSkills
@onready var skill_icons: VBoxContainer = %SkillIcons
@onready var skill_tooltip: PanelContainer = %SkillTooltip
@onready var skill_tooltip_label: Label = %SkillTooltipLabel
@onready var button: Button = %Button

## 当前 Run；选择上场队员时直接写回它的 lineup。
var _run: RunState
## 当前场对手预设队伍；用于地图上的敌方角色名与右栏预览。
var _enemy_team: TeamPreset
## 队员行按钮：profile id -> Button。
var _member_buttons := {}
## 当前预览的球员：我方用 profile id，敌方用槽位索引，二者互斥。
var _preview_profile_id: StringName = &""
var _preview_is_enemy := false
var _preview_enemy_slot := -1
## 右栏的两个技能图标，与技能栏位一一对应；当前查看详情的图标带高亮。
var _skill_icons: Array[SkillIcon] = []
## 右栏两行技能的全称标签，与技能栏位一一对应。
var _skill_name_labels: Array[Label] = []
## 当前右栏查看详情的技能栏位下标；切换预览球员时回到 0（第一个技能）。
var _selected_skill_index := 0
## 当前覆盖层模式：准备、只读暂停或比赛中的非活动状态。
var _screen_mode: ScreenMode = ScreenMode.INACTIVE
## 绑定的真实球场；准备拖动成功时同步刷新其预览单位。
var _pitch: Pitch
## 转场期间锁定按钮、拖动与点击。
var _interaction_locked := false
## 覆盖层自己的转场补间；新转场开始前统一结束旧补间，避免叠加。
var _ui_tween: Tween
## 准备布局下左右面板的静止位置；滑出/滑入都以它为基准。
var _left_rest_x := 0.0
var _right_rest_x := 0.0
var _has_rest_positions := false
## 当前正在播放的转场类型；用于拒绝过期回调。
var _active_transition := &""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	modulate.a = 0.0
	background.visible = false
	_configure_overlay_mouse_filters()
	button.pressed.connect(_on_button_pressed)
	map_preview.spawn_pressed.connect(_on_spawn_pressed)
	map_preview.member_dropped.connect(_on_member_dropped)
	resized.connect(_on_root_resized)
	for index in range(2):
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row.add_theme_constant_override("separation", 8)
		row.gui_input.connect(_on_skill_row_gui_input.bind(index))
		skill_icons.add_child(row)
		var icon := SkillIcon.new(SKILL_ICON_SIZE)
		row.add_child(icon)
		_skill_icons.append(icon)
		var name_label := Label.new()
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name_label)
		_skill_name_labels.append(name_label)


## 只让可交互的面板/按钮/球场交互层接收鼠标；透明覆盖层的装饰容器全部放行。
func _configure_overlay_mouse_filters() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pass_through: Array[Control] = [
		background, margin, root_box, title_label, info_row, columns,
		center_panel, center_margin, center_content, map_legend,
		bottom_bar, bottom_spacer,
	]
	for control in pass_through:
		if control != null:
			control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE


## 由流程层在挂载后调用，显示比赛阶段与地图名称、上场选人，并绑定中央的真实球场。
func show_run(
	run: RunState,
	map_preset: MapPreset,
	enemy_team: TeamPreset,
	stage_text: String = "—",
	pitch: Pitch = null
) -> void:
	_run = run
	_enemy_team = enemy_team
	_pitch = pitch
	_screen_mode = ScreenMode.PREPARE
	_interaction_locked = false
	_active_transition = &""
	_kill_ui_tween()
	modulate.a = 1.0
	map_label.text = map_preset.display_name if map_preset != null and not map_preset.display_name.is_empty() else "—"
	stage_label.text = stage_text if not stage_text.is_empty() else "—"
	map_preview.bind_pitch(_pitch)
	map_preview.set_mode(MapPreview.Mode.PREPARE)
	map_preview.set_interaction_locked(false)

	_fill_member_list()
	_set_rows_draggable(true)
	_update_map_roster()
	_apply_prepare_visual_state()

	# 默认预览门将位已分配的队员，否则预览队伍第一人。
	var initial_profile := run.get_lineup_profile(0)
	if initial_profile == null and not run.roster.is_empty():
		initial_profile = run.roster[0]
	if initial_profile != null:
		_set_preview_own(initial_profile.id)
	else:
		_preview_is_enemy = false
		_preview_profile_id = &""
		_preview_enemy_slot = -1
		_sync_member_buttons()
		_show_preview()
	call_deferred("_capture_panel_rest_positions")


func _apply_prepare_visual_state() -> void:
	background.visible = false
	title_label.modulate.a = 1.0
	info_row.modulate.a = 1.0
	map_legend.modulate.a = 1.0
	bottom_bar.modulate.a = 1.0
	left_panel.modulate.a = 1.0
	right_panel.modulate.a = 1.0
	left_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	right_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	button.text = "开始比赛"
	button.disabled = false
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _on_root_resized() -> void:
	if _screen_mode == ScreenMode.PREPARE and not _interaction_locked:
		call_deferred("_capture_panel_rest_positions")


func _capture_panel_rest_positions() -> void:
	if _screen_mode != ScreenMode.PREPARE or _interaction_locked:
		return
	if not is_inside_tree() or left_panel == null or right_panel == null:
		return
	_left_rest_x = left_panel.position.x
	_right_rest_x = right_panel.position.x
	_has_rest_positions = true


func _panel_slide_targets() -> Dictionary:
	return {
		"left": _left_rest_x - left_panel.size.x - 32.0,
		"right": _right_rest_x + right_panel.size.x + 32.0,
	}


func _kill_ui_tween() -> void:
	if _ui_tween != null and _ui_tween.is_valid():
		_ui_tween.kill()
	_ui_tween = null


func _create_ui_tween() -> Tween:
	_kill_ui_tween()
	_ui_tween = create_tween()
	_ui_tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_ui_tween.set_ignore_time_scale(true)
	return _ui_tween


func _set_rows_draggable(enabled: bool) -> void:
	if _run == null:
		return
	for profile in _run.roster:
		if profile == null:
			continue
		var row: PrepareMemberRow = _member_buttons.get(profile.id)
		if row != null:
			row.draggable = enabled and not profile.is_user


## 点击“开始比赛”：锁定交互，准备交互层与多余标签退出，左右面板向两侧滑出。
func play_match_start_transition() -> void:
	if _screen_mode != ScreenMode.PREPARE or _interaction_locked:
		return
	_capture_panel_rest_positions()
	_interaction_locked = true
	_active_transition = &"start"
	_set_rows_draggable(false)
	map_preview.set_interaction_locked(true)
	map_preview.set_mode(MapPreview.Mode.DISABLED)
	button.disabled = true
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_panel.modulate.a = 1.0
	right_panel.modulate.a = 1.0
	var targets := _panel_slide_targets()
	var duration := maxf(panel_transition_duration, 0.0)
	var tween := _create_ui_tween()
	tween.set_parallel(true)
	tween.tween_property(left_panel, "position:x", float(targets["left"]), duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(right_panel, "position:x", float(targets["right"]), duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for node in [title_label, info_row, map_legend, bottom_bar]:
		tween.tween_property(node, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.chain().tween_callback(_on_start_transition_tween_finished)


func _on_start_transition_tween_finished() -> void:
	if _active_transition != &"start":
		return
	_active_transition = &""
	_screen_mode = ScreenMode.INACTIVE
	left_panel.modulate.a = 0.0
	right_panel.modulate.a = 0.0
	start_transition_finished.emit()


## 暂停：恢复左右赛前 UI 为只读浏览模式，不显示固定重生点名字与拖放标记。
func enter_pause_mode() -> void:
	if _pitch == null or not is_instance_valid(_pitch):
		return
	if _screen_mode != ScreenMode.INACTIVE and _screen_mode != ScreenMode.PAUSE:
		return
	_kill_ui_tween()
	_screen_mode = ScreenMode.PAUSE
	_interaction_locked = true
	_active_transition = &"pause"
	_set_rows_draggable(false)
	button.text = "继续比赛"
	button.disabled = true
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_bar.modulate.a = 0.0
	left_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_panel.modulate.a = 1.0
	right_panel.modulate.a = 1.0
	map_preview.set_mode(MapPreview.Mode.PAUSE_READONLY)
	map_preview.set_interaction_locked(true)
	if not _has_rest_positions:
		_left_rest_x = left_panel.position.x
		_right_rest_x = right_panel.position.x
		_has_rest_positions = true
	var targets := _panel_slide_targets()
	left_panel.position.x = float(targets["left"])
	right_panel.position.x = float(targets["right"])
	var duration := maxf(panel_transition_duration, 0.0)
	var tween := _create_ui_tween()
	tween.set_parallel(true)
	tween.tween_property(left_panel, "position:x", _left_rest_x, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(right_panel, "position:x", _right_rest_x, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(bottom_bar, "modulate:a", 1.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.chain().tween_callback(_on_pause_transition_tween_finished)


func _on_pause_transition_tween_finished() -> void:
	if _active_transition != &"pause":
		return
	_active_transition = &""
	pause_transition_finished.emit()


## 暂停转场全部完成（相机也已拉远）后解除只读交互锁；仍不可拖动改阵。
func finish_pause_transition() -> void:
	if _screen_mode != ScreenMode.PAUSE:
		return
	_interaction_locked = false
	left_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	right_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	button.disabled = false
	button.mouse_filter = Control.MOUSE_FILTER_STOP
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_preview.set_interaction_locked(false)
	_set_rows_draggable(false)


## 点击“继续比赛”或再次按 Esc：暂停 UI 退出，左右面板向两侧滑出。
func play_resume_transition() -> void:
	if _screen_mode != ScreenMode.PAUSE or _active_transition != &"":
		return
	_interaction_locked = true
	_active_transition = &"resume"
	_set_rows_draggable(false)
	button.disabled = true
	button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_preview.set_interaction_locked(true)
	map_preview.set_mode(MapPreview.Mode.DISABLED)
	var targets := _panel_slide_targets()
	var duration := maxf(panel_transition_duration, 0.0)
	var tween := _create_ui_tween()
	tween.set_parallel(true)
	tween.tween_property(left_panel, "position:x", float(targets["left"]), duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(right_panel, "position:x", float(targets["right"]), duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(bottom_bar, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.chain().tween_callback(_on_resume_transition_tween_finished)


func _on_resume_transition_tween_finished() -> void:
	if _active_transition != &"resume":
		return
	_active_transition = &""
	_screen_mode = ScreenMode.INACTIVE
	left_panel.modulate.a = 0.0
	right_panel.modulate.a = 0.0
	bottom_bar.modulate.a = 0.0
	resume_transition_finished.emit()


## 左栏：建立“头像 + 名字 + 两个技能图标”的队员行，顺序与 run.roster 一致。
func _fill_member_list() -> void:
	for child in member_list.get_children():
		member_list.remove_child(child)
		child.queue_free()
	_member_buttons.clear()

	for profile in _run.roster:
		if profile == null:
			continue
		var avatar_color := PLAYER_AVATAR_COLOR if profile.is_user else TEAMMATE_AVATAR_COLOR
		var row := PrepareMemberRow.new()
		row.profile_id = profile.id
		row.drag_display_name = profile.display_name
		row.avatar_color = avatar_color
		row.draggable = not profile.is_user
		row.custom_minimum_size = Vector2(0, 46)
		row.toggle_mode = true
		row.focus_mode = Control.FOCUS_NONE
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.clip_contents = true
		if profile.is_user:
			row.tooltip_text = "玩家固定为门将，不能拖动"
		else:
			row.tooltip_text = "点击预览；拖到地图上的我方前锋重生点即可上场"
		row.pressed.connect(_on_member_pressed.bind(profile.id))

		var margin := MarginContainer.new()
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_top", 5)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_bottom", 5)
		row.add_child(margin)
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

		var content := HBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_theme_constant_override("separation", 10)
		margin.add_child(content)

		var avatar := Label.new()
		avatar.text = profile.display_name.substr(0, 1) if not profile.display_name.is_empty() else "?"
		avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		avatar.custom_minimum_size = Vector2(32, 32)
		avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		avatar.add_theme_font_size_override("font_size", 16)
		avatar.add_theme_color_override("font_color", Color.WHITE)
		var avatar_style := StyleBoxFlat.new()
		avatar_style.bg_color = avatar_color
		avatar_style.set_corner_radius_all(4)
		avatar.add_theme_stylebox_override("normal", avatar_style)
		content.add_child(avatar)

		# 名字放在独立裁剪框里：名字再长也不会改变行宽或左栏宽度，只会省略显示。
		var name_box := Control.new()
		name_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_box.clip_contents = true
		name_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(name_box)

		var name_label := Label.new()
		name_label.text = profile.display_name
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_box.add_child(name_label)
		name_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.name_label = name_label

		# 技能图标靠行右侧，排在名字之后；不拦截点击与拖动，由整行按钮处理。
		var skills_row := HBoxContainer.new()
		skills_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skills_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		skills_row.add_theme_constant_override("separation", 4)
		content.add_child(skills_row)
		for slot in range(2):
			var skill_icon := SkillIcon.new(MEMBER_SKILL_ICON_SIZE)
			skill_icon.show_skill(_profile_skill(profile, slot))
			skills_row.add_child(skill_icon)

		member_list.add_child(row)
		_member_buttons[profile.id] = row
	_update_member_lineup_styles()


func _on_member_pressed(profile_id: StringName) -> void:
	_set_preview_own(profile_id)


func _set_preview_own(profile_id: StringName) -> void:
	_preview_is_enemy = false
	_preview_profile_id = profile_id
	_preview_enemy_slot = -1
	_sync_member_buttons()
	_show_preview()


## 地图重生点被点击：我方预览该位置队员（空位保留当前预览），敌方只切换预览。
func _on_spawn_pressed(is_own: bool, slot: int) -> void:
	if _run == null or _interaction_locked or slot < 0 or slot >= RunState.POSITION_COUNT:
		return

	if is_own:
		var profile := _run.get_lineup_profile(slot)
		if profile != null:
			_set_preview_own(profile.id)
		else:
			if _preview_is_enemy:
				_preview_is_enemy = false
				_preview_profile_id = &""
				_preview_enemy_slot = -1
				_sync_member_buttons()
			_show_preview()
		return

	_preview_is_enemy = true
	_preview_profile_id = &""
	_preview_enemy_slot = slot
	_sync_member_buttons()
	_show_preview()


## 地图收到队友拖放：左侧名单拖入前锋位、场上队友拖到另一前锋位换位，拖到空白处下场。
func _on_member_dropped(profile_id: StringName, _from_slot: int, target_slot: int) -> void:
	if _run == null or _screen_mode != ScreenMode.PREPARE or _interaction_locked:
		return
	var profile := _run.get_profile_by_id(profile_id)
	if profile == null or profile.is_user:
		return
	var source_slot := _find_forward_slot(profile_id)
	var changed := false
	if target_slot < 0:
		if source_slot > 0:
			changed = _run.set_lineup_slot(source_slot, &"")
	else:
		if target_slot <= 0 or target_slot >= RunState.POSITION_COUNT:
			return
		if source_slot > 0 and source_slot != target_slot:
			changed = _run.swap_lineup_slots(source_slot, target_slot)
		elif source_slot != target_slot:
			changed = _run.set_lineup_slot(target_slot, profile_id)
		else:
			changed = true
	if not changed:
		return
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.sync_preview_lineup()
	_update_map_roster()
	_set_preview_own(profile_id)


## 当前阵容中该队友占用的前锋位；未上场返回 -1。
func _find_forward_slot(profile_id: StringName) -> int:
	if _run == null:
		return -1
	for slot in range(1, RunState.POSITION_COUNT):
		if _run.lineup[slot] == profile_id:
			return slot
	return -1


## 把 RunState.lineup 与对手队伍的角色名同步到地图略缩图。
func _update_map_roster() -> void:
	var own_ids: Array[StringName] = []
	var own_names: Array[String] = []
	for slot in range(RunState.POSITION_COUNT):
		var profile := _run.get_lineup_profile(slot)
		own_ids.append(profile.id if profile != null else &"")
		own_names.append(profile.display_name if profile != null else "")
	var enemy_names: Array[String] = []
	for slot in range(RunState.POSITION_COUNT):
		var template := _enemy_template_for_slot(slot)
		enemy_names.append(template.name if template != null else "")
	map_preview.set_roster_names(own_names, enemy_names, own_ids)
	_update_member_lineup_styles()


## 按当前 lineup 刷新左栏名字颜色：已上场的队员名字变灰。
func _update_member_lineup_styles() -> void:
	for profile_id in _member_buttons:
		var row: PrepareMemberRow = _member_buttons[profile_id]
		row.set_on_field(_run != null and _run.lineup.has(profile_id))


func _sync_member_buttons() -> void:
	for profile_id in _member_buttons:
		var row: Button = _member_buttons[profile_id]
		row.set_pressed_no_signal(not _preview_is_enemy and profile_id == _preview_profile_id)


## 刷新右栏预览与地图选中高亮；预览对象可以是任意我方队员或对方槽位角色。
func _show_preview() -> void:
	var profile: UnitProfile

	if _preview_is_enemy:
		profile = _preview_enemy_profile()
	elif _preview_profile_id != &"" and _run != null:
		profile = _run.get_profile_by_id(_preview_profile_id)

	if profile == null:
		detail_name.text = "未选择队员"
		experience_row.visible = false
		detail_level.text = ""
		detail_stats.text = ""
	else:
		detail_name.text = profile.display_name
		experience_row.visible = true
		detail_level.text = "Lv.%d" % profile.level
		var is_own := _run != null and _run.roster.has(profile)
		experience_bar.visible = is_own
		experience_value.visible = is_own
		if is_own:
			var experience_to_next := profile.get_experience_to_next_level()
			experience_bar.max_value = float(experience_to_next)
			experience_bar.value = float(clampi(profile.experience, 0, experience_to_next))
			experience_value.text = "%d/%d" % [profile.experience, experience_to_next]
		detail_stats.text = "\n".join(PackedStringArray([
			"血量：%.0f" % profile.max_health,
			"速度：%.0f" % profile.move_speed,
			"力量：%.0f" % profile.attack_power,
		]))

	_selected_skill_index = 0
	_update_skill_icons(profile)
	_sync_map_selection()


## 按预览球员的两个技能栏位刷新图标；没有球员或空栏位显示空图标。
func _update_skill_icons(profile: UnitProfile) -> void:
	for slot in range(_skill_icons.size()):
		var skill := _profile_skill(profile, slot)
		_skill_icons[slot].show_skill(skill)
		_skill_icons[slot].set_highlighted(slot == _selected_skill_index and skill != null)
		if slot < _skill_name_labels.size():
			_skill_name_labels[slot].text = _skill_full_name(skill)
	_refresh_skill_detail()


func _profile_skill(profile: UnitProfile, slot: int) -> Skill:
	if profile == null or slot < 0 or slot >= profile.skill_ids.size():
		return null
	return SKILL_TABLE.get_by_id(profile.skill_ids[slot])


func _skill_full_name(skill: Skill) -> String:
	if skill == null:
		return "未装备技能"
	return skill.name if not skill.name.is_empty() else String(skill.id)


## 点击技能图标或其名称：切换右栏当前查看详情的技能栏位。
func _on_skill_row_gui_input(event: InputEvent, index: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return
	if _interaction_locked or _screen_mode == ScreenMode.INACTIVE:
		return
	_select_skill(index)


func _select_skill(index: int) -> void:
	if index < 0 or index >= _skill_icons.size() or index == _selected_skill_index:
		return
	_selected_skill_index = index
	for slot in range(_skill_icons.size()):
		var skill := _skill_icons[slot].current_skill
		_skill_icons[slot].set_highlighted(slot == _selected_skill_index and skill != null)
	_refresh_skill_detail()


## 技能详情面板常驻在技能行下方，显示当前选中技能的词条与简介。
func _refresh_skill_detail() -> void:
	skill_tooltip.visible = true
	if _selected_skill_index < 0 or _selected_skill_index >= _skill_icons.size():
		skill_tooltip_label.text = _skill_detail_text(null)
		return
	skill_tooltip_label.text = _skill_detail_text(_skill_icons[_selected_skill_index].current_skill)


func _skill_detail_text(skill: Skill) -> String:
	if skill == null:
		return "未装备技能"
	var title := skill.name if not skill.name.is_empty() else String(skill.id)
	var tag_text := skill.get_tags_text()
	if tag_text.is_empty():
		tag_text = "无"
	var description := skill.description.strip_edges()
	if description.is_empty():
		description = "暂无简介"
	return "%s\n词条：%s\n简介：%s" % [title, tag_text, description]


## 在地图上高亮当前右栏预览的角色：我方按 lineup 槽位，敌方按预览槽位。
func _sync_map_selection() -> void:
	if _preview_is_enemy:
		map_preview.set_preview_selection(false, _preview_enemy_slot)
		return
	if _run == null or _preview_profile_id == &"":
		map_preview.set_preview_selection(true, -1)
		return
	for slot in range(RunState.POSITION_COUNT):
		if _run.lineup[slot] == _preview_profile_id:
			map_preview.set_preview_selection(true, slot)
			return
	map_preview.set_preview_selection(true, -1)


## 当前预览的敌方槽位对应角色；缺失时返回 null。
func _preview_enemy_profile() -> UnitProfile:
	var template := _enemy_template_for_slot(_preview_enemy_slot)
	if template == null:
		return null
	return UnitProfile.from_template(template, false)


func _enemy_template_for_slot(slot: int) -> CharacterTemplate:
	if _enemy_team == null or slot < 0 or slot >= _enemy_team.character_ids.size():
		return null
	return CHARACTER_TABLE.get_by_id(_enemy_team.character_ids[slot])


func _on_button_pressed() -> void:
	if _interaction_locked:
		return
	advanced.emit()
