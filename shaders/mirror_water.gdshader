shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;

uniform vec4 u_deep_color : source_color = vec4(0.014, 0.020, 0.030, 1.0);
uniform vec4 u_shallow_tint : source_color = vec4(0.055, 0.072, 0.095, 1.0);
uniform float u_roughness : hint_range(0.01, 0.35) = 0.04;
uniform float u_wave_strength : hint_range(0.0, 0.25) = 0.045;
uniform float u_wave_speed : hint_range(0.0, 1.0) = 0.16;
uniform float u_uv_scale : hint_range(0.1, 40.0) = 6.0;

uniform vec3 u_ripple_origin = vec3(0.0, 0.0, 0.0);
uniform float u_ripple_time = 99.0;
uniform float u_ripple_strength : hint_range(0.0, 1.0) = 0.65;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float water_height(vec2 xz) {
	float t = TIME * u_wave_speed;
	float h1 = vnoise(xz * 0.85 + vec2(t * 0.6, t * 0.25));
	float h2 = vnoise(xz * 1.95 + vec2(-t * 0.45, t * 0.72));
	return (h1 * 0.6 + h2 * 0.4) * u_wave_strength;
}

float ripple_height(vec2 world_xz) {
	// Interactive concentric footstep ripple ring in unscaled world coordinates
	if (u_ripple_time >= 0.0 && u_ripple_time < 4.5 && u_ripple_strength > 0.001) {
		float dist = length(world_xz - u_ripple_origin.xz);
		float radius = u_ripple_time * 1.85;
		float ring_env = exp(-pow((dist - radius) * 2.4, 2.0)) * exp(-u_ripple_time * 0.95);
		return sin((dist - radius) * 14.0) * ring_env * u_ripple_strength * 0.09;
	}
	return 0.0;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 xz = v_world_pos.xz * (u_uv_scale * 0.2);
	float eps = 0.08;
	float h_c = water_height(xz) + ripple_height(v_world_pos.xz);
	float h_x = water_height(xz + vec2(eps, 0.0)) + ripple_height(v_world_pos.xz + vec2(eps, 0.0));
	float h_z = water_height(xz + vec2(0.0, eps)) + ripple_height(v_world_pos.xz + vec2(0.0, eps));
	vec3 local_n = normalize(vec3((h_c - h_x) / eps, 1.0, (h_c - h_z) / eps));

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 4.0);
	ALBEDO = mix(u_deep_color.rgb, u_shallow_tint.rgb, fresnel * 0.55);
	METALLIC = 0.08;
	ROUGHNESS = clamp(u_roughness + fresnel * 0.015, 0.01, 0.35);
	SPECULAR = 0.92;
	NORMAL_MAP = local_n * 0.5 + 0.5;
	NORMAL_MAP_DEPTH = 1.0;
}
