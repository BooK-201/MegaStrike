class_name AiPerfSampler
extends RefCounted

## 作者用 AI 性能采样器：只由 AI 观察场显式开启，正式比赛不创建。
## 以“一次可行动 AI 物理帧”为单位聚合 CPU 耗时；阶段与技能评估器可以嵌套，不能相加当作总耗时。
## 不写入文件、不参与 AI 决策，也不保存任何比赛状态。

const WINDOW_TICKS := 60
const MAX_WINDOWS := 120
const MAX_SAMPLES := WINDOW_TICKS * MAX_WINDOWS
const TOP_SECTION_COUNT := 20
const TOP_EVALUATOR_COUNT := 12
const TOP_DETAIL_COUNT := 30
const PANEL_WINDOW_COUNT := 6

const SECTION_LABELS := {
	"world_build": "世界快照构建",
	"claim": "球权认领",
	"controller": "控制器合计",
	"skill_debug": "技能状态文本",
	"charging": "蓄力处理",
	"move": "走位策略",
	"kick": "踢球策略",
	"skills": "技能统一评估",
	"decision_text": "决策文本拼接",
	"own_goal_risk": "自家球门风险",
	"rocket_active": "冲撞持续决策",
	"chained_jump": "连跳落点决策",
	"intents": "意图施加",
	"events": "技能事件收集",
	"touch_estimate": "触球时间估计",
	"intercept_estimate": "拦截点估计",
	"walk_cost_cache_hit": "单位成本缓存命中",
	"terrain_walk_line": "地形步行线路",
	"terrain_ball_line": "地形球路线路",
	"terrain_shape": "地形几何求交",
	"terrain_path": "地形寻路",
	"terrain_walk_cost": "地形步行成本",
	"terrain_walk_cost_hit": "步行成本缓存命中",
	"observation_entries": "观察数据构造",
	"observation_panel": "观察面板刷新",
}

## 关闭时 Pitch 与控制器不采集新样本；重新开启后沿用此前的汇总。
var enabled := true
## 是否逐项计时技能评估器；开启后会增加 Time 调用，适合定位而不是精确基线。
var detailed_evaluators := false
var scenario := "manual"

var _in_tick := false
var _tick_started_us := 0
var _tick_index := 0
var _total_tick_us := 0
var _tick_elapsed := 0.0
var _tick_unit_count := 0
var _tick_ball_speed := 0.0
var _tick_parts: Dictionary = {}

var _tick_times := PackedInt64Array()
var _window_tick_times := PackedInt64Array()
var _window_total_us := 0
var _window_max_us := 0
var _window_index := 0
var _windows: Array[Dictionary] = []

## key -> [累计微秒, 调用次数, 单次最大微秒]。
var _run_sections: Dictionary = {}
## 高频地形查询的逐次调用样本，用于完整报告计算 p95；其他阶段不额外收集。
var _call_samples: Dictionary = {}

var _peak_tick_us := 0
var _peak_tick_index := -1
var _peak_elapsed := 0.0
var _peak_unit_count := 0
var _peak_ball_speed := 0.0
var _peak_parts: Dictionary = {}

var _frame_times := PackedInt64Array()


## 开始一次 AI 决策物理帧；必须与 finish_tick 配对。
func begin_tick(elapsed: float, unit_count: int, ball_speed: float) -> void:
	if not enabled:
		return
	_in_tick = true
	_tick_started_us = Time.get_ticks_usec()
	_tick_elapsed = elapsed
	_tick_unit_count = unit_count
	_tick_ball_speed = ball_speed
	_tick_parts.clear()


## 结束当前 AI 物理帧并记录总耗时与窗口波动。
func finish_tick() -> void:
	if not enabled or not _in_tick:
		return
	var total_us := maxi(Time.get_ticks_usec() - _tick_started_us, 0)
	_in_tick = false
	_tick_index += 1
	_total_tick_us += total_us
	_append_sample(_tick_times, total_us)
	_window_tick_times.append(total_us)
	_window_total_us += total_us
	_window_max_us = maxi(_window_max_us, total_us)

	if total_us > _peak_tick_us:
		_peak_tick_us = total_us
		_peak_tick_index = _tick_index
		_peak_elapsed = _tick_elapsed
		_peak_unit_count = _tick_unit_count
		_peak_ball_speed = _tick_ball_speed
		_peak_parts = _tick_parts.duplicate()

	if _window_tick_times.size() >= WINDOW_TICKS:
		_finalize_window()


