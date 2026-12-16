class_name TeamMemberRow
extends HBoxContainer

## 我方成员列表的一行：左侧头像占位，右侧上方名字、下方血条。
## 绑定一个 Unit 后跟随其生命值变化；颜色与头顶血条保持一致。

@onready var avatar: ColorRect = $Avatar
@onready var name_label: Label = $Details/NameLabel
@onready var health_bar: ProgressBar = $Details/HealthBar

var _unit: Unit


## 绑定球员单位并立即刷新显示；重复绑定会先断开旧单位的信号。
func bind_unit(unit: Unit) -> void:
	if _unit != null and _unit.health_changed.is_connected(_on_unit_health_changed):
		_unit.health_changed.disconnect(_on_unit_health_changed)

	_unit = unit
	name_label.text = unit.display_name if not unit.display_name.is_empty() else "球员"
	avatar.color = unit.health_bar_color
	_apply_health_bar_color(unit.health_bar_color)
	_on_unit_health_changed(unit.get_health(), unit.max_health)
	unit.health_changed.connect(_on_unit_health_changed)


func _on_unit_health_changed(current_health: float, max_health: float) -> void:
	health_bar.max_value = max_health
	health_bar.value = current_health


## 复制并改色填充样式，避免多个成员行共享同一个 StyleBox 资源。
func _apply_health_bar_color(color: Color) -> void:
	var fill := health_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill == null:
		return

	var styled_fill := fill.duplicate() as StyleBoxFlat
	styled_fill.bg_color = color
	health_bar.add_theme_stylebox_override("fill", styled_fill)
