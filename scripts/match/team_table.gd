class_name TeamTable
extends Resource

## 预设队伍表：整张表只有一份共享只读定义；每场比赛的对手从表中抽取一支队伍。
## 本表只提供候选项，不参与随机；抽取由 Run 的独立对手随机流负责。

## 所有预设队伍；顺序即随机抽取时的选项顺序。
@export var teams: Array[TeamPreset] = []


## 按 id 查找预设队伍；找不到时返回 null。
func get_by_id(team_id: StringName) -> TeamPreset:
	for team in teams:
		if team != null and team.id == team_id:
			return team
	return null
