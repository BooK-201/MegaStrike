class_name PitchDraw
extends RefCounted

## 比赛表现图元的统一入口：普通 2D 模式直接调用 CanvasItem 原生绘制；
## 透视覆盖层记录同一批逻辑图元，再投影到屏幕。不读取或改写任何玩法状态。

const FEEDBACK_GROUP := "pitch_feedback"

static var _active_canvas: CanvasItem
static var _active_buffer: DrawBuffer


class DrawBuffer extends RefCounted:
	var commands: Array[Dictionary] = []
	var base_transform := Transform2D.IDENTITY
	var draw_transform := Transform2D.IDENTITY
	var modulation := Color.WHITE
	var screen_space := false
	var screen_recenter := Vector2.ZERO
	var screen_anchor := Vector2.ZERO


## 加入透视反馈节点组；覆盖层只处理同一球场内的节点。
static func register(canvas: CanvasItem) -> void:
	canvas.add_to_group(FEEDBACK_GROUP)


## 该画布当前是否正在被透视覆盖层录制（即透视模式重放）；由 PitchView 3D 贴地表现替代的 2D 图元可据此跳过，2D 回退仍照常绘制。
static func is_recording(canvas: CanvasItem) -> bool:
	return _is_recording(canvas)


## 同步执行一次绘制回调。回调中的 PitchDraw 调用会写入返回的缓冲区。
static func record(
	canvas: CanvasItem,
	callback: Callable,
	screen_space: bool = false,
	screen_recenter: Vector2 = Vector2.ZERO
) -> DrawBuffer:
	var previous_canvas := _active_canvas
	var previous_buffer := _active_buffer
	var buffer := DrawBuffer.new()
	buffer.base_transform = canvas.global_transform
	buffer.modulation = _get_effective_modulation(canvas)
	buffer.screen_space = screen_space
	buffer.screen_recenter = screen_recenter
	_active_canvas = canvas
	_active_buffer = buffer
	callback.call()
	_active_canvas = previous_canvas
	_active_buffer = previous_buffer
	return buffer


static func set_transform(
	canvas: CanvasItem,
	position: Vector2,
	rotation: float = 0.0,
	scale: Vector2 = Vector2.ONE
) -> void:
	if _is_recording(canvas):
		var x_axis := Vector2.RIGHT.rotated(rotation) * scale.x
		var y_axis := Vector2.DOWN.rotated(rotation) * scale.y
		_active_buffer.draw_transform = Transform2D(x_axis, y_axis, position)
		return
	canvas.draw_set_transform(position, rotation, scale)


static func arc(
	canvas: CanvasItem,
	center: Vector2,
	radius: float,
	start_angle: float,
	end_angle: float,
	point_count: int,
	color: Color,
	width: float = -1.0,
	antialiased: bool = false
) -> void:
	if not _is_recording(canvas):
		canvas.draw_arc(
			center, radius, start_angle, end_angle, point_count,
			color, width, antialiased)
		return
	var count := maxi(point_count, 2)
	var points := PackedVector2Array()
	points.resize(count + 1)
	for index in range(count + 1):
		var angle := lerpf(start_angle, end_angle, float(index) / float(count))
		points[index] = center + Vector2.RIGHT.rotated(angle) * radius
	_add_polyline(canvas, points, color, width, antialiased, false)


static func circle(
	canvas: CanvasItem,
	position: Vector2,
	radius: float,
	color: Color,
	filled: bool = true,
	width: float = -1.0,
	antialiased: bool = false
) -> void:
	if not _is_recording(canvas):
		canvas.draw_circle(position, radius, color, filled, width, antialiased)
		return
	var points := PackedVector2Array()
	points.resize(64)
	for index in range(64):
		var angle := TAU * float(index) / 64.0
		points[index] = position + Vector2.RIGHT.rotated(angle) * radius
	if filled:
		_add_polygon(canvas, points, color)
	else:
		_add_polyline(canvas, points, color, width, antialiased, true)


static func rect(
	canvas: CanvasItem,
	rect: Rect2,
	color: Color,
	filled: bool = true,
	width: float = -1.0,
	antialiased: bool = false
) -> void:
	if not _is_recording(canvas):
		canvas.draw_rect(rect, color, filled, width, antialiased)
		return
	var points := PackedVector2Array([
		rect.position,
		Vector2(rect.end.x, rect.position.y),
		rect.end,
		Vector2(rect.position.x, rect.end.y),
	])
	if filled:
		_add_polygon(canvas, points, color)
	else:
		_add_polyline(canvas, points, color, width, antialiased, true)


static func string(
	canvas: CanvasItem,
	font: Font,
	position: Vector2,
	text: String,
	alignment: int = HORIZONTAL_ALIGNMENT_LEFT,
	width: float = -1.0,
	font_size: int = 16,
	color: Color = Color.WHITE
) -> void:
	if not _is_recording(canvas):
		canvas.draw_string(font, position, text, alignment, width, font_size, color)
		return
	_add_text(canvas, font, position, text, alignment, width, font_size, color, false)


static func string_outline(
	canvas: CanvasItem,
	font: Font,
	position: Vector2,
	text: String,
	alignment: int = HORIZONTAL_ALIGNMENT_LEFT,
	width: float = -1.0,
	font_size: int = 16,
	outline_size: int = 0,
	outline_color: Color = Color.WHITE
) -> void:
	if not _is_recording(canvas):
		canvas.draw_string_outline(
			font, position, text, alignment, width, font_size,
			outline_size, outline_color)
		return
	_add_text(
		canvas, font, position, text, alignment, width, font_size,
		outline_color, true, outline_size)


