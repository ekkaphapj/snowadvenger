shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The expedition truck: satin paint on composite panels with crisp joints and flush bolts, road salt and packed snow low down.
// Patterned in the vehicle's own space so it does not slide while driving.
uniform vec3 paint_color : source_color = vec3(0.17, 0.20, 0.23);
uniform sampler2D fx_noise : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_leather : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_wood : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float frost_amount : hint_range(0.0, 1.0) = 0.6;
uniform vec2 ledges = vec2(6.40, 3.86); // heights of the roof edge and the ledge between the storeys
uniform vec2 panels = vec2(1.45, 1.28); // width and height of a sheet of cladding
varying vec3 obj_pos;
varying vec3 obj_nrm;
varying float up_facing;

void vertex() {
	obj_pos = VERTEX;
	obj_nrm = NORMAL;
	up_facing = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

float line(float d, float w, float aa) { // sharp up close, fading instead of flickering far away
	return (1.0 - smoothstep(w, w + aa, abs(d))) * clamp(w * 2.0 / aa, 0.0, 1.0);
}

void fragment() {
	vec3 a = abs(obj_nrm);
	bool side = a.x > max(a.y, a.z);
	bool flat_top = !side && a.y > a.z;
	vec2 q = side ? obj_pos.zy : (flat_top ? obj_pos.zx : obj_pos.xy);
	vec3 T = side ? vec3(0.0, 0.0, 1.0) : (flat_top ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
	vec3 B = flat_top ? vec3(1.0, 0.0, 0.0) : vec3(0.0, 1.0, 0.0);
	vec4 big = texture(fx_noise, q * 0.11);
	float fine = texture(detail_leather, q * 1.9).r;
	float mid = texture(detail_leather, q * vec2(0.42, 0.17) + 0.3).r;

	vec2 px = fwidth(q);
	vec2 cell = panels;
	vec2 e = (fract(q / cell + 0.5) - 0.5) * cell; // signed distance to the nearest joint
	float gap = max(line(e.x, 0.006, px.x), line(e.y, 0.006, px.y));
	float lip = max(line(e.x - 0.013, 0.005, px.x), line(e.y + 0.013, 0.005, px.y)); // the edge that catches the light
	// flush bolts, two fingers in from the joints (only computed up close)
	float baa = max(length(px), 0.0005);
	float near = 1.0 - smoothstep(0.004, 0.018, baa);
	float bolt = 0.0;
	float ring = 0.0;
	vec2 bp = vec2(0.0);
	if (near > 0.005) {
		vec2 bc = (fract(q / vec2(0.29, 0.32)) - 0.5) * vec2(0.29, 0.32);
		vec2 ae = abs(e);
		float row = step(min(abs(ae.x - 0.055), abs(ae.y - 0.055)), 0.03);
		bp = vec2(abs(ae.x - 0.055) < 0.03 ? ae.x - 0.055 : bc.x, abs(ae.y - 0.055) < 0.03 ? ae.y - 0.055 : bc.y);
		float bd = length(bp);
		bolt = (1.0 - smoothstep(0.011, 0.011 + baa, bd)) * row * near;
		ring = line(bd - 0.0125, 0.002, baa) * row * near;
	}

	vec3 col = paint_color * (0.93 + 0.14 * big.r) * (0.97 + 0.06 * fine);
	col = mix(col, paint_color * 1.55 + 0.02, max(lip * 0.55, bolt * 0.55));
	col *= 1.0 - 0.80 * max(gap, ring * 0.7);
	// shade under the roof edge and the ledge between the storeys
	if (side) {
		float y = obj_pos.y;
		col *= 1.0 - 0.45 * exp(-max(ledges.x - y, 0.0) * 5.0) - 0.35 * exp(-max(ledges.y - y, 0.0) * 7.0) * step(y, ledges.y + 0.04);
	}
	// thin runs of melt water, then salt and packed snow thrown up by the wheels
	float runs = flat_top ? 0.0 : smoothstep(0.62, 0.95, texture(detail_wood, q.yx * vec2(0.10, 0.9)).r) * smoothstep(0.35, 0.65, big.g);
	col = mix(col, col * 0.72, runs * 0.55);
	float low = 1.0 - smoothstep(0.8, 2.1, obj_pos.y + (big.r - 0.5) * 0.9);
	float grit = smoothstep(0.42, 1.05, fine * 0.30 + big.b * 0.45 + low * 0.45) * low;
	col = mix(col, vec3(0.62, 0.67, 0.73), grit * 0.72);

	float snow = clamp(smoothstep(0.55, 0.78, up_facing + (big.r - 0.5) * 0.5 + (fine - 0.5) * 0.25) * frost_amount * 1.7, 0.0, 0.97);
	ALBEDO = mix(col, vec3(0.90, 0.93, 0.97), snow);
	vec2 wave = (vec2(big.r, big.b) - 0.5) * 0.035 + (vec2(mid, fine) - 0.5) * 0.03; // panels are never perfectly flat
	wave += vec2(line(e.x - 0.010, 0.008, px.x) - line(e.x + 0.010, 0.008, px.x), line(e.y - 0.010, 0.008, px.y) - line(e.y + 0.010, 0.008, px.y)) * 0.45;
	if (bolt > 0.001) {
		wave += bp / 0.011 * bolt * 0.5;
	}
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(normalize(obj_nrm + T * wave.x + B * wave.y), 0.0)).xyz);
	METALLIC = 0.22 * (1.0 - snow) * (1.0 - grit);
	ROUGHNESS = mix(mix(0.30 + fine * 0.12 + runs * 0.15, 0.85, grit), 0.8, snow);
	SPECULAR = mix(0.60, 0.35, snow);
}
