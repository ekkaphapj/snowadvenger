shader_type spatial;
render_mode cull_back;
// Lighting detail comes from a baked map (tools/bake_terrain.gd): rg = world normal xz,
// b = openness (0 in hollows, 1 on crests). Mesh colours: r = crevasse ice, g = trail, b = lake.

uniform sampler2D macro_map : filter_linear_mipmap, repeat_disable;
uniform vec4 macro_rect; // x0, z0, 1/width, 1/depth
uniform sampler2D fx_noise : filter_linear_mipmap, repeat_enable; // fbm, cracks, ridges, white noise
uniform sampler2D snow_normal : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : filter_linear_mipmap, repeat_enable;
uniform float day_factor : hint_range(0.0, 1.0) = 0.5;
uniform float aurora_bounce : hint_range(0.0, 1.0) = 0.0;

uniform vec3 sky_tint : source_color = vec3(0.4, 0.6, 0.85);

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(25.0, 130.0, dist);

	vec3 macro = texture(macro_map, (p - macro_rect.xy) * macro_rect.zw).rgb;
	vec3 n = vec3(macro.x * 2.0 - 1.0, 0.0, macro.y * 2.0 - 1.0);
	n.y = sqrt(max(0.04, 1.0 - dot(n.xz, n.xz)));
	float open = macro.b;
	if (COLOR.a < 0.99) { // snow banked up against a building: not in the map, so it brings its own slope
		n = normalize(mix(normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz), n, COLOR.a));
		open = mix(0.62, open, COLOR.a);
	}

	float ice = COLOR.r;
	float lake = smoothstep(0.35, 0.65, COLOR.b);
	vec4 fx = texture(fx_noise, p * 0.011);
	vec4 fx_fine = dist < 280.0 ? texture(fx_noise, p * 0.067 + fx.rg * 0.05) : vec4(0.5);

	// Wind-carved ridges: the same normal map stretched along the wind, plus fine grain up close.
	vec2 wind = vec2(p.x * 0.91 + p.y * 0.41, p.y * 0.91 - p.x * 0.41);
	vec3 ns = n;
	float ridge_w = 1.0 - smoothstep(90.0, 520.0, dist);
	if (ridge_w > 0.005) {
		vec2 ridge = texture(snow_normal, wind * vec2(0.030, 0.095)).rg * 2.0 - 1.0;
		ns.xz += ridge * (0.20 + 0.50 * fx.r) * ridge_w;
	}
	vec2 grain = vec2(0.0);
	float close = 1.0 - smoothstep(6.0, 34.0, dist);
	float crust = 0.5;
	if (near > 0.0) {
		grain = texture(snow_normal, p * 0.34).rg * 2.0 - 1.0;
		ns.xz += grain * 0.26 * near;
		if (close > 0.0) { // wind crust and loose grains around the feet
			vec2 fine = texture(snow_normal, wind * vec2(0.62, 1.55)).rg * 2.0 - 1.0;
			crust = texture(fx_noise, p * 0.55 + grain * 0.03).r;
			ns.xz += fine * 0.24 * close * smoothstep(0.35, 0.65, crust);
		}
	}

	// Snow: near white on crests, blue where light is scattered in hollows.
	vec3 snow = mix(vec3(0.55, 0.67, 0.82), vec3(0.85, 0.875, 0.905), smoothstep(0.18, 0.72, open));
	snow *= 0.90 + 0.13 * fx_fine.r + 0.06 * (fx.r - 0.5);
	snow *= 1.0 + (crust - 0.5) * 0.10 * close;
	float trail = COLOR.g * (0.55 + 0.45 * fx_fine.b);
	snow = mix(snow, vec3(0.70, 0.78, 0.88), trail * 0.45);

	vec3 albedo = snow;
	float rough = 0.78;
	float spec = 0.35;
	vec3 glow = vec3(0.0);

	// Rock shows where the slope is too steep to hold snow.
	float rock = (1.0 - smoothstep(0.60, 0.74, n.y + (fx_fine.r - 0.5) * 0.22 + (fx.b - 0.5) * 0.16)) * (1.0 - lake) * (1.0 - ice) * COLOR.a;
	if (rock > 0.01) {
		vec2 w = abs(n.xz);
		w /= w.x + w.y + 0.001;
		vec3 rc;
		vec2 rn;
		if (w.x < 0.08) {
			rc = texture(rock_albedo, world_pos.xy * 0.055).rgb;
			rn = texture(rock_normal, world_pos.xy * 0.055).rg * 2.0 - 1.0;
		} else if (w.y < 0.08) {
			rc = texture(rock_albedo, world_pos.zy * 0.055).rgb;
			rn = texture(rock_normal, world_pos.zy * 0.055).rg * 2.0 - 1.0;
		} else {
			rc = texture(rock_albedo, world_pos.zy * 0.055).rgb * w.x + texture(rock_albedo, world_pos.xy * 0.055).rgb * w.y;
			rn = (texture(rock_normal, world_pos.zy * 0.055).rg * w.x + texture(rock_normal, world_pos.xy * 0.055).rg * w.y) * 2.0 - 1.0;
		}
		float strata = texture(fx_noise, vec2(world_pos.y * 0.035 + fx.r * 0.25, 0.37)).r;
		rc *= mix(vec3(0.62, 0.60, 0.64), vec3(1.05, 0.96, 0.88), strata);
		albedo = mix(albedo, rc, rock);
		ns.xz += rn.x * vec2(n.z, -n.x) * 0.9 * rock;
		ns.y += rn.y * 0.5 * rock;
		rough = mix(rough, 0.9, rock);
	}

	// Crevasse walls: layered blue ice that deepens with depth.
	if (ice > 0.01) {
		float depth = 1.0 - smoothstep(0.02, 0.50, open);
		float wall = ice * smoothstep(0.96, 0.74, n.y + depth * 0.2);
		float layers = texture(fx_noise, vec2(world_pos.y * 0.10, p.x * 0.004 + p.y * 0.004)).r;
		vec3 ic = mix(vec3(0.42, 0.74, 0.92), vec3(0.03, 0.24, 0.50), depth) * (0.75 + 0.5 * layers);
		albedo = mix(albedo, ic, wall);
		rough = mix(rough, 0.22, wall);
		spec = mix(spec, 0.6, wall);
		glow += vec3(0.02, 0.16, 0.30) * wall * (0.35 + 0.65 * depth) * mix(0.55, 1.0, day_factor);
	}

	// Frozen lake: dark clear ice, white fracture lines, drifts of blown snow.
	if (lake > 0.01) {
		float cr = texture(fx_noise, p * 0.034 + fx_fine.rb * 0.010).g;
		float cr_deep = texture(fx_noise, p * 0.027 + VIEW.xy * 0.02 + 0.4).g;
		float cloud = smoothstep(0.35, 0.85, fx.b);
		vec3 li = mix(vec3(0.02, 0.10, 0.17), vec3(0.08, 0.30, 0.40), cloud);
		li = mix(li, vec3(0.35, 0.62, 0.72), cr_deep * 0.30);
		li = mix(li, vec3(0.80, 0.90, 0.95), cr * 0.60);
		float drift = smoothstep(0.50, 0.66, texture(fx_noise, wind * vec2(0.006, 0.019) + 0.2).r + (fx_fine.r - 0.5) * 0.20);
		float bare = lake * (1.0 - drift);
		albedo = mix(albedo, li, bare);
		ns = normalize(mix(ns, vec3(grain.x * 0.015, 1.0, grain.y * 0.015), bare));
		rough = mix(rough, 0.10 + cr * 0.35, bare);
		spec = mix(spec, 0.65, bare);
		float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
		glow += (sky_tint * 0.30 * fr + vec3(0.02, 0.20, 0.15) * aurora_bounce * (0.25 + fr)) * bare;
	}

	ns = normalize(ns);

	// Ice crystals catching the light close to the camera.
	float snowy = (1.0 - rock) * (1.0 - lake) * (1.0 - ice);
	if (near > 0.3 && snowy > 0.5) {
		float s = texture(fx_noise, p * 1.9 + VIEW.xy * 0.35).a;
		glow += vec3(0.90, 0.94, 1.0) * smoothstep(0.90, 1.0, s) * near * snowy * mix(0.10, 0.60, day_factor);
	}

	ALBEDO = albedo;
	NORMAL = normalize((VIEW_MATRIX * vec4(ns, 0.0)).xyz);
	ROUGHNESS = rough;
	SPECULAR = spec;
	EMISSION = glow;
	AO = mix(0.45, 1.0, smoothstep(0.10, 0.62, open));
	AO_LIGHT_AFFECT = 0.25;
}
