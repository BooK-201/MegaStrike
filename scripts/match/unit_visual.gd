@tool
extends Polygon2D

## 球员的圆形图案（占位外观）。
## 直径与球员的碰撞体直径保持一致（见 unit.tscn 的 CollisionShape2D）。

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
