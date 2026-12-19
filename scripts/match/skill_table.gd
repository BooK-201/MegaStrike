class_name SkillTable
extends Resource

## 技能表：整张表只有一份共享只读定义；角色模板通过技能 id 引用行。
## 技能不归属于某个角色，多个角色可以引用同一行。

## 全部技能定义；行的顺序没有语义，引用一律用 id。
@export var skills: Array[Skill] = []


## 按 id 查找技能；找不到时返回 null。
func get_by_id(skill_id: StringName) -> Skill:
	for skill in skills:
		if skill != null and skill.id == skill_id:
			return skill
	return null


## 按词条筛选技能；空词条表示全部技能。保持技能表中的原始顺序。
func get_skills_by_tag(tag: StringName) -> Array[Skill]:
	var result: Array[Skill] = []
	for skill in skills:
		if skill == null:
			continue
		if tag == &"" or skill.tags.has(tag):
			result.append(skill)
	return result


## 返回技能表中出现过的全部非空词条，去重后按字符串排序。
func get_all_tags() -> Array[StringName]:
	var result: Array[StringName] = []
	for skill in skills:
		if skill == null:
			continue
		for tag in skill.tags:
			if String(tag).is_empty() or result.has(tag):
				continue
			result.append(tag)
	result.sort_custom(func(left: StringName, right: StringName) -> bool:
		return String(left) < String(right)
	)
	return result


## 检查 id 是否非空且唯一、技能名是否为空、冷却是否大于 0、词条是否非空且不重复；返回问题列表。
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	var seen_ids := {}
	for index in range(skills.size()):
		var skill := skills[index]
		if skill == null:
			problems.append("第 %d 行是空条目。" % (index + 1))
			continue
		if skill.id == &"":
			problems.append("第 %d 行缺少 id。" % (index + 1))
		elif seen_ids.has(skill.id):
			problems.append("id 重复：%s。" % String(skill.id))
		else:
			seen_ids[skill.id] = true
		if skill.name.is_empty():
			problems.append("%s 缺少技能名。" % String(skill.id))
		if skill.cooldown <= 0.0:
			problems.append("%s 的冷却必须大于 0。" % String(skill.id))
		if skill.tags.is_empty():
			problems.append("%s 缺少技能词条。" % String(skill.id))
		var seen_tags := {}
		for tag in skill.tags:
			if String(tag).strip_edges().is_empty():
				problems.append("%s 含空词条。" % String(skill.id))
			elif seen_tags.has(tag):
				problems.append("%s 的词条重复：%s。" % [String(skill.id), String(tag)])
			else:
				seen_tags[tag] = true
	return problems