## 当前是否正在记录 AI 决策帧；地形等共享查询层据此避免给物理阶段增加计时开销。
func is_in_tick() -> bool:
	return enabled and _in_tick


## 记录当前 AI 帧内的一个阶段；同一阶段在一帧内可被多个单位调用并累加。
func record(key: String, elapsed_us: int) -> void:
	_record(key, elapsed_us, 1, elapsed_us)


## 高频共享查询由调用方在本地累加，每帧批量提交一次，避免每次查询都写 Dictionary。
func record_batch(key: String, total_us: int, calls: int, max_us: int) -> void:
	_record(key, total_us, calls, max_us)


## 与 record_batch 相同，同时接收本帧每次调用的耗时样本，供完整报告统计次均/最大/p95。
func record_batch_samples(
	key: String, total_us: int, calls: int, max_us: int, samples: PackedInt64Array
) -> void:
	if not enabled or not _in_tick or total_us < 0:
		return
	_record(key, total_us, calls, max_us)
	if samples.is_empty():
		return
	var target: PackedInt64Array = _call_samples.get(key, PackedInt64Array())
	target.append_array(samples)
	_call_samples[key] = target


func _record(key: String, elapsed_us: int, calls: int, max_us: int) -> void:
	if not enabled or not _in_tick or elapsed_us < 0:
		return
	_accumulate(_run_sections, key, elapsed_us, calls, max_us)
	_tick_parts[key] = int(_tick_parts.get(key, 0)) + elapsed_us


## 记录 AI 帧之外的观察工具开销，不混入 AI 帧峰值。
func record_external(key: String, elapsed_us: int) -> void:
	if not enabled or elapsed_us < 0:
		return
	_accumulate(_run_sections, key, elapsed_us, 1, elapsed_us)


## 记录观察场相邻渲染帧的真实墙钟间隔；暂停时由调用方停止传入。
func record_frame(interval_us: int) -> void:
	if not enabled or interval_us < 0:
		return
	_append_sample(_frame_times, interval_us)


func get_tick_count() -> int:
	return _tick_index


## 侧栏用的短报告；完整复制报告包含全部窗口与更多条目。
func get_panel_text() -> String:
	var lines := PackedStringArray()
	lines.append("性能采样 · %s" % scenario)
	lines.append("AI 帧 均%s p95%s 峰%s" % [
		_format_ms(_average_us(_total_tick_us, _tick_index)),
		_format_ms(_percentile_us(_tick_times, 0.95)),
		_format_ms(_peak_tick_us)])
	lines.append("渲染间隔 均%s p95%s" % [
		_format_ms(_average_value(_frame_times)),
		_format_ms(_percentile_us(_frame_times, 0.95))])
	lines.append("阶段：帧均 / 最大（嵌套，勿相加）")
	var ai_rows := _section_rows("ai")
	for row in ai_rows.slice(0, mini(7, ai_rows.size())):
		lines.append("%s %s / %s" % [
			_short_label(String(row["key"])),
			_format_ms(float(row["total"]) / maxi(_tick_index, 1)),
			_format_ms(int(row["max"]))])
	if detailed_evaluators:
		var eval_rows := _section_rows("eval|")
		if not eval_rows.is_empty():
			lines.append("技能评估：总耗时 / 次数 / 最大")
			for row in eval_rows.slice(0, mini(5, eval_rows.size())):
				lines.append("%s %s ×%d 峰%s" % [
					_evaluator_label(String(row["key"])),
					_format_ms(int(row["total"])),
					int(row["calls"]),
					_format_ms(int(row["max"]))])
	lines.append("最近窗口 均/峰 ms")
	var start := maxi(_windows.size() - PANEL_WINDOW_COUNT, 0)
	for index in range(start, _windows.size()):
		var window: Dictionary = _windows[index]
		lines.append("#%d %.2f/%.2f" % [
			int(window["index"]), float(window["avg"]) / 1000.0, float(window["max"]) / 1000.0])
	if _window_tick_times.size() > 0:
		lines.append("#%d %.2f/%.2f（当前）" % [
			_window_index,
			float(_window_total_us) / maxi(_window_tick_times.size(), 1) / 1000.0,
			float(_window_max_us) / 1000.0])
	return "\n".join(lines)


