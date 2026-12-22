class_name ActualBallContact
extends RefCounted

## 一次技能候选在实际运行时预计对球产生的接触。
## 与技能候选的 ball_contact（主要目的）分开：这里的 expected 表示“无论主要目的如何，实际预计会碰球”，
## 供共享球路风险判断使用，不得直接触发团队让球。

enum Kind {
	NONE,
	PRIMARY,        ## 主要目的就是处理球
	INCIDENTAL,     ## 打人、位移等方案附带击球
	PROTECT_STOP,   ## 让球停下并保护（如滚动出击）
	CONTROL_WRAP,   ## 钩子、气球、包裹等控球效果
}

enum Source {
	NONE,
	DIRECT_PATH,    ## 沿技能实际路径直接命中
	AREA_SWEEP,     ## 扇形/矩形/圆形/爆炸范围推演
	APPROXIMATION,  ## 弹道或低精度近似
}

var expected: bool = false
var confidence: float = 0.0
## 预计接触点（球心）。
var point := Vector2.ZERO
## 本技能会给球赋予的出球方向；停球/包裹类为零向量。
var out_direction := Vector2.ZERO
## 本技能会给球赋予的击球速度；停球类为 0。
var out_speed: float = 0.0
var kind: Kind = Kind.NONE
var source: Source = Source.NONE
## 该球路的正面收益是否已经计入候选 value；避免风险调整时重复加算。
var value_counted: bool = false
## 这次触球的球路目的（射门/解围/推进等），只用于诊断，不代表技能的主要目的。
var purpose := ""


static func none() -> ActualBallContact:
	return ActualBallContact.new()


static func make(
	p_expected: bool,
	p_confidence: float,
	p_point: Vector2,
	p_out_direction: Vector2,
	p_out_speed: float,
	p_kind: Kind,
	p_source: Source,
	p_value_counted: bool = false,
	p_purpose: String = ""
) -> ActualBallContact:
	var contact := ActualBallContact.new()
	contact.expected = p_expected
	contact.confidence = clampf(p_confidence, 0.0, 1.0)
	contact.point = p_point
	contact.out_direction = p_out_direction.normalized() if not p_out_direction.is_zero_approx() else Vector2.ZERO
	contact.out_speed = maxf(p_out_speed, 0.0)
	contact.kind = p_kind
	contact.source = p_source
	contact.value_counted = p_value_counted
	contact.purpose = p_purpose
	return contact


## 是否真的会碰到球；停球/包裹类即使不赋予球速也算接触。
func has_contact() -> bool:
	return expected and kind != Kind.NONE


func to_dict() -> Dictionary:
	return {
		"expected": expected,
		"confidence": confidence,
		"point": point,
		"out_direction": out_direction,
		"out_speed": out_speed,
		"kind": kind,
		"source": source,
		"value_counted": value_counted,
		"purpose": purpose,
	}


func describe() -> String:
	if not has_contact():
		return "无球接触"
	var kind_text := "主要击球"
	match kind:
		Kind.INCIDENTAL:
			kind_text = "附带击球"
		Kind.PROTECT_STOP:
			kind_text = "保护停球"
		Kind.CONTROL_WRAP:
			kind_text = "控球包裹"
	if purpose.is_empty():
		return "%s 置信%.0f%% 出球%.0f" % [kind_text, confidence * 100.0, out_speed]
	return "%s·%s 置信%.0f%% 出球%.0f" % [kind_text, purpose, confidence * 100.0, out_speed]
