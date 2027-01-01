shader_type sky;

uniform float u_time_of_day : hint_range(0.0, 1.0) = 0.15;
uniform int u_constellation_mask = 0;
uniform float u_stargaze_focus : hint_range(0.0, 1.0) = 0.0;
uniform float u_star_rotation : hint_range(0.0, 6.283185) = 0.0;
uniform vec3 u_fog_tint : source_color = vec3(0.24, 0.28, 0.32);
uniform float u_horizon_warmth : hint_range(0.0, 1.0) = 0.0;

const float PI_VAL = 3.14159265359;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

float noise3d(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float n000 = hash31(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash31(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash31(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash31(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash31(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash31(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash31(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash31(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
}

float fbm3d(vec3 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise3d(p);
		p = p * 2.04 + vec3(1.7, 9.2, 3.4);
		a *= 0.5;
	}
	return v;
}

vec3 rotate_axis(vec3 v, vec3 axis, float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return v * c + cross(axis, v) * s + axis * dot(axis, v) * (1.0 - c);
}

float compute_night_factor(float t) {
	float ft = fract(t);
	if (ft <= 0.15 || ft >= 0.85) {
		return 1.0;
	}
	if (ft < 0.32) {
		return 1.0 - smoothstep(0.15, 0.32, ft);
	}
	if (ft > 0.68) {
		return smoothstep(0.68, 0.85, ft);
	}
	return 0.0;
}

vec3 star_layer(vec3 dir, float scale, float density_threshold, float brightness, float twinkle_speed) {
	vec3 p = dir * scale;
	vec3 cell = floor(p);
	vec3 rnd = hash33(cell);
	if (rnd.x < density_threshold) {
		return vec3(0.0);
	}
	vec3 offset = (rnd - 0.5) * 0.65;
	vec3 star_pos = normalize(cell + 0.5 + offset);
	float ang = length(dir - star_pos) * scale;
	float size = mix(0.075, 0.17, fract(rnd.y * 17.3));
	float core = smoothstep(size, 0.0, ang);
	float halo = smoothstep(size * 3.0, 0.0, ang) * 0.38;
	float twinkle = 0.80 + 0.20 * sin(TIME * twinkle_speed + rnd.z * 43.17);
	float temp = fract(rnd.z * 11.7);
	vec3 tint = mix(vec3(0.76, 0.86, 1.0), vec3(1.0, 0.94, 0.84), temp);
	float mag = pow(fract(rnd.y * 31.1), 1.8);
	return tint * (core + halo) * (0.65 + 1.55 * mag) * twinkle * brightness;
}

float angular_dist_to_segment(vec3 p, vec3 a, vec3 b) {
	vec3 ab = b - a;
	float denom = max(dot(ab, ab), 0.00001);
	float t = clamp(dot(p - a, ab) / denom, 0.0, 1.0);
	vec3 q = normalize(mix(a, b, t));
	return length(p - q);
}

float constellation_star(vec3 dir, vec3 s) {
	float d = length(dir - normalize(s));
	float core = smoothstep(0.011, 0.001, d);
	float glow = smoothstep(0.032, 0.0, d) * 0.42;
	return core + glow;
}

float constellation_edge(vec3 dir, vec3 a, vec3 b) {
	float d = angular_dist_to_segment(dir, normalize(a), normalize(b));
	return smoothstep(0.0052, 0.0009, d) * 0.58;
}

vec3 eval_constellations(vec3 cel_dir, float intensity) {
	if (u_constellation_mask == 0 || intensity <= 0.001) {
		return vec3(0.0);
	}
	float acc = 0.0;

	// I - The Wanderer
	if ((u_constellation_mask & 1) != 0) {
		vec3 s0 = vec3(-0.34, 0.58, -0.74);
		vec3 s1 = vec3(-0.22, 0.69, -0.69);
		vec3 s2 = vec3(-0.14, 0.81, -0.57);
		vec3 s3 = vec3(-0.02, 0.72, -0.69);
		vec3 s4 = vec3(0.06, 0.56, -0.82);
		acc += constellation_star(cel_dir, s0) + constellation_star(cel_dir, s1) + constellation_star(cel_dir, s2) + constellation_star(cel_dir, s3) + constellation_star(cel_dir, s4);
		acc += constellation_edge(cel_dir, s0, s1) + constellation_edge(cel_dir, s1, s2) + constellation_edge(cel_dir, s2, s3) + constellation_edge(cel_dir, s3, s4);
	}
	// II - The Departure
	if ((u_constellation_mask & 2) != 0) {
		vec3 s0 = vec3(0.24, 0.62, -0.74);
		vec3 s1 = vec3(0.38, 0.66, -0.65);
		vec3 s2 = vec3(0.49, 0.57, -0.66);
		vec3 s3 = vec3(0.35, 0.52, -0.78);
		acc += constellation_star(cel_dir, s0) + constellation_star(cel_dir, s1) + constellation_star(cel_dir, s2) + constellation_star(cel_dir, s3);
		acc += constellation_edge(cel_dir, s0, s1) + constellation_edge(cel_dir, s1, s2) + constellation_edge(cel_dir, s0, s3) + constellation_edge(cel_dir, s3, s2);
	}
	// III - The Stillness
	if ((u_constellation_mask & 4) != 0) {
		vec3 s0 = vec3(-0.62, 0.64, -0.45);
		vec3 s1 = vec3(-0.52, 0.78, -0.35);
		vec3 s2 = vec3(-0.42, 0.67, -0.61);
		vec3 s3 = vec3(-0.52, 0.55, -0.65);
		acc += constellation_star(cel_dir, s0) + constellation_star(cel_dir, s1) + constellation_star(cel_dir, s2) + constellation_star(cel_dir, s3);
		acc += constellation_edge(cel_dir, s0, s1) + constellation_edge(cel_dir, s1, s2) + constellation_edge(cel_dir, s2, s3) + constellation_edge(cel_dir, s3, s0) + constellation_edge(cel_dir, s1, s3);
	}
	// IV - The Empty Hearth
	if ((u_constellation_mask & 8) != 0) {
		vec3 s0 = vec3(-0.18, 0.88, -0.44);
		vec3 s1 = vec3(0.02, 0.94, -0.34);
		vec3 s2 = vec3(0.19, 0.86, -0.47);
		vec3 s3 = vec3(0.08, 0.76, -0.64);
		vec3 s4 = vec3(-0.11, 0.76, -0.64);
		acc += constellation_star(cel_dir, s0) + constellation_star(cel_dir, s1) + constellation_star(cel_dir, s2) + constellation_star(cel_dir, s3) + constellation_star(cel_dir, s4);
		acc += constellation_edge(cel_dir, s0, s1) + constellation_edge(cel_dir, s1, s2) + constellation_edge(cel_dir, s2, s3) + constellation_edge(cel_dir, s3, s4) + constellation_edge(cel_dir, s4, s0);
	}
	// V - The Crossing
	if ((u_constellation_mask & 16) != 0) {
		vec3 s0 = vec3(0.56, 0.58, -0.59);
		vec3 s1 = vec3(0.47, 0.75, -0.46);
		vec3 s2 = vec3(0.32, 0.84, -0.43);
		vec3 s3 = vec3(0.60, 0.72, -0.34);
		vec3 s4 = vec3(0.44, 0.62, -0.65);
		acc += constellation_star(cel_dir, s0) + constellation_star(cel_dir, s1) + constellation_star(cel_dir, s2) + constellation_star(cel_dir, s3) + constellation_star(cel_dir, s4);
		acc += constellation_edge(cel_dir, s0, s1) + constellation_edge(cel_dir, s1, s2) + constellation_edge(cel_dir, s3, s1) + constellation_edge(cel_dir, s1, s4);
	}
	// VI - The Fall
	if ((u_constellation_mask & 32) != 0) {
		vec3 s0 = vec3(-0.34, 0.90, 0.27);
		vec3 s1 = vec3(-0.18, 0.85, 0.49);
		vec3 s2 = vec3(0.02, 0.77, 0.64);
		vec3 s3 = vec3(0.16, 0.63, 0.76);
		vec3 s4 = vec3(-0.08, 0.68, 0.73);
		acc += constellation_star(cel_dir, s0) + constellation_star(cel_dir, s1) + constellation_star(cel_dir, s2) + constellation_star(cel_dir, s3) + constellation_star(cel_dir, s4);
		acc += constellation_edge(cel_dir, s0, s1) + constellation_edge(cel_dir, s1, s2) + constellation_edge(cel_dir, s2, s3) + constellation_edge(cel_dir, s2, s4);
	}
	// VII - The Hearth
	if ((u_constellation_mask & 64) != 0) {
		vec3 s0 = vec3(-0.12, 0.92, -0.02);
		vec3 s1 = vec3(0.02, 0.98, 0.08);
		vec3 s2 = vec3(0.14, 0.91, -0.04);
		vec3 s3 = vec3(0.01, 0.86, -0.18);
		acc += constellation_star(cel_dir, s0) + constellation_star(cel_dir, s1) + constellation_star(cel_dir, s2) + constellation_star(cel_dir, s3);
		acc += constellation_edge(cel_dir, s0, s1) + constellation_edge(cel_dir, s1, s2) + constellation_edge(cel_dir, s2, s3) + constellation_edge(cel_dir, s3, s0);
	}

	vec3 silver_blue = mix(vec3(0.76, 0.86, 1.0), vec3(0.95, 0.98, 1.0), u_stargaze_focus);
	return silver_blue * acc * intensity;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = clamp(dir.y, -1.0, 1.0);
	float night = compute_night_factor(u_time_of_day);
	float twilight = smoothstep(0.05, 0.95, 1.0 - abs(night * 2.0 - 1.0));

	// Base sky gradients (deep obsidian-indigo night, slate twilight, bleak ash day)
	vec3 night_zenith = vec3(0.012, 0.020, 0.042);
	vec3 night_horizon = vec3(0.048, 0.068, 0.112);

	vec3 day_zenith = vec3(0.24, 0.28, 0.33);
	vec3 day_horizon = vec3(0.42, 0.46, 0.50);

	vec3 twilight_zenith = vec3(0.10, 0.12, 0.20);
	vec3 twilight_horizon = mix(vec3(0.27, 0.26, 0.34), vec3(0.56, 0.36, 0.22), u_horizon_warmth);

	vec3 zenith = mix(day_zenith, night_zenith, night);
	vec3 horizon = mix(day_horizon, night_horizon, night);
	zenith = mix(zenith, twilight_zenith, twilight * 0.72);
	horizon = mix(horizon, twilight_horizon, twilight * 0.82);

	float h_curve = pow(1.0 - clamp(up, 0.0, 1.0), 3.1);
	vec3 col = mix(zenith, horizon, h_curve);

	// Subdued sun disc & veiled northern glow during day/twilight
	float sun_angle = (u_time_of_day - 0.25) * 2.0 * PI_VAL;
	vec3 sun_dir = normalize(vec3(cos(sun_angle) * 0.65, sin(sun_angle), -0.45));
	float sun_dot = max(dot(dir, sun_dir), 0.0);
	float day_mask = 1.0 - night;
	float veiled_sun = smoothstep(0.9965, 0.9994, sun_dot) * day_mask * 1.15;
	float sun_halo = pow(sun_dot, 22.0) * day_mask * 0.28;
	vec3 sun_col = mix(vec3(0.84, 0.86, 0.88), vec3(0.98, 0.72, 0.42), u_horizon_warmth * twilight);
	col += sun_col * (veiled_sun + sun_halo);

	// Extra horizon dawn warmth exclusively when Region 7 enables u_horizon_warmth
	if (u_horizon_warmth > 0.001) {
		float east_glow = pow(max(dot(dir, normalize(vec3(0.7, 0.08, -0.7))), 0.0), 4.0);
		float band = smoothstep(0.32, 0.0, abs(up - 0.04));
		col += vec3(0.68, 0.38, 0.16) * east_glow * band * u_horizon_warmth * 0.55;
	}

	// Celestial sphere: Milky Way + 3-octave starfield + 7 unlockable constellations
	if (up > -0.05) {
		vec3 pole_axis = normalize(vec3(0.28, 0.88, -0.38));
		vec3 cel_dir = normalize(rotate_axis(dir, pole_axis, u_star_rotation));
		float horizon_fade = smoothstep(-0.02, 0.14, up);
		float stargaze_boost = mix(1.0, 2.0, u_stargaze_focus);
		float star_visibility = clamp(night * 1.15 + twilight * 0.48 + u_stargaze_focus * 0.30 * night, 0.0, 1.65) * horizon_fade;

		// Tilted Milky Way band with dark dust rift
		vec3 mw_normal = normalize(vec3(0.62, 0.36, 0.70));
		float mw_dist = abs(dot(cel_dir, mw_normal));
		float mw_band = exp(-mw_dist * mw_dist * 14.0);
		float mw_noise = fbm3d(cel_dir * 6.5);
		float mw_rift = smoothstep(0.42, 0.72, fbm3d(cel_dir * 11.0 + vec3(4.1, -2.3, 1.5)));
		vec3 mw_col = mix(vec3(0.14, 0.20, 0.34), vec3(0.38, 0.48, 0.68), mw_noise);
		float mw_intensity = mw_band * (0.45 + 0.95 * mw_noise) * (1.0 - mw_rift * 0.48) * stargaze_boost;
		col += mw_col * mw_intensity * star_visibility * 1.75;

		// Multi-layer starfield (sized cleanly for 1080p/1440p visibility + subtle AgX bloom)
		float star_gain = star_visibility * mix(1.0, 1.55, u_stargaze_focus);
		col += star_layer(cel_dir, 26.0, 0.88, 3.0 * star_gain, 1.5);
		col += star_layer(cel_dir, 52.0, 0.84, 2.1 * star_gain, 2.2);
		col += star_layer(cel_dir, 84.0, 0.80, 1.35 * (1.0 + mw_band * 1.8) * star_gain, 3.0);

		// Unlockable constellations
		float c_vis = mix(0.85, 1.95, u_stargaze_focus) * clamp(night + twilight * 0.45, 0.0, 1.0) * horizon_fade;
		col += eval_constellations(cel_dir, c_vis);
	}

	// Subtle drifting low-horizon clouds blending smoothly into fog tint
	if (up > 0.005) {
		vec2 cloud_uv = dir.xz / (up + 0.18) * 1.35 + vec2(TIME * 0.004, TIME * 0.002);
		float c_noise = fbm3d(vec3(cloud_uv, TIME * 0.006));
		float c_mask = smoothstep(0.46, 0.80, c_noise) * smoothstep(0.0, 0.09, up) * smoothstep(0.50, 0.14, up);
		float cloud_alpha = c_mask * mix(0.42, 0.22, night) * mix(1.0, 0.45, u_stargaze_focus);
		vec3 cloud_col = mix(u_fog_tint * 1.05, vec3(0.06, 0.08, 0.12), night * 0.8);
		col = mix(col, cloud_col, cloud_alpha);
	}

	// Blend horizon seam and lower hemisphere cleanly into fog tint
	float ground_blend = smoothstep(0.03, -0.06, up);
	vec3 ground_col = mix(u_fog_tint * 0.52, vec3(0.015, 0.020, 0.030), night * 0.85);
	col = mix(col, ground_col, ground_blend);

	COLOR = max(col, vec3(0.0));
}