## 复制到剪贴板或自动输出到控制台的完整报告。
func get_report_text() -> String:
	var lines := PackedStringArray()
	lines.append("AI 性能报告 | scenario=%s | ticks=%d | windows=%d | physics_hz=%d" % [
		scenario, _tick_index, _windows.size(), Engine.physics_ticks_per_second])
	lines.append("AI物理帧 ms: avg=%s p95=%s max=%s total=%s" % [
		_format_ms(_average_us(_total_tick_us, _tick_index)),
		_format_ms(_percentile_us(_tick_times, 0.95)),
		_format_ms(_peak_tick_us),
		_format_ms(_total_tick_us)])
	var frame_avg := _average_value(_frame_times)
	lines.append("渲染帧间隔 ms: avg=%s p50=%s p95=%s max=%s samples=%d" % [
		_format_ms(frame_avg),
		_format_ms(_percentile_us(_frame_times, 0.50)),
		_format_ms(_percentile_us(_frame_times, 0.95)),
		_format_ms(_max_value(_frame_times)),
		_frame_times.size()])
	if frame_avg > 0:
		lines.append("平均渲染 FPS=%.1f（仅供参考，垂直同步与窗口状态会影响）" % (1000000.0 / frame_avg))

	lines.append("")
	lines.append("AI阶段（按累计耗时降序；帧均按全部AI物理帧分摊；嵌套项不能相加）")
	_append_report_rows(lines, _section_rows("ai"), true)
	if detailed_evaluators:
		lines.append("")
		lines.append("技能评估器（eval=evaluate，charge=handle_charge）")
		_append_report_rows(lines, _section_rows("eval|"), false)
		_append_report_rows(lines, _section_rows("charge|"), false)
		var detail_rows := _section_rows("detail|")
		if not detail_rows.is_empty():
			lines.append("")
			lines.append("技能内部明细（嵌套项不能相加）")
			_append_report_rows(lines, detail_rows, false)

	var observation_rows := _section_rows("observation")
	if not observation_rows.is_empty():
		lines.append("")
		lines.append("观察工具开销")
		_append_report_rows(lines, observation_rows, false)

	lines.append("")
	lines.append("峰值AI帧 #%d: total=%s elapsed=%.2fs units=%d ball_speed=%.0f" % [
		_peak_tick_index, _format_ms(_peak_tick_us), _peak_elapsed,
		_peak_unit_count, _peak_ball_speed])
	var peak_rows: Array[Dictionary] = []
	for key in _peak_parts:
		var total := int(_peak_parts[key])
		peak_rows.append({"key": String(key), "total": total})
	peak_rows.sort_custom(func(a, b): return int(a["total"]) > int(b["total"]))
	for row in peak_rows.slice(0, mini(8, peak_rows.size())):
		lines.append("  %s %s" % [
			_display_label(String(row["key"])), _format_ms(int(row["total"]))])

	lines.append("")
	lines.append("窗口趋势（每窗%d个AI帧；avg/p95/max，单位ms）" % WINDOW_TICKS)
	for window in _windows:
		lines.append("#%d avg=%.3f p95=%.3f max=%.3f" % [
			int(window["index"]), float(window["avg"]) / 1000.0,
			float(window["p95"]) / 1000.0, float(window["max"]) / 1000.0])
	if _window_tick_times.size() > 0:
		lines.append("#%d（未完成，%d帧）avg=%.3f max=%.3f" % [
			_window_index, _window_tick_times.size(),
			float(_window_total_us) / maxi(_window_tick_times.size(), 1) / 1000.0,
			float(_window_max_us) / 1000.0])
	return "\n".join(lines)


func _finalize_window() -> void:
	var sorted := _window_tick_times.duplicate()
	sorted.sort()
	_windows.append({
		"index": _window_index,
		"avg": float(_window_total_us) / maxi(_window_tick_times.size(), 1),
		"p95": _percentile_us(_window_tick_times, 0.95),
		"max": _window_max_us,
	})
	if _windows.size() > MAX_WINDOWS:
		_windows.pop_front()
	_window_index += 1
	_window_tick_times.clear()
	_window_total_us = 0
	_window_max_us = 0


