extends Control

## 角色池作者工具：提供“按池管理”和“按角色管理”两个等价视图。
## 两个视图只修改同一份 CharacterPoolTable；角色稀有度变化会写回 CharacterTable。
## 独立运行，不参与 flow / run / match，也不自动写入任何资源。

const CHARACTER_TABLE_PATH := "res://scenes/match/character_table.tres"
const POOL_TABLE_PATH := "res://scenes/match/character_pool_table.tres"
const SKILL_TABLE_PATH := "res://scenes/match/skill_table.tres"

var character_table: CharacterTable
var pool_table: CharacterPoolTable
var skill_table: SkillTable

var _selected_pool: CharacterPool
var _selected_character: CharacterTemplate
var _pool_dirty := false
var _characters_dirty := false
var _building := false
var _notice := ""

var _status_label: Label
var _tabs: TabContainer

var _pool_list: ItemList
var _pool_id_edit: LineEdit
var _pool_name_edit: LineEdit
var _pool_search: LineEdit
var _pool_entries_scroll: ScrollContainer
var _pool_entries_box: VBoxContainer
var _delete_pool_button: Button

var _character_search: LineEdit
var _character_list: ItemList
var _character_summary_label: Label
var _character_info_label: Label
var _rarity_option: OptionButton
var _character_pools_scroll: ScrollContainer
var _character_pools_box: VBoxContainer

var _issue_text: TextEdit
var _delete_pool_dialog: ConfirmationDialog
var _rarity_dialog: ConfirmationDialog
var _rarity_rows_box: VBoxContainer
var _rarity_error_label: Label


func _ready() -> void:
	_build_ui()
	_load_data()
	_refresh_all()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_S and event.ctrl_pressed:
			_on_save_pressed()
			get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# 界面构建
# ---------------------------------------------------------------------------

func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_bottom", 10)
	add_child(margin)

	var root_box := _make_vbox(margin, 8)
	var top_row := _make_hbox(root_box, 8)
	var title := _make_label(top_row, "角色池编辑器")
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status_label = _make_label(top_row, "")
	_status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var validate_button := _make_button(top_row, "校验", _on_validate_pressed)
	validate_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var save_button := _make_button(top_row, "保存全部", _on_save_pressed)
	save_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(_on_tab_changed)
	root_box.add_child(_tabs)
	_build_pool_tab()
	_build_character_tab()

	var issue_title := _make_label(root_box, "校验结果")
	issue_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_issue_text = TextEdit.new()
	_issue_text.editable = false
	_issue_text.custom_minimum_size = Vector2(0, 92)
	_issue_text.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	root_box.add_child(_issue_text)

	_delete_pool_dialog = ConfirmationDialog.new()
	_delete_pool_dialog.title = "删除角色池"
	_delete_pool_dialog.ok_button_text = "删除"
	_delete_pool_dialog.cancel_button_text = "取消"
	_delete_pool_dialog.confirmed.connect(_delete_selected_pool)
	add_child(_delete_pool_dialog)

	_build_rarity_dialog()


