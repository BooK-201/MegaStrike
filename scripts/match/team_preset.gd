class_name TeamPreset
extends Resource

## 预设队伍：一支敌方队伍由固定的一组角色组成，不再逐个随机抽取。
## 角色只保存 CharacterTemplate 的 id；生成单位时按 id 查角色模板表。

## 稳定引用标识；被队伍表或流程引用后不要再改名。
@export var id: StringName = &""

## 准备阶段与队伍表中显示的名字。
@export var display_name: String = "":
	set(value):
		display_name = value
		resource_name = value

## 按重生点槽位顺序排列的角色 id；第一个给门将槽位，其余依次给前场槽位。
@export var character_ids: Array[StringName] = []
