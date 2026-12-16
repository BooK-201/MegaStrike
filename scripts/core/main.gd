extends Node

## MegaStrike 框架外壳。
## 只负责核心场景的生命周期、玩法根节点与 UI 层的挂载点，
## 不承载玩法规则，也不假设游戏类型。
##
## 玩法模块接入约定：
## - 根节点通过 mount_world() 挂到 World；
## - HUD/菜单通过 mount_ui() 挂到 UILayer；
## - 玩法接管后调用 set_shell_visible(false) 隐藏框架外壳。

@onready var world: Node = $World
@onready var ui_layer: CanvasLayer = $UILayer
@onready var shell: Control = $UILayer/Shell
@onready var status_label: Label = %Status


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var version: Dictionary = Engine.get_version_info()
	status_label.text = "Godot %s · 核心场景已加载" % version.get("string", "unknown")


func _unhandled_input(event: InputEvent) -> void:
	# 只有外壳可见时才用 Esc 退出；玩法接管后 Esc 归玩法模块使用。
	if shell.visible and event.is_action_pressed("ui_cancel"):
		get_tree().quit()
		get_viewport().set_input_as_handled()


## 挂载玩法根节点到 World，返回同一实例，便于调用方保留引用。
func mount_world(instance: Node) -> Node:
	world.add_child(instance)
	return instance


## 挂载 HUD/菜单到 UILayer，返回同一实例，便于调用方保留引用。
func mount_ui(instance: Node) -> Node:
	ui_layer.add_child(instance)
	return instance


## 玩法接管后隐藏框架外壳（标题与提示）。
func set_shell_visible(value: bool) -> void:
	shell.visible = value


## 当前是否仍显示框架外壳。
func is_shell_visible() -> bool:
	return shell.visible
