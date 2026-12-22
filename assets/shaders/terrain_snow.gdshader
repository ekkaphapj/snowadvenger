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
uniform float day_factor : hint_range(0.0, 1.0) = 0.5;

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

	// Anisotropic wind-sculpted snow dune ridges (sastrugi) for dramatic low-angle sunlight/moonlight shading!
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
	s_col = mix(s_col, vec3(0.56, 0.70, 0.88), trail_mask * 0.42);

	// Triplanar rugged Antarctic cliff basalt rock
	vec3 r_col = texture(rock_albedo, uv_zy * rock_scale).rgb * blend.x
	           + texture(rock_albedo, uv_xz * rock_scale).rgb * blend.y
	           + texture(rock_albedo, uv_xy * rock_scale).rgb * blend.z;
	vec3 r_nrm = texture(rock_normal, uv_zy * rock_scale).rgb * blend.x
	           + texture(rock_normal, uv_xz * rock_scale).rgb * blend.y
	           + texture(rock_normal, uv_xy * rock_scale).rgb * blend.z;

	// Glacial crevasse translucent turquoise ice & frozen lake ice maps
	float ice_mask = clamp(v_color.r, 0.0, 1.0);
	float lake_mask = clamp(v_color.b, 0.0, 1.0);
	vec3 i_col = texture(ice_albedo, uv_zy * ice_scale).rgb * blend.x
	           + texture(ice_albedo, uv_xz * ice_scale).rgb * blend.y
	           + texture(ice_albedo, uv_xy * ice_scale).rgb * blend.z;
	vec3 i_nrm = texture(ice_normal, uv_zy * ice_scale).rgb * blend.x
	           + texture(ice_normal, uv_xz * ice_scale).rgb * blend.y
	           + texture(ice_normal, uv_xy * ice_scale).rgb * blend.z;

	// Natural snow settling on horizontal cliff ledges & mountain ridges!
	float rock_mask = smoothstep(0.76, 0.44, wn.y) * (1.0 - max(ice_mask, lake_mask) * 0.94);
	vec3 albedo = mix(s_col, r_col * 0.76, rock_mask);
	albedo = mix(albedo, i_col * vec3(0.72, 0.96, 1.05), ice_mask);

	// === FROZEN GLACIAL LAKE ICE (Mirror-smooth sapphire/teal ice with pressure cracks & aurora reflection!) ===
	float fresnel = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 2.8);
	vec3 lake_emissive = vec3(0.0);
	if (lake_mask > 0.01) {
		float depth_core = smoothstep(0.18, 0.85, lake_mask);
		float crack_n1 = 1.0 - abs(vnoise(uv_xz * 0.24) * 2.0 - 1.0);
		float crack_n2 = 1.0 - abs(vnoise(uv_xz * 0.68 + vec2(5.2, 3.1)) * 2.0 - 1.0);
		float cracks = clamp(pow(crack_n1, 12.0) * 0.85 + pow(crack_n2, 14.0) * 0.55, 0.0, 1.0);
		float snow_drift_on_ice = smoothstep(0.56, 0.86, vnoise(uv_xz * 0.09)) * (1.0 - depth_core * 0.55);
		float water_shimmer = 0.5 + 0.5 * sin(TIME * 0.85 + uv_xz.x * 0.22 - uv_xz.y * 0.19 + vnoise(uv_xz * 0.18) * 4.0);

		vec3 deep_water_night = vec3(0.03, 0.14, 0.25);
		vec3 deep_water_day = vec3(0.06, 0.29, 0.46);
		vec3 shallow_ice = vec3(0.46, 0.74, 0.88);
		vec3 lake_base = mix(shallow_ice, mix(deep_water_night, deep_water_day, day_factor), depth_core);
		lake_base += vec3(0.04, 0.14, 0.18) * water_shimmer * depth_core * 0.55;
		lake_base = mix(lake_base, vec3(0.78, 0.92, 1.0), cracks * 0.78);
		lake_base = mix(lake_base, s_col * 0.94, snow_drift_on_ice * 0.52);

		// Grazing sky & Aurora Borealis reflection across the glassy frozen lake!
		vec3 sky_refl = mix(vec3(0.10, 0.22, 0.36), vec3(0.62, 0.82, 0.98), day_factor);
		vec3 aur_refl = vec3(0.08, 0.58, 0.50) * aurora_bounce * (1.0 - day_factor * 0.85);
		lake_base = mix(lake_base, sky_refl + aur_refl, fresnel * 0.62);
		lake_emissive = (vec3(0.02, 0.16, 0.24) * depth_core * (1.0 - day_factor * 0.75) + aur_refl * (0.28 + 0.55 * fresnel)) * lake_mask;

		albedo = mix(albedo, lake_base, lake_mask);
	}

	// Grazing-angle polar sheen + ultra-fine diamond ice-crystal sparkle!
	float snow_sheen = fresnel * (1.0 - rock_mask) * (1.0 - lake_mask * 0.5) * 0.24;
	vec3 cell = floor(world_pos * 46.0 + VIEW * 0.45);
	float sparkle = step(0.994, hash31(cell)) * (1.0 - rock_mask) * (0.35 + 0.65 * fresnel);
	vec3 aurora_tint = vec3(0.06, 0.24, 0.26) * aurora_bounce * (1.0 - day_factor * 0.85) * fresnel * (1.0 - rock_mask);
	albedo += vec3(0.26, 0.38, 0.55) * snow_sheen + vec3(0.45, 0.68, 0.95) * sparkle * 0.30 + aurora_tint;

	// Subtle cool glacial shadow-valley depth shading (hollows deepen into polar cobalt-blue!)
	float slope_ao = smoothstep(-0.2, 0.95, wn.y);
	albedo *= mix(vec3(0.68, 0.78, 0.96), vec3(1.0, 1.02, 1.05), slope_ao);

	// Eerie abyssal turquoise-cyan inner glow rising from deep glacial crevasses!
	float chasm_depth = clamp((-world_pos.y - 1.0) / 13.0, 0.0, 1.0) * ice_mask;
	vec3 chasm_glow = vec3(0.04, 0.42, 0.68) * (0.28 + chasm_depth * 1.10) * mix(1.0, 0.45, day_factor);
	albedo = mix(albedo, vec3(0.02, 0.09, 0.18), chasm_depth * 0.72);

	vec3 day_tint = mix(vec3(0.86, 0.93, 1.02), vec3(0.97, 0.99, 1.02), day_factor);
	ALBEDO = albedo * day_tint;

	vec3 base_nrm = mix(mix(s_nrm, r_nrm, rock_mask), i_nrm, ice_mask);
	NORMAL_MAP = mix(base_nrm, i_nrm, lake_mask * 0.65);
	NORMAL_MAP_DEPTH = mix(mix(1.05, 1.48, max(rock_mask, ice_mask)), 0.32, lake_mask);

	float base_rough = mix(mix(0.54, 0.88, rock_mask), 0.10, ice_mask);
	ROUGHNESS = mix(base_rough, 0.055, lake_mask);
	METALLIC = mix(mix(0.0, 0.08, ice_mask), 0.14, lake_mask);
	SPECULAR = mix(mix(0.68, 0.98, ice_mask), 1.0, lake_mask);
	EMISSION = chasm_glow * ice_mask + lake_emissive + vec3(0.18, 0.30, 0.46) * sparkle * mix(0.35, 0.15, day_factor);
}
