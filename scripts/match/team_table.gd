class_name TeamTable
extends Resource

## 预设队伍表：整张表只有一份共享只读定义；赛事各对手席位按预置种子引用队伍。
## 本表只提供候选项，不参与运行时的对手抽取；席位与种子的对应见 TournamentState（D-139）。

## 所有预设队伍；顺序不代表赛事种子，种子映射由 TournamentState 负责。
@export var teams: Array[TeamPreset] = []


## 按 id 查找预设队伍；找不到时返回 null。
func get_by_id(team_id: StringName) -> TeamPreset:
	for team in teams:
		if team != null and team.id == team_id:
			return team
	return null
