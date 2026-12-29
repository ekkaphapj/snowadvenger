shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://assets/shaders/cabin_light.gdshaderinc"
// Vehicle cabin walls, floors and ceilings (split from room.gdshader for lower register pressure on mobile GPUs),
// using single-tap pre-filtered height+derivative detail maps.

uniform int part = 0; // 0 wall, 1 floor, 2 ceiling
uniform bool rugged = false; // the rover: tread plate underfoot and bare metal overhead
uniform vec2 levels = vec2(1.28, 3.85);
uniform float tall = 2.4;
uniform vec3 upper : source_color = vec3(0.86, 0.87, 0.86);
uniform vec3 lower : source_color = vec3(0.36, 0.42, 0.47);
uniform vec3 stripe : source_color = vec3(0.90, 0.42, 0.10);
uniform sampler2D detail_wood : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_cloth : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_leather : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grime : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 lp;
varying vec3 ln;
varying vec3 face;
varying vec3 eye;

void vertex() {
	lp = VERTEX;
	ln = abs(NORMAL);
	face = NORMAL;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

float line(float d, float w, float aa) {
	return (1.0 - smoothstep(w, w + aa, abs(d))) * clamp(w * 2.0 / aa, 0.0, 1.0);
}

void fragment() {
	vec3 col;
	float rough = 0.85;
	float ao = 1.0;
	vec3 bump = vec3(0.0);
	float base = lp.y > levels.y - 0.12 ? levels.y : levels.x;
	float h = lp.y - base;
	float u = ln.x > ln.z ? lp.z : lp.x;
	vec3 T = ln.x > ln.z ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);

	if (part == 0) {
		vec2 px = max(fwidth(vec2(u, h)), vec2(0.0004));
		vec2 q = vec2(u, h);
		float every = 0.915;
		float jx = (fract(u / every + 0.5) - 0.5) * every;
		float groove = line(jx, 0.0045, px.x);
		if (h > 1.09) { // coated panels (1 texture fetch)
			vec3 s = texture(detail_leather, q * 3.2).rgb;
			vec2 dh = s.gb * 2.0 - 1.0;
			col = upper * (0.965 + 0.05 * s.r);
			rough = 0.42;
			bump = (T * dh.x + vec3(0.0, dh.y, 0.0)) * -0.16;
			float cap = min(abs(h - 1.20), abs(h - 2.24));
			float bx = abs(abs(jx) - 0.05);
			float bolt = 1.0 - smoothstep(0.0075, 0.0075 + px.x, length(vec2(bx, cap)));
			col = mix(col, vec3(0.42, 0.43, 0.44), bolt * 0.85);
		} else if (h > 0.11) { // felt (1 texture fetch)
			vec3 s = texture(detail_cloth, q * 3.2).rgb;
			vec2 dh = s.gb * 2.0 - 1.0;
			col = lower * mix(0.66, 1.16, s.r);
			rough = 0.95;
			bump = (T * dh.x + vec3(0.0, dh.y, 0.0)) * -0.9;
		} else { // skirting (0 texture fetches)
			col = vec3(0.055, 0.058, 0.062);
			rough = 0.45;
		}
		col *= 1.0 - 0.72 * groove;
		col = mix(col, col * 1.28, line(jx - 0.0105, 0.004, px.x) * 0.8);
		float rail = smoothstep(1.035, 1.035 + px.y, h) * (1.0 - smoothstep(1.100, 1.100 + px.y, h));
		float inlay = smoothstep(1.058, 1.058 + px.y, h) * (1.0 - smoothstep(1.078, 1.078 + px.y, h));
		vec3 rc = mix(vec3(0.62, 0.64, 0.65), stripe, inlay);
		col = mix(col, rc, rail);
		rough = mix(rough, 0.28, rail);
		col *= 1.0 - 0.45 * exp(-max(1.035 - h, 0.0) * 38.0) * step(h, 1.035);
		col *= 1.0 - 0.40 * exp(-max(h - 0.11, 0.0) * 40.0) * step(0.11, h) * step(h, 1.0);
		ao = mix(0.60, 1.0, smoothstep(0.0, 0.34, h)) * mix(0.66, 1.0, smoothstep(0.0, 0.42, tall - h));
	} else if (part == 1) {
		vec2 px = max(fwidth(lp.xz), vec2(0.0004));
		bool boots = base < 2.0 && (lp.z < 1.2 || lp.z > 6.9);
		if (rugged) {
			vec2 g = lp.xz / 0.052;
			vec2 id = floor(g);
			vec2 c = (fract(g) - 0.5) * 0.052;
			float s = mod(id.x + id.y, 2.0) < 0.5 ? 1.0 : -1.0;
			vec2 t = vec2(c.x + s * c.y, c.y - s * c.x) * 0.7071;
			float aa = length(px);
			float k = clamp(1.3 - aa * 42.0, 0.0, 1.0);
			float d = length(t / vec2(0.0215, 0.0062));
			float bar = 1.0 - smoothstep(0.75, 1.0 + aa * 60.0, d);
			float dt = texture(detail_leather, lp.xz * 2.2).r;
			float worn = texture(grime, lp.xz * 0.21).r * (1.0 - smoothstep(0.3, 1.2, abs(lp.x)));
			col = mix(vec3(0.125, 0.130, 0.128), vec3(0.23, 0.235, 0.23), worn) * (0.84 + 0.32 * dt);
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
			float d = texture(detail_leather, lp.xz * 4.0).r;
			col = vec3(0.070, 0.074, 0.080) * (0.86 + 0.28 * d) * mix(1.0, 1.0 + 0.55 * stud - 0.55 * rim, k);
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
			vec3 sw = texture(detail_wood, q).rgb;
			float g = sw.r;
			float dg_v = (sw.b * 2.0 - 1.0) * 1.47;
			col = mix(vec3(0.355, 0.245, 0.150), vec3(0.62, 0.465, 0.315), g) * mix(0.80, 1.16, tone);
			float ex = (fract(lp.x / w + 0.5) - 0.5) * w;
			float ez = (fract(along / len + 0.5) - 0.5) * len;
			float gap = max(line(ex, 0.0018, px.x), line(ez, 0.0018, px.y));
			col *= 1.0 - 0.70 * gap;
			bump = vec3(-dg_v * 0.16, 0.0, 0.0);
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
		if (rugged) {
			vec2 b = (fract(lp.xz / vec2(0.19, 0.17)) - 0.5) * vec2(0.19, 0.17);
			float near = step(min(abs(abs(e.x) - 0.03), abs(abs(e.y) - 0.03)), 0.012);
			float dt = texture(detail_leather, lp.xz * vec2(0.6, 2.4)).r;
			float rib = line(fract(lp.z / 0.255) * 0.255 - 0.127, 0.020, px.y);
			col = vec3(0.36, 0.375, 0.36) * (0.90 + 0.16 * dt) * (1.0 + 0.16 * rib) * (1.0 - 0.65 * groove);
			col = mix(col, vec3(0.62), (1.0 - smoothstep(0.007, 0.007 + px.x, length(vec2(b.x, abs(abs(e.y) - 0.03))))) * near * 0.7);
			rough = 0.5;
		} else {
			vec2 c = (fract(lp.xz / 0.024) - 0.5) * 0.024;
			float hole = (1.0 - smoothstep(0.0042, 0.0042 + length(px), length(c))) * clamp(1.4 - length(px) * 130.0, 0.0, 1.0);
			float margin = step(0.06, min(abs(e.x), abs(e.y)));
			col = vec3(0.80, 0.80, 0.78) * (1.0 - 0.72 * hole * margin) * (1.0 - 0.6 * groove);
			rough = 0.8;
		}
		ao = mix(0.62, 1.0, smoothstep(0.0, 0.45, 2.25 - abs(lp.x)));
	}

	ALBEDO = col * ao;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	vec3 n = normalize(face + bump);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n, 0.0)).xyz);
	RADIANCE = vec4(cabin_reflection(lp, reflect(normalize(lp - eye), n), rough) * ao, 1.0);
	IRRADIANCE = vec4(cabin_ambient(lp, n), 1.0);
}
