extends Control

## 流程界面骨架：只放一个推进按钮，点击后发出 advanced，由流程控制器决定下一屏。
## 各界面自己的内容后续再往场景里填。

signal advanced

@onready var button: Button = %Button


func _ready() -> void:
	button.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	advanced.emit()
