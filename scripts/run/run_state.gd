class_name RunState
extends RefCounted

## 一次 Run 的数据：随机种子、队伍与赛事。
##
## 随机约定：只有“明确由随机种子决定”的生成（当前是队友与每场地图）才使用种子随机流；
## 其他随机（例如界面上留空时自动生成种子）走全局随机，不消耗种子流，
## 这样同一个种子在同一操作顺序下总能得到同一支队伍与同一地图序列。

## 默认开局随机队友数量；玩家本人固定占用门将位，四名队友竞争两个前锋位。
const TEAMMATE_COUNT: int = 4

## 上场位置数量：与球场我方 3 个角色重生点槽位一一对应。
const POSITION_COUNT: int = 3

## 上场位置名称；顺序与球场我方重生点槽位（门将、前锋上、前锋下）一致。
const POSITION_NAMES: Array[String] = ["门将", "前锋（上）", "前锋（下）"]

## 本轮随机种子。
var run_seed: int = 0

## 本局使用的地图池标签；为空时地图抽取退回全部地图。
var map_pool_tag: StringName = &""

## 队伍：玩家本人 + 队友，顺序即生成顺序。
var roster: Array[UnitProfile] = []

## 各上场位置的队员 profile id；空字符串表示该位置无人。
## 顺序与 POSITION_NAMES 一致；玩家固定占用门将位，队友只能占用前锋位。
## 同一 profile 最多占用一个位置。
## 比赛结束后不重置，因此下一次准备阶段自动沿用上一场的选择。
var lineup: Array[StringName] = [&"", &"", &""]

## 种子随机流；只允许种子驱动的队友生成使用。
var _seed_rng := RandomNumberGenerator.new()

## 独立地图随机流；每场进入准备阶段时推进一次，不消耗队伍生成流。
var _map_rng := RandomNumberGenerator.new()

## 当前届赛事；由 start_tournament() 创建，新 Run 开始时清空。
var tournament: TournamentState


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

	# 队友池排除玩家所选角色；抽取后从池中移除，保证所有队友与玩家角色都不同。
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
	lineup = [player_profile.id, &"", &""]
	run_seed = seed_value
	_seed_rng.seed = run_seed
	_map_rng.seed = hash("%d:map" % seed_value)
	tournament = null
	return true


## 创建并启动本届 16 队淘汰赛；失败时不改变已有赛事与 Run 状态。
func start_tournament(team_table: TeamTable, player_label: String = "你") -> bool:
	if roster.is_empty():
		push_error("RunState：队伍尚未创建，无法创建赛事。")
		return false
	var new_tournament := TournamentState.new()
	if not new_tournament.start(team_table, player_label):
		return false
	tournament = new_tournament
	return true


## 记录玩家在 round_index 轮的赛事结果：x 为我方得分，y 为对手得分；先校验再交给赛事推进。
## 返回结算文案；比分非法、轮次不匹配或本场已经结算时不改状态并返回空字符串。
func record_tournament_result(own_score: int, enemy_score: int, round_index: int) -> String:
	if tournament == null or tournament.is_finished:
		return ""
	if own_score < 0 or enemy_score < 0 or own_score == enemy_score:
		push_error("RunState：赛事比分为平局或负数，无法用于淘汰赛结算。")
		return ""
	return tournament.record_player_result(own_score > enemy_score, round_index)


## 抽取下一场地图索引；每次调用推进独立地图随机流。
## map_count <= 0 时返回 -1。
func roll_next_map_index(map_count: int) -> int:
	if map_count <= 0:
		return -1
	return _map_rng.randi_range(0, map_count - 1)


## 按 id 查找队伍里的队员；找不到或 id 为空时返回 null。
func get_profile_by_id(profile_id: StringName) -> UnitProfile:
	if profile_id == &"":
		return null
	for profile in roster:
		if profile != null and profile.id == profile_id:
			return profile
	return null


## 某位置上场的队员；空位或越界返回 null。
func get_lineup_profile(position: int) -> UnitProfile:
	if position < 0 or position >= POSITION_COUNT:
		return null
	return get_profile_by_id(lineup[position])


## 设置某位置的上场队员；门将位只能且必须由玩家占用，前锋位可传空字符串清空。
## 玩家不能移到前锋位，队友不能占用门将位。
## 同一名队员已占用的其他位置会被清空，保证一人只上一个位置；失败时不改状态。
func set_lineup_slot(position: int, profile_id: StringName) -> bool:
	if position < 0 or position >= POSITION_COUNT:
		return false
	var profile := get_profile_by_id(profile_id)
	if position == 0:
		if profile == null or not profile.is_user:
			return false
		lineup[0] = profile_id
		return true
	if profile_id != &"":
		if profile == null or profile.is_user:
			return false
		for index in range(1, POSITION_COUNT):
			if index != position and lineup[index] == profile_id:
				lineup[index] = &""
	lineup[position] = profile_id
	return true


## 交换两个前锋位置的队员；前锋位可为空，门将位不参与交换，失败时不改状态。
func swap_lineup_slots(slot_a: int, slot_b: int) -> bool:
	if slot_a <= 0 or slot_a >= POSITION_COUNT or slot_b <= 0 or slot_b >= POSITION_COUNT:
		return false
	if slot_a == slot_b:
		return true
	for slot in [slot_a, slot_b]:
		if lineup[slot] == &"":
			continue
		var profile := get_profile_by_id(lineup[slot])
		if profile == null or profile.is_user:
			return false
	var swapped := lineup[slot_a]
	lineup[slot_a] = lineup[slot_b]
	lineup[slot_b] = swapped
	return true


## Run 内唯一 id：模板 id + 生成序号。
func _make_profile_id(preset_id: StringName, ordinal: int) -> StringName:
	return StringName("%s_%d" % [String(preset_id), ordinal])
