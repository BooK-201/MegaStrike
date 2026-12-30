class_name TrainingDropArea
extends PanelContainer

## 升级页静态拖放区域：浮动技能槽、技能库放置区与学习区条目共用节点脚本。
## 只处理点击、拖出和接收拖放，业务数据与界面刷新仍由 training.gd 负责，节点位置和样式可在场景里调整。

enum Mode { SKILL_SLOT, SKILL_LIBRARY, LEARN_ROW }

var host: Control
var slot: int = 0
var _dragging := false
## 在场景检查器中区分技能槽、技能库放置区和学习区条目。
@export var mode: Mode = Mode.SKILL_SLOT


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if mode == Mode.SKILL_LIBRARY:
		return
	if mode == Mode.SKILL_SLOT:
		# 松开时才算点击；开始拖拽后不触发查看详情。
		if event.pressed:
			_dragging = false
		elif not _dragging and host != null:
			host.call("_select_detail", &"slot", slot)
	elif mode == Mode.LEARN_ROW:
		if event.pressed and host != null:
			host.call("_select_detail", &"learn", &"")


func _get_drag_data(_at_position: Vector2) -> Variant:
	if host == null or mode != Mode.SKILL_SLOT:
		return null
	var data: Variant = host.call("_begin_slot_drag", slot)
	if data is Dictionary:
		_dragging = true
		var preview: Control = host.call(
			"_build_skill_drag_preview", StringName(String(data.get("skill_id", "")))
		)
		if preview != null:
			set_drag_preview(preview)
	return data


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	if host == null:
		return false
	match mode:
		Mode.SKILL_SLOT:
			return bool(host.call("_can_drop_skill_on_slot", slot, data))
		Mode.SKILL_LIBRARY:
			return bool(host.call("_can_drop_skill_on_library", data))
	return false


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	if host == null:
		return
	match mode:
		Mode.SKILL_SLOT:
			host.call("_drop_skill_on_slot", slot, data)
		Mode.SKILL_LIBRARY:
			host.call("_drop_skill_on_library", data)
