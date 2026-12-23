class_name MapPreview
extends Control

## 比赛准备与暂停的透明交互层：不再绘制独立略缩图，真实球场由常驻 Pitch 显示。
## 准备阶段按真实 Pitch 的重生点与当前相机投影绘制名字、可点击区与落点环；
## 我方前锋标记可拖动，也可接收队友拖动：拖到另一前锋位换位、拖到空白处下场、从名单拖入上场。
## 暂停只读模式不显示固定重生点名字与拖放标记，只按真实单位当前位置响应点击查看详情。
## 当前选中查看详情的角色带一圈高亮环：准备阶段按重生点槽位绘制，暂停只读阶段按真实单位位置绘制。

signal spawn_pressed(is_own: bool, slot: int)
signal member_dropped(profile_id: StringName, from_slot: int, target_slot: int)

enum Mode { PREPARE, PAUSE_READONLY, DISABLED }

const DRAG_KIND := &"prepare_member"
const DRAG_AVATAR := preload("res://scripts/flow/prepare_drag_avatar.gd")

const OWN_SPAWN_COLOR := Color(0.35, 0.65, 1.0, 1.0)
const ENEMY_SPAWN_COLOR := Color(1.0, 0.4, 0.4, 1.0)
const EMPTY_SPAWN_COLOR := Color(0.6, 0.66, 0.74, 0.8)
const DROP_TARGET_RING_COLOR := Color(0.55, 1.0, 0.62, 1.0)
const SELECTION_RING_COLOR := Color(1.0, 0.86, 0.35, 1.0)
const LABEL_COLOR := Color(0.94, 0.97, 1.0, 1.0)
const LABEL_BG_COLOR := Color(0.04, 0.05, 0.07, 0.85)

## 每方角色重生点槽位数；与 RunState 的上场位置数量一致。
const SPAWN_SLOT_COUNT := 3

## 绑定的真实球场；由准备界面传入。
var _pitch: Pitch
## 当前交互模式；禁用时不处理输入也不绘制。
var _mode: Mode = Mode.DISABLED
## 转场期间锁定拖动、落点与点击。
var _interaction_locked := false
## 我方/敌方各槽位显示的角色名字；空字符串显示为“空”。
var _own_names: Array[String] = ["", "", ""]
var _enemy_names: Array[String] = ["", "", ""]
## 我方各槽位的队员 profile id，供地图上的己方前锋标记作为拖动来源。
var _own_ids: Array[StringName] = [&"", &"", &""]
## 当前拖动悬停的我方前锋位置；-1 表示没有有效落点。
var _drop_target_slot := -1
## 当前在地图上高亮的选中角色；slot < 0 表示无高亮。
var _selected_is_own := false
var _selected_slot := -1
## 最近一次按真实球场与相机投影得到的可点击重生点：position、radius、is_own、slot。
var _spawn_markers: Array[Dictionary] = []
## 最近一次同步给 Pitch 的中央区域，避免布局/处理循环重复设置相机。
var _last_synced_view_area := Rect2()
var _has_synced_view_area := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_on_layout_changed)
	item_rect_changed.connect(_on_layout_changed)
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_on_layout_changed):
		viewport.size_changed.connect(_on_layout_changed)
	mouse_exited.connect(_on_mouse_exited)
	set_process(false)


func _exit_tree() -> void:
	var viewport := get_viewport()
	if viewport != null and viewport.size_changed.is_connected(_on_layout_changed):
		viewport.size_changed.disconnect(_on_layout_changed)


## 绑定本轮真实球场；之后所有重生点与点击区都从该球场及当前相机投影取得。
func bind_pitch(pitch: Pitch) -> void:
	_pitch = pitch
	_has_synced_view_area = false
	_last_synced_view_area = Rect2()
	_selected_is_own = false
	_selected_slot = -1
	_refresh_spawn_markers()
	_sync_pitch_view_area()
	queue_redraw()


## 切换交互模式：准备可拖动、暂停只读可点击、禁用时不拦截输入也不绘制。
func set_mode(mode: Mode) -> void:
	_mode = mode
	_drop_target_slot = -1
	match _mode:
		Mode.PREPARE:
			mouse_filter = Control.MOUSE_FILTER_STOP
			set_process(true)
			_refresh_spawn_markers()
			_sync_pitch_view_area()
		Mode.PAUSE_READONLY:
			mouse_filter = Control.MOUSE_FILTER_STOP
			set_process(false)
			_spawn_markers.clear()
			_sync_pitch_view_area()
		_:
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			set_process(false)
			_spawn_markers.clear()
	queue_redraw()


