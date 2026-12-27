class_name PitchFeedbackOverlay
extends Node2D

## 透视模式下的投影 2D 反馈层：重放逻辑图元，不参与输入、碰撞或技能判定。
## 地面图元投影到逻辑平面；单位血条与热量保持屏幕像素尺寸。
## 启用低分辨率渲染视口时，地面图元改由渲染视口内的同伴节点按渲染视口坐标绘制并像素化，
## 本节点只绘制屏幕空间的清晰状态条与文字。

var _pitch: Pitch
var _projection: PitchProjection
var _buffers: Array[PitchDraw.DrawBuffer] = []
var _world_renderer: WorldFeedbackRenderer


## 位于低分辨率渲染视口内的地面反馈绘制节点：读取同一份缓冲，不重复录制。
class WorldFeedbackRenderer extends Node2D:
	var overlay: PitchFeedbackOverlay

	func _draw() -> void:
		if overlay != null and is_instance_valid(overlay):
			overlay._draw_world_pass(self)


func setup(pitch: Pitch, projection: PitchProjection) -> void:
	_pitch = pitch
	_projection = projection
	z_index = 0
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 100


## 接入低分辨率渲染视口：地面投影提示在该视口内按渲染视口坐标绘制，共享每帧录制的命令缓冲。
func enable_world_renderer(render_viewport: Viewport) -> void:
	if render_viewport == null or not is_instance_valid(render_viewport):
		return
	if _world_renderer != null and is_instance_valid(_world_renderer):
		return
	_world_renderer = WorldFeedbackRenderer.new()
	_world_renderer.name = "WorldFeedbackRenderer"
	_world_renderer.overlay = self
	_world_renderer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_world_renderer.visible = false
	render_viewport.add_child(_world_renderer)


func _process(_delta: float) -> void:
	if _pitch == null or not is_instance_valid(_pitch) or _projection == null:
		return
	if not _pitch.is_perspective_view_active():
		if visible:
			visible = false
		if _world_renderer != null and is_instance_valid(_world_renderer) and _world_renderer.visible:
			_world_renderer.visible = false
		_buffers.clear()
		return
	if not visible:
		visible = true
	_rebuild_buffers()
	if _world_renderer != null and is_instance_valid(_world_renderer):
		if not _world_renderer.visible:
			_world_renderer.visible = true
		_world_renderer.queue_redraw()
	queue_redraw()


func _draw() -> void:
	if _projection == null or _pitch == null or not _pitch.is_perspective_view_active():
		return
	if _world_renderer != null and is_instance_valid(_world_renderer):
		# 地面投影提示已在低分辨率渲染视口内绘制；本节点只保留清晰的屏幕空间状态条与文字。
		_draw_buffer_pass(true)
		return
	# 旧路径（未启用低分辨率视口）：所有地面提示先绘制，单位血条与热量最后绘制，避免被后处理的地面图元盖住。
	_draw_buffer_pass(false)
	_draw_buffer_pass(true)


func _draw_buffer_pass(screen_space: bool) -> void:
	for buffer in _buffers:
		if buffer.screen_space != screen_space:
			continue
		for command in buffer.commands:
			_draw_command(buffer, command)


func _rebuild_buffers() -> void:
	_buffers.clear()
	if _pitch == null or not is_instance_valid(_pitch):
		return
	var entries: Array[Dictionary] = []
	for node in get_tree().get_nodes_in_group(PitchDraw.FEEDBACK_GROUP):
		if not (node is CanvasItem) or not is_instance_valid(node):
			continue
		var canvas := node as CanvasItem
		if canvas == _pitch or not _pitch.is_ancestor_of(canvas):
			continue
		if not _is_visible_inside_pitch(canvas):
			continue
		entries.append({
			"canvas": canvas,
			"z": _get_relative_z(canvas),
		})
	entries.sort_custom(func(left: Dictionary, right: Dictionary) -> bool:
		return int(left["z"]) < int(right["z"]))
	for entry in entries:
		var canvas := entry["canvas"] as CanvasItem
		if canvas is Unit:
			_record_unit(canvas)
		elif canvas is SlimeSummon:
			_record_slime_summon(canvas)
		elif canvas is SkillTurret:
			_record_turret(canvas)
		elif canvas is SkillHealBomb:
			_buffers.append(PitchDraw.record(canvas, canvas._draw_ground_feedback))
		elif canvas is SkillIceRing:
			_buffers.append(PitchDraw.record(canvas, canvas._draw_ground_feedback))
		elif canvas is Goal:
			_record_goal(canvas)
		else:
			_buffers.append(PitchDraw.record(canvas, Callable(canvas, "_draw")))


