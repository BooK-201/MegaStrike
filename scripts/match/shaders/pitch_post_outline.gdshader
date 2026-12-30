shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled;

// 球场后处理描边：全屏四边形，在低分辨率渲染视口里按 1 个渲染像素（=放大后的 1 个显示像素颗粒）描边。
// 只读取颜色与正常/粗糙度缓冲，不读深度、不做法线重建、不用任何几何阈值：
// 1) 可描边实体（角色、球等，材质 roughness 写 0.5 作标记）：实体像素保持原色；其他像素四邻域有实体就在外圈描 1 像素。
// 2) 地形按“平面面组”分类（卡通材质 roughness 写 0）：缓冲视图法线经 INV_VIEW_MATRIX 转世界空间后，
//    朝上的为顶面组，其余按水平朝向归入 8 个方向组（曲面分段朝向不同但法线差很小，不视为棱边）。
//    相邻像素面组不同且法线差足够大时是真实棱边/墙角，只由组优先级高的一侧描 1 像素；
//    地形顶面与地面/背景/其他非地形相接时也描边（外轮廓）；竖直侧面与地面相接不描边（避免掠射薄面整面变黑）。
// 3) 其他物件默认不描边。
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_rough_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform vec4 outline_color : source_color = vec4(0.16, 0.1, 0.07, 1.0);
uniform vec2 viewport_pixel_size = vec2(480.0, 320.0);
uniform float outline_strength : hint_range(0.0, 1.0) = 1.0;
// 粗糙度低于该值视为地形卡通材质像素（地面/背景/围边/其他物件保持默认粗糙度）。
uniform float terrain_roughness_tag = 0.25;
// 世界法线的向上分量（y）大于该值视为顶面组。
uniform float top_face_up_dot_min = 0.7;
// 相邻地形像素法线差异（1 - |dot|）超过该值才视为棱边；曲面分段间法线差很小，不会在光滑弧面内产生假线。
uniform float crease_normal_diff_min = 0.15;
// 角色、球等可描边实体材质的粗糙度标记范围（材质写 0.5）。
uniform float character_roughness_min = 0.15;
uniform float character_roughness_max = 0.7;

bool is_entity_roughness(float roughness) {
	return roughness > character_roughness_min && roughness < character_roughness_max;
}

// 返回像素的地形世界法线；非地形像素返回零向量。
vec3 terrain_world_normal(vec2 uv, mat4 inv_view) {
	vec4 gbuffer = textureLod(normal_rough_tex, uv, 0.0);
	if (gbuffer.w >= terrain_roughness_tag || length(gbuffer.xyz) <= 0.001) {
		return vec3(0.0);
	}
	vec3 view_normal = normalize(gbuffer.xyz * 2.0 - 1.0);
	return normalize((inv_view * vec4(view_normal, 0.0)).xyz);
}

// 面组优先级：顶面 8（最高），侧面按 8 个水平朝向分 0..7；同一面组内不描边。
int face_group_rank(vec3 world_normal) {
	if (world_normal.y > top_face_up_dot_min) {
		return 8;
	}
	float angle = atan(world_normal.x, world_normal.z);
	float bin_float = floor((angle + PI) / (PI * 0.25) + 0.5);
	return int(mod(bin_float, 8.0));
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}

void fragment() {
	vec3 color = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec2 pixel = 1.0 / max(viewport_pixel_size, vec2(1.0));
	float center_roughness = textureLod(normal_rough_tex, SCREEN_UV, 0.0).w;
	if (is_entity_roughness(center_roughness)) {
		ALBEDO = color;
	} else {
		float edge = 0.0;
		mat4 inv_view = INV_VIEW_MATRIX;
		vec3 center_normal = terrain_world_normal(SCREEN_UV, inv_view);
		bool center_terrain = dot(center_normal, center_normal) > 0.5;
		int center_rank = center_terrain ? face_group_rank(center_normal) : -1;
		bool center_is_top = center_terrain && center_rank == 8;
		for (int index = 0; index < 4; index++) {
			vec2 offset = index == 0 ? vec2(pixel.x, 0.0) : (index == 1 ? vec2(-pixel.x, 0.0) : (index == 2 ? vec2(0.0, pixel.y) : vec2(0.0, -pixel.y)));
			vec2 sample_uv = SCREEN_UV + offset;
			float neighbor_roughness = textureLod(normal_rough_tex, sample_uv, 0.0).w;
			if (is_entity_roughness(neighbor_roughness)) {
				// 实体剪影外圈描边。
				edge = 1.0;
			} else if (center_terrain) {
				vec3 neighbor_normal = terrain_world_normal(sample_uv, inv_view);
				if (dot(neighbor_normal, neighbor_normal) > 0.5) {
					int neighbor_rank = face_group_rank(neighbor_normal);
					float normal_diff = 1.0 - abs(dot(center_normal, neighbor_normal));
					if (neighbor_rank != center_rank
							&& center_rank > neighbor_rank
							&& normal_diff > crease_normal_diff_min) {
						// 地形棱边/墙角：只有优先级高的一侧描边，恒定 1 像素。
						edge = 1.0;
					}
				} else if (center_is_top) {
					// 顶面外轮廓：顶面与地面/背景/其他非地形交界处描边；竖直侧面与地面交界不描边。
					edge = 1.0;
				}
			}
		}
		ALBEDO = mix(color, outline_color.rgb, edge * outline_strength);
	}
}
