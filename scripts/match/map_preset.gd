class_name MapPreset
extends Resource

## 地图预设：每张地图独立定义场地尺寸与内部墙/屏障布局。
## 不同预设的尺寸、墙/屏障格和障碍布局都是各自独立的，不做尺寸与障碍的组合。

## 场地格子的像素边长。
const CELL_SIZE := 32.0
## 球门开口占用的格子数（左右墙中央开口高度）。
const GOAL_OPENING_CELLS := 5

## 稳定引用标识；选定地图与测试引用使用该 id。
@export var id: StringName = &""

## 准备阶段显示的地图名称。
@export var display_name: String = ""

## 场地内部宽度（格数）；高度须为不小于球门开口格数的奇数。
@export var width_cells: int = 15

## 场地内部高度（格数）；当前球门开口按中央居中计算，预设应使用奇数高度。
@export var height_cells: int = 9

## 内部墙格：同时阻挡球员与球。
@export var wall_cells: Array[Vector2i] = []

## 内部屏障格：只阻挡球，不阻挡球员。
@export var barrier_cells: Array[Vector2i] = []