func set_interaction_locked(locked: bool) -> void:
	_interaction_locked = locked
	if locked:
		_drop_target_slot = -1
	queue_redraw()


func is_prepare_interactive() -> bool:
	return _mode == Mode.PREPARE and not _interaction_locked


## 更新双方重生点上方显示的角色名字与我方槽位队员 id；由比赛准备界面在选人变化后调用。
func set_roster_names(
	own_names: Array[String],
	enemy_names: Array[String],
	own_ids: Array[StringName] = []
) -> void:
	_own_names = _names_of_size(own_names)
	_enemy_names = _names_of_size(enemy_names)
	_own_ids = _ids_of_size(own_ids)
	queue_redraw()


## 更新地图上要高亮的选中角色；slot 越界或小于 0 时清除高亮。
func set_preview_selection(is_own: bool, slot: int) -> void:
	if slot < 0 or slot >= SPAWN_SLOT_COUNT:
		is_own = false
		slot = -1
	if _selected_is_own == is_own and _selected_slot == slot:
		return
	_selected_is_own = is_own
	_selected_slot = slot
	queue_redraw()


func _process(_delta: float) -> void:
	if _mode != Mode.PREPARE or _pitch == null or not is_instance_valid(_pitch):
		return
	_sync_pitch_view_area()
	if _refresh_spawn_markers():
		queue_redraw()


func _on_layout_changed() -> void:
	if _mode == Mode.DISABLED:
		return
	_sync_pitch_view_area()
	if _mode == Mode.PREPARE and _refresh_spawn_markers():
		queue_redraw()


## 把本控件在视口中的区域交给真实球场，让相机按三栏中央区域等比取景。
func _sync_pitch_view_area() -> void:
	if _pitch == null or not is_instance_valid(_pitch):
		return
	if _mode == Mode.DISABLED or size.x <= 0.0 or size.y <= 0.0:
		return
	var rect := Rect2(get_global_transform_with_canvas().origin, size)
	if _has_synced_view_area:
		if _last_synced_view_area.position.is_equal_approx(rect.position) and _last_synced_view_area.size.is_equal_approx(rect.size):
			return
	_last_synced_view_area = rect
	_has_synced_view_area = true
	_pitch.set_preview_view_area(rect)


## 从我方前锋标记开始拖动：只有已上场队友可拖动，玩家门将位不可拖动。
func _get_drag_data(at_position: Vector2) -> Variant:
	if not is_prepare_interactive() or _pitch == null or not is_instance_valid(_pitch):
		return null
	_refresh_spawn_markers()
	var slot := _own_forward_slot_at(at_position)
	if slot < 0 or _own_ids[slot] == &"":
		return null
	set_drag_preview(DRAG_AVATAR.create(_own_names[slot], OWN_SPAWN_COLOR))
	return {"kind": DRAG_KIND, "profile_id": _own_ids[slot], "from_slot": slot}


## 拖动悬停在地图上时判定落点：名单拖入只能放到前锋位；
## 场上队友可拖到另一前锋位换位；拖到无任何重生点标记的空白处表示下场。
func _can_drop_data(at_position: Vector2, data: Variant) -> bool:
	if not is_prepare_interactive() or _pitch == null or not is_instance_valid(_pitch):
		_set_drop_target_slot(-1)
		return false
	if not _is_member_drag(data):
		_set_drop_target_slot(-1)
		return false
	_refresh_spawn_markers()
	var payload: Dictionary = data
	var target_slot := _own_forward_slot_at(at_position)
	var from_slot := int(payload.get("from_slot", -1))
	var accepted := false
	if from_slot >= 0:
		accepted = _can_drop_from_map(payload, from_slot, target_slot, at_position)
	else:
		accepted = target_slot >= 0
	_set_drop_target_slot(target_slot if accepted else -1)
	return accepted


func _drop_data(at_position: Vector2, data: Variant) -> void:
	if not is_prepare_interactive():
		return
	var accepted := _can_drop_data(at_position, data)
	_set_drop_target_slot(-1)
	if not accepted:
		return
	var payload: Dictionary = data
	var slot := _own_forward_slot_at(at_position)
	member_dropped.emit(
		StringName(payload.get("profile_id", &"")),
		int(payload.get("from_slot", -1)),
		slot
	)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		_set_drop_target_slot(-1)


