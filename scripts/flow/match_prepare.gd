extends Control

## 比赛准备：
## 左栏只显示队伍全部队员的头像与名字，队友可拖到地图上的我方前锋重生点；
## 队友也可从地图拖动换位或拖到空白处下场；玩家固定为门将，不能拖动；
## 中栏地图略缩图显示可点击的双方重生点与角色名；右栏预览选中的球员（含对方），
## 名字下方显示等级与经验条（敌方仅显示等级），并显示其上场状态。
## 左栏每行右侧固定显示两个技能图标，已上场队员的名字变灰；左栏宽度不随名字长短变化。
## 右栏两个技能各占一行：方形图标加技能全称；鼠标悬停该行时在下方显示技能名、词条与简介。
## 位置选择直接写入 RunState.lineup，下一场准备阶段自动沿用上一场的选人。

signal advanced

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


## 技能图标：沿用 HUD 的占位样式（技能底色加技能名首字），只负责显示；悬停由所在行处理。
class SkillIcon extends ColorRect:
	const EMPTY_COLOR := Color(0.14, 0.17, 0.22, 0.95)

	var caption: Label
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
		show_skill(null)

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

@onready var map_label: Label = %MapLabel
@onready var enemy_label: Label = %EnemyLabel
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
@onready var target_label: Label = %TargetLabel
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
## 右栏的两个技能图标，与技能栏位一一对应；只显示图标，详细说明在悬停提示中。
var _skill_icons: Array[SkillIcon] = []
## 右栏两行技能的全称标签，与技能栏位一一对应。
var _skill_name_labels: Array[Label] = []
## 当前鼠标悬停的图标下标；-1 表示没有悬停任何技能图标。
var _hovered_skill_icon := -1


func _ready() -> void:
	button.pressed.connect(_on_button_pressed)
	map_preview.spawn_pressed.connect(_on_spawn_pressed)
	map_preview.member_dropped.connect(_on_member_dropped)
	for index in range(2):
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.add_theme_constant_override("separation", 8)
		row.mouse_entered.connect(_on_skill_row_hovered.bind(index))
		row.mouse_exited.connect(_on_skill_row_unhovered.bind(index))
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


## 由流程层在挂载后调用，显示本轮摘要、当前场地图略缩图、对手队伍与上场选人。
func show_run(
	run: RunState,
	map_preset: MapPreset,
	enemy_team: TeamPreset,
	enemy_text: String = "—"
) -> void:
	_run = run
	_enemy_team = enemy_team
	map_label.text = "地图：%s" % (map_preset.display_name if map_preset != null else "—")
	enemy_label.text = "对手：%s" % enemy_text
	map_preview.show_map(map_preset)

	_fill_member_list()
	_update_map_roster()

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
	if _run == null or slot < 0 or slot >= RunState.POSITION_COUNT:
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
	if _run == null:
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


## 刷新右栏预览与当前上场状态；预览对象可以是任意我方队员或对方槽位角色。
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
			"血量：%.0f" % Unit.BASE_MAX_HEALTH,
			"速度：%.0f" % profile.move_speed,
			"力量：%.0f" % profile.attack_power,
			"体型：%.2f" % profile.body_scale,
		]))

	_update_skill_icons(profile)
	_update_lineup_status()


## 按预览球员的两个技能栏位刷新图标；没有球员或空栏位显示空图标。
func _update_skill_icons(profile: UnitProfile) -> void:
	for slot in range(_skill_icons.size()):
		var skill := _profile_skill(profile, slot)
		_skill_icons[slot].show_skill(skill)
		if slot < _skill_name_labels.size():
			_skill_name_labels[slot].text = _skill_full_name(skill)
	_refresh_skill_tooltip()


func _profile_skill(profile: UnitProfile, slot: int) -> Skill:
	if profile == null or slot < 0 or slot >= profile.skill_ids.size():
		return null
	return SKILL_TABLE.get_by_id(profile.skill_ids[slot])


func _skill_full_name(skill: Skill) -> String:
	if skill == null:
		return "未装备技能"
	return skill.name if not skill.name.is_empty() else String(skill.id)


func _on_skill_row_hovered(index: int) -> void:
	_hovered_skill_icon = index
	_refresh_skill_tooltip()


func _on_skill_row_unhovered(index: int) -> void:
	if _hovered_skill_icon != index:
		return
	_hovered_skill_icon = -1
	_refresh_skill_tooltip()


## 悬停详情面板直接显示在技能行下方；鼠标离开该行即收起。
func _refresh_skill_tooltip() -> void:
	if _hovered_skill_icon < 0 or _hovered_skill_icon >= _skill_icons.size():
		skill_tooltip.visible = false
		return
	skill_tooltip_label.text = _skill_detail_text(_skill_icons[_hovered_skill_icon].current_skill)
	skill_tooltip.visible = true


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


## 右栏状态行：显示预览球员实际占用的位置，未上场队友提示需要拖到前锋位。
func _update_lineup_status() -> void:
	if _preview_is_enemy:
		target_label.text = "对方球员（仅预览）"
		return
	if _run == null or _preview_profile_id == &"":
		target_label.text = "上场位置：未选择队员"
		return
	var profile := _run.get_profile_by_id(_preview_profile_id)
	if profile == null:
		target_label.text = "上场位置：未上场"
		return
	if profile.is_user:
		target_label.text = "上场位置：门将（固定）"
		return
	for slot in range(1, RunState.POSITION_COUNT):
		if _run.lineup[slot] == profile.id:
			target_label.text = "上场位置：%s" % RunState.POSITION_NAMES[slot]
			return
	target_label.text = "上场位置：未上场"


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
	advanced.emit()
