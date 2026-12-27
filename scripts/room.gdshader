shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Walls, floors and ceilings of the buildings: panels, tiles, skirting, dirt and soft darkening in the corners,
// all worked out from the position in the room, so one material covers a whole building.

uniform int part = 0; // 0 wall, 1 floor, 2 ceiling
uniform bool own_space = false; // for a vehicle: measured in its own space, whichever way it leans
uniform bool station = false; // the research centre: orange corridors, pale bedrooms
uniform vec3 origin;
uniform vec2 levels = vec2(0.3, 3.7); // height of both floors above the origin
uniform float tall = 3.1;
uniform vec3 upper : source_color = vec3(0.86, 0.87, 0.84);
uniform vec3 lower : source_color = vec3(0.45, 0.56, 0.58);
uniform vec3 stripe : source_color = vec3(0.80, 0.38, 0.12);
uniform float dirt : hint_range(0.0, 1.0) = 0.0;
uniform float cell = 0.6;
uniform float gloss = 0.4;
uniform sampler2D grime : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - origin;
	ln = abs((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (own_space) {
		lp = VERTEX;
		ln = abs(NORMAL);
	}
}

float seam(float x, float every, float w) {
	float f = abs(fract(x / every + 0.5) - 0.5) * every;
	float aa = max(fwidth(x), 0.0005);
	return (1.0 - smoothstep(w, w + aa, f)) * clamp(w * 2.5 / aa, 0.0, 1.0);
}

void fragment() {
	vec3 col;
	float rough = 0.85;
	float ao = 1.0;
	if (part == 0) {
		float h = lp.y - (lp.y > levels.y - 0.12 ? levels.y : levels.x);
		float u = ln.x > ln.z ? lp.z : lp.x;
		vec3 g = texture(grime, vec2(u, h) * 0.23).rgb;
		vec3 g2 = texture(grime, vec2(u * 0.61 + 0.3, h * 0.17)).rgb;
		float low = 1.0 - smoothstep(1.02, 1.03, h);
		col = mix(upper, lower, low);
		col = mix(col, stripe, step(1.03, h) * step(h, 1.09));
		col *= 1.0 - 0.28 * seam(u, 1.22, 0.006);
		col = mix(col, vec3(0.13, 0.14, 0.15), step(h, 0.11)); // skirting
		rough = mix(0.82, 0.5, low);
		col *= 0.94 + 0.12 * g.b;
		if (station) {
			bool hall = (abs(lp.z) < 1.46) || (lp.x < -4.05 && lp.z > 1.2);
			bool bedroom = lp.y > levels.y - 0.1 && lp.z > 1.55 && lp.x > -3.95;
			if (hall) {
				// orange panels, blue uprights between steel strips
				float at = ln.x > ln.z ? u - 0.62 : (lp.z > 0.0 ? u - 0.85 : u - 1.25);
				float every = ln.x > ln.z ? 2.6 : (lp.z > 0.0 ? 3.3 : 2.5);
				float d = abs(fract(at / every + 0.5) - 0.5) * every;
				float aa = max(fwidth(u), 0.0005);
				col = vec3(0.88, 0.335, 0.035) * (0.93 + 0.14 * g.b) * (1.0 - 0.35 * seam(at + 0.62, 1.25, 0.004)) * (1.0 - 0.25 * seam(h - 2.28, 40.0, 0.004));
				col = mix(col, vec3(0.62, 0.65, 0.68), 1.0 - smoothstep(0.125, 0.125 + aa, d));
				col = mix(col, vec3(0.035, 0.12, 0.36), 1.0 - smoothstep(0.105, 0.105 + aa, d));
				col = mix(col, vec3(0.55, 0.57, 0.58), step(h, 0.10));
				rough = 0.42;
			} else if (bedroom) {
				col = vec3(0.74, 0.725, 0.70) * (0.96 + 0.07 * g.b) * (1.0 - 0.20 * seam(u + 0.3, 1.45, 0.004));
				if (ln.z > ln.x && lp.z < 1.7) {
					col = mix(col, vec3(0.03, 0.16, 0.50), step(abs(lp.x - (lp.x > 3.0 ? 7.28 : 0.28)), 0.055));
				}
				col = mix(col, vec3(0.50, 0.49, 0.47), step(h, 0.08));
				rough = 0.6;
			}
		}
		// dirt: runs down from the ceiling, creeps up from the floor, damp patches
		float run = smoothstep(0.62, 1.02, g2.g + 0.30 * smoothstep(1.0, tall, h)) * smoothstep(0.46, 0.68, g2.r);
		float damp = smoothstep(0.52, 0.80, g.r + 0.25 * (1.0 - smoothstep(0.0, 0.9, h)));
		col = mix(col, col * vec3(0.42, 0.36, 0.28), clamp(run * 0.7 + damp * 0.6, 0.0, 0.85) * dirt);
		col = mix(col, vec3(0.30, 0.31, 0.30), smoothstep(0.74, 0.78, g.r) * dirt * 0.8); // paint has come off
		ao = mix(0.52, 1.0, smoothstep(0.0, 0.42, h)) * mix(0.62, 1.0, smoothstep(0.0, 0.5, tall - h));
	} else if (part == 1) {
		vec3 g = texture(grime, lp.xz * 0.19).rgb;
		vec3 g2 = texture(grime, lp.xz * 1.3).rgb;
		vec2 id = floor(lp.xz / cell + 0.5);
		float odd = fract(sin(dot(id, vec2(12.99, 78.23))) * 4375.5);
		col = mix(upper, lower, step(0.5, fract((id.x + id.y) * 0.5)) * 0.35) * (0.94 + 0.10 * odd);
		col *= 0.80 + 0.36 * g2.b;
		float s = max(seam(lp.x + cell * 0.5, cell, 0.004), seam(lp.z + cell * 0.5, cell, 0.004));
		col *= 1.0 - 0.38 * s;
		rough = mix(gloss, 0.8, clamp(s + g.r * 0.35, 0.0, 1.0));
		if (station) {
			bool upper_floor = lp.y > levels.y - 0.1;
			if (abs(lp.z) < 1.5 || (lp.x < -4.0 && lp.z > 0.0)) {
				// speckled beige vinyl with blue bands across
				float sp = texture(grime, lp.xz * 5.0).b;
				col = vec3(0.76, 0.69, 0.57) * (0.78 + 0.42 * sp) * (0.92 + 0.14 * g2.b);
				float band = abs(fract((lp.x + 1.25) / 2.5) - 0.5) * 2.5;
				float aa = max(fwidth(lp.x), 0.0005);
				if (abs(lp.z) < 1.5) {
					col = mix(col, vec3(0.13, 0.17, 0.42), 1.0 - smoothstep(0.07, 0.07 + aa, band));
					col = mix(col, vec3(0.50, 0.52, 0.53), smoothstep(1.32, 1.33, abs(lp.z)));
				}
				rough = 0.30;
			} else if (upper_floor) {
				col = vec3(0.56, 0.55, 0.52) * (0.86 + 0.24 * g2.b);
				rough = 0.45;
			}
		}
		float mess = smoothstep(0.50, 0.80, g.r) * 0.75;
		col = mix(col, col * vec3(0.34, 0.31, 0.28), mess * dirt);
		col = mix(col, vec3(0.72, 0.80, 0.87), smoothstep(0.64, 0.84, 1.0 - g.r) * dirt * 0.5); // blown in snow and frost
		rough = mix(rough, 0.32, mess * dirt); // wet
	} else {
		vec2 id = floor(lp.xz / 0.61);
		float odd = fract(sin(dot(id + floor(lp.y), vec2(41.3, 17.9))) * 9134.7);
		vec3 g = texture(grime, lp.xz * 0.15).rgb;
		col = upper * (0.95 + 0.05 * odd) * (0.90 + 0.16 * texture(grime, lp.xz * 2.1).b);
		col = mix(col, vec3(0.62, 0.64, 0.66), max(seam(lp.x, 0.61, 0.011), seam(lp.z, 0.61, 0.011)) * 0.8);
		col = mix(col, col * vec3(0.50, 0.40, 0.26), smoothstep(0.55, 0.8, g.r) * dirt);
		if (station && (abs(lp.z) < 1.5)) {
			col = vec3(0.36, 0.35, 0.33) * (0.7 + 0.5 * g.b); // bare concrete above the ducts
		}
		float gone = step(1.0 - dirt * 0.30, odd); // tiles that have fallen down
		col = mix(col, vec3(0.012, 0.013, 0.015), gone);
		rough = 0.95;
	}
	ALBEDO = col * ao;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
}
