shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

// 球场外观层卡通渲染：不依赖场景灯光，按面法线与固定光向把明暗量化成少量色阶（色块感），
// 贴图只提供基础配色与少量细节；toon_strength 为 0 时退回纯色平面外观（主题缺失回退用）。
uniform sampler2D albedo_tex : source_color, filter_nearest, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec3 light_direction = vec3(0.35, 0.9, 0.45);
uniform float bright_threshold = 0.6;
uniform float mid_threshold = -0.5;
uniform float bright_scale = 1.0;
uniform float mid_scale = 0.96;
uniform float dark_scale = 0.86;
uniform vec4 shadow_tint : source_color = vec4(1.0, 0.98, 0.96, 1.0);
uniform float toon_strength : hint_range(0.0, 1.0) = 1.0;

varying vec3 world_normal;

void vertex() {
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	vec3 n = normalize(world_normal);
	float ndl = dot(n, normalize(light_direction));
	float shade = bright_scale;
	vec3 shadow_mix = vec3(1.0);
	if (ndl < bright_threshold) {
		shade = mid_scale;
		shadow_mix = mix(vec3(1.0), shadow_tint.rgb, 0.45);
	}
	if (ndl < mid_threshold) {
		shade = dark_scale;
		shadow_mix = shadow_tint.rgb;
	}
	shade = mix(1.0, shade, toon_strength);
	shadow_mix = mix(vec3(1.0), shadow_mix, toon_strength);
	ALBEDO = tex.rgb * tint.rgb * shade * shadow_mix;
	ROUGHNESS = 0.0;
}
