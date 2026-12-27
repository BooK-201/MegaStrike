class_name MapPoolEntry
extends Resource

## 地图池成员：只保存稳定地图 id 与可选的池内权重覆盖。
## 名字、尺寸、标签与地形仍以 MapPreset 为唯一来源。

## 地图预设 id；地图改名时由地图编辑器同步迁移，不要在池内复制地图数据。
@export var map_id: StringName = &"":
	set(value):
		map_id = value
		resource_name = String(value)

## 是否忽略中性默认权重，改用本条目单独配置的绝对权重。
@export var has_weight_override: bool = false

## 池内绝对权重；仅 has_weight_override 为 true 时生效。
@export var weight_override: float = 1.0
