class_name MapPreview
extends Control

## 比赛准备与暂停的透明交互层：不再绘制独立略缩图，真实球场由常驻 Pitch 显示。
## 准备阶段按真实 Pitch 的重生点与当前相机投影绘制名字、可点击区与落点环；
## 透视投影下地面圆按真实投影轮廓绘制并判定点击区，不再当作等半径屏幕圆；2D 回退保留等半径圆。
## 我方前锋标记可拖动，也可接收队友拖动：拖到另一前锋位换位、拖到空白处下场、从名单拖入上场。
## 暂停只读模式不显示固定重生点名字与拖放标记，只按真实单位当前位置响应点击查看详情。
## 当前选中查看详情的角色带一圈高亮环：准备阶段按重生点槽位绘制，暂停只读阶段按真实单位位置绘制。
## 相机姿态或映射变化时由 Pitch 的 camera_view_changed 通知重投影；本控件不直接控制相机。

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
## 透视投影下地面圆沿逻辑圆周采样的分段数；用于绘制真实投影轮廓并按轮廓判定命中。
const GROUND_CIRCLE_SEGMENTS := 24
## 标记命中区的最小等效半径（轮廓退化或 2D 回退时的兜底）。
const MIN_MARKER_RADIUS := 6.0
## 轮廓外命中判定的保守宽限，沿用旧等半径圆的容差。
const MARKER_HIT_TOLERANCE := 10.0
## 拖放目标环、选中环相对标记轮廓的外扩宽度，以及名字标签与轮廓顶边的间距。
const DROP_TARGET_RING_GAP := 4.0
const SELECTION_RING_GAP := 7.0
const SPAWN_NAME_GAP := 4.0
## 绑定的真实球场；由准备界面传入。
var _pitch: Pitch
## 当前 Run；只按拖动 id 读取角色快照，不保存阵容副本。
var _run: RunState
## 当前拖动中的队员 profile id；落点 3D 预览由球场内真实单位显示（D-213）。
var _drag_profile_id := &""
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
## 最近一次按真实球场与相机投影得到的可点击重生点：position、radius、outline、is_own、slot。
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
	if _pitch != null and is_instance_valid(_pitch):
		_pitch.clear_preview_drop_ghost()
	_disconnect_pitch_camera(_pitch)
	var viewport := get_viewport()
	if viewport != null and viewport.size_changed.is_connected(_on_layout_changed):
		viewport.size_changed.disconnect(_on_layout_changed)


## 绑定本轮真实球场；之后所有重生点与点击区都从该球场及当前相机投影取得。
func bind_pitch(pitch: Pitch) -> void:
	if is_instance_valid(_pitch) and _pitch != pitch:
		_pitch.clear_preview_drop_ghost()
		_disconnect_pitch_camera(_pitch)
	_pitch = pitch
	_connect_pitch_camera()
	_has_synced_view_area = false
	_last_synced_view_area = Rect2()
	_selected_is_own = false
	_selected_slot = -1
	_refresh_spawn_markers()
	_sync_pitch_view_area()
	queue_redraw()


## 绑定当前 Run，供地图拖动与落点预览按 profile id 读取角色外观。
func bind_run(run: RunState) -> void:
	_run = run


## 监听球场相机姿态与映射变化；镜头节奏仍由 Pitch 统一调度，本控件只刷新投影结果。
func _connect_pitch_camera() -> void:
	if _pitch == null or not is_instance_valid(_pitch):
		return
	if not _pitch.camera_view_changed.is_connected(_on_pitch_camera_changed):
		_pitch.camera_view_changed.connect(_on_pitch_camera_changed)


func _disconnect_pitch_camera(pitch: Pitch) -> void:
	if pitch == null or not is_instance_valid(pitch):
		return
	if pitch.camera_view_changed.is_connected(_on_pitch_camera_changed):
		pitch.camera_view_changed.disconnect(_on_pitch_camera_changed)


## 切换交互模式：准备可拖动、暂停只读可点击、禁用时不拦截输入也不绘制。
func set_mode(mode: Mode) -> void:
	_mode = mode
	_drop_target_slot = -1
	_drag_profile_id = &""
	_update_drop_preview()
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
		_drag_profile_id = &""
		_update_drop_preview()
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
	if _drop_target_slot >= 0:
		_update_drop_preview()


func _on_layout_changed() -> void:
	if _mode == Mode.DISABLED:
		return
	_sync_pitch_view_area()
	if _mode == Mode.PREPARE:
		_refresh_spawn_markers()
	queue_redraw()


