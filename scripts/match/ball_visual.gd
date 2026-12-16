@tool
extends Polygon2D

## 球的纯白色封闭圆形图案。
## 球场景与球重生点共用本图案，保证两者视觉一致。
## 直径与球的碰撞体半径保持一致（见 ball.tscn 的 CollisionShape2D）。

const DIAMETER := 20.0
const SEGMENTS := 64


func _ready() -> void:
	_rebuild_polygon()


func _rebuild_polygon() -> void:
	var radius := DIAMETER * 0.5
	var points := PackedVector2Array()
	for index in range(SEGMENTS):
		var angle := TAU * float(index) / float(SEGMENTS)
		points.append(Vector2(cos(angle), sin(angle)) * radius)
	polygon = points
