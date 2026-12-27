shader_type spatial;
render_mode diffuse_lambert, specular_schlick_ggx;
// A specimen tank: murky glowing liquid with rising bubbles and something hanging in it that sways a little.

varying vec3 centre;
varying float hy;

void vertex() {
	centre = (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	hy = VERTEX.y;
}

float blob(vec2 p, vec2 c, vec2 r) {
	return length((p - c) / r) - 1.0;
}

void fragment() {
	vec2 p = vec2(VERTEX.x - centre.x, hy);
	float t = TIME * 0.6 + centre.y;
	p.x += sin(t + p.y * 1.7) * 0.03;
	float s = blob(p, vec2(0.03, 0.40), vec2(0.17, 0.19));
	s = min(s, blob(p, vec2(-0.02, 0.02), vec2(0.21, 0.36)));
	s = min(s, blob(p, vec2(0.05, -0.38), vec2(0.17, 0.26)));
	s = min(s, blob(p, vec2(-0.24, -0.04), vec2(0.07, 0.34)));
	s = min(s, blob(p, vec2(0.25, -0.10), vec2(0.06, 0.30)));
	s = min(s, blob(p, vec2(-0.09, -0.66), vec2(0.08, 0.25)));
	s = min(s, blob(p, vec2(0.13, -0.62), vec2(0.07, 0.22)));
	float body = 1.0 - smoothstep(-0.25, 0.55, s);
	float rim = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float bub = 0.0;
	for (int i = 0; i < 5; i++) {
		float k = float(i);
		vec2 c = vec2(sin(k * 5.1) * 0.42, fract(k * 0.37 + TIME * (0.10 + 0.03 * k)) * 2.1 - 1.05);
		bub += smoothstep(0.035, 0.015, abs(length(p - c) - 0.02 - 0.005 * k));
	}
	vec3 deep = vec3(0.02, 0.20, 0.07);
	vec3 lit = vec3(0.24, 0.95, 0.38);
	vec3 col = mix(deep, lit, pow(rim, 1.6) * (0.55 + 0.45 * smoothstep(-1.1, 0.9, -hy)));
	col = mix(col, vec3(0.012, 0.05, 0.025), body * 0.93);
	ALBEDO = vec3(0.02, 0.06, 0.04);
	EMISSION = col * 0.95 + vec3(0.25, 0.6, 0.35) * bub * (1.0 - body) * 0.5;
	ROUGHNESS = 0.06;
	SPECULAR = 0.6;
}
