shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, specular_schlick_ggx;

uniform vec4 u_sky_reflect_color : source_color = vec4(0.14, 0.19, 0.28, 1.0);
uniform vec4 u_water_tint : source_color = vec4(0.05, 0.06, 0.07, 1.0);
uniform float u_wave_speed : hint_range(0.0, 1.0) = 0.22;
uniform vec3 u_ripple_origin = vec3(0.0, 0.0, 0.0);
uniform float u_ripple_time = 99.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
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

float ripple_h(vec2 world_xz) {
	float t = TIME * u_wave_speed;
	float h = vnoise(world_xz * 2.8 + vec2(t * 0.7, -t * 0.4)) * 0.6
		+ vnoise(world_xz * 6.4 + vec2(-t * 0.5, t * 0.8)) * 0.4;
	h *= 0.022;
	if (u_ripple_time >= 0.0 && u_ripple_time < 3.5) {
		float dist = length(world_xz - u_ripple_origin.xz);
		float radius = u_ripple_time * 1.4;
		float env = exp(-pow((dist - radius) * 3.0, 2.0)) * exp(-u_ripple_time * 1.15);
		h += sin((dist - radius) * 18.0) * env * 0.04;
	}
	return h;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = UV - vec2(0.5);
	// Domain-warped organic radial mask (zero hard edges or rectangular corners)
	float w1 = vnoise(UV * 4.5 + vec2(1.7, 3.1)) - 0.5;
	float w2 = vnoise(UV * 9.5 + vec2(-2.4, 5.3)) - 0.5;
	float d = length(p) + w1 * 0.14 + w2 * 0.06;

	float wet_ring = smoothstep(0.47, 0.34, d);
	float inner_water = smoothstep(0.36, 0.22, d);
	float alpha = max(wet_ring * 0.42, inner_water * 0.88);
	if (alpha < 0.01) {
		discard;
	}

	float eps = 0.04;
	float hc = ripple_h(v_world_pos.xz);
	float hx = ripple_h(v_world_pos.xz + vec2(eps, 0.0));
	float hz = ripple_h(v_world_pos.xz + vec2(0.0, eps));
	vec3 rn = normalize(vec3((hc - hx) / eps, 1.0, (hc - hz) / eps));

	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.6);
	vec3 col = mix(u_water_tint.rgb, u_sky_reflect_color.rgb, clamp(0.18 + fresnel * 0.82, 0.0, 1.0));
	col = mix(u_water_tint.rgb * 0.85, col, inner_water);

	ALBEDO = col;
	ROUGHNESS = mix(0.28, 0.05, inner_water);
	SPECULAR = mix(0.65, 0.95, inner_water);
	METALLIC = 0.06 * inner_water;
	NORMAL_MAP = mix(vec3(0.5, 0.5, 1.0), rn * 0.5 + 0.5, inner_water);
	NORMAL_MAP_DEPTH = 0.85;
	ALPHA = alpha;
}
