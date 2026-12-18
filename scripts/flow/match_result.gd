extends Control

## 比赛结算界面：显示本场每名队员获得的经验与升级结果。
## 数据由 flow 在收到 match_finished 后从 Pitch.get_match_experience_summary() 读取并传入。

signal advanced

@onready var summary_label: Label = %SummaryLabel
@onready var button: Button = %Button


func _ready() -> void:
	button.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	advanced.emit()


## 由流程层在挂载后调用；entries 的字段见 Pitch.get_match_experience_summary()。
func show_summary(entries: Array[Dictionary]) -> void:
	if entries.is_empty():
		summary_label.text = "本场没有可显示的经验结算。"
		return

	var lines := PackedStringArray()
	var total_experience := 0
	var upgraded_members := 0
	for entry in entries:
		var display_name := String(entry.get("display_name", ""))
		if display_name.is_empty():
			display_name = "球员"
		var identity := "玩家" if bool(entry.get("is_user", false)) else "队友"
		var gained := int(entry.get("experience_gained", 0))
		var level_before := int(entry.get("level_before", 1))
		var level_after := int(entry.get("level_after", level_before))
		var experience_after := int(entry.get("experience_after", 0))
		var experience_to_next := int(entry.get("experience_to_next_level", 0))
		total_experience += gained

		var line := "%s（%s）：+%d 经验" % [display_name, identity, gained]
		if level_after > level_before:
			upgraded_members += 1
			line += "    Lv.%d → Lv.%d（升级）" % [level_before, level_after]
		else:
			line += "    Lv.%d" % level_after
		if experience_to_next > 0:
			line += "    当前经验 %d/%d" % [experience_after, experience_to_next]
		lines.append(line)

	lines.append("")
	lines.append("本场共获得 %d 经验，%d 名队员升级。" % [total_experience, upgraded_members])
	summary_label.text = "\n".join(lines)
