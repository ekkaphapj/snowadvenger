shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D snow_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D snow_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D ice_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D ice_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform float snow_scale = 0.085;
uniform float rock_scale = 0.065;
uniform float ice_scale = 0.075;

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

	vec3 blend = pow(abs(wn), vec3(4.0));
	blend /= max(blend.x + blend.y + blend.z, 0.0001);

	// Dual-frequency photorealistic snow (macro drifts + crisp close-up snow grains!)
	vec3 s_col = texture(snow_albedo, uv_xz * snow_scale).rgb;
	vec3 s_col_macro = texture(snow_albedo, uv_xz * snow_scale * 0.21 + vec2(0.31, 0.17)).rgb;
	s_col = mix(s_col, s_col_macro, 0.42);
	vec3 s_nrm_detail = texture(snow_normal, uv_xz * snow_scale * 1.45).rgb;
	vec3 s_nrm_macro = texture(snow_normal, uv_xz * snow_scale * 0.25).rgb;
	vec3 s_nrm = normalize(mix(s_nrm_detail, s_nrm_macro, 0.40));

	// Packed expedition trail snow (slightly compressed darker cool ice-blue snow)
	float trail_mask = clamp(v_color.g, 0.0, 1.0);
	s_col = mix(s_col, vec3(0.68, 0.78, 0.90), trail_mask * 0.42);

	// Triplanar rugged Antarctic cliff basalt rock
	vec3 r_col = texture(rock_albedo, uv_zy * rock_scale).rgb * blend.x
	           + texture(rock_albedo, uv_xz * rock_scale).rgb * blend.y
	           + texture(rock_albedo, uv_xy * rock_scale).rgb * blend.z;
	vec3 r_nrm = texture(rock_normal, uv_zy * rock_scale).rgb * blend.x
	           + texture(rock_normal, uv_xz * rock_scale).rgb * blend.y
	           + texture(rock_normal, uv_xy * rock_scale).rgb * blend.z;

	// Glacial crevasse translucent turquoise ice
	float ice_mask = clamp(v_color.r, 0.0, 1.0);
	vec3 i_col = texture(ice_albedo, uv_zy * ice_scale).rgb * blend.x
	           + texture(ice_albedo, uv_xz * ice_scale).rgb * blend.y
	           + texture(ice_albedo, uv_xy * ice_scale).rgb * blend.z;
	vec3 i_nrm = texture(ice_normal, uv_zy * ice_scale).rgb * blend.x
	           + texture(ice_normal, uv_xz * ice_scale).rgb * blend.y
	           + texture(ice_normal, uv_xy * ice_scale).rgb * blend.z;

	// Natural snow settling on horizontal cliff ledges!
	float rock_mask = smoothstep(0.76, 0.46, wn.y) * (1.0 - ice_mask * 0.92);

	vec3 albedo = mix(s_col, r_col * 0.85, rock_mask);
	albedo = mix(albedo, i_col, ice_mask);

	// Realistic grazing-angle moonlit snow sheen & ice crystal micro-glints!
	float fresnel = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 3.2);
	float snow_sheen = fresnel * (1.0 - rock_mask) * 0.14;
	vec3 cell = floor(world_pos * 18.0);
	float sparkle = step(0.988, hash31(cell)) * (1.0 - rock_mask) * (1.0 - ice_mask);
	albedo += vec3(0.16, 0.25, 0.38) * (sparkle + snow_sheen);

	// Eerie abyssal turquoise-cyan inner glow rising from deep glacial crevasses at night!
	float chasm_depth = clamp((-world_pos.y - 1.2) / 14.0, 0.0, 1.0) * ice_mask;
	vec3 chasm_glow = vec3(0.03, 0.34, 0.56) * (0.28 + chasm_depth * 0.95);
	albedo = mix(albedo, vec3(0.02, 0.08, 0.16), chasm_depth * 0.72);

	ALBEDO = albedo * vec3(0.84, 0.91, 1.0);
	NORMAL_MAP = mix(mix(s_nrm, r_nrm, rock_mask), i_nrm, ice_mask);
	NORMAL_MAP_DEPTH = mix(0.82, 1.35, max(rock_mask, ice_mask));
	ROUGHNESS = mix(mix(0.62, 0.90, rock_mask), 0.14, ice_mask);
	METALLIC = 0.0;
	SPECULAR = mix(0.58, 0.94, ice_mask);
	EMISSION = chasm_glow * ice_mask;
}
