shader_type spatial;
// Vehicle windows seen from outside. Opaque, so the furnished interior need not be drawn.
uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable;
uniform vec3 sky_tint : source_color = vec3(0.4, 0.6, 0.85);
uniform float lamp_glow : hint_range(0.0, 1.5) = 0.4;
varying vec3 obj_pos;
void vertex() { obj_pos = VERTEX; }
void fragment() {
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.2);
	float deck = fract((obj_pos.y - 1.28) / 2.57); // 0 at the floor, 1 at the ceiling
	float lamp = 0.45 + 0.55 * smoothstep(0.3, 0.95, deck);
	lamp *= 0.62 + 0.38 * sin(obj_pos.z * 2.1 + floor(obj_pos.y / 3.8) * 1.7);
	float shapes = smoothstep(0.30, 0.70, texture(fx_noise, vec2(obj_pos.z + obj_pos.x, obj_pos.y * 0.6) * 0.16).r);
	vec3 inside = vec3(1.0, 0.62, 0.27) * lamp * mix(0.85, 1.0, shapes);
	float frost = (1.0 - smoothstep(0.30, 0.46, deck)) * texture(fx_noise, obj_pos.zy * 0.45).r; // creeping up from the sill
	ALBEDO = mix(vec3(0.02, 0.035, 0.05), vec3(0.55, 0.65, 0.75), frost * 0.25);
	ROUGHNESS = 0.08 + frost * 0.3;
	SPECULAR = 0.7;
	EMISSION = inside * lamp_glow * (1.0 - fr * 0.7) + sky_tint * (0.10 + 0.50 * fr) * (0.55 + 0.45 * smoothstep(0.35, 0.60, texture(fx_noise, (obj_pos.zy + obj_pos.xx) * vec2(0.10, 0.22)).g));
}
