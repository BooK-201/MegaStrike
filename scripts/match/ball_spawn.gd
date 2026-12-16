class_name BallSpawn
extends Marker2D

## 球重生点：在自身位置生成球，并把自己注册为球的重生点。
## 基础球场只放重生点，不预置球节点。

@export var ball_scene: PackedScene

## 当前由本节点生成的球；未生成时为 null。
var ball: Ball


func _ready() -> void:
	# 父场景可能还在搭建子节点，直接 add_child 会被拒绝；默认生成走 deferred。
	spawn_ball.call_deferred()


## 生成球并挂到球场根节点下；球已存在时直接返回。
func spawn_ball() -> Ball:
	if is_instance_valid(ball):
		return ball

	if ball_scene == null:
		push_error("BallSpawn 未配置 ball_scene，无法生成球。")
		return null

	var instance := ball_scene.instantiate()
	if not (instance is Ball):
		instance.free()
		push_error("BallSpawn 的 ball_scene 根节点不是 Ball。")
		return null

	ball = instance as Ball
	ball.set_spawn_point(self)

	var parent := get_parent()
	if parent != null:
		parent.add_child(ball)
	else:
		add_child(ball)
	ball.global_position = global_position
	return ball


## 让球回到重生点；球已被释放时重新生成。
func respawn_ball() -> Ball:
	if is_instance_valid(ball):
		ball.respawn()
		return ball
	return spawn_ball()
