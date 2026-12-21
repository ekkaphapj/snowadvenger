shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.008, 0.014, 0.038);
uniform vec3 sky_horizon_color : source_color = vec3(0.045, 0.088, 0.145);
uniform vec3 ground_color : source_color = vec3(0.015, 0.028, 0.052);
uniform vec3 moon_color : source_color = vec3(0.72, 0.85, 1.0);
uniform float storm_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float aurora_intensity : hint_range(0.0, 1.0) = 0.85;
uniform float star_intensity : hint_range(0.0, 1.0) = 0.95;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise2(p);
		p = p * 2.05 + vec2(17.1, 31.7);
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float elev = clamp(dir.y, -1.0, 1.0);

	// Deep haunting polar night gradient
	float horizon_mix = pow(1.0 - max(elev, 0.0), 3.1);
	vec3 col = mix(sky_top_color, sky_horizon_color, horizon_mix);
	if (elev < 0.0) {
		col = mix(sky_horizon_color, ground_color, clamp(-elev * 3.8, 0.0, 1.0));
	}

	// Pale eerie full polar moon with ghostly icy mist halo
	if (LIGHT0_ENABLED && elev > -0.08) {
		float moon_dot = max(dot(dir, LIGHT0_DIRECTION), 0.0);
		float moon_disc = smoothstep(0.99935, 0.99972, moon_dot);
		float moon_halo = pow(moon_dot, 55.0) * 0.42 + pow(moon_dot, 8.0) * 0.14;
		float clear_vis = 1.0 - storm_intensity * 0.85;
		// Subtle moon crater mottling
		float crater = 0.85 + 0.15 * noise2(dir.xy * 65.0);
		col += moon_color * (moon_halo + moon_disc * 1.9 * crater) * clear_vis;
	}

	// Dense crisp polar night stars
	if (elev > 0.04 && star_intensity > 0.01) {
		vec2 star_uv = dir.xz / (elev + 0.18) * 115.0;
		float s = hash21(floor(star_uv));
		float star = smoothstep(0.991, 0.9985, s);
		float twinkle = 0.62 + 0.38 * sin(TIME * 2.2 + s * 80.0);
		vec3 star_tint = mix(vec3(0.75, 0.88, 1.0), vec3(1.0, 0.95, 0.85), fract(s * 17.3));
		col += star_tint * star * twinkle * smoothstep(0.04, 0.35, elev) * star_intensity * (1.0 - storm_intensity * 0.95);
	}

	// Ethereal, mysterious Aurora Borealis curtains shimmering in emerald, ice-teal & phantom violet!
	if (elev > 0.05 && aurora_intensity > 0.01) {
		vec2 auv = dir.xz / (elev + 0.26);
		float t = TIME * 0.065;
		float wave1 = sin(auv.x * 1.35 + t * 1.6 + fbm(auv * 0.6 + t) * 2.8);
		float ribbon1 = exp(-abs(auv.y * 0.85 - wave1 * 0.55) * 3.4);
		float curtain1 = fbm(vec2(auv.x * 3.8 + t * 1.9, elev * 4.5 - t));

		float wave2 = cos(auv.x * 0.90 - t * 1.1 + fbm(auv * 0.52 - t) * 2.4);
		float ribbon2 = exp(-abs(auv.y * 0.72 + 0.70 - wave2 * 0.62) * 3.0);
		float curtain2 = fbm(vec2(auv.x * 2.9 - t * 1.4, elev * 3.8));

		float aur_mask = smoothstep(0.03, 0.16, elev) * smoothstep(0.92, 0.28, elev);
		vec3 ghost_green = vec3(0.08, 0.92, 0.62);
		vec3 abyss_teal = vec3(0.10, 0.55, 0.85);
		vec3 phantom_violet = vec3(0.48, 0.18, 0.78);

		vec3 aur1 = mix(ghost_green, abyss_teal, clamp(elev * 1.6, 0.0, 1.0)) * ribbon1 * (0.35 + 0.80 * curtain1);
		vec3 aur2 = mix(abyss_teal, phantom_violet, clamp(elev * 1.4, 0.0, 1.0)) * ribbon2 * (0.30 + 0.72 * curtain2);
		vec3 aur_total = (aur1 + aur2 * 0.75) * aur_mask * aurora_intensity * (1.0 - storm_intensity * 0.88) * 0.58;
		col += clamp(aur_total, vec3(0.0), vec3(0.68));
	}

	// Dark ominous drifting polar night clouds
	if (elev > -0.04) {
		vec2 cuv = dir.xz / (max(elev, 0.06) + 0.22) * 1.15;
		float clouds = fbm(cuv + vec2(TIME * 0.028, TIME * 0.014));
		float cloud_mask = smoothstep(0.40, 0.78, clouds) * smoothstep(-0.02, 0.22, elev);
		vec3 cloud_col = mix(vec3(0.05, 0.09, 0.15), vec3(0.08, 0.11, 0.16), storm_intensity);
		col = mix(col, cloud_col, cloud_mask * (0.45 + 0.45 * storm_intensity));
	}

	// Pitch-dark stormy snow-haze during Midnight Blizzards
	vec3 dark_blizzard = vec3(0.05, 0.08, 0.13);
	col = mix(col, dark_blizzard, storm_intensity * 0.78);

	COLOR = col;
}
