class_name MapPoolTable
extends Resource

## 全部静态地图池的唯一共享定义。
## 与地图标签系统并存：标签池由 MapPreset.tags 过滤，本表提供显式池成员与池内权重。
## 运行时只查询；池成员的双向编辑由作者工具完成。

## 未启用条目覆盖时的中性默认权重。
const DEFAULT_ENTRY_WEIGHT := 1.0

## 池定义；顺序仅用于作者工具显示，没有抽取语义。
@export var pools: Array[MapPool] = []


## 按稳定 id 查找地图池；找不到时返回 null。
func get_pool(pool_id: StringName) -> MapPool:
	for pool in pools:
		if pool != null and pool.id == pool_id:
			return pool
	return null


## 计算一个池成员的实际抽取权重：条目覆盖优先，否则使用中性默认权重。
func get_entry_weight(entry: MapPoolEntry) -> float:
	if entry == null:
		return 0.0
	if entry.has_weight_override:
		return maxf(0.0, entry.weight_override)
	return DEFAULT_ENTRY_WEIGHT


## 地图 id 在地图编辑器改名后，同步迁移所有池成员引用；返回改动的条目数。
func rename_map_id(old_id: StringName, new_id: StringName) -> int:
	if old_id == new_id:
		return 0
	var changed := 0
	for pool in pools:
		if pool == null:
			continue
		var preferred_new_entry := pool.get_entry(new_id)
		for index in range(pool.entries.size() - 1, -1, -1):
			var entry := pool.entries[index]
			if entry == null or entry.map_id != old_id:
				continue
			if preferred_new_entry != null:
				pool.entries.remove_at(index)
			else:
				entry.map_id = new_id
				preferred_new_entry = entry
			changed += 1
	return changed


## 地图被删除后，从所有池中移除它的成员条目；返回移除的条目数。
func remove_map_id(map_id: StringName) -> int:
	if map_id == &"":
		return 0
	var removed := 0
	for pool in pools:
		if pool == null:
			continue
		for index in range(pool.entries.size() - 1, -1, -1):
			var entry := pool.entries[index]
			if entry == null or entry.map_id != map_id:
				continue
			pool.entries.remove_at(index)
			removed += 1
	return removed


## 检查池 id、成员引用、重复项与权重配置；返回错误及带“警告”前缀的提示。
func validate(map_table: MapTable) -> PackedStringArray:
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

		var seen_map_ids := {}
		for entry_index in range(pool.entries.size()):
			var entry := pool.entries[entry_index]
			if entry == null:
				problems.append("池「%s」第 %d 个成员是空条目。" % [pool_label, entry_index + 1])
				continue
			if entry.map_id == &"":
				problems.append("池「%s」第 %d 个成员缺少地图 id。" % [pool_label, entry_index + 1])
				continue
			if seen_map_ids.has(entry.map_id):
				problems.append("池「%s」内地图重复：%s。" % [pool_label, String(entry.map_id)])
			else:
				seen_map_ids[entry.map_id] = true
			if map_table != null and map_table.get_by_id(entry.map_id) == null:
				problems.append("池「%s」引用了不存在的地图：%s。" % [pool_label, String(entry.map_id)])
			if entry.has_weight_override and entry.weight_override < 0.0:
				problems.append("池「%s」的地图 %s 配置了负权重。" % [pool_label, String(entry.map_id)])
	return problems
