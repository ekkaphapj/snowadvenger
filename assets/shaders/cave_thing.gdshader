shader_type spatial;
render_mode cull_disabled;
// Columns, roots, bones, webs and icicles in the caves: baked light in the corners, like the walls.

uniform vec3 tint : source_color = vec3(0.3);
uniform float rough = 0.7;
uniform float bump = 0.0;
uniform float dim = 1.0;
uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D bumps : filter_linear_mipmap, repeat_enable;

varying vec3 wp;
varying vec3 wn;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = NORMAL;
}

void fragment() {
	vec3 n = normalize(wn);
	vec2 p = abs(n.y) > 0.7 ? wp.xz : (abs(n.x) > abs(n.z) ? wp.zy : wp.xy);
	vec4 fx = texture(fx_noise, p * 0.31);
	vec3 col = tint * (0.62 + 0.75 * fx.r);
	float relief = 1.0;
	if (bump > 0.0) {
		vec2 b = texture(bumps, p * 0.42).rg * 2.0 - 1.0;
		relief = 0.95 + bump * (b.x * 0.5 + b.y * 0.7);
		col = mix(col, vec3(0.75, 0.84, 0.92), smoothstep(0.55, 0.9, n.y) * 0.45 * fx.r);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(b.x, b.y, b.x, 0.0)).xyz * bump * 0.35);
	}
	vec3 light = COLOR.rgb * COLOR.rgb * 4.0 * dim;
	float rim = pow(1.0 - clamp(abs(dot(normalize(NORMAL), VIEW)), 0.0, 1.0), 2.5);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = rough < 0.3 ? 0.8 : 0.35;
	EMISSION = col * light * max(relief, 0.2) + light * rim * (rough < 0.3 ? 0.35 : 0.08);
	RADIANCE = vec4(0.0);
}
