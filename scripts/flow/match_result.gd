extends Control

## 比赛结算界面：显示比分、双方球员数据、本场 MVP 与每名队员获得的经验及当前进度。
## 数据由 flow 在收到 match_finished 后从 Pitch 读取并传入。

signal advanced
signal retry_requested

const NAME_MIN_WIDTH := 150.0
const STAT_MIN_WIDTHS := [64.0, 64.0, 96.0]
const EXPERIENCE_NAME_MIN_WIDTH := 180.0
const EXPERIENCE_GAIN_MIN_WIDTH := 110.0
const EXPERIENCE_LEVEL_MIN_WIDTH := 64.0
const EXPERIENCE_BAR_MIN_WIDTH := 240.0
const EXPERIENCE_VALUE_MIN_WIDTH := 150.0

@onready var score_label: Label = %ScoreLabel
@onready var mvp_label: Label = %MvpLabel
@onready var stats_container: HBoxContainer = %StatsContainer
@onready var experience_container: VBoxContainer = %ExperienceContainer
@onready var tournament_label: Label = %TournamentLabel
@onready var retry_hint: Label = %RetryHint
@onready var button: Button = %Button
@onready var retry_button: Button = %RetryButton


func _ready() -> void:
	button.pressed.connect(_on_button_pressed)
	retry_button.pressed.connect(_on_retry_button_pressed)


func _on_button_pressed() -> void:
	button.disabled = true
	retry_button.disabled = true
	advanced.emit()


func _on_retry_button_pressed() -> void:
	button.disabled = true
	retry_button.disabled = true
	retry_requested.emit()


## 由流程层在挂载后调用；字段见 Pitch.get_match_experience_summary() 与 get_match_player_stats()。
## show_retry 为真时显示“接受失败 / 重新挑战”两个选项与补贴说明（D-222）；
## next_button_text 为主动作按钮文案（失败时“接受失败”、夺冠时“查看冠军总结”、其余“前往基地”）。
func show_summary(
	entries: Array[Dictionary],
	player_stats: Array[Dictionary] = [],
	own_score: int = 0,
	enemy_score: int = 0,
	tournament_text: String = "",
	show_retry: bool = false,
	next_button_text: String = "前往基地"
) -> void:
	tournament_label.text = tournament_text
	tournament_label.visible = not tournament_text.is_empty()
	button.disabled = false
	retry_button.disabled = false
	button.text = next_button_text
	retry_button.visible = show_retry
	retry_hint.visible = show_retry
	retry_hint.text = (
		"重新挑战：获得 %d 奖金补贴，保持经验与奖金不变，重开这一轮。" % RunState.RETRY_SUBSIDY
		if show_retry
		else ""
	)
	_show_player_stats(player_stats, own_score, enemy_score)
	_show_experience_summary(entries)


## 展示比分、左右分列的双方三项数据与高亮 MVP。
func _show_player_stats(player_stats: Array[Dictionary], own_score: int, enemy_score: int) -> void:
	_clear_container(stats_container)
	if player_stats.is_empty():
		score_label.text = ""
		mvp_label.text = "★ 本场 MVP：暂无数据"
		var empty_label := _make_label("本场没有可显示的选手数据。")
		stats_container.add_child(empty_label)
		return

	score_label.text = "我方 %d : %d 对手" % [own_score, enemy_score]
	var mvp_entry: Dictionary = {}
	var own_entries: Array[Dictionary] = []
	var enemy_entries: Array[Dictionary] = []
	for entry in player_stats:
		if bool(entry.get("is_own", false)):
			own_entries.append(entry)
		else:
			enemy_entries.append(entry)
		if bool(entry.get("is_mvp", false)):
			mvp_entry = entry

	if not mvp_entry.is_empty():
		var mvp_name := String(mvp_entry.get("display_name", "球员"))
		if mvp_name.is_empty():
			mvp_name = "球员"
		mvp_label.text = "★ 本场 MVP：%s\n破门 %d ｜ 击球 %d ｜ 对人伤害 %s" % [
			mvp_name,
			int(mvp_entry.get("goal_damage", 0)),
			int(mvp_entry.get("ball_hits", 0)),
			_format_amount(float(mvp_entry.get("damage_to_players", 0.0))),
		]
	else:
		mvp_label.text = "★ 本场 MVP：暂无数据"

	stats_container.add_child(_build_stats_column("我方", own_entries))
	stats_container.add_child(_build_stats_column("对手", enemy_entries))


