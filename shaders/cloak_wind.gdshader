shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, hint_default_white;
uniform sampler2D normal_tex : hint_normal;
uniform sampler2D roughness_tex : hint_default_white;

uniform vec4 u_base_color : source_color = vec4(0.075, 0.082, 0.095, 1.0);
uniform float u_roughness : hint_range(0.2, 1.0) = 0.88;
uniform float u_uv_scale : hint_range(0.5, 16.0) = 5.0;
uniform float u_wind_strength : hint_range(0.0, 2.0) = 0.40;
uniform vec2 u_wind_dir = vec2(0.82, 0.57);
uniform float u_move_speed : hint_range(0.0, 6.0) = 0.0;
uniform float u_hem_start_y : hint_range(0.0, 2.0) = 1.35;
uniform vec3 u_rim_tint : source_color = vec3(0.45, 0.58, 0.78);
uniform float u_rim_strength : hint_range(0.0, 1.0) = 0.24;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

void vertex() {
	// Weight displacement smoothly from pinned hood/shoulders down to billowing hem
	float hem_weight = clamp((u_hem_start_y - VERTEX.y) / max(u_hem_start_y, 0.05), 0.0, 1.0);
	hem_weight = hem_weight * hem_weight;

	vec2 wd = normalize(u_wind_dir + vec2(0.0001, 0.0));
	float gust = sin(TIME * 2.1 + VERTEX.x * 3.8 + VERTEX.z * 2.9)
		+ 0.45 * sin(TIME * 4.7 + VERTEX.y * 5.2 + VERTEX.x * 2.1);
	float walk_billow = clamp(u_move_speed / 3.4, 0.0, 1.0);
	float walk_ripple = sin(TIME * (5.2 + walk_billow * 3.0) + VERTEX.x * 6.0) * 0.045 * walk_billow;

	// Trailing drag pushes cloak gently behind traveler (+Z in local traveler space)
	VERTEX.x += (wd.x * (0.065 + gust * 0.04) * u_wind_strength + walk_ripple * 0.35) * hem_weight;
	VERTEX.z += (wd.y * (0.065 + gust * 0.04) * u_wind_strength + walk_billow * 0.22 + walk_ripple) * hem_weight;
	VERTEX.y += abs(gust) * 0.015 * u_wind_strength * hem_weight;
}

void fragment() {
	vec2 uv = UV * u_uv_scale;
	vec3 tex_alb = texture(albedo_tex, uv).rgb;
	float tex_rough = texture(roughness_tex, uv).r;

	// Subtle procedural woven wool micro-variation
	float warp = sin(uv.x * 48.0) * 0.5 + 0.5;
	float weft = sin(uv.y * 42.0) * 0.5 + 0.5;
	float weave = mix(0.88, 1.08, (warp * 0.5 + weft * 0.5) * 0.65 + hash21(floor(uv * 24.0)) * 0.35);

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.2);
	float shoulder_mask = smoothstep(0.25, 0.9, clamp(NORMAL.y, 0.0, 1.0) + 0.35);

	ALBEDO = tex_alb * u_base_color.rgb * weave;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = 0.75;
	ROUGHNESS = clamp(tex_rough * u_roughness, 0.35, 1.0);
	SPECULAR = 0.25;
	EMISSION = u_rim_tint * fresnel * shoulder_mask * u_rim_strength;
}
