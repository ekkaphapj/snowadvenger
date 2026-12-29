shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The polar armour. Colour and roughness come with every corner; UV.x says what it is and UV.y goes with it:
// 0 plain (metal), 1 painted in the wearer's colour, 2 light, 3 a bar of the battery gauge (from what charge it is lit), 4 visor.
// Every light on it fades with the battery and goes out when it is flat.

uniform vec3 paint : source_color = vec3(0.90, 0.34, 0.05);
uniform vec3 glow : source_color = vec3(1.0, 0.45, 0.10);
uniform float charge : hint_range(0.0, 1.0) = 1.0;

varying flat vec2 what;

void vertex() {
	what = UV;
}

void fragment() {
	float kind = floor(what.x);
	vec3 col = COLOR.rgb;
	float metal = 0.0;
	vec3 lit = vec3(0.0);
	float on = smoothstep(0.0, 0.03, charge);
	float faint = on * mix(0.35, 1.0, smoothstep(0.05, 0.45, charge));
	// Below a quarter it blinks slowly, so that everybody sees who has to go back.
	faint *= charge < 0.25 ? 0.62 + 0.38 * sin(TIME * 5.0) : 1.0;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	if (kind < 0.5) {
		metal = what.y;
	} else if (kind < 1.5) {
		col = paint;
		metal = 0.1;
	} else if (kind < 2.5) {
		col = mix(vec3(0.05), glow * 0.12, on);
		lit = pow(glow, vec3(1.35)) * 1.45 * faint;
	} else if (kind < 3.5) {
		float full = step(what.y - 0.10, charge) * on;
		col = mix(vec3(0.035), glow * 0.12, full);
		lit = pow(glow, vec3(1.35)) * 1.45 * full * (charge < 0.25 ? 0.62 + 0.38 * sin(TIME * 5.0) : 1.0);
	} else {
		metal = 0.6;
		vec3 up = (INV_VIEW_MATRIX * vec4(reflect(-VIEW, NORMAL), 0.0)).xyz;
		lit = mix(vec3(0.006, 0.010, 0.016), vec3(0.13, 0.19, 0.26), smoothstep(-0.15, 0.75, up.y)) * 0.55;
		lit += glow * (rim * 0.55 + 0.035) * faint;
	}
	ALBEDO = col;
	ROUGHNESS = COLOR.a;
	METALLIC = metal;
	SPECULAR = 0.5;
	EMISSION = lit + col * rim * 0.10;
}