func _build_pool_tab() -> void:
	var tab := Control.new()
	tab.name = "按池管理"
	_tabs.add_child(tab)
	var split := HSplitContainer.new()
	split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tab.add_child(split)

	var left := _make_vbox(split, 6)
	left.custom_minimum_size = Vector2(230, 0)
	_make_label(left, "角色池")
	_pool_list = ItemList.new()
	_pool_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pool_list.item_selected.connect(_on_pool_selected)
	left.add_child(_pool_list)
	var pool_buttons := _make_hbox(left, 6)
	var new_pool_button := _make_button(pool_buttons, "新建池", _on_new_pool_pressed)
	new_pool_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_delete_pool_button = _make_button(pool_buttons, "删除池", _on_delete_pool_pressed)
	_delete_pool_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var right := _make_vbox(split, 6)
	right.custom_minimum_size = Vector2(540, 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var form := GridContainer.new()
	form.columns = 2
	right.add_child(form)
	_make_label(form, "池 ID")
	_pool_id_edit = LineEdit.new()
	_pool_id_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pool_id_edit.tooltip_text = "稳定引用 id；被流程或 Run 配置引用后不要随意改名。"
	_pool_id_edit.text_changed.connect(_on_pool_id_changed)
	form.add_child(_pool_id_edit)
	_make_label(form, "显示名称")
	_pool_name_edit = LineEdit.new()
	_pool_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pool_name_edit.text_changed.connect(_on_pool_name_changed)
	form.add_child(_pool_name_edit)

	_pool_search = LineEdit.new()
	_pool_search.placeholder_text = "搜索角色名、id、职业或稀有度"
	_pool_search.text_changed.connect(_on_pool_search_changed)
	right.add_child(_pool_search)
	_make_label(right, "成员（勾选加入；未勾选的单独权重不生效）")
	_pool_entries_scroll = ScrollContainer.new()
	_pool_entries_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pool_entries_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_pool_entries_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(_pool_entries_scroll)
	_pool_entries_box = _make_vbox(_pool_entries_scroll, 4)
	_pool_entries_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _build_character_tab() -> void:
	var tab := Control.new()
	tab.name = "按角色管理"
	_tabs.add_child(tab)
	var split := HSplitContainer.new()
	split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tab.add_child(split)

	var left := _make_vbox(split, 6)
	left.custom_minimum_size = Vector2(280, 0)
	_make_label(left, "角色")
	_character_search = LineEdit.new()
	_character_search.placeholder_text = "搜索角色名、id、职业或稀有度"
	_character_search.text_changed.connect(_on_character_search_changed)
	left.add_child(_character_search)
	_character_list = ItemList.new()
	_character_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_character_list.item_selected.connect(_on_character_selected)
	left.add_child(_character_list)

	var right := _make_vbox(split, 6)
	right.custom_minimum_size = Vector2(540, 0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_summary_label = _make_label(right, "未选择角色")
	_character_summary_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rarity_row := _make_hbox(right, 6)
	_make_label(rarity_row, "稀有度")
	_rarity_option = OptionButton.new()
	_rarity_option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rarity_option.item_selected.connect(_on_rarity_selected)
	rarity_row.add_child(_rarity_option)
	var rarity_button := _make_button(rarity_row, "编辑稀有度权重", _open_rarity_dialog)
	rarity_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_character_info_label = _make_label(right, "")
	_character_info_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_character_info_label.custom_minimum_size = Vector2(0, 104)
	_character_info_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_make_label(right, "所属池与权重")
	_character_pools_scroll = ScrollContainer.new()
	_character_pools_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_character_pools_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_pools_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(_character_pools_scroll)
	_character_pools_box = _make_vbox(_character_pools_scroll, 4)
	_character_pools_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _build_rarity_dialog() -> void:
	_rarity_dialog = ConfirmationDialog.new()
	_rarity_dialog.title = "稀有度默认权重"
	_rarity_dialog.ok_button_text = "应用"
	_rarity_dialog.cancel_button_text = "取消"
	_rarity_dialog.confirmed.connect(_apply_rarity_edits)
	add_child(_rarity_dialog)

	var content := _make_vbox(_rarity_dialog, 6)
	content.custom_minimum_size = Vector2(560, 300)
	_make_label(content, "每个稀有度 id 对应一个默认绝对权重；角色未设置稀有度或缺少配置时使用中性回退权重。")
	var header := _make_hbox(content, 6)
	var id_header := _make_label(header, "稀有度 id")
	id_header.custom_minimum_size.x = 220
	var weight_header := _make_label(header, "默认权重")
	weight_header.custom_minimum_size.x = 130
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(scroll)
	_rarity_rows_box = _make_vbox(scroll, 4)
	_rarity_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var add_button := _make_button(content, "添加稀有度", _on_add_rarity_row)
	add_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_rarity_error_label = _make_label(content, "")
	_rarity_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# ---------------------------------------------------------------------------
# 数据载入与通用刷新
# ---------------------------------------------------------------------------

func _load_data() -> void:
	character_table = load(CHARACTER_TABLE_PATH) as CharacterTable
	if character_table == null:
		push_error("角色池编辑器：无法载入角色表 %s" % CHARACTER_TABLE_PATH)
	pool_table = load(POOL_TABLE_PATH) as CharacterPoolTable
	if pool_table == null:
		pool_table = CharacterPoolTable.new()
		_pool_dirty = true
		_notice = "池表不存在，已新建内存数据；保存后写入目标路径。"
	skill_table = load(SKILL_TABLE_PATH) as SkillTable

	if pool_table.pools.size() > 0:
		_selected_pool = pool_table.pools[0]
	if character_table != null and character_table.characters.size() > 0:
		_selected_character = character_table.characters[0]


func _refresh_all() -> void:
	_refresh_pool_list()
	_refresh_character_list()
	_refresh_pool_detail()
	_refresh_character_detail()
	_update_save_status()
	_validate_all()


func _refresh_pool_list() -> void:
	if _pool_list == null:
		return
	_building = true
	_pool_list.clear()
	var selected_index := -1
	if pool_table != null:
		for pool in pool_table.pools:
			if pool == null:
				continue
			var index := _pool_list.add_item(_pool_display_name(pool))
			_pool_list.set_item_metadata(index, pool)
			if pool == _selected_pool:
				selected_index = index
	if selected_index < 0 and _pool_list.item_count > 0:
		selected_index = 0
		_selected_pool = _pool_list.get_item_metadata(0) as CharacterPool
	if selected_index >= 0:
		_pool_list.select(selected_index)
	_building = false
	if _delete_pool_button != null:
		_delete_pool_button.disabled = _selected_pool == null


func _refresh_character_list() -> void:
	if _character_list == null:
		return
	_building = true
	_character_list.clear()
	var filter := _character_search.text if _character_search != null else ""
	var selected_index := -1
	if character_table != null:
		for template in character_table.characters:
			if template == null or not _matches_filter(template, filter):
				continue
			var index := _character_list.add_item(_character_option_name(template))
			_character_list.set_item_metadata(index, template)
			if template == _selected_character:
				selected_index = index
	if selected_index < 0 and _character_list.item_count > 0:
		selected_index = 0
		_selected_character = _character_list.get_item_metadata(0) as CharacterTemplate
	elif _character_list.item_count == 0:
		_selected_character = null
	if selected_index >= 0:
		_character_list.select(selected_index)
	_building = false


func _refresh_pool_detail() -> void:
	var has_pool := _selected_pool != null
	_pool_id_edit.editable = has_pool
	_pool_name_edit.editable = has_pool
	_building = true
	_pool_id_edit.text = String(_selected_pool.id) if has_pool else ""
	_pool_name_edit.text = _selected_pool.display_name if has_pool else ""
	_building = false
	if _delete_pool_button != null:
		_delete_pool_button.disabled = not has_pool
	_rebuild_pool_entries()


func _refresh_character_detail() -> void:
	_refresh_character_info()
	_building = true
	_rarity_option.clear()
	_rarity_option.add_item("未设置")
	_rarity_option.set_item_metadata(0, &"")
	var selected_index := 0
	var rarity_ids: Array[String] = []
	if pool_table != null:
		for rarity in pool_table.rarity_weights.keys():
			rarity_ids.append(String(rarity))
	rarity_ids.sort()
	for rarity_id in rarity_ids:
		var index := _rarity_option.item_count
		_rarity_option.add_item(rarity_id)
		_rarity_option.set_item_metadata(index, StringName(rarity_id))
		if _selected_character != null and _selected_character.rarity == StringName(rarity_id):
			selected_index = index
	if _selected_character != null and _selected_character.rarity != &"":
		var current_rarity := String(_selected_character.rarity)
		if not rarity_ids.has(current_rarity):
			var index := _rarity_option.item_count
			_rarity_option.add_item("%s（缺少权重配置）" % current_rarity)
			_rarity_option.set_item_metadata(index, _selected_character.rarity)
			selected_index = index
	_rarity_option.select(selected_index)
	_rarity_option.disabled = _selected_character == null or pool_table == null
	_building = false
	_rebuild_character_pools()


func _refresh_character_info() -> void:
	if _selected_character == null:
		_character_summary_label.text = "未选择角色"
		_character_info_label.text = ""
		return
	var template := _selected_character
	_character_summary_label.text = "%s · %s" % [
		_character_display_name(template), String(template.id)
	]
	var skill_0 := &""
	var skill_1 := &""
	if template.skill_ids.size() > 0:
		skill_0 = template.skill_ids[0]
	if template.skill_ids.size() > 1:
		skill_1 = template.skill_ids[1]
	_character_info_label.text = "\n".join(PackedStringArray([
		"职业：%s    稀有度：%s" % [_or_dash(String(template.tag)), _or_dash(String(template.rarity))],
		"移动速度：%s    攻击力：%s    体型：%s    击打冷却：%s" % [
			str(template.move_speed), str(template.attack_power),
			str(template.body_scale), str(template.strike_cooldown)
		],
		"右键技能：%s" % _skill_name(skill_0),
		"Shift 技能：%s" % _skill_name(skill_1),
		"" if template.description.is_empty() else template.description,
	]))


func _update_save_status() -> void:
	if _status_label == null:
		return
	var dirty_parts := PackedStringArray()
	if _pool_dirty:
		dirty_parts.append("池表未保存")
	if _characters_dirty:
		dirty_parts.append("角色稀有度未保存")
	var text := "所有更改已保存" if dirty_parts.is_empty() else "；".join(dirty_parts)
	if not _notice.is_empty():
		text += "｜" + _notice
	_status_label.text = text


func _mark_pool_dirty() -> void:
	_pool_dirty = true
	_notice = ""
	_update_save_status()


func _mark_characters_dirty() -> void:
	_characters_dirty = true
	_notice = ""
	_update_save_status()


# ---------------------------------------------------------------------------
# 按池视图
# ---------------------------------------------------------------------------

func _rebuild_pool_entries() -> void:
	if _pool_entries_box == null:
		return
	var old_scroll := _pool_entries_scroll.scroll_vertical
	_clear_children(_pool_entries_box)
	if _selected_pool == null or character_table == null:
		var hint := _make_label(_pool_entries_box, "请选择或新建角色池。")
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		return
	var filter := _pool_search.text if _pool_search != null else ""
	for template in character_table.characters:
		if template == null or not _matches_filter(template, filter):
			continue
		var entry := _selected_pool.get_entry(template.id)
		var row := _make_hbox(_pool_entries_box, 6)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var member_check := CheckBox.new()
		member_check.text = _character_option_name(template)
		member_check.button_pressed = entry != null
		member_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		member_check.toggled.connect(_on_pool_member_toggled.bind(template.id))
		row.add_child(member_check)

		var rarity_label := _make_label(row, _or_dash(String(template.rarity)))
		rarity_label.custom_minimum_size = Vector2(90, 0)
		rarity_label.clip_text = true

		var override_check := CheckBox.new()
		override_check.text = "单独权重"
		override_check.button_pressed = entry != null and entry.has_weight_override
		override_check.disabled = entry == null
		override_check.toggled.connect(_on_pool_override_toggled.bind(template.id))
		row.add_child(override_check)

		var displayed_weight := 1.0
		if entry != null:
			displayed_weight = pool_table.get_entry_weight(entry, template)
		else:
			displayed_weight = pool_table.get_rarity_weight(template.rarity)
		var weight_spin := _make_weight_spin(displayed_weight)
		weight_spin.editable = entry != null and entry.has_weight_override
		weight_spin.value_changed.connect(_on_pool_weight_changed.bind(template.id))
		row.add_child(weight_spin)
	_pool_entries_scroll.scroll_vertical = old_scroll


func _on_pool_selected(index: int) -> void:
	if _building or index < 0:
		return
	var pool = _pool_list.get_item_metadata(index)
	if pool is CharacterPool:
		_selected_pool = pool
		_refresh_pool_detail()


func _on_pool_search_changed(_new_text: String) -> void:
	_rebuild_pool_entries()


func _on_pool_id_changed(new_text: String) -> void:
	if _building or _selected_pool == null:
		return
	_selected_pool.id = StringName(new_text)
	_mark_pool_dirty()
	_refresh_pool_list()


func _on_pool_name_changed(new_text: String) -> void:
	if _building or _selected_pool == null:
		return
	_selected_pool.display_name = new_text
	_mark_pool_dirty()
	_refresh_pool_list()


func _on_pool_member_toggled(pressed: bool, character_id: StringName) -> void:
	if _selected_pool == null or character_table == null:
		return
	if pressed:
		_selected_pool.add_character(character_id)
	else:
		_selected_pool.remove_character(character_id)
	_mark_pool_dirty()
	_rebuild_pool_entries()
	_refresh_character_detail()
	_validate_all()


func _on_pool_override_toggled(pressed: bool, character_id: StringName) -> void:
	if _selected_pool == null or pool_table == null:
		return
	var entry := _selected_pool.get_entry(character_id)
	if entry == null:
		return
	if pressed and not entry.has_weight_override:
		var template := character_table.get_by_id(character_id) if character_table != null else null
		entry.weight_override = pool_table.get_entry_weight(entry, template)
	entry.has_weight_override = pressed
	_mark_pool_dirty()
	_rebuild_pool_entries()
	_refresh_character_detail()


func _on_pool_weight_changed(value: float, character_id: StringName) -> void:
	if _selected_pool == null:
		return
	var entry := _selected_pool.get_entry(character_id)
	if entry == null or not entry.has_weight_override:
		return
	entry.weight_override = value
	_mark_pool_dirty()


func _on_new_pool_pressed() -> void:
	if pool_table == null:
		return
	var index := 1
	var candidate := StringName("pool_%d" % index)
	while pool_table.get_pool(candidate) != null:
		index += 1
		candidate = StringName("pool_%d" % index)
	var pool := CharacterPool.new()
	pool.id = candidate
	pool.display_name = "新角色池"
	pool_table.pools.append(pool)
	_selected_pool = pool
	_mark_pool_dirty()
	_refresh_pool_list()
	_refresh_pool_detail()
	_pool_id_edit.grab_focus()
	_pool_id_edit.select_all()


func _on_delete_pool_pressed() -> void:
	if _selected_pool == null:
		return
	_delete_pool_dialog.dialog_text = "确定删除角色池「%s」？此操作只删除池定义，不删除角色。" % _pool_display_name(_selected_pool)
	_delete_pool_dialog.popup_centered()


func _delete_selected_pool() -> void:
	if pool_table == null or _selected_pool == null:
		return
	for index in range(pool_table.pools.size()):
		if pool_table.pools[index] == _selected_pool:
			pool_table.pools.remove_at(index)
			break
	_selected_pool = null
	_mark_pool_dirty()
	_refresh_pool_list()
	_refresh_pool_detail()
	_refresh_character_detail()
	_validate_all()


# ---------------------------------------------------------------------------
# 按角色视图
# ---------------------------------------------------------------------------

func _on_character_selected(index: int) -> void:
	if _building or index < 0:
		return
	var template = _character_list.get_item_metadata(index)
	if template is CharacterTemplate:
		_selected_character = template
		_refresh_character_detail()


func _on_character_search_changed(_new_text: String) -> void:
	_refresh_character_list()
	_refresh_character_detail()


func _rebuild_character_pools() -> void:
	if _character_pools_box == null:
		return
	var old_scroll := _character_pools_scroll.scroll_vertical
	_clear_children(_character_pools_box)
	if _selected_character == null or pool_table == null:
		_make_label(_character_pools_box, "请选择角色。")
		return
	if pool_table.pools.is_empty():
		_make_label(_character_pools_box, "还没有角色池，请先在“按池管理”页新建。")
		return
	for pool in pool_table.pools:
		if pool == null:
			continue
		var entry := pool.get_entry(_selected_character.id)
		var row := _make_hbox(_character_pools_box, 6)
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var member_check := CheckBox.new()
		member_check.text = _pool_display_name(pool)
		member_check.button_pressed = entry != null
		member_check.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		member_check.toggled.connect(_on_character_pool_toggled.bind(pool))
		row.add_child(member_check)

		var override_check := CheckBox.new()
		override_check.text = "单独权重"
		override_check.button_pressed = entry != null and entry.has_weight_override
		override_check.disabled = entry == null
		override_check.toggled.connect(_on_character_override_toggled.bind(pool))
		row.add_child(override_check)

		var displayed_weight := 1.0
		if entry != null:
			displayed_weight = pool_table.get_entry_weight(entry, _selected_character)
		else:
			displayed_weight = pool_table.get_rarity_weight(_selected_character.rarity)
		var weight_spin := _make_weight_spin(displayed_weight)
		weight_spin.editable = entry != null and entry.has_weight_override
		weight_spin.value_changed.connect(_on_character_weight_changed.bind(pool))
		row.add_child(weight_spin)
	_character_pools_scroll.scroll_vertical = old_scroll


func _on_character_pool_toggled(pressed: bool, pool: CharacterPool) -> void:
	if _selected_character == null or pool == null:
		return
	if pressed:
		pool.add_character(_selected_character.id)
	else:
		pool.remove_character(_selected_character.id)
	_mark_pool_dirty()
	_rebuild_character_pools()
	_refresh_pool_list()
	_validate_all()


func _on_character_override_toggled(pressed: bool, pool: CharacterPool) -> void:
	if _selected_character == null or pool == null:
		return
	var entry := pool.get_entry(_selected_character.id)
	if entry == null or pool_table == null:
		return
	if pressed and not entry.has_weight_override:
		entry.weight_override = pool_table.get_entry_weight(entry, _selected_character)
	entry.has_weight_override = pressed
	_mark_pool_dirty()
	_rebuild_character_pools()
	_refresh_pool_detail()


func _on_character_weight_changed(value: float, pool: CharacterPool) -> void:
	if _selected_character == null or pool == null:
		return
	var entry := pool.get_entry(_selected_character.id)
	if entry == null or not entry.has_weight_override:
		return
	entry.weight_override = value
	_mark_pool_dirty()


func _on_rarity_selected(index: int) -> void:
	if _building or _selected_character == null or index < 0:
		return
	var rarity := _as_string_name(_rarity_option.get_item_metadata(index))
	_selected_character.rarity = rarity
	_mark_characters_dirty()
	_refresh_character_list()
	_refresh_character_info()
	_rebuild_pool_entries()
	_rebuild_character_pools()
	_validate_all()


# ---------------------------------------------------------------------------
# 稀有度权重编辑
# ---------------------------------------------------------------------------

func _open_rarity_dialog() -> void:
	if pool_table == null:
		return
	_clear_children(_rarity_rows_box)
	var rarity_ids: Array[String] = []
	for rarity in pool_table.rarity_weights.keys():
		rarity_ids.append(String(rarity))
	rarity_ids.sort()
	for rarity_id in rarity_ids:
		var weight := float(pool_table.rarity_weights.get(rarity_id, pool_table.rarity_weights.get(StringName(rarity_id), 1.0)))
		_add_rarity_row(StringName(rarity_id), weight)
	_rarity_error_label.text = ""
	_rarity_dialog.popup_centered(Vector2i(620, 470))


func _add_rarity_row(old_id: StringName, weight: float) -> LineEdit:
	var row := _make_hbox(_rarity_rows_box, 6)
	var id_edit := LineEdit.new()
	id_edit.name = "RarityIdEdit"
	id_edit.text = String(old_id)
	id_edit.placeholder_text = "稀有度 id"
	id_edit.custom_minimum_size.x = 220
	id_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	id_edit.set_meta("old_id", old_id)
	row.add_child(id_edit)
	var weight_spin := _make_weight_spin(weight)
	weight_spin.name = "RarityWeightSpin"
	weight_spin.custom_minimum_size.x = 130
	row.add_child(weight_spin)
	var remove_button := _make_button(row, "移除", _remove_rarity_row.bind(row))
	remove_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return id_edit


func _on_add_rarity_row() -> void:
	var id_edit := _add_rarity_row(&"", 1.0)
	id_edit.grab_focus()


func _remove_rarity_row(row: HBoxContainer) -> void:
	if is_instance_valid(row):
		row.queue_free()


func _apply_rarity_edits() -> void:
	var new_weights := {}
	var id_mapping := {}
	var seen_ids := {}
	for row in _rarity_rows_box.get_children():
		if not (row is HBoxContainer):
			continue
		var id_edit := row.get_node_or_null("RarityIdEdit") as LineEdit
		var weight_spin := row.get_node_or_null("RarityWeightSpin") as SpinBox
		if id_edit == null or weight_spin == null:
			continue
		var new_id := StringName(id_edit.text.strip_edges())
		if new_id == &"":
			_show_rarity_error("稀有度 id 不能为空。")
			return
		if seen_ids.has(new_id):
			_show_rarity_error("稀有度 id 重复：%s。" % String(new_id))
			return
		seen_ids[new_id] = true
		new_weights[new_id] = weight_spin.value
		var old_id := _as_string_name(id_edit.get_meta("old_id", &""))
		if old_id != &"" and old_id != new_id:
			id_mapping[old_id] = new_id

	var characters: Array[CharacterTemplate] = character_table.characters if character_table != null else []
	for old_id in id_mapping.keys():
		for template in characters:
			if template != null and template.rarity == old_id:
				template.rarity = id_mapping[old_id]
				_characters_dirty = true

	pool_table.rarity_weights = new_weights
	_mark_pool_dirty()
	_rarity_dialog.hide()
	_refresh_character_list()
	_refresh_character_detail()
	_rebuild_pool_entries()
	_validate_all()


func _show_rarity_error(message: String) -> void:
	_rarity_error_label.text = message
	_rarity_dialog.popup_centered.call_deferred(Vector2i(620, 470))


# ---------------------------------------------------------------------------
# 校验与保存
# ---------------------------------------------------------------------------

func _on_validate_pressed() -> void:
	var problems := _validate_all()
	_notice = "校验发现 %d 条提示" % problems.size() if not problems.is_empty() else "校验通过"
	_update_save_status()


func _validate_all() -> PackedStringArray:
	var problems := PackedStringArray()
	if pool_table == null:
		problems.append("角色池表未载入。")
	else:
		problems = pool_table.validate(character_table)
	if _issue_text != null:
		if problems.is_empty():
			_issue_text.text = "校验通过：未发现问题。"
		else:
			_issue_text.text = "\n".join(problems)
	return problems


func _on_save_pressed() -> void:
	if character_table == null or pool_table == null:
		_notice = "保存失败：角色表或池表未正确载入。"
		_update_save_status()
		return
	_validate_all()
	var save_problems := PackedStringArray()
	if _characters_dirty:
		var character_error := ResourceSaver.save(character_table, CHARACTER_TABLE_PATH)
		if character_error == OK:
			_characters_dirty = false
		else:
			save_problems.append("角色表错误码 %d" % character_error)
	if _pool_dirty:
		var pool_error := ResourceSaver.save(pool_table, POOL_TABLE_PATH)
		if pool_error == OK:
			_pool_dirty = false
		else:
			save_problems.append("池表错误码 %d" % pool_error)
	if save_problems.is_empty():
		_notice = "保存成功"
	else:
		_notice = "部分保存失败：" + "、".join(save_problems)
	_update_save_status()


func _on_tab_changed(_tab: int) -> void:
	# TabContainer 在构建首个页时就会发出切换信号，此时另一页尚未创建。
	if _pool_id_edit == null or _pool_name_edit == null or _rarity_option == null:
		return
	_refresh_character_list()
	_refresh_character_detail()
	_refresh_pool_detail()


# ---------------------------------------------------------------------------
# 小工具
# ---------------------------------------------------------------------------

func _make_vbox(parent: Node, separation: int = 6) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box


func _make_hbox(parent: Node, separation: int = 6) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box


func _make_label(parent: Node, text: String) -> Label:
	var label := Label.new()
	label.text = text
	parent.add_child(label)
	return label


func _make_button(parent: Node, text: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.pressed.connect(callback)
	parent.add_child(button)
	return button


func _make_weight_spin(value: float) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = 0.0
	spin.max_value = 1000000.0
	spin.step = 0.05
	spin.value = value
	spin.custom_minimum_size.x = 112
	spin.update_on_text_changed = true
	spin.tooltip_text = "抽取时使用的绝对权重；0 表示保留在池中但不会被抽中。"
	return spin


func _clear_children(box: Node) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _matches_filter(template: CharacterTemplate, filter: String) -> bool:
	if filter.is_empty():
		return true
	var haystack := "%s %s %s %s" % [
		String(template.id), template.name, String(template.tag), String(template.rarity)
	]
	return haystack.to_lower().contains(filter.to_lower())


func _character_display_name(template: CharacterTemplate) -> String:
	if template == null:
		return ""
	return template.name if not template.name.is_empty() else String(template.id)


func _character_option_name(template: CharacterTemplate) -> String:
	var rarity := _or_dash(String(template.rarity))
	return "%s · %s（%s）" % [
		_character_display_name(template), String(template.id), rarity
	]


func _pool_display_name(pool: CharacterPool) -> String:
	if pool == null:
		return "（空池）"
	return pool.display_name if not pool.display_name.is_empty() else String(pool.id)


func _skill_name(skill_id: StringName) -> String:
	if skill_id == &"":
		return "—"
	if skill_table != null:
		var skill := skill_table.get_by_id(skill_id)
		if skill != null:
			return skill.get_display_text()
	return String(skill_id)


func _or_dash(text: String) -> String:
	return text if not text.is_empty() else "—"


func _as_string_name(value: Variant) -> StringName:
	if value is StringName:
		return value
	if value is String:
		return StringName(value)
	return &""
