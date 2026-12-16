extends Control

## 角色选择：选择玩家角色（当前只允许 Alex）并输入随机种子。
## 只负责收集选择，不创建 Run 数据；确认后把角色 id 与种子文本交给流程层。

signal confirmed(player_character_id: StringName, seed_text: String)

## 玩家角色的可选项来源；只允许选择 PLAYER_CHARACTER_ID。
const CHARACTER_TABLE: CharacterTable = preload("res://scenes/match/character_table.tres")
const PLAYER_CHARACTER_ID: StringName = &"alex"

@onready var character_list: ItemList = %CharacterList
@onready var seed_input: LineEdit = %SeedInput
@onready var confirm_button: Button = %Button


func _ready() -> void:
	_fill_character_list()
	confirm_button.pressed.connect(_on_confirm_pressed)


## 用角色模板表填列表；只有 Alex 可选，其余显示但禁用。
func _fill_character_list() -> void:
	for character in CHARACTER_TABLE.characters:
		if character == null:
			continue

		var index := character_list.add_item(character.name)
		character_list.set_item_metadata(index, character.id)

		if character.id == PLAYER_CHARACTER_ID:
			character_list.select(index)
		else:
			character_list.set_item_disabled(index, true)
			character_list.set_item_tooltip(index, "当前版本只能选择 Alex")


func _on_confirm_pressed() -> void:
	var selected := character_list.get_selected_items()
	if selected.is_empty():
		return

	var character_id: StringName = character_list.get_item_metadata(selected[0])
	confirmed.emit(character_id, seed_input.text.strip_edges())