func _accumulate(
	target: Dictionary, key: String, elapsed_us: int, calls: int, max_us: int
) -> void:
	var aggregate: Array = target.get(key, [])
	if aggregate.is_empty():
		aggregate = [0, 0, 0]
		target[key] = aggregate
	aggregate[0] = int(aggregate[0]) + elapsed_us
	aggregate[1] = int(aggregate[1]) + calls
	aggregate[2] = maxi(int(aggregate[2]), max_us)


func _append_sample(target: PackedInt64Array, value: int) -> void:
	if target.size() >= MAX_SAMPLES:
		target.clear()
	target.append(value)


func _section_rows(group: String) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for key_value in _run_sections:
		var key := String(key_value)
		if group == "ai":
			if (
				key.begins_with("eval|") or key.begins_with("charge|")
				or key.begins_with("detail|") or key.begins_with("observation_")
			):
				continue
		elif group == "observation":
			if not key.begins_with("observation_"):
				continue
		elif not key.begins_with(group):
			continue
		var aggregate: Array = _run_sections[key_value]
		var row := {
			"key": key,
			"total": int(aggregate[0]),
			"calls": int(aggregate[1]),
			"max": int(aggregate[2]),
		}
		if _call_samples.has(key_value):
			var samples: PackedInt64Array = _call_samples[key_value]
			if not samples.is_empty():
				row["p95"] = _percentile_us(samples, 0.95)
		rows.append(row)
	rows.sort_custom(func(a, b): return int(a["total"]) > int(b["total"]))
	if group == "eval|" or group == "charge|":
		return rows.slice(0, mini(TOP_EVALUATOR_COUNT, rows.size()))
	if group == "detail|":
		return rows.slice(0, mini(TOP_DETAIL_COUNT, rows.size()))
	return rows.slice(0, mini(TOP_SECTION_COUNT, rows.size()))


func _append_report_rows(lines: PackedStringArray, rows: Array[Dictionary], include_frame_average: bool) -> void:
	for row in rows:
		var total_us := int(row["total"])
		var calls := int(row["calls"])
		var average_us := float(total_us) / maxi(calls, 1)
		var frame_part := ""
		if include_frame_average:
			frame_part = " 帧均=%s" % _format_ms(float(total_us) / maxi(_tick_index, 1))
		var p95_part := ""
		if row.has("p95"):
			p95_part = " p95=%s" % _format_ms(int(row["p95"]))
		lines.append("%-24s 总=%s%s 次均=%s%s 最大=%s ×%d" % [
			_display_label(String(row["key"])), _format_ms(total_us), frame_part,
			_format_ms(average_us), p95_part, _format_ms(int(row["max"])), calls])


func _display_label(key: String) -> String:
	if key.begins_with("eval|"):
		return "评估:" + _evaluator_label(key)
	if key.begins_with("charge|"):
		return "蓄力:" + _evaluator_label(key)
	if key.begins_with("detail|"):
		return "明细:" + key.trim_prefix("detail|")
	return String(SECTION_LABELS.get(key, key))


func _short_label(key: String) -> String:
	var label := _display_label(key)
	return label.left(10)


func _evaluator_label(key: String) -> String:
	var label := key
	if label.begins_with("eval|"):
		label = label.trim_prefix("eval|")
	elif label.begins_with("charge|"):
		label = label.trim_prefix("charge|")
	label = label.trim_prefix("ai_").trim_suffix("_evaluator")
	return label


func _average_us(total_us: int, count: int) -> float:
	return float(total_us) / maxi(count, 1)


func _percentile_us(values: PackedInt64Array, percentile: float) -> int:
	if values.is_empty():
		return 0
	var sorted := values.duplicate()
	sorted.sort()
	var index := clampi(int(floor(float(sorted.size()) * clampf(percentile, 0.0, 1.0))), 0, sorted.size() - 1)
	return sorted[index]


func _average_value(values: PackedInt64Array) -> float:
	if values.is_empty():
		return 0.0
	var total := 0
	for value in values:
		total += int(value)
	return float(total) / values.size()


func _max_value(values: PackedInt64Array) -> int:
	var result := 0
	for value in values:
		result = maxi(result, int(value))
	return result


func _format_ms(us: float) -> String:
	return "%.3fms" % (us / 1000.0)
