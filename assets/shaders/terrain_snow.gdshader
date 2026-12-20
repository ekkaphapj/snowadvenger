shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D snow_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D snow_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ice_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D ice_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform float snow_scale = 0.055;
uniform float rock_scale = 0.045;
uniform float ice_scale = 0.07;

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec4 v_color;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_nrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_color = COLOR;
}

void fragment() {
	vec3 wn = normalize(world_nrm);
	vec2 uv_xz = world_pos.xz;
	vec2 uv_xy = world_pos.xy;
	vec2 uv_zy = world_pos.zy;

	// Blend weights for crisp cliff triplanar mapping
	vec3 blend = abs(wn);
	blend = pow(blend, vec3(4.0));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);

	// Snow texture (top-down + slight macro variation)
	vec3 s_col = texture(snow_albedo, uv_xz * snow_scale).rgb;
	vec3 s_col_macro = texture(snow_albedo, uv_xz * snow_scale * 0.19 + vec2(0.31, 0.17)).rgb;
	s_col = mix(s_col, s_col_macro, 0.35);
	vec3 s_nrm = texture(snow_normal, uv_xz * snow_scale).rgb;

	// Subtle cool-blue packed trail snow tint from v_color.g
	float trail_mask = clamp(v_color.g, 0.0, 1.0);
	s_col = mix(s_col, vec3(0.76, 0.85, 0.94), trail_mask * 0.45);

	// Triplanar Antarctic slate cliff rock
	vec3 r_col = texture(rock_albedo, uv_zy * rock_scale).rgb * blend.x
	           + texture(rock_albedo, uv_xz * rock_scale).rgb * blend.y
	           + texture(rock_albedo, uv_xy * rock_scale).rgb * blend.z;
	vec3 r_nrm = texture(rock_normal, uv_zy * rock_scale).rgb * blend.x
	           + texture(rock_normal, uv_xz * rock_scale).rgb * blend.y
	           + texture(rock_normal, uv_xy * rock_scale).rgb * blend.z;

	// Glacial crevasse turquoise ice (driven by v_color.r)
	float ice_mask = clamp(v_color.r, 0.0, 1.0);
	vec3 i_col = texture(ice_albedo, uv_zy * ice_scale).rgb * blend.x
	           + texture(ice_albedo, uv_xz * ice_scale).rgb * blend.y
	           + texture(ice_albedo, uv_xy * ice_scale).rgb * blend.z;
	vec3 i_nrm = texture(ice_normal, uv_zy * ice_scale).rgb * blend.x
	           + texture(ice_normal, uv_xz * ice_scale).rgb * blend.y
	           + texture(ice_normal, uv_xy * ice_scale).rgb * blend.z;

	// Slope factor: 0 = flat snow, 1 = steep mountain rock cliff
	float rock_mask = smoothstep(0.78, 0.50, wn.y) * (1.0 - ice_mask * 0.9);

	// Combine Snow -> Rock -> Glacial Ice
	vec3 albedo = mix(s_col, r_col, rock_mask);
	albedo = mix(albedo, i_col, ice_mask);

	// Subtle sunlit sparkle on fresh snow
	vec3 cell = floor(world_pos * 14.0);
	float sparkle = step(0.985, hash31(cell)) * (1.0 - rock_mask) * (1.0 - ice_mask);
	albedo += vec3(0.18, 0.22, 0.28) * sparkle;

	// Deep crevasse shadow/cyan inner glow so chasms read dramatically
	float chasm_depth = clamp((-world_pos.y - 1.5) / 14.0, 0.0, 1.0) * ice_mask;
	vec3 chasm_glow = vec3(0.04, 0.26, 0.42) * chasm_depth * (1.0 - chasm_depth * 0.4);
	albedo = mix(albedo, vec3(0.03, 0.11, 0.20), chasm_depth * 0.65);

	ALBEDO = albedo;
	NORMAL_MAP = mix(mix(s_nrm, r_nrm, rock_mask), i_nrm, ice_mask);
	NORMAL_MAP_DEPTH = mix(0.65, 1.15, max(rock_mask, ice_mask));
	ROUGHNESS = mix(mix(0.72, 0.92, rock_mask), 0.18, ice_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.45, 0.85, ice_mask);
	EMISSION = chasm_glow;
}