## Pitch 相机姿态或投影映射变化后刷新本控件投影：准备阶段重算重生点，暂停只读阶段重绘选中环。
func _on_pitch_camera_changed() -> void:
	if _mode == Mode.DISABLED or _pitch == null or not is_instance_valid(_pitch):
		return
	if _mode == Mode.PREPARE:
		_refresh_spawn_markers()
		if _drop_target_slot >= 0:
			_update_drop_preview()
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
	var profile := _run.get_profile_by_id(_own_ids[slot]) if _run != null else null
	set_drag_preview(DRAG_AVATAR.create(profile, _drag_scene_height(profile)))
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
	_drag_profile_id = StringName(payload.get("profile_id", &""))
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
		_drag_profile_id = &""


func _on_mouse_exited() -> void:
	_set_drop_target_slot(-1)


func _set_drop_target_slot(slot: int) -> void:
	if _drop_target_slot == slot:
		return
	_drop_target_slot = slot
	_update_drop_preview()
	queue_redraw()


## 在有效目标前锋位显示拖动角色的落点预览：由球场内临时 3D 单位显示，与球场同相机同比例（D-213）。
func _update_drop_preview() -> void:
	if _pitch == null or not is_instance_valid(_pitch):
		return
	if _drop_target_slot <= 0 or _drag_profile_id == &"" or _run == null:
		_pitch.clear_preview_drop_ghost()
		return
	var profile := _run.get_profile_by_id(_drag_profile_id)
	if profile == null:
		_pitch.clear_preview_drop_ghost()
		return
	_pitch.show_preview_drop_ghost(_drop_target_slot, profile)


## 拖动预览在球场当前取景下应匹配的角色屏幕高度（UI 像素）；不可用时返回 0 走默认尺寸。
func _drag_scene_height(profile: UnitProfile) -> float:
	if profile == null or _pitch == null or not is_instance_valid(_pitch):
		return 0.0
	var reference_spawn := _pitch.own_forward_top_spawn
	if reference_spawn == null:
		return 0.0
	return _pitch.get_preview_unit_screen_height(reference_spawn.position, profile.body_scale)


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
## 命中判定见 _is_marker_hit；多个命中的标记取中心距离最近者。
func _marker_at(at_position: Vector2, markers: Array[Dictionary]) -> Dictionary:
	var best := {}
	var best_distance := INF
	for marker in markers:
		var center: Vector2 = marker.get("position", Vector2.ZERO)
		var distance := at_position.distance_to(center)
		if distance >= best_distance or not _is_marker_hit(at_position, marker):
			continue
		best = marker
		best_distance = distance
	return best


## 透视标记按真实投影轮廓命中：轮廓内部直接命中，轮廓外保留容差内的保守宽限；
## 2D 回退或轮廓退化时沿用中心距离与等效半径判定。
func _is_marker_hit(at_position: Vector2, marker: Dictionary) -> bool:
	var outline: PackedVector2Array = marker.get("outline", PackedVector2Array())
	if outline.size() >= 3:
		if Geometry2D.is_point_in_polygon(at_position, outline):
			return true
		return _distance_to_outline(at_position, outline) <= MARKER_HIT_TOLERANCE
	var center: Vector2 = marker.get("position", Vector2.ZERO)
	var radius: float = marker.get("radius", 0.0)
	return at_position.distance_to(center) <= radius + MARKER_HIT_TOLERANCE


