extends Control

## 夺冠后的冠军总结页面：显示“我们是冠军！”与全体队员的全局统计，
## 按为每名队员花费的奖金从高到低排名（D-222）。数据全部从 RunState 只读读取。

signal advanced

const HEADERS: Array[String] = [
	"排名", "球员", "等级", "花费奖金", "出场", "胜场", "破门", "击球", "对人伤害", "MVP", "累计经验"
]
const COLUMN_MIN_WIDTHS: Array[float] = [48.0, 150.0, 56.0, 96.0, 56.0, 56.0, 56.0, 56.0, 88.0, 56.0, 96.0]

@onready var subtitle_label: Label = %SubtitleLabel
@onready var ranking_container: VBoxContainer = %RankingContainer
@onready var button: Button = %Button


func _ready() -> void:
	button.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	button.disabled = true
	advanced.emit()


## 由流程层在挂载后调用；从 Run 读取冠军队伍与队员全局统计。
func show_summary(run: RunState) -> void:
	button.disabled = false
	_clear_container(ranking_container)
	if run == null:
		subtitle_label.text = ""
		ranking_container.add_child(_make_label("暂无队员统计。"))
		return
	if run.tournament != null:
		subtitle_label.text = "恭喜 %s 夺得本届赛事冠军！" % run.tournament.get_champion_label()
	else:
		subtitle_label.text = "恭喜夺冠！"
	var entries := run.get_member_global_ranking()
	if entries.is_empty():
		ranking_container.add_child(_make_label("暂无队员统计。"))
		return
	var grid := GridContainer.new()
	grid.columns = HEADERS.size()
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 5)
	ranking_container.add_child(grid)
	for index in range(HEADERS.size()):
		var header := _make_label(HEADERS[index], 14, Color(0.58, 0.65, 0.76, 1))
		_set_column_width(header, index)
		if index >= 2:
			header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(header)
	for entry in entries:
		var display_name := String(entry.get("display_name", ""))
		if display_name.is_empty():
			display_name = "球员"
		var values := [
			str(int(entry.get("rank", 0))),
			display_name,
			"Lv.%d" % int(entry.get("level", 1)),
			str(int(entry.get("spent_coins", 0))),
			str(int(entry.get("matches_played", 0))),
			str(int(entry.get("match_wins", 0))),
			str(int(entry.get("total_goal_damage", 0))),
			str(int(entry.get("total_ball_hits", 0))),
			_format_amount(float(entry.get("total_damage_to_players", 0.0))),
			str(int(entry.get("mvp_count", 0))),
			str(int(entry.get("total_experience_gained", 0))),
		]
		for index in range(values.size()):
			var is_rank_one := int(entry.get("rank", 0)) == 1
			var color := Color(0.82, 0.88, 0.96, 1)
			if index == 0 and is_rank_one:
				color = Color(1, 0.84, 0.35, 1)
			elif index == 3:
				color = Color(1, 0.84, 0.35, 1)
			var label := _make_label(values[index], 16, color)
			_set_column_width(label, index)
			if index == 1:
				label.clip_text = true
				label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			elif index >= 2:
				label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(label)


func _set_column_width(label: Label, column: int) -> void:
	label.custom_minimum_size.x = COLUMN_MIN_WIDTHS[column]
	if column == 1:
		label.size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _make_label(
	text: String,
	font_size: int = 16,
	color: Color = Color(0.82, 0.88, 0.96, 1)
) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _clear_container(container: Container) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()


## 统计值统一保留到一位小数；整数不显示多余的小数位。
func _format_amount(value: float) -> String:
	var rounded := roundf(value)
	if is_equal_approx(value, rounded):
		return str(int(rounded))
	return "%.1f" % value
