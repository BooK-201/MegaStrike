extends Label

## 准备界面拖动预览：显示与队员列表一致的角色方形头像，不附带操作说明文字。

const AVATAR_SIZE := 40.0


static func create(display_name: String, avatar_color: Color) -> Label:
	var avatar := Label.new()
	avatar.text = display_name.substr(0, 1) if not display_name.is_empty() else "?"
	avatar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar.custom_minimum_size = Vector2(AVATAR_SIZE, AVATAR_SIZE)
	avatar.size = Vector2(AVATAR_SIZE, AVATAR_SIZE)
	avatar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	avatar.add_theme_font_size_override("font_size", 20)
	avatar.add_theme_color_override("font_color", Color.WHITE)
	var style := StyleBoxFlat.new()
	style.bg_color = avatar_color
	style.set_corner_radius_all(6)
	avatar.add_theme_stylebox_override("normal", style)
	return avatar
