class_name TeamMemberRow
extends HBoxContainer

## 我方成员列表的一行：左侧头像占位，右侧上方名字与等级、下方血条与玩家技能图标。
## 绑定一个 Unit 后跟随其生命值、等级经验与技能冷却变化；颜色与头顶血条保持一致。
## 只有玩家行显示两个技能图标：左侧为右键技能，右侧为 Shift 技能。

const EMPTY_SKILL_ICON_COLOR := Color(0.14, 0.17, 0.22, 0.95)

@onready var avatar: ColorRect = $Avatar
@onready var name_label: Label = $Details/NameLabel
@onready var health_bar: ProgressBar = $Details/StatsRow/HealthBar
@onready var skills: HBoxContainer = $Details/StatsRow/Skills
@onready var _skill_icons: Array[ColorRect] = [
	$Details/StatsRow/Skills/Skill1,
	$Details/StatsRow/Skills/Skill2,
]
@onready var _skill_labels: Array[Label] = [
	$Details/StatsRow/Skills/Skill1/Label,
	$Details/StatsRow/Skills/Skill2/Label,
]

var _unit: Unit
var _show_skills := false
var _skill_texts: Array[String] = ["", ""]


## 绑定球员单位并立即刷新显示；重复绑定会先断开旧单位的信号。
func bind_unit(unit: Unit) -> void:
	if _unit != null:
		if _unit.health_changed.is_connected(_on_unit_health_changed):
			_unit.health_changed.disconnect(_on_unit_health_changed)
		if _unit.experience_changed.is_connected(_on_unit_experience_changed):
			_unit.experience_changed.disconnect(_on_unit_experience_changed)

	_unit = unit
	avatar.color = unit.health_bar_color
	_apply_health_bar_color(unit.health_bar_color)
	_on_unit_health_changed(unit.get_health(), unit.max_health)
	unit.health_changed.connect(_on_unit_health_changed)
	_on_unit_experience_changed(unit.level, unit.experience, unit.experience_to_next_level)
	unit.experience_changed.connect(_on_unit_experience_changed)

	_show_skills = unit is Player
	skills.visible = _show_skills
	set_process(_show_skills)
	if _show_skills:
		_refresh_skill_icons()


func _process(_delta: float) -> void:
	if not _show_skills or _unit == null or not is_instance_valid(_unit):
		return
	_refresh_skill_icons()


func _on_unit_health_changed(current_health: float, max_health: float) -> void:
	health_bar.max_value = max_health
	health_bar.value = current_health


## 名字后显示当前等级；经验进度在赛前详情与升级时同步到 UnitProfile（D-070）。
func _on_unit_experience_changed(current_level: int, _experience: int, _experience_to_next: int) -> void:
	if _unit == null:
		return
	var display_name := _unit.display_name if not _unit.display_name.is_empty() else "球员"
	name_label.text = "%s  Lv.%d" % [display_name, current_level]


## 刷新玩家两个技能图标：冷却中在中央显示向上取整的整数，否则显示技能名首字。
func _refresh_skill_icons() -> void:
	for slot in range(_skill_icons.size()):
		var skill := _unit.get_skill(slot)
		var icon := _skill_icons[slot]
		var label := _skill_labels[slot]

		icon.color = skill.icon_color if skill != null else EMPTY_SKILL_ICON_COLOR

		var text := ""
		var cooldown_left := _unit.get_skill_cooldown_left(slot)
		if cooldown_left > 0.0:
			text = str(int(ceilf(cooldown_left)))
		elif skill == null:
			text = "—"
		else:
			text = _skill_initial(skill)

		if _skill_texts[slot] != text:
			_skill_texts[slot] = text
			label.text = text


## 技能图标的占位文字：优先取技能名首字，缺少名称时取 id 首字母。
func _skill_initial(skill: Skill) -> String:
	if not skill.name.is_empty():
		return skill.name.substr(0, 1)
	var skill_id := String(skill.id)
	return skill_id.substr(0, 1).to_upper() if not skill_id.is_empty() else "—"


## 复制并改色填充样式，避免多个成员行共享同一个 StyleBox 资源。
func _apply_health_bar_color(color: Color) -> void:
	var fill := health_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill == null:
		return

	var styled_fill := fill.duplicate() as StyleBoxFlat
	styled_fill.bg_color = color
	health_bar.add_theme_stylebox_override("fill", styled_fill)
