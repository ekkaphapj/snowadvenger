shader_type spatial;
// Glacier ice: pale and frosty at the top, saturated blue inside, snow on upward faces.
uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable;
uniform float day_factor : hint_range(0.0, 1.0) = 0.5;
varying vec3 world_pos;
varying float height;
void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	height = clamp(VERTEX.y, 0.0, 1.0);
}
void fragment() {
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec4 fx = texture(fx_noise, vec2(world_pos.x + world_pos.z, world_pos.y) * 0.10);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 ice = mix(vec3(0.10, 0.42, 0.66), vec3(0.62, 0.84, 0.94), height * 0.55 + fx.r * 0.45);
	ice = mix(ice, vec3(0.86, 0.94, 0.98), fx.g * 0.45 + fr * 0.35);
	float snow = smoothstep(0.40, 0.62, dot(NORMAL, up) + (fx.r - 0.5) * 0.4);
	snow = max(snow, 1.0 - smoothstep(0.02, 0.12, height + (fx.r - 0.5) * 0.1));
	ALBEDO = mix(ice, vec3(0.91, 0.94, 0.98), snow);
	ROUGHNESS = mix(0.14 + fx.r * 0.18, 0.78, snow);
	SPECULAR = mix(0.6, 0.35, snow);
	EMISSION = vec3(0.03, 0.17, 0.28) * (1.0 - snow) * (0.35 + 0.65 * fr) * mix(0.45, 1.0, day_factor);
}
