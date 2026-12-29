shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Walls, floors and ceilings of buildings (HQ & derelict labs): panels, tiles, skirting, dirt and soft corner darkening.
// Vehicle cabin interiors use scripts/room_cabin.gdshader so each shader stays lean on mobile GPUs.

uniform int part = 0; // 0 wall, 1 floor, 2 ceiling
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
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable; // height of wood in red, its slopes in green and blue

const int HALL = 0;   // corridors and stairs: orange
const int BED = 1;
const int WARM = 2;   // where people eat, talk and write: birch below, warm white above
const int CLEAN = 3;  // clinic and laboratory: white and ice blue
const int STORE = 4;  // stores and armoury: ribbed aluminium, rubber floor

int room_of(vec3 p) {
	if (abs(p.z) < 1.5 || (p.x < -4.0 && p.z > 0.0)) return HALL;
	if (p.y > levels.y - 0.12) return p.z > 0.0 ? BED : WARM;
	if (p.z < 0.0) return p.x > 0.0 ? WARM : (p.x > -5.0 ? STORE : CLEAN);
	return p.x > 1.0 ? CLEAN : STORE;
}

// Boards side by side: x runs across them, y along. Returns colour, and the tilt of the surface across.
vec4 boards(vec2 q, float width, float len, vec3 pale, vec3 deep) {
	float row = floor(q.x / width);
	float r = fract(sin(row * 91.7) * 437.5);
	float piece = floor((q.y + r * len) / len);
	float tone = fract(sin(dot(vec2(row, piece), vec2(12.99, 78.23))) * 4375.5);
	vec3 t = texture(grain, vec2(q.x * 1.6 + r * 3.0, q.y * 0.55 + tone * 5.0)).rgb;
	float f = (fract(q.x / width) - 0.5) * width;
	float edge = width * 0.5 - abs(f);
	float aa = max(fwidth(q.x), 0.0006);
	float gap = (1.0 - smoothstep(0.002, 0.002 + aa, edge)) * clamp(0.006 / aa, 0.0, 1.0);
	float e2 = abs(fract((q.y + r * len) / len + 0.5) - 0.5) * len;
	float a2 = max(fwidth(q.y), 0.0006);
	gap = max(gap, (1.0 - smoothstep(0.001, 0.001 + a2, e2)) * clamp(0.003 / a2, 0.0, 1.0));
	return vec4(mix(deep, pale, 0.25 + 0.75 * t.r) * (0.86 + 0.24 * tone) * (1.0 - 0.62 * gap), sign(f) * (1.0 - smoothstep(0.0, 0.010 + aa, edge)) * 0.5);
}

varying vec3 lp;
varying vec3 ln;

