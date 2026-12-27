class_name CharacterPoolEntry
extends Resource

## 角色池成员：只保存稳定角色 id 与可选的池内权重覆盖。
## 名字、属性、技能与稀有度仍以 CharacterTemplate 为唯一来源。

## 角色模板 id；角色改名时由作者工具同步迁移，不要在池内复制角色数据。
@export var character_id: StringName = &"":
	set(value):
		character_id = value
		resource_name = String(value)

## 是否忽略稀有度默认权重，改用本条目单独配置的绝对权重。
@export var has_weight_override: bool = false

## 池内绝对权重；仅 has_weight_override 为 true 时生效。
@export var weight_override: float = 1.0
