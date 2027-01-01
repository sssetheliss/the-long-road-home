shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D albedo_tex : source_color, hint_default_white;
uniform sampler2D normal_tex : hint_normal;
uniform sampler2D roughness_tex : hint_default_white;
uniform sampler2D ao_tex : hint_default_white;

uniform vec4 u_base_color : source_color = vec4(0.54, 0.52, 0.48, 1.0);
uniform float u_roughness_scale : hint_range(0.05, 1.0) = 0.80;
uniform float u_normal_strength : hint_range(0.0, 2.0) = 1.15;
uniform float u_uv_scale : hint_range(0.1, 32.0) = 2.2;
uniform float u_night_factor : hint_range(0.0, 1.0) = 0.0;
uniform float u_wetness : hint_range(0.0, 1.0) = 0.24;
uniform float u_frost_amount : hint_range(0.0, 1.0) = 0.26;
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

	// Cross-road shaping: lighter worn gravel crown, subtle twin wheel tracks, feathered mossy verge
	float edge_warp = (vnoise(vec2(UV.y * 1.9, 3.1)) - 0.5) * 0.14;
	float edge_dist = abs(UV.x - 0.5) * 2.0 + edge_warp;
	float crown_mask = 1.0 - smoothstep(0.45, 0.78, edge_dist);
	float rut_l = exp(-pow((UV.x - 0.31) * 9.5, 2.0));
	float rut_r = exp(-pow((UV.x - 0.69) * 9.5, 2.0));
	float rut = clamp(rut_l + rut_r, 0.0, 1.0);
	float verge_blend = smoothstep(0.74, 1.0, edge_dist);

	// Crisp multi-octave gravel & frost modulation
	float pebble = vnoise(uv * 13.0);
	float frost_patch = smoothstep(0.52, 0.86, vnoise(uv * 2.8) * 0.50 + vnoise(uv * 9.5) * 0.35 + vnoise(uv * 24.0) * 0.15) * u_frost_amount;
	float damp_patch = smoothstep(0.46, 0.80, vnoise(uv * 1.6 + vec2(3.7, -1.9))) * u_wetness;
	damp_patch = clamp(damp_patch + rut * 0.18 * u_wetness, 0.0, 1.0);

	vec3 base_col = tex_albedo * u_base_color.rgb;
	base_col *= mix(1.0, 1.22, crown_mask);
	base_col = mix(base_col, base_col * 0.74, damp_patch * 0.45 + rut * 0.14);
	base_col = mix(base_col, vec3(0.62, 0.67, 0.76), frost_patch * 0.36);
	// Soft mossy moorland verge feathering so road edges never look like a rigid tape
	vec3 verge_col = vec3(0.10, 0.11, 0.095) * (0.85 + 0.30 * pebble);
	base_col = mix(base_col, verge_col, verge_blend * 0.88);

	float rough = tex_rough * u_roughness_scale;
	rough = mix(rough, 0.18, damp_patch * 0.80);
	rough = mix(rough, 0.32, frost_patch * 0.50);
	rough = mix(rough, 0.94, verge_blend * 0.75);
	rough += (pebble - 0.5) * 0.08;

	// Subtle smooth circular starlight frost glints
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.4);
	vec2 sp_cell = floor(uv * 64.0);
	vec2 sp_f = fract(uv * 64.0) - 0.5;
	float sp_rnd = hash21(sp_cell);
	float spark = step(0.92, sp_rnd) * smoothstep(0.16, 0.02, length(sp_f)) * frost_patch * (1.0 - verge_blend);
	vec3 sheen = u_starlight_tint * (fresnel * (0.036 + damp_patch * 0.050) + spark * 0.075) * u_night_factor;

	ALBEDO = base_col;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = u_normal_strength;
	ROUGHNESS = clamp(rough, 0.06, 1.0);
	SPECULAR = mix(0.45, 0.80, max(damp_patch, frost_patch * 0.55) * (1.0 - verge_blend));
	AO = clamp(tex_ao * mix(0.84, 1.0, pebble), 0.0, 1.0);
	EMISSION = sheen;
}
