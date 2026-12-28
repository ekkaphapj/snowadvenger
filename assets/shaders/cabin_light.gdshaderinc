// What a shiny or a matt surface receives inside the vehicle: the reflection is traced against the room it stands in
// (side walls, floor, ceiling with its two light strips), so floors, doors and worktops mirror the real cabin
// without rendering anything twice.
const vec2 DECKS = vec2(1.28, 3.85);

vec3 cabin_reflection(vec3 at, vec3 r, float rough) {
	float base = at.y > DECKS.y - 0.12 ? DECKS.y : DECKS.x;
	vec3 inv = 1.0 / (r + vec3(1e-4));
	float tx = max((2.26 - at.x) * inv.x, (-2.26 - at.x) * inv.x);
	float ty = max((base + 2.42 - at.y) * inv.y, (base - at.y) * inv.y);
	float t = max(min(tx, ty), 0.0);
	vec3 hit = at + r * t;
	float blur = 0.05 + rough * (0.25 + t * 0.55);
	float h = (hit.y - base) / 2.42;
	vec3 wall = mix(vec3(0.17, 0.20, 0.23), vec3(0.50, 0.50, 0.48), smoothstep(0.43 - blur, 0.43 + blur, h));
	vec3 top = vec3(0.62, 0.61, 0.58);
	vec3 c = mix(vec3(0.13, 0.105, 0.085), wall, smoothstep(-blur, blur * 0.6, h));
	c = mix(c, top, smoothstep(1.0 - blur, 1.0 + 0.02, h + 0.02));
	float d = length(vec2(abs(hit.x) - 2.0, (h - 0.96) * 2.42));
	c += vec3(1.0, 0.90, 0.74) * (0.22 / (0.10 + blur)) * exp(-d * d / (blur * blur * 0.5 + 0.0012));
	float lamp = length(vec2(max(abs(hit.x - 0.30) - 0.45, 0.0), (h - 1.0) * 2.42));
	c += vec3(1.0, 0.93, 0.82) * 0.55 * exp(-lamp * lamp / (blur * blur + 0.004)) * step(0.0, r.y);
	return c;
}

vec3 cabin_ambient(vec3 at, vec3 n) {
	// brighter from above, warm; darker near the floor and in the angle under the ceiling
	float base = at.y > DECKS.y - 0.12 ? DECKS.y : DECKS.x;
	float h = clamp((at.y - base) / 2.42, 0.0, 1.0);
	float open = mix(0.52, 1.0, smoothstep(0.0, 0.16, h)) * mix(0.80, 1.0, smoothstep(0.0, 0.10, 1.0 - h));
	return mix(vec3(0.205, 0.205, 0.205), vec3(0.53, 0.525, 0.51), n.y * 0.5 + 0.5) * open;
}
