class_name MapPreset
extends Resource

## 地图预设：一个只读的地形布局定义。
## 各预设共用同一球场尺寸、球门与重生点，只改变内部的墙与屏障格子。

## 地图内部网格尺寸（与基础球场的 15×9 格内部区域一致）。
const GRID_SIZE := Vector2i(15, 9)

## 稳定引用标识；选定地图与测试引用使用该 id。
@export var id: StringName = &""

## 准备阶段显示的地图名称。
@export var display_name: String = ""

## 内部墙格：同时阻挡球员与球。
@export var wall_cells: Array[Vector2i] = []

## 内部屏障格：只阻挡球，不阻挡球员。
@export var barrier_cells: Array[Vector2i] = []
