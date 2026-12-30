shader_type spatial;
render_mode cull_back;
// Ice and rock below the mountains. The light of everything that glows is baked into the corners (tools/caves/sculpt.py,
// square root of a quarter), so the only real lights are the headlamp, the guns and a few lamps for people.

uniform vec3 deep : source_color = vec3(0.16, 0.34, 0.50);
uniform vec3 pale : source_color = vec3(0.66, 0.84, 0.95);
uniform vec3 vein : source_color = vec3(0.0);
uniform vec3 mouth;          // where it opens; the snow of the outside lies on the first metres
uniform float turn = 1.0;    // which way it leads
uniform float dim = 1.0; // the fires go out
uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable; // fbm, cracks, ridges, white noise
uniform sampler2D bumps : filter_linear_mipmap, repeat_enable;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL; // never turned
}

void fragment() {
	vec3 n = normalize(wn);
	float up = smoothstep(0.35, 0.8, abs(n.y));
	vec2 side = abs(n.x) > abs(n.z) ? wp.zy : wp.xy;
	vec4 fx = mix(texture(fx_noise, side * 0.085), texture(fx_noise, wp.xz * 0.085), up);
	vec4 fine = mix(texture(fx_noise, side * vec2(0.42, 0.30)), texture(fx_noise, wp.xz * 0.42), up);
	vec2 b = mix(texture(bumps, side * 0.16).rg, texture(bumps, wp.xz * 0.16).rg, up) * 2.0 - 1.0;
	vec3 t = up > 0.5 ? vec3(b.x, 0.0, b.y) : (abs(n.x) > abs(n.z) ? vec3(0.0, b.y, b.x) : vec3(b.x, b.y, 0.0));
	vec3 nn = normalize(n + t * 0.75);

	float frost = smoothstep(0.42, 0.72, fx.r + 0.30 * max(n.y, 0.0) + (fine.r - 0.5) * 0.35);
	vec3 col = mix(deep * (0.55 + 0.9 * fine.r), pale, frost * 0.72);
	float crack = smoothstep(0.55, 0.95, fx.g);
	col = mix(col, pale * 1.05, crack * 0.55 * (1.0 - frost));
	col *= 0.72 + 0.5 * fine.b;

	vec3 light = COLOR.rgb * COLOR.rgb * 4.0 * dim;
	float relief = 0.78 + 0.62 * (dot(nn, vec3(0.30, 0.72, 0.42)) - dot(n, vec3(0.30, 0.72, 0.42))) + 0.30 * (fine.r - 0.5);
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
	vec3 e = col * light * max(relief, 0.15);
	e += light * deep * rim * 0.35;               // light that travels inside the ice
	e += light * smoothstep(0.93, 1.0, texture(fx_noise, (up > 0.5 ? wp.xz : side) * 1.7 + VIEW.xy * 0.3).a) * 0.8 * (1.0 - smoothstep(4.0, 14.0, length(VERTEX)));
	if (vein.r > 0.0) {
		float v = smoothstep(0.62, 0.98, fx.g) * (0.55 + 0.45 * sin(TIME * 1.7 + wp.x * 0.35 + wp.z * 0.2));
		e += vein * v * 0.55;
	}
	float lx = (wp.x - mouth.x) * turn;
	float snow = smoothstep(6.5, 1.0, lx + (fine.r - 0.5) * 3.0) * smoothstep(0.15, 0.55, n.y);
	col = mix(col, vec3(0.70, 0.755, 0.84) * (0.88 + 0.2 * fine.r), snow);
	e *= 1.0 - snow;
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(nn, n, snow * 0.8), 0.0)).xyz);
	ROUGHNESS = mix(0.24, 0.75, max(frost, snow));
	SPECULAR = 0.5 - 0.35 * snow;
	EMISSION = e;
	RADIANCE = vec4(0.0);
}
