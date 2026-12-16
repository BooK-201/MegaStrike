class_name TeamHud
extends VBoxContainer

## 比赛界面左侧的我方成员列表。
## 只负责把传入的我方单位按顺序渲染成成员行；不读取比赛状态，也不包含敌方信息。

const ROW_SCENE: PackedScene = preload("res://scenes/match/team_member_row.tscn")


## 清空旧行并按传入顺序建立成员行；调用方传入玩家本人与我方队友。
func show_members(units: Array[Unit]) -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()

	for unit in units:
		if unit == null:
			continue

		var row := ROW_SCENE.instantiate() as TeamMemberRow
		if row == null:
			push_error("TeamHud：team_member_row 场景根节点不是 TeamMemberRow。")
			continue

		add_child(row)
		row.bind_unit(unit)
