shader_type spatial;
render_mode cull_back;
// The lake below the crystals: still, and lit from its own bottom.

uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 a = texture(fx_noise, wp.xz * 0.09 + TIME * vec2(0.008, 0.005)).rb;
	vec2 b = texture(fx_noise, wp.xz * 0.17 - TIME * vec2(0.006, 0.010)).rb;
	vec2 w = a + b - 1.0;
	float net = pow(1.0 - abs(texture(fx_noise, wp.xz * 0.21 + w * 0.10).r * 2.0 - 1.0), 7.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(w.x * 0.10, 1.0, w.y * 0.10, 0.0)).xyz);
	float f = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = vec3(0.01, 0.05, 0.07);
	ROUGHNESS = 0.05;
	SPECULAR = 0.9;
	EMISSION = vec3(0.02, 0.34, 0.42) * (0.55 + 0.5 * a.x) + vec3(0.25, 0.95, 0.95) * net * 0.55 + vec3(0.10, 0.30, 0.55) * f;
	RADIANCE = vec4(0.0);
}