static func line(
	canvas: CanvasItem,
	from: Vector2,
	to: Vector2,
	color: Color,
	width: float = -1.0,
	antialiased: bool = false
) -> void:
	if not _is_recording(canvas):
		canvas.draw_line(from, to, color, width, antialiased)
		return
	_add_polyline(
		canvas, PackedVector2Array([from, to]), color, width, antialiased, false)


static func dashed_line(
	canvas: CanvasItem,
	from: Vector2,
	to: Vector2,
	color: Color,
	width: float = -1.0,
	dash: float = 2.0,
	aligned: bool = true,
	antialiased: bool = false
) -> void:
	if not _is_recording(canvas):
		canvas.draw_dashed_line(
			from, to, color, width, dash, aligned, antialiased)
		return
	var delta := to - from
	var length := delta.length()
	if length <= 0.0001 or dash <= 0.0:
		return
	var direction := delta / length
	if aligned:
		# 与 CanvasItem 的 aligned 语义一致：虚线等比调整，首尾均为实线段。
		var dash_count := maxi(1, roundi((length / dash + 1.0) * 0.5))
		var dash_length := length / float(dash_count * 2 - 1)
		for index in range(dash_count):
			var start := float(index * 2) * dash_length
			var end := minf(start + dash_length, length)
			_add_line_segment(
				canvas, from + direction * start, from + direction * end,
				color, width, antialiased)
		return
	var traveled := 0.0
	while traveled < length:
		var end := minf(traveled + dash, length)
		_add_line_segment(
			canvas, from + direction * traveled, from + direction * end,
			color, width, antialiased)
		traveled = end + dash


static func colored_polygon(
	canvas: CanvasItem,
	points: PackedVector2Array,
	color: Color
) -> void:
	if not _is_recording(canvas):
		canvas.draw_colored_polygon(points, color)
		return
	_add_polygon(canvas, points, color)


static func polyline(
	canvas: CanvasItem,
	points: PackedVector2Array,
	color: Color,
	width: float = -1.0,
	antialiased: bool = false
) -> void:
	if not _is_recording(canvas):
		canvas.draw_polyline(points, color, width, antialiased)
		return
	_add_polyline(canvas, points, color, width, antialiased, false)


static func primitive(
	canvas: CanvasItem,
	points: PackedVector2Array,
	colors: PackedColorArray,
	uvs: PackedVector2Array
) -> void:
	if not _is_recording(canvas):
		canvas.draw_primitive(points, colors, uvs)
		return
	if points.is_empty():
		return
	var transformed := _transform_points(canvas, points)
	var modulated_colors := PackedColorArray()
	modulated_colors.resize(colors.size())
	for index in range(colors.size()):
		modulated_colors[index] = _modulate_color(canvas, colors[index])
	_active_buffer.commands.append({
		"type": "polygon",
		"points": transformed,
		"colors": modulated_colors,
	})


static func _add_text(
	canvas: CanvasItem,
	font: Font,
	position: Vector2,
	text: String,
	alignment: int,
	width: float,
	font_size: int,
	color: Color,
	outline: bool,
	outline_size: int = 0
) -> void:
	_active_buffer.commands.append({
		"type": "text_outline" if outline else "text",
		"font": font,
		"position": _transform_point(canvas, position),
		"text": text,
		"alignment": alignment,
		"width": width,
		"font_size": font_size,
		"outline_size": outline_size,
		"color": _modulate_color(canvas, color),
	})


static func _add_line_segment(
	canvas: CanvasItem,
	from: Vector2,
	to: Vector2,
	color: Color,
	width: float,
	antialiased: bool
) -> void:
	_add_polyline(
		canvas, PackedVector2Array([from, to]), color, width, antialiased, false)


static func _add_polygon(
	canvas: CanvasItem,
	points: PackedVector2Array,
	color: Color
) -> void:
	if points.size() < 3:
		return
	_active_buffer.commands.append({
		"type": "polygon",
		"points": _transform_points(canvas, points),
		"color": _modulate_color(canvas, color),
	})


static func _add_polyline(
	canvas: CanvasItem,
	points: PackedVector2Array,
	color: Color,
	width: float,
	antialiased: bool,
	closed: bool
) -> void:
	if points.size() < 2:
		return
	_active_buffer.commands.append({
		"type": "polyline",
		"points": _transform_points(canvas, points),
		"color": _modulate_color(canvas, color),
		"width": width,
		"antialiased": antialiased,
		"closed": closed,
	})


static func _transform_points(
	canvas: CanvasItem,
	points: PackedVector2Array
) -> PackedVector2Array:
	var transformed := PackedVector2Array()
	transformed.resize(points.size())
	for index in range(points.size()):
		transformed[index] = _transform_point(canvas, points[index])
	return transformed


static func _transform_point(canvas: CanvasItem, point: Vector2) -> Vector2:
	var local := _active_buffer.draw_transform * point
	if _active_buffer.screen_space:
		return local - _active_buffer.screen_recenter
	return _active_buffer.base_transform * local


static func _modulate_color(canvas: CanvasItem, color: Color) -> Color:
	return color * _active_buffer.modulation


static func _get_effective_modulation(canvas: CanvasItem) -> Color:
	var modulation := Color.WHITE
	var item := canvas
	var is_canvas := true
	while item != null:
		# 祖先的 self_modulate 只影响祖先自身，不向子节点传递。
		modulation *= item.modulate
		if is_canvas:
			modulation *= item.self_modulate
			is_canvas = false
		item = item.get_parent() as CanvasItem
	return modulation


static func _is_recording(canvas: CanvasItem) -> bool:
	return _active_buffer != null and is_instance_valid(_active_canvas) and _active_canvas == canvas
