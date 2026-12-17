class_name RunState
extends RefCounted

## 一次 Run 的数据：随机种子与队伍。
##
## 随机约定：只有“明确由随机种子决定”的生成（当前是队友、每场地图与每场对手队伍）才使用种子随机流；
## 其他随机（例如界面上留空时自动生成种子）走全局随机，不消耗种子流，
## 这样同一个种子在同一操作顺序下总能得到同一支队伍、地图序列与对手队伍序列。

## 默认队友数量。
const TEAMMATE_COUNT: int = 2

## 本轮随机种子。
var run_seed: int = 0

## 本局使用的地图池标签；为空时地图抽取退回全部地图。
var map_pool_tag: StringName = &""

## 队伍：玩家本人 + 队友，顺序即生成顺序。
var roster: Array[UnitProfile] = []

## 种子随机流；只允许种子驱动的队友生成使用。
var _seed_rng := RandomNumberGenerator.new()

## 独立地图随机流；每场进入准备阶段时推进一次，不消耗队伍生成流。
var _map_rng := RandomNumberGenerator.new()

## 独立对手队伍随机流；每场进入准备阶段时推进一次，不与地图随机流互相消耗。
var _opponent_rng := RandomNumberGenerator.new()


## 开始新 Run：先按所选角色生成玩家本人，再按随机种子抽取队友。
## 返回是否成功；失败时不改变现有队伍、种子与种子随机流。
func start_new_run(
	seed_value: int,
	player_character_id: StringName,
	table: CharacterTable,
	teammate_count: int = TEAMMATE_COUNT
) -> bool:
	if table == null:
		push_error("RunState：缺少角色模板表。")
		return false

	var player_template := table.get_by_id(player_character_id)
	if player_template == null:
		push_error("RunState：角色模板表中找不到 %s。" % String(player_character_id))
		return false

	# 队友池排除玩家所选角色，保证两个队友与玩家角色都不同。
	var pool: Array[CharacterTemplate] = []
	for character in table.characters:
		if character != null and character.id != player_character_id:
			pool.append(character)

	if teammate_count < 0 or pool.size() < teammate_count:
		push_error("RunState：角色模板不足，无法生成 %d 名队友。" % teammate_count)
		return false

	# 先在局部变量里生成完整队伍，成功后再整体提交，避免失败留下半成品。
	var new_roster: Array[UnitProfile] = []

	var player_profile := UnitProfile.from_template(player_template, true)
	player_profile.id = _make_profile_id(player_template.id, 1)
	new_roster.append(player_profile)

	var seeded_rng := RandomNumberGenerator.new()
	seeded_rng.seed = seed_value

	for _index in range(teammate_count):
		var pick := seeded_rng.randi_range(0, pool.size() - 1)
		var teammate_template: CharacterTemplate = pool[pick]
		pool.remove_at(pick)

		var teammate := UnitProfile.from_template(teammate_template, false)
		teammate.id = _make_profile_id(teammate_template.id, new_roster.size() + 1)
		new_roster.append(teammate)

	roster = new_roster
	run_seed = seed_value
	_seed_rng.seed = run_seed
	_map_rng.seed = hash("%d:map" % seed_value)
	_opponent_rng.seed = hash("%d:opponent" % seed_value)
	return true


## 抽取下一场地图索引；每次调用推进独立地图随机流。
## map_count <= 0 时返回 -1。
func roll_next_map_index(map_count: int) -> int:
	if map_count <= 0:
		return -1
	return _map_rng.randi_range(0, map_count - 1)


## 抽取下一场对手队伍索引；每次调用推进独立对手随机流。
## team_count <= 0 时返回 -1。
func roll_next_opponent_index(team_count: int) -> int:
	if team_count <= 0:
		return -1
	return _opponent_rng.randi_range(0, team_count - 1)


## Run 内唯一 id：模板 id + 生成序号。
func _make_profile_id(preset_id: StringName, ordinal: int) -> StringName:
	return StringName("%s_%d" % [String(preset_id), ordinal])