func _build_stats_column(title: String, entries: Array[Dictionary]) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 6)
	column.add_child(_make_label(title, 18, Color(0.95, 0.97, 1, 1)))

	if entries.is_empty():
		column.add_child(_make_label("暂无数据"))
		return column

	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 4)
	column.add_child(grid)

	var headers := ["球员", "破门", "击球", "对人伤害"]
	for index in headers.size():
		var header := _make_label(headers[index], 14, Color(0.58, 0.65, 0.76, 1))
		if index == 0:
			header.custom_minimum_size.x = NAME_MIN_WIDTH
			header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			header.custom_minimum_size.x = STAT_MIN_WIDTHS[index - 1]
			header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(header)

	for entry in entries:
		var display_name := String(entry.get("display_name", ""))
		if display_name.is_empty():
			display_name = "球员"
		if bool(entry.get("is_mvp", false)):
			display_name = "★ " + display_name

		var name_label := _make_label(display_name)
		name_label.custom_minimum_size.x = NAME_MIN_WIDTH
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		grid.add_child(name_label)

		var values := [
			str(int(entry.get("goal_damage", 0))),
			str(int(entry.get("ball_hits", 0))),
			_format_amount(float(entry.get("damage_to_players", 0.0))),
		]
		for index in values.size():
			var value_label := _make_label(values[index])
			value_label.custom_minimum_size.x = STAT_MIN_WIDTHS[index]
			value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			grid.add_child(value_label)

	return column


## 展示本场经验与当前进度；经验只累加不自动升级，进度条只钳制显示比例。
func _show_experience_summary(entries: Array[Dictionary]) -> void:
	_clear_container(experience_container)
	experience_container.add_child(_make_label("角色经验", 18, Color(0.95, 0.97, 1, 1)))
	if entries.is_empty():
		experience_container.add_child(_make_label("本场没有可显示的经验结算。"))
		return

	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 5)
	experience_container.add_child(grid)

	var headers := ["球员", "本场经验", "等级", "进度", "当前经验"]
	for index in headers.size():
		var header := _make_label(headers[index], 14, Color(0.58, 0.65, 0.76, 1))
		_set_experience_column_width(header, index)
		if index == 3:
			header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		elif index == 1 or index == 2 or index == 4:
			header.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(header)

	for entry in entries:
		var display_name := String(entry.get("display_name", ""))
		if display_name.is_empty():
			display_name = "球员"
		var gained := int(entry.get("experience_gained", 0)) + int(entry.get("end_experience", 0))
		var level_after := int(entry.get("level_after", 1))
		var experience_after := int(entry.get("experience_after", 0))
		var experience_to_next := int(entry.get("experience_to_next_level", 0))

		var name_label := _make_label(display_name)
		_set_experience_column_width(name_label, 0)
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		grid.add_child(name_label)

		var gained_label := _make_label("+%d 经验" % gained, 16, Color(1, 0.84, 0.35, 1))
		_set_experience_column_width(gained_label, 1)
		gained_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(gained_label)

		var level_label := _make_label("Lv.%d" % level_after)
		_set_experience_column_width(level_label, 2)
		level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(level_label)

		var progress := ProgressBar.new()
		progress.min_value = 0.0
		progress.max_value = maxf(1.0, float(experience_to_next))
		progress.value = clampf(float(experience_after), 0.0, progress.max_value)
		progress.show_percentage = false
		progress.custom_minimum_size = Vector2(EXPERIENCE_BAR_MIN_WIDTH, 20.0)
		progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(progress)

		var value_text := str(experience_after)
		if experience_to_next > 0:
			value_text += "/%d" % experience_to_next
		var value_label := _make_label(value_text)
		_set_experience_column_width(value_label, 4)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(value_label)


func _set_experience_column_width(label: Label, column: int) -> void:
	match column:
		0:
			label.custom_minimum_size.x = EXPERIENCE_NAME_MIN_WIDTH
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		1:
			label.custom_minimum_size.x = EXPERIENCE_GAIN_MIN_WIDTH
		2:
			label.custom_minimum_size.x = EXPERIENCE_LEVEL_MIN_WIDTH
		3:
			label.custom_minimum_size.x = EXPERIENCE_BAR_MIN_WIDTH
		4:
			label.custom_minimum_size.x = EXPERIENCE_VALUE_MIN_WIDTH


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
