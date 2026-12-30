shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, fog_disabled;

// 球场后处理描边：全屏四边形，在低分辨率渲染视口里做 1 个渲染像素（=放大后的 1 个显示像素颗粒）边缘检测。
// 法线来源按物件区分：地形卡通材质把 ROUGHNESS 写为 0 作为标记，用正常/粗糙度缓冲里的真实面法线
// （避免薄面、掠射面用深度重建法线失真导致整面被误描）；其余物件（蒙皮角色、球、地面等）用深度重建法线，
// 避免蒙皮网格在法线缓冲里与动画姿态不一致而产生大片误描边。
// 单侧前向差分（右、下邻像素）：每条几何边界只命中一次，轮廓恒定 1 像素宽且连续。
uniform sampler2D screen_tex : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_rough_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform vec4 outline_color : source_color = vec4(0.16, 0.1, 0.07, 1.0);
uniform vec2 viewport_pixel_size = vec2(480.0, 320.0);
uniform float outline_strength : hint_range(0.0, 1.0) = 1.0;
// 邻像素相对中心像素法平面的偏离超过多少个像素足迹即视为折线/轮廓。
uniform float plane_edge_threshold = 0.35;
// 邻像素与中心深度差超过多少个像素足迹即视为遮挡轮廓（防斜地面误判）。
uniform float depth_edge_threshold = 3.0;
// 地形法线缓冲相邻朝向差超过该值即视为折线（补足薄面边缘）。
uniform float normal_edge_threshold = 0.3;
// 粗糙度低于该值视为地形卡通材质像素（启用缓冲法线）。
uniform float terrain_roughness_tag = 0.25;

vec3 view_position_at(vec2 uv, mat4 inv_projection) {
	float depth = textureLod(depth_tex, uv, 0.0).r;
	vec4 upos = inv_projection * vec4(uv * 2.0 - 1.0, depth, 1.0);
	return upos.xyz / upos.w;
}

vec3 view_normal_from_depth(vec2 uv, vec2 pixel, mat4 inv_projection) {
	vec3 left = view_position_at(uv - vec2(pixel.x, 0.0), inv_projection);
	vec3 right = view_position_at(uv + vec2(pixel.x, 0.0), inv_projection);
	vec3 up = view_position_at(uv + vec2(0.0, pixel.y), inv_projection);
	vec3 down = view_position_at(uv - vec2(0.0, pixel.y), inv_projection);
	vec3 normal = cross(right - left, up - down);
	float len = length(normal);
	return len > 0.000001 ? normal / len : vec3(0.0, 0.0, 1.0);
}

bool read_buffer_normal(vec4 gbuffer, out vec3 normal) {
	if (gbuffer.w < terrain_roughness_tag && length(gbuffer.xyz) > 0.001) {
		normal = normalize(gbuffer.xyz * 2.0 - 1.0);
		return true;
	}
	normal = vec3(0.0, 0.0, 1.0);
	return false;
}

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.0, 1.0);
}

void fragment() {
	vec3 color = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	vec2 pixel = 1.0 / max(viewport_pixel_size, vec2(1.0));
	mat4 inv_projection = INV_PROJECTION_MATRIX;
	vec3 center_pos = view_position_at(SCREEN_UV, inv_projection);
	float center_depth = -center_pos.z;
	vec3 buffer_normal = vec3(0.0, 0.0, 1.0);
	bool has_buffer_normal = read_buffer_normal(
		textureLod(normal_rough_tex, SCREEN_UV, 0.0), buffer_normal);
	vec3 center_normal = center_pos;
	if (has_buffer_normal) {
		center_normal = buffer_normal;
	} else {
		center_normal = view_normal_from_depth(SCREEN_UV, pixel, inv_projection);
	}
	float projection_y = abs(PROJECTION_MATRIX[1][1]);
	float footprint = max(
		2.0 * max(center_depth, 0.001) / max(projection_y * viewport_pixel_size.y, 0.001),
		0.0001);
	float edge = 0.0;
	for (int index = 0; index < 2; index++) {
		vec2 offset = index == 0 ? vec2(pixel.x, 0.0) : vec2(0.0, pixel.y);
		vec2 sample_uv = SCREEN_UV + offset;
		vec3 neighbor_pos = view_position_at(sample_uv, inv_projection);
		float neighbor_depth = -neighbor_pos.z;
		float planar = abs(dot(neighbor_pos - center_pos, center_normal)) / footprint;
		float depth_gap = abs(neighbor_depth - center_depth) / footprint;
		float normal_diff = 0.0;
		if (has_buffer_normal) {
			vec3 neighbor_normal = vec3(0.0, 0.0, 1.0);
			if (read_buffer_normal(
					textureLod(normal_rough_tex, sample_uv, 0.0), neighbor_normal)) {
				normal_diff = 1.0 - abs(dot(center_normal, neighbor_normal));
			}
		}
		if (planar > plane_edge_threshold
				|| depth_gap > depth_edge_threshold
				|| normal_diff > normal_edge_threshold) {
			edge = 1.0;
		}
	}
	ALBEDO = mix(color, outline_color.rgb, edge * outline_strength);
}
