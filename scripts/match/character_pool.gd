class_name CharacterPool
extends Resource

## 一个手工维护的固定角色池。同一角色可以出现在多个池中。

## 稳定引用标识；被流程或 Run 配置引用后不要再改名。
@export var id: StringName = &"":
	set(value):
		id = value
		resource_name = display_name if not display_name.is_empty() else String(value)

## 作者工具与后续界面使用的显示名称。
@export var display_name: String = "":
	set(value):
		display_name = value
		resource_name = value if not value.is_empty() else String(id)

## 池成员；同池内每个角色 id 最多出现一次。
@export var entries: Array[CharacterPoolEntry] = []


## 按角色 id 查找池成员；不存在时返回 null。
func get_entry(character_id: StringName) -> CharacterPoolEntry:
	for entry in entries:
		if entry != null and entry.character_id == character_id:
			return entry
	return null


func has_character(character_id: StringName) -> bool:
	return get_entry(character_id) != null


## 添加角色并返回新条目；已存在时直接返回原条目，不产生重复成员。
func add_character(character_id: StringName) -> CharacterPoolEntry:
	var existing := get_entry(character_id)
	if existing != null:
		return existing
	var entry := CharacterPoolEntry.new()
	entry.character_id = character_id
	entries.append(entry)
	return entry


## 移除一个角色成员；返回是否实际移除。
func remove_character(character_id: StringName) -> bool:
	for index in range(entries.size()):
		var entry := entries[index]
		if entry != null and entry.character_id == character_id:
			entries.remove_at(index)
			return true
	return false


## 返回成员角色 id 的有序副本，供抽取或运行时候选查询使用。
func get_character_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for entry in entries:
		if entry != null and entry.character_id != &"":
			result.append(entry.character_id)
	return result
