class_name Skill
extends Resource

## 技能定义：独立于角色的只读共享资源。
## 角色模板只保存技能 id，生成球员时按 id 从技能表解析；不同角色可以引用同一个技能。
## 具体技能继承本类并覆盖 activate()；冷却的启动时机由具体技能决定（例如加速在效果结束后才开始冷却）。

## 稳定引用标识；被角色模板引用后不要再改名。
@export var id: StringName = &""

## 技能名；赋值时同步写回 resource_name，方便在编辑器里识别。
@export var name: String = "":
	set(value):
		name = value
		resource_name = value

## 技能冷却，单位：秒；必须大于 0。
@export var cooldown: float = 0.0

## 技能图标的占位底色；当前没有图标素材，HUD 用该底色加技能名首字表示技能。
@export var icon_color: Color = Color(0.25, 0.3, 0.38, 1.0)


## 释放技能；由 Unit.try_use_skill() 在通过栏位、冷却与行动状态检查后调用。
## caster 是释放者，slot 是技能栏位索引，direction 是释放时的瞄准方向（零向量已由调用方替换为朝向）。
## 返回是否成功释放；具体技能负责调用 Unit.start_skill_cooldown() 或把冷却推迟到效果结束。
## 基类视为无法释放。
func activate(_caster: Node2D, _slot: int, _direction: Vector2) -> bool:
	return false


## 是否需要“按下开始蓄力、松开才释放”的按住语义；基类默认不需要。
func uses_hold() -> bool:
	return false


## 开始按住蓄力；由 Unit.begin_skill_hold() 在通过硬门槛后调用。
## 返回是否成功开始；开始后技能负责让单位进入行动锁并调用 Unit.start_skill_charge()。
func begin_hold(_caster: Node2D, _slot: int, _direction: Vector2) -> bool:
	return false


## 松开释放；由 Unit.release_skill_hold() 在确认仍处于蓄力状态后调用。
## elapsed 是本次蓄力已持续的时间，单位：秒。
func release_hold(_caster: Node2D, _slot: int, _direction: Vector2, _elapsed: float) -> bool:
	return false


## 取消按住蓄力（被击退、重新开球或调试替换时调用）；基类无事可做。
func cancel_hold(_caster: Node2D, _slot: int) -> void:
	pass
