class_name PitchThemeTable
extends Resource

## 球场外观主题表（共享只读定义数据）：默认主题 + 按地图 id 指派主题。
## 由 PitchView 按当前地图预设 id 解析外观；未指派的地图使用默认主题，表缺失时回退纯色外观。

## 所有未单独指派的地图共用的主题。
@export var default_theme: PitchTheme

## 地图 id（MapPreset.id 的 StringName）→ 该地图单独使用的 PitchTheme。
@export var map_themes: Dictionary = {}


## 解析地图对应的外观主题；地图未指派主题时返回默认主题。
func resolve_theme(map_id: StringName) -> PitchTheme:
	if map_id != &"":
		var assigned: Variant = map_themes.get(map_id)
		if assigned == null:
			assigned = map_themes.get(String(map_id))
		if assigned is PitchTheme:
			return assigned as PitchTheme
	return default_theme
