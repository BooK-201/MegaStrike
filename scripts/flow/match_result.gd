extends Control

## 比赛结算界面：显示比分、双方球员数据、本场 MVP 与每名队员获得的经验及升级结果。
## 数据由 flow 在收到 match_finished 后从 Pitch 读取并传入。

signal advanced

@onready var summary_label: Label = %SummaryLabel
@onready var score_label: Label = %ScoreLabel
@onready var mvp_label: Label = %MvpLabel
@onready var stats_label: Label = %StatsLabel
@onready var tournament_label: Label = %TournamentLabel
@onready var button: Button = %Button


func _ready() -> void:
	button.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	advanced.emit()


## 由流程层在挂载后调用；字段见 Pitch.get_match_experience_summary() 与 get_match_player_stats()。
func show_summary(
	entries: Array[Dictionary],
	player_stats: Array[Dictionary] = [],
	own_score: int = 0,
	enemy_score: int = 0,
	tournament_text: String = ""
) -> void:
	tournament_label.text = tournament_text
	tournament_label.visible = not tournament_text.is_empty()
	button.text = "查看对阵"
	_show_player_stats(player_stats, own_score, enemy_score)
	_show_experience_summary(entries)


## 展示比分、全部球员三项数据与高亮 MVP。
func _show_player_stats(player_stats: Array[Dictionary], own_score: int, enemy_score: int) -> void:
	if player_stats.is_empty():
		score_label.text = ""
		mvp_label.text = "★ 本场 MVP：暂无数据"
		stats_label.text = "本场没有可显示的选手数据。"
		return

	score_label.text = "我方 %d : %d 对手" % [own_score, enemy_score]
	var mvp_entry: Dictionary = {}
	var own_lines := PackedStringArray()
	var enemy_lines := PackedStringArray()
	for entry in player_stats:
		var display_name := String(entry.get("display_name", ""))
		if display_name.is_empty():
			display_name = "球员"
		var is_own := bool(entry.get("is_own", false))
		var identity := "对手"
		if is_own:
			identity = "玩家" if bool(entry.get("is_user", false)) else "队友"
		var is_mvp := bool(entry.get("is_mvp", false))
		var mark := "★ " if is_mvp else "  "
		var line := "%s%s（%s）    破门 %d    击球 %d    对人伤害 %s" % [
			mark,
			display_name,
			identity,
			int(entry.get("goal_damage", 0)),
			int(entry.get("ball_hits", 0)),
			_format_amount(float(entry.get("damage_to_players", 0.0))),
		]
		if is_own:
			own_lines.append(line)
		else:
			enemy_lines.append(line)
		if is_mvp:
			mvp_entry = entry

	if not mvp_entry.is_empty():
		var mvp_name := String(mvp_entry.get("display_name", "球员"))
		if mvp_name.is_empty():
			mvp_name = "球员"
		var mvp_identity := "对手"
		if bool(mvp_entry.get("is_own", false)):
			mvp_identity = "玩家" if bool(mvp_entry.get("is_user", false)) else "队友"
		mvp_label.text = "★ 本场 MVP：%s（%s）\n破门 %d ｜ 击球 %d ｜ 对人伤害 %s" % [
			mvp_name,
			mvp_identity,
			int(mvp_entry.get("goal_damage", 0)),
			int(mvp_entry.get("ball_hits", 0)),
			_format_amount(float(mvp_entry.get("damage_to_players", 0.0))),
		]
	else:
		mvp_label.text = "★ 本场 MVP：暂无数据"

	var lines := PackedStringArray(["选手数据", "我方"])
	lines.append_array(own_lines)
	lines.append("对手")
	lines.append_array(enemy_lines)
	stats_label.text = "\n".join(lines)


## 展示本场经验与升级；条目缺失时保留可读的占位说明。
func _show_experience_summary(entries: Array[Dictionary]) -> void:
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


## 统计值统一保留到一位小数；整数不显示多余的小数位。
func _format_amount(value: float) -> String:
	var rounded := roundf(value)
	if is_equal_approx(value, rounded):
		return str(int(rounded))
	return "%.1f" % value
