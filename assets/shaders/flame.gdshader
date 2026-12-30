shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// A flame on an upright card that always turns to the eye.
uniform vec3 col : source_color = vec3(1.0, 0.45, 0.12);
uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable;

void vertex() {
	vec3 x = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(x * length(MODEL_MATRIX[0].xyz), 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(normalize(cross(x, vec3(0.0, 1.0, 0.0))), 0.0), MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y);
	float n = texture(fx_noise, vec2(UV.x * 0.35, UV.y * 0.30 + TIME * 0.62)).r * 0.65 + texture(fx_noise, vec2(UV.x * 0.8 + 0.4, UV.y * 0.6 + TIME * 1.05)).r * 0.35;
	float w = mix(0.62, 0.10, p.y) * smoothstep(-0.02, 0.16, p.y);
	float f = smoothstep(w, w * 0.25, abs(p.x + (n - 0.5) * p.y * 1.1)) * smoothstep(1.0, 0.45, p.y + (0.5 - n) * 0.9);
	ALBEDO = mix(col, vec3(1.0, 0.92, 0.65), f * f * smoothstep(0.7, 0.0, p.y)) * f * 1.5;
}