void vertex() {
	lp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - origin;
	ln = abs((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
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
	float tilt = 0.0; // how far the surface leans along the wall, for grooves and ribs
	if (part == 0) {
		float h = lp.y - (lp.y > levels.y - 0.12 ? levels.y : levels.x);
		float u = ln.x > ln.z ? lp.z : lp.x;
		vec3 g = texture(grime, vec2(u, h) * 0.23).rgb;
		float low = 1.0 - smoothstep(1.02, 1.03, h);
		col = mix(upper, lower, low);
		col = mix(col, stripe, step(1.03, h) * step(h, 1.09));
		col *= 1.0 - 0.28 * seam(u, 1.22, 0.006);
		col = mix(col, vec3(0.13, 0.14, 0.15), step(h, 0.11)); // skirting
		rough = mix(0.82, 0.5, low);
		col *= 0.94 + 0.12 * g.b;
		if (station) {
			int room = room_of(lp);
			float aa = max(fwidth(u), 0.0005);
			if (room == HALL) {
				float at = ln.x > ln.z ? u - 0.62 : (lp.z > 0.0 ? u - 0.85 : u - 1.25);
				float every = ln.x > ln.z ? 2.6 : (lp.z > 0.0 ? 3.3 : 2.5);
				float d = abs(fract(at / every + 0.5) - 0.5) * every;
				col = vec3(0.76, 0.345, 0.075) * (0.91 + 0.18 * g.b);
				col = mix(col, vec3(0.80, 0.79, 0.76) * (0.95 + 0.08 * g.b), step(2.30, h)); // white above the rail
				col = mix(col, vec3(0.40, 0.42, 0.44), step(2.27, h) * step(h, 2.31));
				float sm = fract((at + 0.62) / 1.25 + 0.5) - 0.5;
				col *= 1.0 - 0.45 * seam(at + 0.62, 1.25, 0.004);
				tilt = sign(sm) * (1.0 - smoothstep(0.0, 0.016 + aa, abs(sm) * 1.25)) * 0.45;
				float pil = 1.0 - smoothstep(0.125, 0.125 + aa, d);
				col = mix(col, vec3(0.62, 0.65, 0.68), pil);
				col = mix(col, vec3(0.040, 0.105, 0.26), 1.0 - smoothstep(0.105, 0.105 + aa, d));
				tilt *= 1.0 - pil;
				col = mix(col, vec3(0.30, 0.32, 0.34), step(h, 0.16));
				rough = 0.42;
			} else if (room == BED) {
				col = vec3(0.74, 0.725, 0.70) * (0.96 + 0.07 * g.b) * (1.0 - 0.20 * seam(u + 0.3, 1.45, 0.004));
				if (ln.z > ln.x && lp.z < 1.7) {
					col = mix(col, vec3(0.03, 0.16, 0.50), step(abs(lp.x - (lp.x > 3.0 ? 7.28 : 0.28)), 0.055));
				}
				col = mix(col, vec3(0.50, 0.49, 0.47), step(h, 0.08));
				rough = 0.6;
			} else if (room == WARM) {
				float wide = 1.22;
				float sm = (fract(u / wide + 0.5) - 0.5) * wide;
				col = vec3(0.79, 0.765, 0.715) * (0.95 + 0.09 * g.b) * (1.0 - 0.34 * seam(u, wide, 0.004));
				tilt = sign(sm) * (1.0 - smoothstep(0.0, 0.014 + aa, abs(sm))) * 0.4;
				rough = 0.72;
				if (h < 1.07) {
					vec4 w = boards(vec2(u, h), 0.145, 3.0, vec3(0.86, 0.68, 0.47), vec3(0.54, 0.385, 0.235));
					float rail = step(1.02, h);
					col = mix(w.rgb, vec3(0.62, 0.45, 0.28) * (0.9 + 0.2 * g.b), rail);
					tilt = w.a * (1.0 - rail);
					rough = 0.46;
					col = mix(col, vec3(0.060, 0.070, 0.085), step(h, 0.09));
				}
			} else if (room == CLEAN) {
				float wide = 1.22;
				float sm = (fract(u / wide + 0.5) - 0.5) * wide;
				col = mix(vec3(0.80, 0.835, 0.85), vec3(0.42, 0.60, 0.69), step(h, 1.02)) * (0.96 + 0.07 * g.b);
				col *= 1.0 - 0.26 * seam(u, wide, 0.0035);
				tilt = sign(sm) * (1.0 - smoothstep(0.0, 0.012 + aa, abs(sm))) * 0.35;
				col = mix(col, vec3(0.72, 0.27, 0.06), step(1.02, h) * step(h, 1.055));
				col = mix(col, vec3(0.62, 0.70, 0.74), step(h, 0.13)); // the floor runs up the wall
				rough = 0.36;
			} else {
				float rib = u * TAU / 0.17;
				float see = 1.0 - smoothstep(0.02, 0.06, aa);
				col = vec3(0.60, 0.635, 0.66) * (0.93 + 0.12 * g.b) * (1.0 + 0.13 * cos(rib) * see);
				tilt = sin(rib) * 0.42 * see;
				rough = 0.42;
				if (h < 1.10) {
					col = vec3(0.225, 0.275, 0.32) * (0.92 + 0.14 * g.b) * (1.0 - 0.3 * seam(u, 1.22, 0.004));
					tilt = 0.0;
					col = mix(col, vec3(0.78, 0.34, 0.05), step(1.03, h));
				}
			}
		}
		if (dirt > 0.005) {
			vec3 g2 = texture(grime, vec2(u * 0.61 + 0.3, h * 0.17)).rgb;
			float run = smoothstep(0.62, 1.02, g2.g + 0.30 * smoothstep(1.0, tall, h)) * smoothstep(0.46, 0.68, g2.r);
			float damp = smoothstep(0.52, 0.80, g.r + 0.25 * (1.0 - smoothstep(0.0, 0.9, h)));
			col = mix(col, col * vec3(0.42, 0.36, 0.28), clamp(run * 0.7 + damp * 0.6, 0.0, 0.85) * dirt);
			col = mix(col, vec3(0.30, 0.31, 0.30), smoothstep(0.74, 0.78, g.r) * dirt * 0.8);
		}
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
			int room = room_of(lp);
			if (room == HALL) {
				float sp = texture(grime, lp.xz * 5.0).b;
				col = vec3(0.60, 0.565, 0.50) * (0.80 + 0.38 * sp) * (0.92 + 0.14 * g2.b);
				float band = abs(fract((lp.x + 1.25) / 2.5) - 0.5) * 2.5;
				float aa = max(fwidth(lp.x), 0.0005);
				if (abs(lp.z) < 1.5) {
					col = mix(col, vec3(0.075, 0.125, 0.27), 1.0 - smoothstep(0.07, 0.07 + aa, band));
					col = mix(col, vec3(0.34, 0.36, 0.38), smoothstep(1.32, 1.33, abs(lp.z)));
				}
				rough = 0.30;
			} else if (room == BED) {
				col = vec3(0.56, 0.55, 0.52) * (0.86 + 0.24 * g2.b);
				rough = 0.45;
			} else if (room == WARM) {
				if (lp.y > levels.y - 0.12) { // carpet tiles, each laid a quarter turn from the next
					vec2 t = floor(lp.xz / 0.5);
					vec2 q = fract((t.x + t.y) * 0.5) > 0.25 ? lp.xz : lp.zx;
					float pile = texture(grime, q * vec2(9.0, 2.2)).b;
					float tone = fract(sin(dot(t, vec2(12.99, 78.23))) * 4375.5);
					col = mix(vec3(0.225, 0.275, 0.320), vec3(0.300, 0.350, 0.385), tone) * (0.62 + 0.75 * pile);
					rough = 0.97;
				} else {
					vec4 w = boards(lp.zx, 0.19, 1.9, vec3(0.74, 0.61, 0.46), vec3(0.46, 0.355, 0.25));
					col = w.rgb * (0.90 + 0.16 * g2.b);
					rough = 0.40;
				}
			} else if (room == CLEAN) {
				float sp = texture(grime, lp.xz * 6.0).b;
				col = vec3(0.47, 0.565, 0.615) * (0.84 + 0.30 * sp) * (0.95 + 0.08 * g.b);
				rough = 0.24 + 0.2 * g.r;
			} else {
				vec2 c = (fract(lp.xz / 0.062) - 0.5) * 0.062;
				float aa = max(fwidth(lp.x) + fwidth(lp.z), 0.0005);
				float see = 1.0 - smoothstep(0.010, 0.032, aa);
				float stud = 1.0 - smoothstep(0.019, 0.019 + aa, length(c));
				col = vec3(0.155, 0.168, 0.180) * (0.85 + 0.35 * g2.b) * mix(1.12, 0.80 + 0.75 * stud, see);
				rough = 0.55;
			}
		}
		if (dirt > 0.005) {
			float mess = smoothstep(0.50, 0.80, g.r) * 0.75;
			col = mix(col, col * vec3(0.34, 0.31, 0.28), mess * dirt);
			col = mix(col, vec3(0.72, 0.80, 0.87), smoothstep(0.64, 0.84, 1.0 - g.r) * dirt * 0.5);
			rough = mix(rough, 0.32, mess * dirt);
		}
	} else {
		vec2 id = floor(lp.xz / 0.61);
		float odd = fract(sin(dot(id + floor(lp.y), vec2(41.3, 17.9))) * 9134.7);
		vec3 g = texture(grime, lp.xz * 0.15).rgb;
		col = upper * (0.95 + 0.05 * odd) * (0.90 + 0.16 * texture(grime, lp.xz * 2.1).b);
		col = mix(col, vec3(0.62, 0.64, 0.66), max(seam(lp.x, 0.61, 0.011), seam(lp.z, 0.61, 0.011)) * 0.8);
		if (station) {
			int room = room_of(lp);
			if (abs(lp.z) < 1.5) {
				col = vec3(0.36, 0.35, 0.33) * (0.7 + 0.5 * g.b);
			} else if (room == STORE) {
				col = vec3(0.60, 0.63, 0.65) * (0.90 + 0.14 * g.b) * (1.0 - 0.45 * seam(lp.x, 0.30, 0.008));
			} else {
				float s2 = max(seam(lp.x, 1.22, 0.007), seam(lp.z + 0.3, 2.44, 0.007));
				col = (room == CLEAN ? vec3(0.84, 0.87, 0.89) : vec3(0.84, 0.825, 0.79)) * (0.95 + 0.08 * g.b) * (1.0 - 0.34 * s2);
			}
		}
		if (dirt > 0.005) {
			col = mix(col, col * vec3(0.50, 0.40, 0.26), smoothstep(0.55, 0.8, g.r) * dirt);
			float gone = step(1.0 - dirt * 0.30, odd);
			col = mix(col, vec3(0.012, 0.013, 0.015), gone);
		}
		rough = 0.95;
	}
	if (tilt != 0.0) {
		vec3 along = ln.x > ln.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(along, 0.0)).xyz * tilt);
	}
	ALBEDO = col * ao;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	RADIANCE = vec4(0.0);
	IRRADIANCE = vec4(0.0);
}
