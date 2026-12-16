class_name Goal
extends StaticBody2D

## 球场两侧的球门。
## 被球撞击时扣 1 点生命值；每次被击中发出 hit，生命值归零时发出 depleted，由球场控制器计分并重新开球。
## 生命值归零期间球门视为暂时被击碎：碰撞关闭、不再阻挡球；重新开球时恢复伤害与碰撞。
## 本节点只负责自身生命值与命中信号，不直接改比分或移动实体。

## 球门每次被球击中（未归零的命中也会发出）。
signal hit

## 球门生命值归零时发出。
signal depleted

## 球门最大生命值；每次重新开球时恢复到该值。
@export var max_health: int = 3

var health: int
var _depleted := false

@onready var collision_shape: CollisionShape2D = $CollisionShape2D


func _ready() -> void:
	health = max_health


## 被球撞击一次调用一次；已归零时忽略后续命中。
## 返回 true 表示这一下把球门击破（生命值归零）。
func take_hit() -> bool:
	if _depleted:
		return false

	health = maxi(health - 1, 0)
	hit.emit()
	if health == 0:
		_depleted = true
		# 暂时关闭碰撞：破门那一下起球门不再阻挡球，直到重新开球恢复。
		collision_shape.set_deferred("disabled", true)
		depleted.emit()
		return true
	return false


## 重新开球时恢复生命值与碰撞阻挡。
func reset_health() -> void:
	health = max_health
	_depleted = false
	collision_shape.disabled = false


## 当前剩余生命值。
func get_health() -> int:
	return health
