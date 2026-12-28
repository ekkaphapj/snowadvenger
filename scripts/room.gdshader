shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/cabin_light.gdshaderinc"
// Walls, floors and ceilings of the buildings: panels, tiles, skirting, dirt and soft darkening in the corners,
// all worked out from the position in the room, so one material covers a whole building.

uniform int part = 0; // 0 wall, 1 floor, 2 ceiling
uniform bool own_space = false; // for a vehicle: measured in its own space, whichever way it leans
uniform bool rugged = false; // the rover: tread plate underfoot and bare metal overhead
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
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 lp;
varying vec3 ln;
varying vec3 face; // signed normal in the vehicle's space
varying vec3 eye;

void vertex() {
	lp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - origin;
	ln = abs((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (own_space) {
		lp = VERTEX;
		ln = abs(NORMAL);
		face = NORMAL;
		eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	}
}

float seam(float x, float every, float w) {
	float f = abs(fract(x / every + 0.5) - 0.5) * every;
	float aa = max(fwidth(x), 0.0005);
	return (1.0 - smoothstep(w, w + aa, f)) * clamp(w * 2.5 / aa, 0.0, 1.0);
}

float line(float d, float w, float aa) {
	return (1.0 - smoothstep(w, w + aa, abs(d))) * clamp(w * 2.0 / aa, 0.0, 1.0);
}

// The vehicle's cabin: wall panels in an aluminium track, a felt dado, oak planks upstairs and studded rubber where boots go.
void cabin(out vec3 col, out float rough, out vec3 bump, out float ao) {
	bool wall = part == 0;
	float base = lp.y > levels.y - 0.12 ? levels.y : levels.x;
	float h = lp.y - base;
	float u = ln.x > ln.z ? lp.z : lp.x;
	bump = vec3(0.0);
	ao = 1.0;
	vec3 T = ln.x > ln.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
	if (wall) {
		vec2 px = max(fwidth(vec2(u, h)), vec2(0.0004));
		vec2 q = vec2(u, h);
		vec3 d = texture(detail, q * 3.2, -0.6).rgb;
		vec3 dx = texture(detail, q * 3.2 + vec2(0.0015, 0.0), -0.6).rgb;
		vec3 dy = texture(detail, q * 3.2 + vec2(0.0, 0.0015), -0.6).rgb;
		float every = 0.915;
		float jx = (fract(u / every + 0.5) - 0.5) * every;
		float groove = line(jx, 0.0045, px.x);
		if (h > 1.09) { // coated panels
			col = upper * (0.965 + 0.05 * d.b);
			rough = 0.42;
			bump = (T * (dx.b - d.b) + vec3(0.0, dy.b - d.b, 0.0)) * -0.16;
			float cap = min(abs(h - 1.20), abs(h - 2.24));
			float bx = abs(abs(jx) - 0.05);
			float bolt = 1.0 - smoothstep(0.0075, 0.0075 + px.x, length(vec2(bx, cap)));
			col = mix(col, vec3(0.42, 0.43, 0.44), bolt * 0.85);
		} else if (h > 0.11) { // felt
			col = lower * mix(0.66, 1.16, d.g);
			rough = 0.95;
			bump = (T * (dx.g - d.g) + vec3(0.0, dy.g - d.g, 0.0)) * -0.9;
		} else {
			col = vec3(0.055, 0.058, 0.062);
			rough = 0.45;
		}
		col *= 1.0 - 0.72 * groove;
		col = mix(col, col * 1.28, line(jx - 0.0105, 0.004, px.x) * 0.8);
		// rail: aluminium with an orange inlay
		float rail = smoothstep(1.035, 1.035 + px.y, h) * (1.0 - smoothstep(1.100, 1.100 + px.y, h));
		float inlay = smoothstep(1.058, 1.058 + px.y, h) * (1.0 - smoothstep(1.078, 1.078 + px.y, h));
		vec3 rc = mix(vec3(0.62, 0.64, 0.65), stripe, inlay);
		col = mix(col, rc, rail);
		rough = mix(rough, 0.28, rail);
		col *= 1.0 - 0.45 * exp(-max(1.035 - h, 0.0) * 38.0) * step(h, 1.035); // the rail's shadow
		col *= 1.0 - 0.40 * exp(-max(h - 0.11, 0.0) * 40.0) * step(0.11, h) * step(h, 1.0);
		ao = mix(0.60, 1.0, smoothstep(0.0, 0.34, h)) * mix(0.66, 1.0, smoothstep(0.0, 0.42, tall - h));
	} else if (part == 1) {
		vec2 px = max(fwidth(lp.xz), vec2(0.0004));
		bool boots = base < 2.0 && (lp.z < 1.2 || lp.z > 6.9);
		if (rugged) {
			// raised bars, every other one turned
			vec2 g = lp.xz / 0.052;
			vec2 id = floor(g);
			vec2 c = (fract(g) - 0.5) * 0.052;
			float s = mod(id.x + id.y, 2.0) < 0.5 ? 1.0 : -1.0;
			vec2 t = vec2(c.x + s * c.y, c.y - s * c.x) * 0.7071;
			float aa = length(px);
			float k = clamp(1.3 - aa * 42.0, 0.0, 1.0);
			float d = length(t / vec2(0.0215, 0.0062));
			float bar = 1.0 - smoothstep(0.75, 1.0 + aa * 60.0, d);
			vec3 dt = texture(detail, lp.xz * 2.2).rgb;
			float worn = texture(grime, lp.xz * 0.21).r * (1.0 - smoothstep(0.3, 1.2, abs(lp.x)));
			col = mix(vec3(0.125, 0.130, 0.128), vec3(0.23, 0.235, 0.23), worn) * (0.84 + 0.32 * dt.b);
			col *= mix(1.0, 0.86 + 0.75 * bar, k);
			bump = vec3(t.x, 0.0, t.y) * 26.0 * bar * (1.0 - bar) * k;
			rough = mix(0.62, 0.34, bar * k);
		} else if (boots) {
			vec2 c = (fract(lp.xz / 0.062) - 0.5) * 0.062;
			float r = length(c);
			float aa = length(px);
			float k = clamp(1.3 - aa * 45.0, 0.0, 1.0);
			float stud = 1.0 - smoothstep(0.019, 0.019 + aa, r);
			float rim = line(r - 0.019, 0.0016, aa);
			vec3 d = texture(detail, lp.xz * 4.0).rgb;
			col = vec3(0.070, 0.074, 0.080) * (0.86 + 0.28 * d.b) * mix(1.0, 1.0 + 0.55 * stud - 0.55 * rim, k);
			bump = vec3(c.x, 0.0, c.y) / 0.019 * rim * 0.9 * k;
			rough = mix(0.58, 0.40, stud * k);
		} else {
			float w = 0.158;
			float id = floor(lp.x / w);
			float rnd = fract(sin(id * 78.23) * 4375.5);
			float along = lp.z + rnd * 1.7;
			float len = 1.45;
			float id2 = floor(along / len);
			float tone = fract(sin(dot(vec2(id, id2), vec2(12.99, 78.23))) * 4375.5);
			vec2 q = vec2(along * 0.62 + tone * 7.0, lp.x * 2.1 + tone * 3.0);
			float g = texture(detail, q).r;
			float gx = texture(detail, q + vec2(0.0, 0.0022)).r;
			col = mix(vec3(0.355, 0.245, 0.150), vec3(0.62, 0.465, 0.315), g) * mix(0.80, 1.16, tone);
			float ex = (fract(lp.x / w + 0.5) - 0.5) * w;
			float ez = (fract(along / len + 0.5) - 0.5) * len;
			float gap = max(line(ex, 0.0018, px.x), line(ez, 0.0018, px.y));
			col *= 1.0 - 0.70 * gap;
			bump = vec3((g - gx) * 0.16, 0.0, 0.0);
			rough = 0.30 + 0.20 * (1.0 - g) + gap * 0.3;
		}
		float wear = texture(grime, lp.xz * 0.33).r;
		rough = clamp(rough + (wear - 0.5) * 0.22, 0.12, 1.0);
		float side = min(2.25 - abs(lp.x), 0.5);
		ao = mix(0.55, 1.0, smoothstep(0.0, 0.40, side));
	} else {
		vec2 px = max(fwidth(lp.xz), vec2(0.0004));
		vec2 cellc = vec2(0.76, 1.02);
		vec2 e = (fract(lp.xz / cellc + 0.5) - 0.5) * cellc;
		float groove = max(line(e.x, 0.005, px.x), line(e.y, 0.005, px.y));
		vec2 c = (fract(lp.xz / 0.024) - 0.5) * 0.024;
		float hole = (1.0 - smoothstep(0.0042, 0.0042 + length(px), length(c))) * clamp(1.4 - length(px) * 130.0, 0.0, 1.0);
		float margin = step(0.06, min(abs(e.x), abs(e.y)));
		col = vec3(0.80, 0.80, 0.78) * (1.0 - 0.72 * hole * margin) * (1.0 - 0.6 * groove);
		rough = 0.8;
		if (rugged) { // pressed sheets held by rivets
			vec2 b = (fract(lp.xz / vec2(0.19, 0.17)) - 0.5) * vec2(0.19, 0.17);
			float near = step(min(abs(abs(e.x) - 0.03), abs(abs(e.y) - 0.03)), 0.012);
			vec3 dt = texture(detail, lp.xz * vec2(0.6, 2.4)).rgb;
			float rib = line(fract(lp.z / 0.255) * 0.255 - 0.127, 0.020, px.y);
			col = vec3(0.36, 0.375, 0.36) * (0.90 + 0.16 * dt.b) * (1.0 + 0.16 * rib) * (1.0 - 0.65 * groove);
			col = mix(col, vec3(0.62), (1.0 - smoothstep(0.007, 0.007 + px.x, length(vec2(b.x, abs(abs(e.y) - 0.03))))) * near * 0.7);
			rough = 0.5;
		}
		ao = mix(0.62, 1.0, smoothstep(0.0, 0.45, 2.25 - abs(lp.x)));
	}
}

void fragment() {
	vec3 col;
	float rough = 0.85;
	float ao = 1.0;
	vec3 bump = vec3(0.0);
	if (own_space) {
		cabin(col, rough, bump, ao);
	} else if (part == 0) {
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
				col = vec3(0.76, 0.275, 0.045) * (0.93 + 0.14 * g.b) * (1.0 - 0.35 * seam(at + 0.62, 1.25, 0.004)) * (1.0 - 0.25 * seam(h - 2.28, 40.0, 0.004));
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
	if (own_space) {
		vec3 n = normalize(face + bump);
		NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
		RADIANCE = vec4(cabin_reflection(lp, reflect(normalize(lp - eye), n), rough) * ao, 1.0);
		IRRADIANCE = vec4(cabin_ambient(lp, n), 1.0);
	} else {
		RADIANCE = vec4(0.0);
		IRRADIANCE = vec4(0.0);
	}
}
