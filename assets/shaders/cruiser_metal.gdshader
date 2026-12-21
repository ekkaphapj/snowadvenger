shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 paint_color : source_color = vec3(0.54, 0.07, 0.09);
uniform sampler2D metal_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D metal_roughness : filter_linear_mipmap, repeat_enable;
uniform float tex_scale = 0.52;
uniform float frost_amount : hint_range(0.0, 1.0) = 0.58;

varying vec3 w_pos;
varying vec3 w_nrm;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wn = normalize(w_nrm);
	vec3 b = pow(abs(wn), vec3(4.0));
	b /= max(b.x + b.y + b.z, 0.0001);

	vec3 nrm = texture(metal_normal, w_pos.zy * tex_scale).rgb * b.x
	         + texture(metal_normal, w_pos.xz * tex_scale).rgb * b.y
	         + texture(metal_normal, w_pos.xy * tex_scale).rgb * b.z;
	float rgh = texture(metal_roughness, w_pos.zy * tex_scale).r * b.x
	          + texture(metal_roughness, w_pos.xz * tex_scale).r * b.y
	          + texture(metal_roughness, w_pos.xy * tex_scale).r * b.z;

	// Natural Antarctic snow/frost dusting clinging to top shoulders & panel edges!
	float patch_n = noise2(w_pos.xz * 0.75 + w_pos.y * 0.5) * 0.65 + noise2(w_pos.xz * 2.8) * 0.35;
	float top_snow = smoothstep(0.52, 0.90, wn.y) * smoothstep(0.28, 0.72, patch_n) * frost_amount;
	float rim_frost = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.0) * 0.16 * frost_amount;

	vec3 weathered_paint = paint_color * (0.86 + 0.24 * rgh);
	vec3 snow_col = vec3(0.84, 0.90, 0.97);

	ALBEDO = mix(weathered_paint, snow_col, clamp(top_snow + rim_frost, 0.0, 0.88));
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = mix(0.62, 0.25, top_snow);
	METALLIC = mix(0.45, 0.02, clamp(top_snow * 1.4, 0.0, 1.0));
	ROUGHNESS = mix(clamp(rgh * 0.82 + 0.16, 0.22, 0.85), 0.88, top_snow);
	SPECULAR = mix(0.62, 0.35, top_snow);
}
