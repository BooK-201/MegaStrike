extends Control

## 比赛准备：显示本轮种子、当前地图、对手队伍与我方队伍，点击按钮开始比赛。

signal advanced

@onready var seed_label: Label = %SeedLabel
@onready var map_label: Label = %MapLabel
@onready var enemy_label: Label = %EnemyLabel
@onready var roster_label: Label = %RosterLabel
@onready var button: Button = %Button


func _ready() -> void:
	button.pressed.connect(_on_button_pressed)


## 由流程层在挂载后调用，显示当前的 Run 摘要、当前场地图名称与对手队伍。
func show_run(run: RunState, map_name: String = "—", enemy_text: String = "—") -> void:
	seed_label.text = "随机种子：%d" % run.run_seed
	map_label.text = "地图：%s" % map_name
	enemy_label.text = "对手：%s" % enemy_text

	var lines := PackedStringArray()
	for profile in run.roster:
		var marker := "玩家" if profile.is_user else "队友"
		lines.append("%s  %s（%s）" % [marker, profile.display_name, String(profile.tag)])
	roster_label.text = "\n".join(lines)


func _on_button_pressed() -> void:
	advanced.emit()
