extends Control

## 比赛准备：
## 左栏只显示队伍全部队员的头像与名字，队友可拖到地图上的我方前锋重生点；
## 队友也可从地图拖动换位或拖到空白处下场；玩家固定为门将，不能拖动；
## 中栏地图略缩图显示可点击的双方重生点与角色名；右栏预览选中的球员（含对方），
## 名字下方显示等级与经验条（敌方仅显示等级），并显示其上场状态。
## 位置选择直接写入 RunState.lineup，下一场准备阶段自动沿用上一场的选人。

signal advanced

const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")
const SKILL_TABLE: SkillTable = preload("res://scenes/match/skill_table.tres")
const PLAYER_AVATAR_COLOR := Color(0.35, 1.0, 0.55, 1.0)
const TEAMMATE_AVATAR_COLOR := Color(0.35, 0.65, 1.0, 1.0)


## 左栏队员行：点击预览；非玩家行可拖动，拖到地图的我方前锋位完成上场。
class PrepareMemberRow extends Button:
	const DRAG_AVATAR := preload("res://scripts/flow/prepare_drag_avatar.gd")

	var profile_id: StringName = &""
	var drag_display_name := ""
	var avatar_color := Color.WHITE
	var draggable := false

	func _get_drag_data(_at_position: Vector2) -> Variant:
		if not draggable or profile_id == &"":
			return null
		set_drag_preview(DRAG_AVATAR.create(drag_display_name, avatar_color))
		return {"kind": &"prepare_member", "profile_id": profile_id, "from_slot": -1}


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
@onready var detail_skills: Label = %DetailSkills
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


func _ready() -> void:
	button.pressed.connect(_on_button_pressed)
	map_preview.spawn_pressed.connect(_on_spawn_pressed)
	map_preview.member_dropped.connect(_on_member_dropped)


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


## 左栏：只建立“头像 + 名字”的队员行，顺序与 run.roster 一致。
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
		detail_skills.text = ""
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
		detail_skills.text = "技能\n右键：%s\nShift：%s" % [
			_skill_name(profile.skill_ids[0]),
			_skill_name(profile.skill_ids[1]),
		]

	_update_lineup_status()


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


func _skill_name(skill_id: StringName) -> String:
	if skill_id == &"":
		return "—"
	var skill := SKILL_TABLE.get_by_id(skill_id)
	return skill.get_display_text() if skill != null else String(skill_id)


func _on_button_pressed() -> void:
	advanced.emit()
