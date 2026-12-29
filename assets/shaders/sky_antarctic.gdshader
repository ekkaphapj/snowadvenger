shader_type sky;

uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable;
// Global uniforms on purpose: a change to one of the sky's own parameters, or any use of TIME, makes
// the engine redraw the whole reflection map. AntarcticWorld asks for that only when the light has moved.
global uniform float sky_time;
global uniform vec3 sky_top_color;
global uniform vec3 sky_horizon_color;
global uniform vec3 sky_ground_color;
global uniform vec4 sky_state; // day, twilight, storm, aurora
uniform float refresh = 0.0; // set to redraw the reflection map
uniform int aurora_steps = 14;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float ign(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

void sky() {
	float day_factor = sky_state.x;
	float twilight_factor = sky_state.y;
	float storm_intensity = sky_state.z;
	float aurora_intensity = sky_state.w;
	vec3 dir = EYEDIR;
	float up = max(dir.y, 0.0);
	float clear_sky = 1.0 - storm_intensity;
	float night = 1.0 - day_factor;
	float sd = LIGHT0_ENABLED ? max(dot(dir, LIGHT0_DIRECTION), 0.0) : 0.0;

	vec3 col = mix(sky_top_color, sky_horizon_color, exp(-up * mix(4.2, 3.7, day_factor)));
	// Low sun: warm band on the sun side, pink-violet opposite.
	float band = exp(-up * 7.0) * twilight_factor * clear_sky;
	col += (vec3(1.0, 0.42, 0.14) * pow(sd, 3.0) * 0.95 + vec3(0.42, 0.20, 0.30) * (1.0 - sd) * 0.45) * band;

	if (!AT_CUBEMAP_PASS) {
		// Sun or moon.
		vec3 sun_c = mix(vec3(1.0, 0.55, 0.25), vec3(1.0, 0.94, 0.82), smoothstep(0.35, 1.0, day_factor));
		col += sun_c * (pow(sd, 6.0) * 0.10 + pow(sd, 60.0) * 0.30 + pow(sd, 900.0) * 1.2 + smoothstep(0.99955, 0.99975, sd) * 6.0) * day_factor * clear_sky;
		// 22-degree ice halo, common in polar air.
		col += sun_c * exp(-pow((sd - 0.927) * 160.0, 2.0)) * 0.10 * day_factor * clear_sky;
		if (night > 0.02) {
			float crater = sd > 0.999 ? (0.72 + 0.28 * texture(fx_noise, dir.xy * 9.0).r) : 1.0;
			col += vec3(0.75, 0.85, 1.0) * (pow(sd, 24.0) * 0.06 + pow(sd, 500.0) * 0.22 + smoothstep(0.99970, 0.99982, sd) * 1.6 * crater) * night * clear_sky;
		}

		// Stars on a cube-face grid, so they stay round everywhere.
		float star_vis = (1.0 - smoothstep(0.05, 0.45, day_factor)) * clear_sky;
		if (star_vis > 0.01 && dir.y > 0.0) {
			vec3 a = abs(dir);
			vec2 f = a.y > max(a.x, a.z) ? dir.xz / a.y : (a.x > a.z ? dir.zy / a.x : dir.xy / a.z);
			for (int i = 0; i < 2; i++) {
				vec2 g = f * (i == 0 ? 60.0 : 130.0) + float(i) * 7.3;
				vec2 id = floor(g);
				float h = hash21(id);
				if (h > 0.80) {
					vec2 c = vec2(hash21(id + 3.1), hash21(id + 8.7)) * 0.6 + 0.2;
					float d = length(fract(g) - c);
					float mag = pow((h - 0.80) * 5.0, 5.0);
					float tw = 0.75 + 0.25 * sin(sky_time * 2.0 + h * 90.0);
					col += mix(vec3(0.7, 0.82, 1.0), vec3(1.0, 0.86, 0.7), fract(h * 57.0)) * smoothstep(0.17, 0.0, d) * (0.10 + 1.5 * mag) * tw * star_vis * smoothstep(0.0, 0.18, dir.y);
				}
			}
			float mw = exp(-pow(dot(dir, normalize(vec3(0.75, 0.35, 0.55))) * 3.4, 2.0));
			if (mw > 0.01) {
				col += vec3(0.16, 0.19, 0.30) * mw * pow(texture(fx_noise, dir.xz * 0.6 + dir.y * 0.3).r, 2.0) * 0.55 * star_vis;
			}
		}

		// Aurora: march up through a thin curtain so vertical rays form naturally.
		float av = aurora_intensity * (1.0 - smoothstep(0.10, 0.5, day_factor)) * clear_sky;
		if (av > 0.01 && dir.y > 0.03) {
			vec3 acc = vec3(0.0);
			float inv_steps = 1.0 / float(aurora_steps);
			float jitter = ign(FRAGCOORD.xy) * inv_steps;
			vec2 base_p = dir.xz / (dir.y + 0.12);
			for (int i = 0; i < aurora_steps; i++) {
				float t = float(i) * inv_steps + jitter;
				vec2 p = base_p * (0.55 + t * 0.32);
				vec2 warp = textureLod(fx_noise, p * 0.05 + sky_time * 0.0016, 2.0).rb - 0.5;
				float curtain = textureLod(fx_noise, p * vec2(0.050, 0.120) + warp * 0.20 + vec2(sky_time * 0.0022, 0.17), 1.0).b;
				curtain = smoothstep(0.74, 0.97, curtain) * 0.7;
				// Two folded arcs that are always up, one ahead along the route and one behind it.
				float fold = sin(p.x * 1.1 + sky_time * 0.035) * 0.28 + (warp.x + warp.y * 0.6) * 1.5;
				float d1 = abs(p.y + 1.45 + fold);
				float d2 = abs(p.y - 1.75 + fold * 1.3);
				curtain += exp(-d1 * d1 * 38.0) * 0.95 + exp(-d2 * d2 * 26.0) * 0.8;
				if (curtain > 0.005) {
					float rays = 0.25 + 1.3 * pow(textureLod(fx_noise, p * 0.55 + warp, 0.0).r, 1.5);
					vec3 c = mix(vec3(0.10, 1.0, 0.45), vec3(0.45, 0.18, 0.95), smoothstep(0.15, 1.0, t));
					acc += c * curtain * rays * exp(-t * 2.6) * smoothstep(0.0, 0.08, t);
				}
			}
			col += acc * inv_steps * 4.6 * av * smoothstep(0.03, 0.22, dir.y);
		}
	}

	// High, wind-drawn cirrus and a low cloud deck in bad weather.
	if (dir.y > 0.0) {
		vec2 cuv = dir.xz / (dir.y + 0.16);
		float c1 = texture(fx_noise, cuv * vec2(0.055, 0.15) + vec2(sky_time * 0.0009, 0.0)).r;
		float c2 = texture(fx_noise, cuv * vec2(0.17, 0.33) + c1 * 0.12 + vec2(sky_time * 0.0018, 0.3)).r;
		float cloud = smoothstep(mix(0.50, 0.20, storm_intensity), 0.88, c1 * 0.68 + c2 * 0.42) * smoothstep(0.0, 0.16, dir.y);
		vec3 lit = mix(vec3(0.05, 0.08, 0.13), vec3(0.95, 0.97, 1.0), day_factor);
		lit = mix(lit, vec3(1.0, 0.56, 0.38), twilight_factor * 0.7 * clear_sky);
		lit += vec3(1.0, 0.85, 0.65) * pow(sd, 10.0) * 0.5 * max(day_factor, twilight_factor);
		col = mix(col, lit, cloud * mix(0.62, 0.9, storm_intensity));
		// A bank of low grey cloud over the frozen sea, out to the west.
		if (dir.x < 0.10 && dir.y > 0.045 && dir.y < 0.36 && clear_sky > 0.02) {
			float n1 = texture(fx_noise, vec2(dir.x * 0.32 + dir.z * 0.27, dir.y * 1.5) + vec2(sky_time * 0.0004, 0.6)).r;
			float n2 = texture(fx_noise, vec2(dir.z * 1.1 - dir.x * 0.4, dir.y * 3.6)).b;
			float bank = smoothstep(0.34, 0.60, n1 * 0.75 + n2 * 0.30) * smoothstep(0.045, 0.10, dir.y) * (1.0 - smoothstep(0.16, 0.36, dir.y)) * smoothstep(0.10, -0.75, dir.x);
			vec3 grey = mix(vec3(0.035, 0.05, 0.08), mix(vec3(0.66, 0.73, 0.82), vec3(0.90, 0.93, 0.96), smoothstep(0.35, 0.75, n2 + dir.y)), day_factor);
			col = mix(col, mix(grey, lit, twilight_factor * 0.4), bank * 0.82 * clear_sky);
		}
	} else {
		col = mix(sky_horizon_color, sky_ground_color, clamp(-dir.y * 4.0, 0.0, 1.0));
	}

	vec3 haze = mix(vec3(0.045, 0.065, 0.10), vec3(0.66, 0.73, 0.82), day_factor);
	COLOR = mix(col, haze, storm_intensity * 0.88);
}