func _record_goal(goal: Goal) -> void:
	var pitch_view := _pitch.get_perspective_view()
	if pitch_view == null:
		return
	var anchor_world: Variant = pitch_view.get_goal_anchor_world(goal)
	if anchor_world == null:
		return
	var anchor_screen := _projection.world_to_screen(anchor_world)
	var buffer := PitchDraw.record(goal, goal._draw_health_number, true)
	buffer.screen_anchor = anchor_screen
	_buffers.append(buffer)


func _record_unit(unit: Unit) -> void:
	_buffers.append(PitchDraw.record(unit, unit._draw_ground_feedback))
	var pitch_view := _pitch.get_perspective_view()
	if pitch_view == null:
		return
	var anchor_world: Variant = pitch_view.get_unit_bar_anchor_world(unit)
	if anchor_world == null:
		return
	var anchor_screen := _projection.world_to_screen(anchor_world)
	var buffer := PitchDraw.record(
		unit, unit._draw_status_bars, true, unit.health_bar_offset)
	# 屏幕空间命令以血条中心为原点；锚点由 PitchView 的角色高度与跳跃高度决定。
	buffer.screen_anchor = anchor_screen
	_buffers.append(buffer)


func _record_slime_summon(summon: SlimeSummon) -> void:
	var pitch_view := _pitch.get_perspective_view()
	if pitch_view == null:
		return
	var anchor_world: Variant = pitch_view.get_summon_bar_anchor_world(summon)
	if anchor_world == null:
		return
	var state := summon.get_visual_state()
	var bar_center: Vector2 = state["bar_center"]
	var anchor_screen := _projection.world_to_screen(anchor_world)
	var buffer := PitchDraw.record(summon, summon._draw_status_bars, true, bar_center)
	buffer.screen_anchor = anchor_screen
	_buffers.append(buffer)


func _record_turret(turret: SkillTurret) -> void:
	var pitch_view := _pitch.get_perspective_view()
	if pitch_view == null:
		return
	var anchor_world: Variant = pitch_view.get_turret_bar_anchor_world(turret)
	if anchor_world == null:
		return
	var state := turret.get_turret_visual_state()
	var bar_center: Vector2 = state["bar_center"]
	var anchor_screen := _projection.world_to_screen(anchor_world)
	var buffer := PitchDraw.record(turret, turret._draw_status_bars, true, bar_center)
	buffer.screen_anchor = anchor_screen
	_buffers.append(buffer)


func _is_visible_inside_pitch(canvas: CanvasItem) -> bool:
	var current: Node = canvas
	while current != null and current != _pitch:
		if current is CanvasItem and not (current as CanvasItem).visible:
			return false
		current = current.get_parent()
	return true


func _get_relative_z(canvas: CanvasItem) -> int:
	var z_index := 0
	var current: CanvasItem = canvas
	while current != null and current != _pitch:
		if not current.z_as_relative:
			return current.z_index
		z_index += current.z_index
		current = current.get_parent() as CanvasItem
	return z_index


func _draw_command(buffer: PitchDraw.DrawBuffer, command: Dictionary) -> void:
	var command_type := String(command.get("type", ""))
	if command_type == "text" or command_type == "text_outline":
		_draw_text_command(buffer, command)
		return
	var points := _project_points(buffer, command.get("points", PackedVector2Array()))
	if points.size() < (3 if command_type == "polygon" else 2):
		return
	if command_type == "polygon":
		var colors = command.get("colors", PackedColorArray())
		if colors is PackedColorArray and not colors.is_empty():
			draw_polygon(points, colors)
		else:
			draw_colored_polygon(points, command["color"])
		return
	if command_type != "polyline":
		return
	if bool(command.get("closed", false)) and points.size() > 1:
		points.append(points[0])
	draw_polyline(
		points,
		command["color"],
		maxf(float(command.get("width", 1.0)), 1.0),
		bool(command.get("antialiased", false)))