func _on_mouse_exited() -> void:
	_set_drop_target_slot(-1)


func _set_drop_target_slot(slot: int) -> void:
	if _drop_target_slot == slot:
		return
	_drop_target_slot = slot
	queue_redraw()


func _is_member_drag(data: Variant) -> bool:
	if not (data is Dictionary):
		return false
	var payload: Dictionary = data
	return (
		payload.get("kind", &"") == DRAG_KIND
		and StringName(payload.get("profile_id", &"")) != &""
	)


func _can_drop_from_map(
	payload: Dictionary,
	from_slot: int,
	target_slot: int,
	at_position: Vector2
) -> bool:
	if from_slot <= 0 or from_slot >= SPAWN_SLOT_COUNT:
		return false
	if _own_ids[from_slot] == &"":
		return false
	if StringName(payload.get("profile_id", &"")) != _own_ids[from_slot]:
		return false
	if target_slot >= 0:
		return target_slot != from_slot
	return _marker_at(at_position, _spawn_markers).is_empty()


## 找到鼠标位置对应的我方前锋落点；门将位与敌方位置均不是落点。
func _own_forward_slot_at(at_position: Vector2) -> int:
	var marker := _marker_at(at_position, _spawn_markers)
	if marker.is_empty() or not bool(marker.get("is_own", false)):
		return -1
	var slot := int(marker.get("slot", -1))
	return slot if slot > 0 else -1


## 找到鼠标位置下最近的重生点标记；空白处返回空字典。
func _marker_at(at_position: Vector2, markers: Array[Dictionary]) -> Dictionary:
	var best := {}
	var best_distance := INF
	for marker in markers:
		var center: Vector2 = marker.get("position", Vector2.ZERO)
		var radius: float = marker.get("radius", 0.0)
		var distance := at_position.distance_to(center)
		if distance <= radius + 10.0 and distance < best_distance:
			best = marker
			best_distance = distance
	return best


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton):
		return
	var mouse_event := event as InputEventMouseButton
	if mouse_event.button_index != MOUSE_BUTTON_LEFT or not mouse_event.pressed:
		return
	if _pitch == null or not is_instance_valid(_pitch):
		return

	if _mode == Mode.PREPARE:
		if _interaction_locked:
			return
		_refresh_spawn_markers()
		var marker := _marker_at(mouse_event.position, _spawn_markers)
		if not marker.is_empty():
			spawn_pressed.emit(bool(marker.get("is_own", false)), int(marker.get("slot", 0)))
			accept_event()
		return

	if _mode == Mode.PAUSE_READONLY:
		if _interaction_locked:
			return
		var live_marker := _marker_at(mouse_event.position, _live_unit_markers())
		if not live_marker.is_empty():
			spawn_pressed.emit(bool(live_marker.get("is_own", false)), int(live_marker.get("slot", 0)))
			accept_event()


## 按真实球场重生点与当前相机投影刷新准备阶段标记。
func _refresh_spawn_markers() -> bool:
	if _mode != Mode.PREPARE or _pitch == null or not is_instance_valid(_pitch):
		if _spawn_markers.is_empty():
			return false
		_spawn_markers.clear()
		return true
	var refreshed: Array[Dictionary] = []
	for raw_marker in _pitch.get_spawn_marker_data():
		refreshed.append(_project_marker(raw_marker))
	var changed := not _markers_equal(_spawn_markers, refreshed)
	_spawn_markers = refreshed
	return changed


## 暂停只读模式按真实单位当前位置生成点击区；不用于绘制名字或落点。
func _live_unit_markers() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _pitch == null or not is_instance_valid(_pitch):
		return result
	for raw_marker in _pitch.get_live_unit_marker_data():
		result.append(_project_marker(raw_marker))
	return result


## 把真实球场给出的世界坐标与半径按当前相机投影到本控件局部坐标。
func _project_marker(raw_marker: Dictionary) -> Dictionary:
	var world_position: Vector2 = raw_marker.get("world_position", Vector2.ZERO)
	var world_radius := float(raw_marker.get("world_radius", 1.0))
	var screen_center := _pitch.world_to_viewport(world_position)
	var screen_edge := _pitch.world_to_viewport(world_position + Vector2(world_radius, 0.0))
	var to_local := get_global_transform_with_canvas().affine_inverse()
	var local_center: Vector2 = to_local * screen_center
	var local_edge: Vector2 = to_local * screen_edge
	return {
		"position": local_center,
		"radius": maxf(local_center.distance_to(local_edge), 6.0),
		"is_own": bool(raw_marker.get("is_own", false)),
		"slot": int(raw_marker.get("slot", -1)),
	}


