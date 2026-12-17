class_name CharacterTable
extends Resource

## 角色模板库：整张表只有一份共享只读定义，每一行是一个具体角色。
## 比赛生成球员时按 id 查表并拷贝数值；表本身不被运行时改写。

## 全部角色模板；行的顺序没有语义，引用一律用 id。
@export var characters: Array[CharacterTemplate] = []


## 按 id 查找角色模板；找不到时返回 null。
func get_by_id(character_id: StringName) -> CharacterTemplate:
	for character in characters:
		if character != null and character.id == character_id:
			return character
	return null


## 检查 id 是否非空且唯一、角色名是否为空；返回问题列表，空数组表示通过。
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var seen_ids := {}
	for index in range(characters.size()):
		var character := characters[index]
		if character == null:
			problems.append("第 %d 行是空条目。" % (index + 1))
			continue
		if character.id == &"":
			problems.append("第 %d 行缺少 id。" % (index + 1))
		elif seen_ids.has(character.id):
			problems.append("id 重复：%s。" % String(character.id))
		else:
			seen_ids[character.id] = true
		if character.name.is_empty():
			problems.append("%s 缺少角色名。" % String(character.id))
		if character.skill_ids.size() != CharacterTemplate.SKILL_SLOT_COUNT:
			problems.append("%s 必须恰好配置 %d 个技能栏位。" % [String(character.id), CharacterTemplate.SKILL_SLOT_COUNT])
	return problems
