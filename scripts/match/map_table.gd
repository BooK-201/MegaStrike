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