func _draw_text_command(buffer: PitchDraw.DrawBuffer, command: Dictionary) -> void:
	var font := command.get("font") as Font
	if font == null:
		return
	var position: Vector2 = command["position"]
	if buffer.screen_space:
		position += buffer.screen_anchor
	else:
		position = _projection.plane_to_screen(position)
	var text := String(command.get("text", ""))
	var alignment := int(command.get("alignment", HORIZONTAL_ALIGNMENT_LEFT))
	var width := float(command.get("width", -1.0))
	var font_size := int(command.get("font_size", 16))
	var color: Color = command.get("color", Color.WHITE)
	if String(command["type"]) == "text_outline":
		draw_string_outline(
			font,
			position,
			text,
			alignment,
			width,
			font_size,
			int(command.get("outline_size", 0)),
			color)
	else:
		draw_string(font, position, text, alignment, width, font_size, color)


func _project_points(
	buffer: PitchDraw.DrawBuffer,
	points: PackedVector2Array
) -> PackedVector2Array:
	var projected := PackedVector2Array()
	projected.resize(points.size())
	for index in range(points.size()):
		if buffer.screen_space:
			projected[index] = buffer.screen_anchor + points[index]
		else:
			projected[index] = _projection.plane_to_screen(points[index])
	return projected


## 低分辨率渲染视口内的地面反馈绘制：投影到 RENDER_VIEWPORT 坐标，关闭抗锯齿，线宽按渲染比例换算并保底 1 个渲染像素。
func _draw_world_pass(canvas: CanvasItem) -> void:
	if _projection == null or _pitch == null or not _pitch.is_perspective_view_active():
		return
	var render_scale := _projection.get_render_scale()
	var width_scale := minf(render_scale.x, render_scale.y)
	# 低分辨率渲染时关闭抗锯齿并按渲染比例缩放线宽；调试切回 UI 全分辨率时保留原抗锯齿表现。
	var pixelated := width_scale < 0.999
	for buffer in _buffers:
		if buffer.screen_space:
			continue
		for command in buffer.commands:
			_draw_world_command(canvas, command, width_scale, pixelated)


func _draw_world_command(
	canvas: CanvasItem,
	command: Dictionary,
	width_scale: float,
	pixelated: bool
) -> void:
	var command_type := String(command.get("type", ""))
	if command_type == "text" or command_type == "text_outline":
		_draw_world_text_command(canvas, command)
		return
	var points := _project_points_render(command.get("points", PackedVector2Array()))
	if points.size() < (3 if command_type == "polygon" else 2):
		return
	if command_type == "polygon":
		var colors = command.get("colors", PackedColorArray())
		if colors is PackedColorArray and not colors.is_empty():
			canvas.draw_polygon(points, colors)
		else:
			canvas.draw_colored_polygon(points, command["color"])
		return
	if command_type != "polyline":
		return
	if bool(command.get("closed", false)) and points.size() > 1:
		points.append(points[0])
	canvas.draw_polyline(
		points,
		command["color"],
		maxf(float(command.get("width", 1.0)) * width_scale, 1.0),
		bool(command.get("antialiased", false)) and not pixelated)


func _draw_world_text_command(canvas: CanvasItem, command: Dictionary) -> void:
	var font := command.get("font") as Font
	if font == null:
		return
	var render_scale := _projection.get_render_scale()
	var width_scale := minf(render_scale.x, render_scale.y)
	var position: Vector2 = command["position"]
	position = _projection.plane_to_screen(
		position, PitchProjection.CoordinateSpace.RENDER_VIEWPORT)
	var text := String(command.get("text", ""))
	var alignment := int(command.get("alignment", HORIZONTAL_ALIGNMENT_LEFT))
	var width := float(command.get("width", -1.0))
	var scaled_width := width * width_scale if width > 0.0 else width
	var font_size := maxi(roundi(float(int(command.get("font_size", 16))) * width_scale), 1)
	var color: Color = command.get("color", Color.WHITE)
	if String(command["type"]) == "text_outline":
		canvas.draw_string_outline(
			font,
			position,
			text,
			alignment,
			scaled_width,
			font_size,
			maxi(roundi(float(int(command.get("outline_size", 0))) * width_scale), 0),
			color)
	else:
		canvas.draw_string(font, position, text, alignment, scaled_width, font_size, color)


func _project_points_render(points: PackedVector2Array) -> PackedVector2Array:
	var projected := PackedVector2Array()
	projected.resize(points.size())
	for index in range(points.size()):
		projected[index] = _projection.plane_to_screen(
			points[index], PitchProjection.CoordinateSpace.RENDER_VIEWPORT)
	return projected
