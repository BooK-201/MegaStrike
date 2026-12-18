extends Control

## 比赛准备：
## 左栏只显示队伍全部队员的头像与名字；中栏地图略缩图显示可点击的双方重生点与角色名；
## 右栏预览选中的球员（含对方），点击“上场”把预览中的我方队员放到地图上选中的位置。
## 位置选择直接写入 RunState.lineup，下一场准备阶段自动沿用上一场的选人。

signal advanced

const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")
const SKILL_TABLE: SkillTable = preload("res://scenes/match/skill_table.tres")
const PLAYER_AVATAR_COLOR := Color(0.35, 1.0, 0.55, 1.0)
const TEAMMATE_AVATAR_COLOR := Color(0.35, 0.65, 1.0, 1.0)

@onready var seed_label: Label = %SeedLabel
@onready var map_label: Label = %MapLabel
@onready var enemy_label: Label = %EnemyLabel
@onready var member_list: VBoxContainer = %MemberList
@onready var map_preview: MapPreview = %MapPreview
@onready var detail_name: Label = %DetailName
@onready var detail_tag: Label = %DetailTag
@onready var detail_stats: Label = %DetailStats
@onready var detail_skills: Label = %DetailSkills
@onready var target_label: Label = %TargetLabel
@onready var assign_button: Button = %AssignButton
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
## 当前选中的我方上场位置；-1 表示尚未在地图上选择位置。
var _selected_position := -1


func _ready() -> void:
	button.pressed.connect(_on_button_pressed)
	assign_button.pressed.connect(_on_assign_pressed)
	map_preview.spawn_pressed.connect(_on_spawn_pressed)


## 由流程层在挂载后调用，显示本轮摘要、当前场地图略缩图、对手队伍与上场选人。
func show_run(
	run: RunState,
	map_preset: MapPreset,
	enemy_team: TeamPreset,
	enemy_text: String = "—"
) -> void:
	_run = run
	_enemy_team = enemy_team
	seed_label.text = "随机种子：%d" % run.run_seed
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


## 左栏：只建立“头像 + 名字”的队员行，顺序与 run.roster 一致。
func _fill_member_list() -> void:
	for child in member_list.get_children():
		member_list.remove_child(child)
		child.queue_free()
	_member_buttons.clear()

	for profile in _run.roster:
		if profile == null:
			continue
		var row := Button.new()
		row.custom_minimum_size = Vector2(0, 46)
		row.toggle_mode = true
		row.focus_mode = Control.FOCUS_NONE
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.clip_contents = true
		row.tooltip_text = profile.display_name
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
		avatar_style.bg_color = PLAYER_AVATAR_COLOR if profile.is_user else TEAMMATE_AVATAR_COLOR
		avatar_style.set_corner_radius_all(4)
		avatar.add_theme_stylebox_override("normal", avatar_style)
		content.add_child(avatar)

		var name_label := Label.new()
		name_label.text = profile.display_name
		name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.custom_minimum_size = Vector2(0, 0)
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(name_label)

		member_list.add_child(row)
		_member_buttons[profile.id] = row


func _on_member_pressed(profile_id: StringName) -> void:
	_set_preview_own(profile_id)


func _set_preview_own(profile_id: StringName) -> void:
	_preview_is_enemy = false
	_preview_profile_id = profile_id
	_preview_enemy_slot = -1
	_sync_member_buttons()
	_show_preview()


## 地图重生点被点击：我方点选位置并预览该位置队员（空位保留当前预览），敌方只切换预览。
func _on_spawn_pressed(is_own: bool, slot: int) -> void:
	if _run == null or slot < 0 or slot >= RunState.POSITION_COUNT:
		return

	if is_own:
		_selected_position = slot
		map_preview.set_selected_own_slot(slot)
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


func _on_assign_pressed() -> void:
	if not _can_assign():
		return
	if not _run.set_lineup_slot(_selected_position, _preview_profile_id):
		return
	_update_map_roster()
	_show_preview()


func _can_assign() -> bool:
	return (
		_run != null
		and not _preview_is_enemy
		and _selected_position >= 0
		and _preview_profile_id != &""
		and _run.get_profile_by_id(_preview_profile_id) != null
	)


