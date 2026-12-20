shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.05, 0.12, 0.25);
uniform vec3 sky_horizon_color : source_color = vec3(0.55, 0.72, 0.85);
uniform vec3 ground_color : source_color = vec3(0.32, 0.44, 0.56);
uniform vec3 sun_color : source_color = vec3(1.0, 0.86, 0.65);
uniform float storm_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float aurora_intensity : hint_range(0.0, 1.0) = 0.65;
uniform float star_intensity : hint_range(0.0, 1.0) = 0.4;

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

	// Base sky gradient
	float horizon_mix = pow(1.0 - max(elev, 0.0), 2.6);
	vec3 col = mix(sky_top_color, sky_horizon_color, horizon_mix);
	if (elev < 0.0) {
		col = mix(sky_horizon_color, ground_color, clamp(-elev * 3.5, 0.0, 1.0));
	}

	// Polar sun & soft halo
	if (LIGHT0_ENABLED && elev > -0.1) {
		float sun_dot = max(dot(dir, LIGHT0_DIRECTION), 0.0);
		float sun_disc = smoothstep(0.9991, 0.9996, sun_dot);
		float sun_halo = pow(sun_dot, 24.0) * 0.45 + pow(sun_dot, 4.0) * 0.16;
		float clear_vis = 1.0 - storm_intensity * 0.88;
		col += sun_color * (sun_halo + sun_disc * 2.2) * clear_vis;
	}

	// Crisp polar stars
	if (elev > 0.08 && star_intensity > 0.01) {
		vec2 star_uv = dir.xz / (elev + 0.15) * 95.0;
		float s = hash21(floor(star_uv));
		float star = smoothstep(0.994, 0.999, s);
		float twinkle = 0.7 + 0.3 * sin(TIME * 2.5 + s * 60.0);
		col += vec3(0.85, 0.94, 1.0) * star * twinkle * smoothstep(0.08, 0.45, elev) * star_intensity * (1.0 - storm_intensity);
	}

	// Procedural Aurora Borealis curtains!
	if (elev > 0.04 && aurora_intensity > 0.01) {
		vec2 auv = dir.xz / (elev + 0.28);
		float t = TIME * 0.08;
		float wave1 = sin(auv.x * 1.4 + t * 1.8 + fbm(auv * 0.65 + t) * 2.6);
		float ribbon1 = exp(-abs(auv.y * 0.9 - wave1 * 0.55) * 3.2);
		float curtain1 = fbm(vec2(auv.x * 3.5 + t * 2.0, elev * 4.0 - t));

		float wave2 = cos(auv.x * 0.95 - t * 1.2 + fbm(auv * 0.5 - t) * 2.2);
		float ribbon2 = exp(-abs(auv.y * 0.75 + 0.65 - wave2 * 0.6) * 2.8);
		float curtain2 = fbm(vec2(auv.x * 2.8 - t * 1.6, elev * 3.5));

		float aur_mask = smoothstep(0.04, 0.22, elev) * smoothstep(0.92, 0.35, elev);
		vec3 green_col = vec3(0.12, 0.95, 0.62);
		vec3 teal_col = vec3(0.18, 0.65, 0.95);
		vec3 violet_col = vec3(0.58, 0.25, 0.88);

		vec3 aur1 = mix(green_col, teal_col, clamp(elev * 1.8, 0.0, 1.0)) * ribbon1 * (0.45 + 0.9 * curtain1);
		vec3 aur2 = mix(teal_col, violet_col, clamp(elev * 1.6, 0.0, 1.0)) * ribbon2 * (0.35 + 0.8 * curtain2);
		col += (aur1 + aur2 * 0.7) * aur_mask * aurora_intensity * (1.0 - storm_intensity * 0.85) * 0.75;
	}

	// High wispy clouds + blizzard whiteout overcast
	if (elev > -0.05) {
		vec2 cuv = dir.xz / (max(elev, 0.06) + 0.22) * 1.1;
		float clouds = fbm(cuv + vec2(TIME * 0.03, TIME * 0.015));
		float cloud_mask = smoothstep(0.38, 0.78, clouds) * smoothstep(-0.02, 0.2, elev);
		vec3 cloud_col = mix(vec3(0.75, 0.84, 0.92), vec3(0.58, 0.66, 0.75), storm_intensity);
		col = mix(col, cloud_col, cloud_mask * (0.28 + 0.45 * storm_intensity));
	}

	// Severe blizzard whiteout tint
	vec3 blizzard_col = vec3(0.62, 0.71, 0.80);
	col = mix(col, blizzard_col, storm_intensity * 0.72);

	COLOR = col;
}
