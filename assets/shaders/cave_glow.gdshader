shader_type spatial;
render_mode cull_back;
// Crystals, eggs and carved lines that give light. Colour in the corners; alpha runs from the foot (0) to the tip (1).

uniform float solid = 0.0;
uniform float beat = 0.35;
uniform float dim = 1.0;
uniform vec3 own = vec3(0.0);  // one colour for all of it, brighter towards the top
uniform float tall = 3.0;
uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable;

varying vec3 wp;
varying float top;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	top = own == vec3(0.0) ? COLOR.a : clamp((wp.y - MODEL_MATRIX[3].y) / tall, 0.0, 1.0);
}

void fragment() {
	vec3 c = own == vec3(0.0) ? COLOR.rgb * COLOR.rgb * 2.0 : own;
	float f = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float rim = pow(1.0 - f, 2.2);
	float inside = texture(fx_noise, wp.xy * 0.45 + wp.zz * 0.31 + VIEW.xy * 0.12).g;
	float pulse = 1.0 + beat * 0.45 * sin(TIME * (1.0 + beat * 1.4) + wp.x * 0.6 + wp.z * 0.45);
	float glow = mix(0.22 + 0.55 * top * top + 0.75 * rim + 0.55 * inside, 0.55 + 0.55 * rim + 0.35 * inside, solid);
	ALBEDO = c * 0.12 + vec3(0.02);
	ROUGHNESS = mix(0.10, 0.45, solid);
	SPECULAR = 0.7;
	EMISSION = (c * glow + vec3(0.85, 0.93, 1.0) * pow(rim, 3.0) * 0.35 * (1.0 - solid)) * pulse * dim;
	RADIANCE = vec4(0.0);
}
