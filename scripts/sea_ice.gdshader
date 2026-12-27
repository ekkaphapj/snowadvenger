shader_type spatial;
render_mode specular_schlick_ggx;
// A frozen bay seen from the road: wind-packed sea ice cut by a lead of dark open water.
// The shoreline must match AntarcticWorld.lead_at().

uniform vec2 centre;
uniform sampler2D grain : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float lead(vec2 p) {
	float u = p.x - centre.x;
	float v = p.y - centre.y;
	float taper = max(0.0, 1.0 - v * v / 12500.0);
	float w = (27.0 + 9.0 * sin(v * 0.045 + 1.0) + 5.0 * sin(v * 0.11) + 2.2 * sin(v * 0.31 + u * 0.05)) * taper;
	float open_water = w - abs(u - 14.0 - 10.0 * sin(v * 0.028));
	float crack = 2.6 * smoothstep(-75.0, -20.0, u) * (1.0 - smoothstep(20.0, 72.0, u)) - abs(v + 46.0 - 0.32 * u - 3.0 * sin(u * 0.13));
	return max(open_water, crack);
}

void fragment() {
	vec3 g = texture(grain, wp.xz * 0.011).rgb;
	vec3 g2 = texture(grain, wp.xz * 0.09).rgb;
	vec3 g3 = texture(grain, wp.xz * 0.45).rgb;
	float d = lead(wp.xz) + (g3.r - 0.5) * 1.1 + (g2.b - 0.5) * 1.6;
	float aa = max(fwidth(d), 0.02);
	float water = smoothstep(-aa, aa, d);
	float slush = smoothstep(-2.2, 0.0, d) * (1.0 - water);
	vec3 ice = mix(vec3(0.70, 0.79, 0.88), vec3(0.90, 0.94, 0.98), smoothstep(0.28, 0.62, g.r * 0.6 + g2.g * 0.4)) * (0.93 + 0.12 * g3.b);
	ice = mix(ice, vec3(0.42, 0.58, 0.70), slush * 0.65);
	// loose plates and frazil drifting on the water
	float plates = smoothstep(0.66, 0.70, g2.r + (1.0 - smoothstep(0.0, 14.0, d)) * 0.16);
	vec3 sea = mix(vec3(0.020, 0.045, 0.065), vec3(0.045, 0.085, 0.11), g.b);
	sea = mix(sea, vec3(0.62, 0.72, 0.80), plates * 0.85);
	ALBEDO = mix(ice, sea, water);
	ROUGHNESS = mix(0.86, mix(0.16, 0.8, plates), water);
	SPECULAR = mix(0.25, 0.5, water);
}
