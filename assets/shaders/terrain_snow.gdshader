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
uniform float aurora_bounce : hint_range(0.0, 1.0) = 0.65;

varying vec3 world_pos;
varying vec3 world_nrm;
varying vec4 v_color;

float hash31(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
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

	// Dual-frequency photorealistic snow + procedural wind-carved Antarctic sastrugi ripples!
	vec3 s_col = texture(snow_albedo, uv_xz * snow_scale).rgb;
	vec3 s_col_macro = texture(snow_albedo, uv_xz * snow_scale * 0.19 + vec2(0.31, 0.17)).rgb;
	s_col = mix(s_col, s_col_macro, 0.44);

	// Anisotropic wind-sculpted snow dune ridges (sastrugi) for dramatic low-angle moonlight shading!
	vec2 wind_uv = vec2(uv_xz.x * 0.28 + uv_xz.y * 0.09, uv_xz.y * 0.065);
	float sastrugi_a = vnoise(wind_uv * 2.2);
	float sastrugi_b = vnoise(wind_uv * 2.2 + vec2(0.18, 0.0));
	float sastrugi_c = vnoise(wind_uv * 2.2 + vec2(0.0, 0.18));
	vec3 sastrugi_nrm = normalize(vec3((sastrugi_a - sastrugi_b) * 1.35, (sastrugi_a - sastrugi_c) * 0.95, 1.0)) * 0.5 + 0.5;
	s_col *= mix(0.86, 1.08, sastrugi_a);

	vec3 s_nrm_detail = texture(snow_normal, uv_xz * snow_scale * 1.45).rgb;
	vec3 s_nrm_macro = texture(snow_normal, uv_xz * snow_scale * 0.24).rgb;
	vec3 s_nrm = normalize(mix(mix(s_nrm_detail, s_nrm_macro, 0.38), sastrugi_nrm, 0.34));

	// Packed expedition trail snow (compressed darker sapphire-blue compacted tracks)
	float trail_mask = clamp(v_color.g, 0.0, 1.0);
	s_col = mix(s_col, vec3(0.56, 0.70, 0.88), trail_mask * 0.46);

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

	// Natural snow settling on horizontal cliff ledges & mountain ridges!
	float rock_mask = smoothstep(0.76, 0.44, wn.y) * (1.0 - ice_mask * 0.92);
	vec3 albedo = mix(s_col, r_col * 0.78, rock_mask);
	albedo = mix(albedo, i_col * vec3(0.72, 0.96, 1.05), ice_mask);

	// Realistic grazing-angle polar moonlit rim-sheen + ultra-fine diamond ice-crystal sparkle!
	float fresnel = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.8);
	float snow_sheen = fresnel * (1.0 - rock_mask) * 0.24;
	vec3 cell = floor(world_pos * 46.0 + VIEW * 0.45);
	float sparkle = step(0.994, hash31(cell)) * (1.0 - rock_mask) * (0.35 + 0.65 * fresnel);
	vec3 aurora_tint = vec3(0.06, 0.24, 0.26) * aurora_bounce * fresnel * (1.0 - rock_mask);
	albedo += vec3(0.26, 0.38, 0.55) * snow_sheen + vec3(0.45, 0.68, 0.95) * sparkle * 0.30 + aurora_tint;

	// Subtle cool glacial shadow-valley depth shading (hollows deepen into polar cobalt-blue!)
	float slope_ao = smoothstep(-0.2, 0.95, wn.y);
	albedo *= mix(vec3(0.68, 0.78, 0.96), vec3(1.0, 1.02, 1.05), slope_ao);

	// Eerie abyssal turquoise-cyan inner glow rising from deep glacial crevasses at night!
	float chasm_depth = clamp((-world_pos.y - 1.0) / 13.0, 0.0, 1.0) * ice_mask;
	vec3 chasm_glow = vec3(0.04, 0.42, 0.68) * (0.32 + chasm_depth * 1.15);
	albedo = mix(albedo, vec3(0.02, 0.09, 0.18), chasm_depth * 0.72);

	ALBEDO = albedo * vec3(0.86, 0.93, 1.02);
	NORMAL_MAP = mix(mix(s_nrm, r_nrm, rock_mask), i_nrm, ice_mask);
	NORMAL_MAP_DEPTH = mix(1.05, 1.48, max(rock_mask, ice_mask));
	ROUGHNESS = mix(mix(0.54, 0.88, rock_mask), 0.10, ice_mask);
	METALLIC = mix(0.0, 0.08, ice_mask);
	SPECULAR = mix(0.68, 0.98, ice_mask);
	EMISSION = chasm_glow * ice_mask + vec3(0.18, 0.30, 0.46) * sparkle * 0.35;
}
