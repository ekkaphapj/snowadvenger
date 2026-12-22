shader_type spatial;
// Painted, riveted steel. Patterned in the vehicle's own space so it does not slide while driving.
uniform vec3 paint_color : source_color = vec3(0.54, 0.07, 0.09);
uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable;
uniform float frost_amount : hint_range(0.0, 1.0) = 0.6;
varying vec3 obj_pos;
varying vec3 obj_nrm;
varying float up_facing;
void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
	up_facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}
void fragment() {
	vec3 a = abs(obj_nrm);
	// Panel coordinates on the dominant face.
	vec2 q = a.x > max(a.y, a.z) ? obj_pos.zy : (a.y > a.z ? obj_pos.zx : obj_pos.xy);
	vec4 big = texture(fx_noise, q * 0.09);
	vec4 fine = texture(fx_noise, q * 0.55);

	vec2 cell = vec2(1.45, 1.28);
	vec2 e = (0.5 - abs(fract(q / cell) - 0.5)) * cell; // distance to the nearest seam
	float px = length(fwidth(q));
	float seam = 1.0 - smoothstep(0.008, 0.016 + px, min(e.x, e.y));
	vec2 rc = fract(q / 0.145) - 0.5;
	float near_seam = step(min(e.x, e.y), 0.085) * step(0.03, min(e.x, e.y));
	float rivet = (1.0 - smoothstep(0.10, 0.17, length(rc))) * near_seam * (1.0 - smoothstep(0.01, 0.045, px));

	vec3 col = paint_color * (0.80 + 0.36 * big.r);
	col = mix(col, paint_color * 1.25 + 0.03, rivet * 0.5);
	col *= 1.0 - seam * 0.55 * (1.0 - smoothstep(0.02, 0.10, px));
	// Chipped paint and rust streaks below seams, road grime near the bottom.
	float chip = smoothstep(0.90, 0.98, fine.r * 0.6 + big.b * 0.5);
	col = mix(col, vec3(0.20, 0.12, 0.08), chip * 0.7);
	float low = 1.0 - smoothstep(0.9, 2.6, obj_pos.y);
	col = mix(col, vec3(0.62, 0.68, 0.75), low * smoothstep(0.35, 0.8, fine.r + low * 0.35) * 0.65);

	float snow = smoothstep(0.55, 0.80, up_facing + (big.r - 0.5) * 0.7) * frost_amount * 1.5;
	snow = max(snow, smoothstep(0.62, 0.95, fine.r * 0.5 + big.b * 0.6) * frost_amount * 0.22);
	snow = clamp(snow, 0.0, 0.96);

	ALBEDO = mix(col, vec3(0.90, 0.93, 0.97), snow);
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(vec3(big.r - 0.5, big.b - 0.5, fine.r - 0.5) * 0.10, 0.0)).xyz);
	METALLIC = 0.15 * (1.0 - snow);
	ROUGHNESS = mix(0.36 + fine.r * 0.22 + chip * 0.3, 0.8, snow);
	SPECULAR = mix(0.55, 0.35, snow);
}
