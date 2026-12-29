class_name PitchViewDefaults
extends Resource

## 默认视角数据：由比赛调试面板的“保存为默认视角”写入项目资源，球场每次挂载时读取并应用。
## 只保存表现层取景参数（俯角、视野角、全视口横向/纵向留边、额外拉近倍率）；
## 不参与玩法、物理、AI、判定或输入映射，也不随单场比赛保存。

## 正常比赛相机俯角，单位：度。
@export var pitch_angle: float = 60.0
## 透视相机垂直视野角，单位：度。
@export var field_of_view: float = 45.0
## 全视口自动取景的横向留边比例。
@export var view_fit_horizontal_margin_ratio: float = 0.01
## 全视口自动取景的纵向留边比例。
@export var view_fit_vertical_margin_ratio: float = 0.05
## 调试用额外拉近倍率；1 为自动取景基线。
@export var debug_view_zoom: float = 1.0