func _markers_equal(left: Array[Dictionary], right: Array[Dictionary]) -> bool:
	if left.size() != right.size():
		return false
	for index in range(left.size()):
		var a: Dictionary = left[index]
		var b: Dictionary = right[index]
		if bool(a.get("is_own", false)) != bool(b.get("is_own", false)):
			return false
		if int(a.get("slot", -1)) != int(b.get("slot", -1)):
			return false
		var a_pos: Vector2 = a.get("position", Vector2.ZERO)
		var b_pos: Vector2 = b.get("position", Vector2.ZERO)
		if not a_pos.is_equal_approx(b_pos):
			return false
		if not is_equal_approx(float(a.get("radius", 0.0)), float(b.get("radius", 0.0))):
			return false
	return true


func _names_of_size(source: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for index in range(SPAWN_SLOT_COUNT):
		result.append(source[index] if index < source.size() else "")
	return result


func _ids_of_size(source: Array[StringName]) -> Array[StringName]:
	var result: Array[StringName] = []
	for index in range(SPAWN_SLOT_COUNT):
		result.append(source[index] if index < source.size() else &"")
	return result


func _draw() -> void:
	if _mode == Mode.PREPARE:
		_refresh_spawn_markers()
		for marker in _spawn_markers:
			var is_own := bool(marker.get("is_own", false))
			var slot := int(marker.get("slot", -1))
			if slot < 0 or slot >= SPAWN_SLOT_COUNT:
				continue
			var screen_position: Vector2 = marker.get("position", Vector2.ZERO)
			var radius: float = marker.get("radius", 6.0)
			var name_text: String = _own_names[slot] if is_own else _enemy_names[slot]
			var has_player := not name_text.is_empty()
			var marker_color := OWN_SPAWN_COLOR if is_own else ENEMY_SPAWN_COLOR
			if has_player:
				# 只画彩色描边，避免遮住真实球场上的单位；颜色仍按敌我区分。
				draw_arc(screen_position, radius, 0.0, TAU, 24, Color(0, 0, 0, 0.7), 3.0)
				draw_arc(screen_position, radius, 0.0, TAU, 24, marker_color, 1.5)
			else:
				draw_arc(screen_position, radius, 0.0, TAU, 24, EMPTY_SPAWN_COLOR, 2.0)

			if is_own and slot == _drop_target_slot:
				draw_arc(screen_position, radius + 4.0, 0.0, TAU, 28, DROP_TARGET_RING_COLOR, 3.0)
			if _is_selected_marker(marker):
				_draw_selection_ring(screen_position, radius)

			_draw_spawn_name(screen_position, radius, name_text if has_player else "空")
		return
	if _mode == Mode.PAUSE_READONLY and _selected_slot >= 0:
		for marker in _live_unit_markers():
			if _is_selected_marker(marker):
				_draw_selection_ring(
					marker.get("position", Vector2.ZERO),
					float(marker.get("radius", 6.0))
				)


func _is_selected_marker(marker: Dictionary) -> bool:
	if _selected_slot < 0:
		return false
	return (
		bool(marker.get("is_own", false)) == _selected_is_own
		and int(marker.get("slot", -1)) == _selected_slot
	)


## 选中角色的高亮环：深色底环加金色描边，画在名字之前以免遮住文字。
func _draw_selection_ring(center: Vector2, radius: float) -> void:
	draw_arc(center, radius + 7.0, 0.0, TAU, 32, Color(0, 0, 0, 0.75), 5.0)
	draw_arc(center, radius + 7.0, 0.0, TAU, 32, SELECTION_RING_COLOR, 2.5)


## 重生点上方的名字：深色底 + 浅色字，避免与地形混在一起。
func _draw_spawn_name(center: Vector2, radius: float, text: String) -> void:
	var font := get_theme_default_font()
	if font == null:
		return
	var font_size := clampi(int(radius * 1.4), 9, 16)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := Vector2(center.x - text_size.x * 0.5, center.y - radius - 4.0)
	var background := Rect2(
		baseline.x - 2.0,
		baseline.y - text_size.y + 2.0,
		text_size.x + 4.0,
		text_size.y + 2.0
	)
	draw_rect(background, LABEL_BG_COLOR)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, LABEL_COLOR)