## 点到闭合轮廓边界的最近距离。
func _distance_to_outline(point: Vector2, outline: PackedVector2Array) -> float:
	var count := outline.size()
	if count < 3:
		return INF
	var best := INF
	for index in range(count):
		var closest := Geometry2D.get_closest_point_to_segment(
			point, outline[index], outline[(index + 1) % count])
		best = minf(best, point.distance_to(closest))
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
## 透视投影下地面圆不再是等半径屏幕圆：沿逻辑圆周采样得到真实投影轮廓与等效半径；
## 2D 回退保留两方向投影取较大半径的近似圆，轮廓为空。
func _project_marker(raw_marker: Dictionary) -> Dictionary:
	var world_position: Vector2 = raw_marker.get("world_position", Vector2.ZERO)
	var world_radius := float(raw_marker.get("world_radius", 1.0))
	var to_local := get_global_transform_with_canvas().affine_inverse()
	var local_center: Vector2 = to_local * _pitch.world_to_viewport(world_position)
	var outline := PackedVector2Array()
	var projected_radius := 0.0
	var perspective_active := _pitch.is_perspective_view_active()
	if perspective_active:
		outline.resize(GROUND_CIRCLE_SEGMENTS)
		for index in range(GROUND_CIRCLE_SEGMENTS):
			var angle := TAU * float(index) / float(GROUND_CIRCLE_SEGMENTS)
			var world_point := world_position + Vector2(cos(angle), sin(angle)) * world_radius
			var local_point: Vector2 = to_local * _pitch.world_to_viewport(world_point)
			outline[index] = local_point
			projected_radius = maxf(projected_radius, local_center.distance_to(local_point))
	else:
		var local_edge_x: Vector2 = to_local * _pitch.world_to_viewport(
			world_position + Vector2(world_radius, 0.0))
		var local_edge_y: Vector2 = to_local * _pitch.world_to_viewport(
			world_position + Vector2(0.0, world_radius))
		projected_radius = maxf(
			local_center.distance_to(local_edge_x),
			local_center.distance_to(local_edge_y))
	# 有 3D 单位时名字锚点取头顶血条上方；空位仍取重生点地面中心。
	var has_unit := bool(raw_marker.get("has_unit", false))
	var name_anchor := local_center
	if has_unit and perspective_active:
		var anchor_plane: Vector2 = raw_marker.get("name_anchor_plane_position", world_position)
		var anchor_height := float(raw_marker.get("name_anchor_visual_height", 0.0))
		name_anchor = to_local * _pitch.plane_and_height_to_viewport(anchor_plane, anchor_height)
	return {
		"position": local_center,
		"radius": maxf(projected_radius, MIN_MARKER_RADIUS),
		"outline": outline,
		"is_own": bool(raw_marker.get("is_own", false)),
		"slot": int(raw_marker.get("slot", -1)),
		"has_unit": has_unit,
		"name_anchor": name_anchor,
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
		var a_outline: PackedVector2Array = a.get("outline", PackedVector2Array())
		var b_outline: PackedVector2Array = b.get("outline", PackedVector2Array())
		if a_outline.size() != b_outline.size():
			return false
		for point_index in range(a_outline.size()):
			if not a_outline[point_index].is_equal_approx(b_outline[point_index]):
				return false
		if bool(a.get("has_unit", false)) != bool(b.get("has_unit", false)):
			return false
		var a_anchor: Vector2 = a.get("name_anchor", Vector2.ZERO)
		var b_anchor: Vector2 = b.get("name_anchor", Vector2.ZERO)
		if not a_anchor.is_equal_approx(b_anchor):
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
			var radius: float = marker.get("radius", MIN_MARKER_RADIUS)
			var outline: PackedVector2Array = marker.get("outline", PackedVector2Array())
			var uses_outline := outline.size() >= 3
			var name_text: String = _own_names[slot] if is_own else _enemy_names[slot]
			var has_player := not name_text.is_empty()
			var marker_color := OWN_SPAWN_COLOR if is_own else ENEMY_SPAWN_COLOR
			if uses_outline:
				# 透视投影按地面圆的真实投影轮廓描边，避免遮住真实球场上的单位；颜色仍按敌我区分。
				var closed_outline := _closed_outline(outline)
				if has_player:
					draw_polyline(closed_outline, Color(0, 0, 0, 0.7), 3.0, true)
					draw_polyline(closed_outline, marker_color, 1.5, true)
				else:
					draw_polyline(closed_outline, EMPTY_SPAWN_COLOR, 2.0, true)
			elif has_player:
				# 只画彩色描边，避免遮住真实球场上的单位；颜色仍按敌我区分。
				draw_arc(screen_position, radius, 0.0, TAU, GROUND_CIRCLE_SEGMENTS, Color(0, 0, 0, 0.7), 3.0)
				draw_arc(screen_position, radius, 0.0, TAU, GROUND_CIRCLE_SEGMENTS, marker_color, 1.5)
			else:
				draw_arc(screen_position, radius, 0.0, TAU, GROUND_CIRCLE_SEGMENTS, EMPTY_SPAWN_COLOR, 2.0)

			if is_own and slot == _drop_target_slot:
				if uses_outline:
					draw_polyline(
						_closed_outline(_offset_outline(outline, screen_position, DROP_TARGET_RING_GAP)),
						DROP_TARGET_RING_COLOR, 3.0, true)
				else:
					draw_arc(
						screen_position, radius + DROP_TARGET_RING_GAP, 0.0, TAU, 28,
						DROP_TARGET_RING_COLOR, 3.0)
			if _is_selected_marker(marker):
				_draw_selection_ring(marker)

			var has_unit := bool(marker.get("has_unit", false))
			if has_unit and uses_outline:
				var name_anchor: Vector2 = marker.get("name_anchor", screen_position)
				_draw_spawn_name_at(name_anchor, radius, name_text if has_player else "空")
			else:
				_draw_spawn_name(screen_position, radius, outline, name_text if has_player else "空")
		return
	if _mode == Mode.PAUSE_READONLY and _selected_slot >= 0:
		for marker in _live_unit_markers():
			if _is_selected_marker(marker):
				_draw_selection_ring(marker)


func _is_selected_marker(marker: Dictionary) -> bool:
	if _selected_slot < 0:
		return false
	return (
		bool(marker.get("is_own", false)) == _selected_is_own
		and int(marker.get("slot", -1)) == _selected_slot
	)


## 闭合轮廓绘制路径：把轮廓首点追加到末尾，供 draw_polyline 画出闭合环。
func _closed_outline(outline: PackedVector2Array) -> PackedVector2Array:
	var closed: PackedVector2Array = outline.duplicate()
	if not closed.is_empty():
		closed.append(closed[0])
	return closed


## 把投影轮廓各点相对中心径向向外扩 extra 像素，用于拖放目标环与选中环。
func _offset_outline(outline: PackedVector2Array, center: Vector2, extra: float) -> PackedVector2Array:
	var offset := PackedVector2Array()
	offset.resize(outline.size())
	for index in range(outline.size()):
		var delta := outline[index] - center
		if delta.length_squared() <= 0.000001:
			offset[index] = outline[index]
		else:
			offset[index] = center + delta.normalized() * (delta.length() + extra)
	return offset


## 选中角色的高亮环：深色底环加金色描边，画在名字之前以免遮住文字。
## 透视标记沿真实投影轮廓外扩绘制，2D 回退沿用等半径圆。
func _draw_selection_ring(marker: Dictionary) -> void:
	var center: Vector2 = marker.get("position", Vector2.ZERO)
	var radius: float = marker.get("radius", MIN_MARKER_RADIUS)
	var outline: PackedVector2Array = marker.get("outline", PackedVector2Array())
	if outline.size() >= 3:
		var ring := _closed_outline(_offset_outline(outline, center, SELECTION_RING_GAP))
		draw_polyline(ring, Color(0, 0, 0, 0.75), 5.0, true)
		draw_polyline(ring, SELECTION_RING_COLOR, 2.5, true)
		return
	draw_arc(center, radius + SELECTION_RING_GAP, 0.0, TAU, 32, Color(0, 0, 0, 0.75), 5.0)
	draw_arc(center, radius + SELECTION_RING_GAP, 0.0, TAU, 32, SELECTION_RING_COLOR, 2.5)


## 重生点上方的名字：深色底 + 浅色字，避免与地形混在一起。
## 透视标记以真实投影轮廓顶边为基准，2D 回退沿用等效圆顶边。
func _draw_spawn_name(
	center: Vector2,
	radius: float,
	outline: PackedVector2Array,
	text: String
) -> void:
	var font := get_theme_default_font()
	if font == null:
		return
	var font_size := clampi(int(radius * 1.4), 9, 16)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var top := center.y - radius
	if outline.size() >= 3:
		top = _outline_top_y(outline)
	var baseline := Vector2(center.x - text_size.x * 0.5, top - SPAWN_NAME_GAP)
	_draw_spawn_name_text(font, baseline, text_size, text, font_size)


## 有单位时把名字画在单位头顶血条上方：anchor 为血条上方锚点的本地投影坐标。
func _draw_spawn_name_at(anchor: Vector2, radius: float, text: String) -> void:
	var font := get_theme_default_font()
	if font == null:
		return
	var font_size := clampi(int(radius * 1.4), 9, 16)
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline := Vector2(anchor.x - text_size.x * 0.5, anchor.y - SPAWN_NAME_GAP)
	_draw_spawn_name_text(font, baseline, text_size, text, font_size)


func _draw_spawn_name_text(
	font: Font,
	baseline: Vector2,
	text_size: Vector2,
	text: String,
	font_size: int
) -> void:
	var background := Rect2(
		baseline.x - 2.0,
		baseline.y - text_size.y + 2.0,
		text_size.x + 4.0,
		text_size.y + 2.0
	)
	draw_rect(background, LABEL_BG_COLOR)
	draw_string(font, baseline, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, LABEL_COLOR)


func _outline_top_y(outline: PackedVector2Array) -> float:
	var top := INF
	for point in outline:
		top = minf(top, point.y)
	return top if top < INF else 0.0
