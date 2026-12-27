extends RefCounted

## 准备界面拖动预览：与选中角色同源的 3D 模型，默认朝右，不附带操作说明文字。
## 外层透明 Control 交给引擎居中跟随鼠标；内部 CharacterPreview 按当前球场透视取景下的
## 角色屏幕高度缩放，并把角色本体中心移到外层中心，使拖拽小人对准鼠标且与场景同比例（D-213）。

const FALLBACK_SIZE := Vector2(96, 96)


## scene_height_px 为球场当前取景下该体型角色的屏幕高度（UI 像素）；<=0 时退回默认尺寸。
static func create(profile: UnitProfile, scene_height_px: float = 0.0) -> Control:
	var metrics := CharacterPreview.get_subject_screen_metrics(
		profile.body_scale if profile != null else 1.0)
	var height_fraction: float = maxf(float(metrics.get("height_fraction", 0.85)), 0.01)
	var center_from_top: float = float(metrics.get("center_from_top", 0.5))
	var preview_size := FALLBACK_SIZE
	if scene_height_px > 0.5:
		preview_size = Vector2.ONE * (scene_height_px / height_fraction)

	var wrapper := Control.new()
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrapper.custom_minimum_size = preview_size
	wrapper.size = preview_size

	var preview := CharacterPreview.new()
	preview.face_right = true
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.size = preview_size
	preview.custom_minimum_size = preview_size
	# 角色本体中心位于控件的 center_from_top 处；下移控件使本体中心落在外层中心（鼠标位置）。
	preview.position = Vector2(0.0, (0.5 - center_from_top) * preview_size.y)
	wrapper.add_child(preview)
	preview.show_profile(profile)
	return wrapper
