shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, hint_default_white;
uniform sampler2D normal_tex : hint_normal;
uniform sampler2D roughness_tex : hint_default_white;
uniform sampler2D ao_tex : hint_default_white;

uniform vec4 u_base_color : source_color = vec4(0.18, 0.17, 0.16, 1.0);
uniform float u_roughness_scale : hint_range(0.05, 1.0) = 0.78;
uniform float u_normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float u_uv_scale : hint_range(0.1, 32.0) = 4.0;
uniform float u_night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float u_wetness : hint_range(0.0, 1.0) = 0.35;
uniform float u_frost_amount : hint_range(0.0, 1.0) = 0.45;
uniform vec3 u_starlight_tint : source_color = vec3(0.55, 0.68, 0.90);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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

void fragment() {
	vec2 uv = UV * u_uv_scale;
	vec3 tex_albedo = texture(albedo_tex, uv).rgb;
	float tex_rough = texture(roughness_tex, uv).r;
	float tex_ao = texture(ao_tex, uv).r;

	// Procedural micro-pebble & frost-crystal modulation (works with or without PBR maps)
	float pebble = vnoise(uv * 11.0);
	float frost_patch = smoothstep(0.48, 0.84, vnoise(uv * 2.2) * 0.65 + vnoise(uv * 8.5) * 0.35) * u_frost_amount;
	float damp_patch = smoothstep(0.42, 0.78, vnoise(uv * 1.4 + vec2(3.7, -1.9))) * u_wetness;

	vec3 base_col = tex_albedo * u_base_color.rgb;
	base_col = mix(base_col, base_col * 0.68, damp_patch * 0.55);
	base_col = mix(base_col, vec3(0.58, 0.64, 0.74), frost_patch * 0.38);

	float rough = tex_rough * u_roughness_scale;
	rough = mix(rough, 0.16, damp_patch * 0.85);
	rough = mix(rough, 0.30, frost_patch * 0.55);
	rough += (pebble - 0.5) * 0.08;

	// Subtle smooth circular starlight glint (no square cell blocks)
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.4);
	vec2 sp_cell = floor(uv * 64.0);
	vec2 sp_f = fract(uv * 64.0) - 0.5;
	float sp_rnd = hash21(sp_cell);
	float spark = step(0.92, sp_rnd) * smoothstep(0.16, 0.02, length(sp_f)) * frost_patch;
	vec3 sheen = u_starlight_tint * (fresnel * (0.042 + damp_patch * 0.055) + spark * 0.08) * u_night_factor;

	ALBEDO = base_col;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = u_normal_strength;
	ROUGHNESS = clamp(rough, 0.06, 1.0);
	SPECULAR = mix(0.48, 0.82, max(damp_patch, frost_patch * 0.6));
	AO = clamp(tex_ao * mix(0.82, 1.0, pebble), 0.0, 1.0);
	EMISSION = sheen;
}
