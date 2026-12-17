class_name MapTable
extends Resource

## 地图预设表：整张表只有一份共享只读定义；战斗流程按 id 取用预设。
## 地图选择随机数由 Run 种子驱动，本表只提供候选项，不参与随机。

## 所有地图预设；顺序即随机抽取时的选项顺序。
@export var maps: Array[MapPreset] = []


## 按 id 查找地图预设；找不到时返回 null。
func get_by_id(map_id: StringName) -> MapPreset:
	for map in maps:
		if map != null and map.id == map_id:
			return map
	return null


## 按地图池标签筛选地图；空标签表示全部地图。保持地图表中的原始顺序。
func get_maps_by_tag(tag: StringName) -> Array[MapPreset]:
	var result: Array[MapPreset] = []
	for map in maps:
		if map == null:
			continue
		if tag == &"" or map.tags.has(tag):
			result.append(map)
	return result


## 返回地图表中出现过的全部非空标签，去重后按字符串排序。
func get_all_tags() -> Array[StringName]:
	var result: Array[StringName] = []
	for map in maps:
		if map == null:
			continue
		for tag in map.tags:
			if String(tag).is_empty() or result.has(tag):
				continue
			result.append(tag)
	result.sort_custom(func(left: StringName, right: StringName) -> bool:
		return String(left) < String(right)
	)
	return result
