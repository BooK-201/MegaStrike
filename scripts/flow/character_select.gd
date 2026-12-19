extends Control

## 角色选择：所有角色都可以作为玩家角色，并在列表中显示各自的技能。
## 只负责收集选择，不创建 Run 数据；确认后把角色 id 与种子文本交给流程层。

signal confirmed(player_character_id: StringName, seed_text: String)

## 角色模板表与技能表；全部角色可选，技能名与词条按技能表解析。
const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")
const SKILL_TABLE: SkillTable = preload("res://scenes/match/skill_table.tres")
## 进入界面时默认选中的角色。
const DEFAULT_CHARACTER_ID: StringName = &"alex"

@onready var character_list: ItemList = %CharacterList
@onready var seed_input: LineEdit = %SeedInput
@onready var confirm_button: Button = %Button


func _ready() -> void:
	_fill_character_list()
	confirm_button.pressed.connect(_on_confirm_pressed)


## 用角色模板表填列表；每个条目显示角色名与两个技能的“技能名（词条）”，全部角色可选。
func _fill_character_list() -> void:
	for character in CHARACTER_TABLE.characters:
		if character == null:
			continue

		var skill_text := "右键：%s    Shift：%s" % [
			_skill_name(character.skill_ids[0]),
			_skill_name(character.skill_ids[1]),
		]
		var index := character_list.add_item("%s    %s" % [character.name, skill_text])
		character_list.set_item_metadata(index, character.id)

		if character.id == DEFAULT_CHARACTER_ID:
			character_list.select(index)


## 技能 id 转显示文本（技能名附词条）；缺失时显示短横线或原 id。
func _skill_name(skill_id: StringName) -> String:
	if skill_id == &"":
		return "—"
	var skill := SKILL_TABLE.get_by_id(skill_id)
	return skill.get_display_text() if skill != null else String(skill_id)


func _on_confirm_pressed() -> void:
	var selected := character_list.get_selected_items()
	if selected.is_empty():
		return

	var character_id: StringName = character_list.get_item_metadata(selected[0])
	confirmed.emit(character_id, seed_input.text.strip_edges())
