class_name LabNumberField
extends LineEdit

## 作者工具数值输入框：只接受数字字符；滚轮不调整数值而交给外层滚动容器。
## 输入合法数字即提交；回车或点击别处失焦时按 step 取整合并格式化文本。

signal value_changed(value: float)

## 可输入范围与最小调整步长；allow_greater / allow_lesser 为 true 时允许超出对应边界。
var min_value := 0.0
var max_value := 1000000.0
var step := 0.1
var allow_greater := false
var allow_lesser := false
## 为 true 时只接受整数；键盘上下键同样按整数步长调整。
var integer_only := false

var _value := 0.0
var _syncing_text := false
var _edited_since_focus := false

var value: float:
	get:
		return _value
	set(new_value):
		set_value_no_signal(new_value)


func _init() -> void:
	alignment = HORIZONTAL_ALIGNMENT_RIGHT
	max_length = 24
	text_changed.connect(_on_text_changed)
	text_submitted.connect(_on_text_submitted)
	focus_entered.connect(_on_focus_entered)
	focus_exited.connect(_on_focus_exited)
	gui_input.connect(_on_gui_input)


## 程序化赋值：保留载入值本身，不按步长取整；只做范围约束并刷新文本。
func set_value_no_signal(raw_value: float) -> void:
	if not is_finite(raw_value):
		return
	_value = _coerce(raw_value, false)
	_format_value()


## 把文本解析结果约束到范围，并在用户编辑时按 step 取整。
func _coerce(raw_value: float, apply_step: bool) -> float:
	var result := raw_value
	if integer_only:
		result = roundf(result)
	elif apply_step and step > 0.0:
		result = snappedf(result, step)
	if not allow_lesser:
		result = maxf(result, min_value)
	if not allow_greater:
		result = minf(result, max_value)
	if is_zero_approx(result):
		result = 0.0
	return result


func _on_text_changed(new_text: String) -> void:
	if _syncing_text:
		return
	_edited_since_focus = true
	var sanitized := _sanitize_text(new_text)
	if sanitized != new_text:
		var clean_caret := _sanitize_text(new_text.left(caret_column)).length()
		_syncing_text = true
		text = sanitized
		caret_column = clampi(clean_caret, 0, sanitized.length())
		_syncing_text = false
	if not _is_parseable(text):
		return
	_emit_value(_coerce(text.to_float(), true))


func _on_text_submitted(_submitted_text: String) -> void:
	if _edited_since_focus:
		_commit_text()
	_edited_since_focus = false
	release_focus()


func _on_focus_entered() -> void:
	_edited_since_focus = false
	select_all.call_deferred()


func _on_focus_exited() -> void:
	if _edited_since_focus:
		_commit_text()
	_edited_since_focus = false


## 上下键按步长增减；滚轮不处理，留给外层 ScrollContainer 翻页。
func _on_gui_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.ctrl_pressed or key_event.alt_pressed or key_event.meta_pressed:
		return
	if key_event.keycode == KEY_UP:
		_step_value(1.0)
		accept_event()
	elif key_event.keycode == KEY_DOWN:
		_step_value(-1.0)
		accept_event()


func _step_value(direction: float) -> void:
	var new_value := _coerce(_value + direction * step, true)
	_edited_since_focus = false
	_emit_value(new_value)
	_format_value()


func _commit_text() -> void:
	var sanitized := _sanitize_text(text)
	if _is_parseable(sanitized):
		_emit_value(_coerce(sanitized.to_float(), true))
	_format_value()


func _emit_value(new_value: float) -> void:
	if is_equal_approx(new_value, _value):
		return
	_value = new_value
	value_changed.emit(_value)


## 只保留数字、开头的一个负号和（非整数时的）一个小数点；其余输入直接舍弃。
func _sanitize_text(raw_text: String) -> String:
	var result := ""
	var has_decimal := false
	for index in range(raw_text.length()):
		var character := raw_text[index]
		if character >= "0" and character <= "9":
			result += character
		elif character == "." and not integer_only and not has_decimal:
			has_decimal = true
			result += character
		elif character == "-" and result.is_empty() and (allow_lesser or min_value < 0.0):
			result += character
	return result


func _is_parseable(candidate: String) -> bool:
	if candidate.is_empty() or candidate == "-" or candidate == "." or candidate == "-.":
		return false
	return candidate.is_valid_float()


func _format_value() -> void:
	_syncing_text = true
	text = _format_number(_value)
	caret_column = text.length()
	_syncing_text = false


## 整数不显示小数；浮点数最多显示两位、至少保留一位小数，避免改变载入值精度。
func _format_number(number: float) -> String:
	if integer_only:
		return str(int(roundf(number)))
	var formatted := "%.2f" % number
	while formatted.ends_with("0") and not formatted.ends_with(".0"):
		formatted = formatted.left(formatted.length() - 1)
	if formatted == "-0.0":
		formatted = "0.0"
	return formatted
