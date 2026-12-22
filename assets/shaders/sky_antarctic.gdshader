shader_type sky;

uniform vec3 sky_top_color : source_color = vec3(0.008, 0.014, 0.038);
uniform vec3 sky_horizon_color : source_color = vec3(0.045, 0.088, 0.145);
uniform vec3 ground_color : source_color = vec3(0.015, 0.028, 0.052);
uniform vec3 sun_color : source_color = vec3(1.0, 0.93, 0.80);
uniform vec3 moon_color : source_color = vec3(0.72, 0.85, 1.0);
uniform vec3 twilight_color : source_color = vec3(0.95, 0.46, 0.24);
uniform float day_factor : hint_range(0.0, 1.0) = 0.0;
uniform float twilight_factor : hint_range(0.0, 1.0) = 0.0;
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
	float clear_vis = 1.0 - storm_intensity * 0.85;

	// Dynamic Polar Day / Twilight / Night Sky Gradient
	float horizon_mix = pow(1.0 - max(elev, 0.0), mix(3.1, 2.2, day_factor));
	vec3 col = mix(sky_top_color, sky_horizon_color, horizon_mix);
	if (elev < 0.0) {
		col = mix(sky_horizon_color, ground_color, clamp(-elev * 3.8, 0.0, 1.0));
	}

	// Sunrise / Sunset Antarctic Golden-Amber Alpenglow along horizon
	if (twilight_factor > 0.01 && elev > -0.06) {
		vec2 d_xz = dir.xz / max(length(dir.xz), 0.0001);
		vec2 l_xz = LIGHT0_DIRECTION.xz / max(length(LIGHT0_DIRECTION.xz), 0.0001);
		float sun_az_bias = LIGHT0_ENABLED ? (0.45 + 0.55 * max(dot(d_xz, l_xz), 0.0)) : 0.65;
		float band = pow(1.0 - clamp(abs(elev) * 2.2, 0.0, 1.0), 2.4);
		col += twilight_color * band * twilight_factor * sun_az_bias * (1.0 - storm_intensity * 0.72) * 0.68;
	}

	// Celestial Disc: Bright Polar Sun by Day, Eerie Full Polar Moon by Night!
	if (LIGHT0_ENABLED && elev > -0.08) {
		float cel_dot = max(dot(dir, LIGHT0_DIRECTION), 0.0);
		// Daytime Sun
		if (day_factor > 0.02) {
			float sun_disc = smoothstep(0.9990, 0.9996, cel_dot);
			float sun_glow = pow(cel_dot, 36.0) * 0.55 + pow(cel_dot, 5.0) * 0.16;
			vec3 s_col = mix(twilight_color, sun_color, clamp(day_factor * 1.15, 0.0, 1.0));
			col += s_col * (sun_glow + sun_disc * 2.8) * day_factor * clear_vis;
		}
		// Nighttime Polar Moon
		float night_w = 1.0 - day_factor;
		if (night_w > 0.02) {
			float moon_disc = smoothstep(0.99935, 0.99972, cel_dot);
			float moon_halo = pow(cel_dot, 55.0) * 0.42 + pow(cel_dot, 8.0) * 0.14;
			float crater = 0.85 + 0.15 * noise2(dir.xy * 65.0);
			col += moon_color * (moon_halo + moon_disc * 1.9 * crater) * night_w * clear_vis;
		}
	}

	// Crisp Polar Night Stars (fade out cleanly at dawn!)
	float star_vis = star_intensity * (1.0 - smoothstep(0.08, 0.48, day_factor)) * (1.0 - storm_intensity * 0.95);
	if (elev > 0.04 && star_vis > 0.01) {
		vec2 star_uv = dir.xz / (elev + 0.18) * 115.0;
		float s = hash21(floor(star_uv));
		float star = smoothstep(0.991, 0.9985, s);
		float twinkle = 0.62 + 0.38 * sin(TIME * 2.2 + s * 80.0);
		vec3 star_tint = mix(vec3(0.75, 0.88, 1.0), vec3(1.0, 0.95, 0.85), fract(s * 17.3));
		col += star_tint * star * twinkle * smoothstep(0.04, 0.35, elev) * star_vis;
	}

	// Ethereal Aurora Borealis curtains shimmering in emerald, ice-teal & phantom violet (Night & Twilight!)
	float aurora_vis = aurora_intensity * (1.0 - smoothstep(0.12, 0.62, day_factor)) * (1.0 - storm_intensity * 0.88);
	if (elev > 0.05 && aurora_vis > 0.01) {
		vec2 auv = dir.xz / (elev + 0.26);
		float t = TIME * 0.065;
		float wave1 = sin(auv.x * 1.35 + t * 1.6 + fbm(auv * 0.6 + t) * 2.8);
		float ribbon1 = exp(-abs(auv.y * 0.85 - wave1 * 0.55) * 3.4);
		float curtain1 = fbm(vec2(auv.x * 3.8 + t * 1.9, elev * 4.5 - t));

		float wave2 = cos(auv.x * 0.90 - t * 1.1 + fbm(auv * 0.52 - t) * 2.4);
		float ribbon2 = exp(-abs(auv.y * 0.72 + 0.70 - wave2 * 0.62) * 3.0);
		float curtain2 = fbm(vec2(auv.x * 2.9 - t * 1.4, elev * 3.8));

		float aur_mask = smoothstep(0.03, 0.16, elev) * smoothstep(0.92, 0.28, elev);
		vec3 ghost_green = vec3(0.08, 0.95, 0.64);
		vec3 abyss_teal = vec3(0.10, 0.58, 0.88);
		vec3 phantom_violet = vec3(0.52, 0.20, 0.82);

		vec3 aur1 = mix(ghost_green, abyss_teal, clamp(elev * 1.6, 0.0, 1.0)) * ribbon1 * (0.35 + 0.80 * curtain1);
		vec3 aur2 = mix(abyss_teal, phantom_violet, clamp(elev * 1.4, 0.0, 1.0)) * ribbon2 * (0.30 + 0.72 * curtain2);
		vec3 aur_total = (aur1 + aur2 * 0.78) * aur_mask * aurora_vis * 0.64;
		col += clamp(aur_total, vec3(0.0), vec3(0.75));
	}

	// Dynamic Polar Clouds (Sunlit white/gold during Day/Twilight, Dark brooding slate at Night)
	if (elev > -0.04) {
		vec2 cuv = dir.xz / (max(elev, 0.06) + 0.22) * 1.15;
		float clouds = fbm(cuv + vec2(TIME * 0.028, TIME * 0.014));
		float cloud_mask = smoothstep(mix(0.46, 0.34, storm_intensity), 0.78, clouds) * smoothstep(-0.02, 0.22, elev);
		vec3 night_cloud = mix(vec3(0.05, 0.09, 0.15), vec3(0.08, 0.11, 0.16), storm_intensity);
		vec3 day_cloud = mix(vec3(0.74, 0.82, 0.92), vec3(0.44, 0.54, 0.66), storm_intensity);
		vec3 cloud_col = mix(night_cloud, day_cloud, day_factor);
		cloud_col = mix(cloud_col, mix(twilight_color, vec3(0.96, 0.76, 0.62), 0.45), twilight_factor * 0.55 * (1.0 - storm_intensity * 0.6));
		col = mix(col, cloud_col, cloud_mask * (0.36 + 0.52 * storm_intensity));
	}

	// Storm Snow-Haze (Stormy Steel-Blue Whiteout during Day Blizzards, Pitch-Dark Haze during Night Blizzards!)
	vec3 dark_blizzard = vec3(0.05, 0.08, 0.13);
	vec3 day_blizzard = vec3(0.42, 0.52, 0.64);
	vec3 storm_haze = mix(dark_blizzard, day_blizzard, day_factor);
	col = mix(col, storm_haze, storm_intensity * 0.82);

	COLOR = col;
}
