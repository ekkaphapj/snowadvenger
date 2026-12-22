shader_type spatial;
// Photoscanned rock with snow settled on whatever faces up.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;
uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable;
varying vec3 world_pos;
void vertex() { world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float n = texture(fx_noise, world_pos.xz * 0.23).r;
	float snow = smoothstep(0.46, 0.62, dot(NORMAL, up) + (n - 0.5) * 0.35);
	ALBEDO = mix(texture(albedo_tex, UV).rgb * vec3(0.80, 0.82, 0.88), vec3(0.90, 0.93, 0.97), snow);
	NORMAL_MAP = texture(normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.25, snow);
	ROUGHNESS = mix(0.9, 0.78, snow);
}