## 把 RunState.lineup 与对手队伍的角色名同步到地图略缩图。
func _update_map_roster() -> void:
	var own_names: Array[String] = []
	for position in range(RunState.POSITION_COUNT):
		var profile := _run.get_lineup_profile(position)
		own_names.append(profile.display_name if profile != null else "")
	var enemy_names: Array[String] = []
	for position in range(RunState.POSITION_COUNT):
		var template := _enemy_template_for_slot(position)
		enemy_names.append(template.name if template != null else "")
	map_preview.set_roster_names(own_names, enemy_names)
	map_preview.set_selected_own_slot(_selected_position)


func _sync_member_buttons() -> void:
	for profile_id in _member_buttons:
		var row: Button = _member_buttons[profile_id]
		row.set_pressed_no_signal(not _preview_is_enemy and profile_id == _preview_profile_id)


## 刷新右栏预览与“上场”按钮状态；预览对象可以是任意我方队员或对方槽位角色。
func _show_preview() -> void:
	var profile: UnitProfile
	var identity := ""
	var position_text := "—"

	if _preview_is_enemy:
		profile = _preview_enemy_profile()
		identity = "对方"
		if _preview_enemy_slot >= 0 and _preview_enemy_slot < RunState.POSITION_COUNT:
			position_text = RunState.POSITION_NAMES[_preview_enemy_slot]
	elif _preview_profile_id != &"" and _run != null:
		profile = _run.get_profile_by_id(_preview_profile_id)
		if profile != null:
			identity = "玩家本人" if profile.is_user else "队友"
			position_text = _lineup_position_text(profile.id)

	if profile == null:
		detail_name.text = "未选择队员"
		detail_tag.text = ""
		detail_stats.text = ""
		detail_skills.text = ""
	else:
		detail_name.text = profile.display_name
		detail_tag.text = "特质：%s    身份：%s    位置：%s" % [
			String(profile.tag) if profile.tag != &"" else "—",
			identity,
			position_text,
		]
		var stat_lines := PackedStringArray([
			"移动速度：%.0f" % profile.move_speed,
			"攻击力：%.0f" % profile.attack_power,
			"体型倍率：%.2f" % profile.body_scale,
			"击打冷却：%.2f 秒" % profile.strike_cooldown,
		])
		if _run != null and _run.roster.has(profile):
			stat_lines.append("等级：%d" % profile.level)
			stat_lines.append("经验：%d/%d" % [profile.experience, profile.get_experience_to_next_level()])
		detail_stats.text = "\n".join(stat_lines)
		detail_skills.text = "技能\n右键：%s\nShift：%s" % [
			_skill_name(profile.skill_ids[0]),
			_skill_name(profile.skill_ids[1]),
		]

	_update_assign_state()


func _update_assign_state() -> void:
	if _selected_position >= 0:
		target_label.text = "上场位置：%s" % RunState.POSITION_NAMES[_selected_position]
	else:
		target_label.text = "上场位置：未选择（点击地图上的我方重生点）"

	var can_assign := _can_assign()
	assign_button.disabled = not can_assign
	if can_assign:
		var profile := _run.get_profile_by_id(_preview_profile_id)
		assign_button.tooltip_text = "把 %s 放到%s" % [
			profile.display_name,
			RunState.POSITION_NAMES[_selected_position],
		]
	elif _preview_is_enemy:
		assign_button.tooltip_text = "对方球员不能上场"
	elif _selected_position < 0:
		assign_button.tooltip_text = "先点击地图上的我方重生点选择位置"
	else:
		assign_button.tooltip_text = "先从左侧选择我方队员"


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


## 队员当前占用的位置名；未上场时返回“未上场”。
func _lineup_position_text(profile_id: StringName) -> String:
	for position in range(RunState.POSITION_COUNT):
		if _run != null and _run.lineup[position] == profile_id:
			return RunState.POSITION_NAMES[position]
	return "未上场"


func _skill_name(skill_id: StringName) -> String:
	if skill_id == &"":
		return "—"
	var skill := SKILL_TABLE.get_by_id(skill_id)
	return skill.name if skill != null else String(skill_id)


func _on_button_pressed() -> void:
	advanced.emit()
