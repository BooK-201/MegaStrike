class_name CharacterPoolTable
extends Resource

## 全部静态角色池与稀有度默认权重的唯一共享定义。
## 运行时只查询；池成员的双向编辑由作者工具完成。

## 池定义；顺序仅用于作者工具显示，没有抽取语义。
@export var pools: Array[CharacterPool] = []

## 稀有度 id → 默认绝对权重。未配置的稀有度使用中性回退权重，并由 validate() 提示。
@export var rarity_weights: Dictionary = {}


## 按稳定 id 查找角色池；找不到时返回 null。
func get_pool(pool_id: StringName) -> CharacterPool:
	for pool in pools:
		if pool != null and pool.id == pool_id:
			return pool
	return null


## 读取稀有度默认权重；空稀有度或未配置项回退到中性权重。
func get_rarity_weight(rarity: StringName) -> float:
	if rarity == &"":
		return 1.0
	var value: Variant = null
	if rarity_weights.has(rarity):
		value = rarity_weights[rarity]
	elif rarity_weights.has(String(rarity)):
		value = rarity_weights[String(rarity)]
	if value is int or value is float:
		return maxf(0.0, float(value))
	return 1.0


## 计算一个池成员的实际抽取权重：条目覆盖优先，否则使用角色稀有度默认权重。
func get_entry_weight(entry: CharacterPoolEntry, character: CharacterTemplate) -> float:
	if entry == null:
		return 0.0
	if entry.has_weight_override:
		return maxf(0.0, entry.weight_override)
	var rarity := character.rarity if character != null else &""
	return get_rarity_weight(rarity)


## 角色 id 在技能试验场改名后，同步迁移所有池成员引用；返回改动的条目数。
func rename_character_id(old_id: StringName, new_id: StringName) -> int:
	if old_id == new_id:
		return 0
	var changed := 0
	for pool in pools:
		if pool == null:
			continue
		var preferred_new_entry := pool.get_entry(new_id)
		for index in range(pool.entries.size() - 1, -1, -1):
			var entry := pool.entries[index]
			if entry == null or entry.character_id != old_id:
				continue
			if preferred_new_entry != null:
				pool.entries.remove_at(index)
			else:
				entry.character_id = new_id
				preferred_new_entry = entry
			changed += 1
	return changed


## 检查池 id、成员引用、重复项与权重配置；返回错误及带“警告”前缀的提示。
func validate(character_table: CharacterTable) -> PackedStringArray:
	var problems := PackedStringArray()
	var seen_pool_ids := {}

	for pool_index in range(pools.size()):
		var pool := pools[pool_index]
		if pool == null:
			problems.append("第 %d 个池是空条目。" % (pool_index + 1))
			continue
		var pool_label := pool.display_name if not pool.display_name.is_empty() else String(pool.id)
		if pool.id == &"":
			problems.append("池「%s」缺少 id。" % pool_label)
		elif seen_pool_ids.has(pool.id):
			problems.append("池 id 重复：%s。" % String(pool.id))
		else:
			seen_pool_ids[pool.id] = true

		if pool.entries.is_empty():
			problems.append("警告：池「%s」还没有成员。" % pool_label)

		var seen_character_ids := {}
		for entry_index in range(pool.entries.size()):
			var entry := pool.entries[entry_index]
			if entry == null:
				problems.append("池「%s」第 %d 个成员是空条目。" % [pool_label, entry_index + 1])
				continue
			if entry.character_id == &"":
				problems.append("池「%s」第 %d 个成员缺少角色 id。" % [pool_label, entry_index + 1])
				continue
			if seen_character_ids.has(entry.character_id):
				problems.append("池「%s」内角色重复：%s。" % [pool_label, String(entry.character_id)])
			else:
				seen_character_ids[entry.character_id] = true
			if character_table != null and character_table.get_by_id(entry.character_id) == null:
				problems.append("池「%s」引用了不存在的角色：%s。" % [pool_label, String(entry.character_id)])
			if entry.has_weight_override and entry.weight_override < 0.0:
				problems.append("池「%s」的角色 %s 配置了负权重。" % [pool_label, String(entry.character_id)])

	for rarity in rarity_weights.keys():
		var rarity_id := String(rarity)
		if rarity_id.is_empty():
			problems.append("稀有度权重表存在空 id。")
			continue
		var value = rarity_weights[rarity]
		if not (value is int or value is float):
			problems.append("稀有度「%s」的权重不是数字。" % rarity_id)
		elif float(value) < 0.0:
			problems.append("稀有度「%s」配置了负权重。" % rarity_id)

	if character_table != null:
		for character in character_table.characters:
			if character == null or character.rarity == &"":
				continue
			if not rarity_weights.has(character.rarity) and not rarity_weights.has(String(character.rarity)):
				problems.append(
					"警告：角色 %s 的稀有度「%s」未配置默认权重，当前使用中性回退权重。" % [
						String(character.id), String(character.rarity)
					]
				)
	return problems
