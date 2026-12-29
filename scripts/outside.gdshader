shader_type spatial;
render_mode unshaded, shadows_disabled, ambient_light_disabled, fog_disabled;
// What a window of the research centre shows: the country round the station, photographed in the game itself and wrapped
// around the building, so that it slides past the frame as you walk by. The sky, the hour and the storm are the real ones.

uniform sampler2D land : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grime : filter_linear_mipmap, repeat_enable;
global uniform vec3 sky_top_color;
global uniform vec3 sky_horizon_color;
global uniform vec4 sky_state; // day, twilight, storm, aurora

varying vec3 ray;

void vertex() {
	ray = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
}

float flakes(vec2 p, float t, float size) {
	p += vec2(t * 0.55, t);
	vec2 c = floor(p);
	float r = fract(sin(dot(c, vec2(12.9898, 78.233))) * 43758.5453);
	vec2 at = vec2(0.25 + 0.5 * r, 0.25 + 0.5 * fract(r * 57.0));
	return (1.0 - smoothstep(size * 0.4, size, length(p - c - at))) * step(0.45, r);
}

void fragment() {
	vec3 d = normalize(ray);
	float flat_l = max(length(d.xz), 0.05);
	float rise = d.y / flat_l;
	// A wider view than a pane this size would give: twice round the circle, and lifted, so that the mountains are in it.
	vec2 uv = vec2(atan(d.x, -d.z) / TAU * 2.0, clamp(0.5 - (rise * 1.9 + 0.17) / 1.1547, 0.004, 0.996));
	// No jump of the mipmap where the circle closes.
	vec4 g = textureLod(land, uv, 0.0);
	float day = sky_state.x;
	vec3 sky = mix(sky_horizon_color, sky_top_color, smoothstep(0.0, 0.55, rise * 1.9 + 0.1));
	vec3 light = mix(vec3(0.055, 0.080, 0.135), vec3(1.0, 1.0, 1.0), day) * mix(vec3(1.0), vec3(1.10, 0.86, 0.74), sky_state.y * 0.7);
	vec3 col = mix(sky, g.rgb * light, g.a);
	float storm = sky_state.z;
	col = mix(col, sky_horizon_color * 0.85, clamp(storm * 0.85 * smoothstep(-0.75, 0.0, rise) + storm * 0.25, 0.0, 0.92));
	vec2 fall = vec2(atan(d.x, -d.z) * 34.0, -rise * 34.0);
	float n = flakes(fall, TIME * 5.0, 0.13) + flakes(fall * 1.9 + 7.0, TIME * 6.5, 0.16) * 0.7;
	col += n * (0.10 + 0.45 * storm) * mix(vec3(0.16, 0.20, 0.28), vec3(1.0), day);
	// frost grows in from the frame, thickest in the lower corners
	vec2 e = min(UV, 1.0 - UV);
	float near = min(e.x * 1.3, e.y);
	float rag = texture(grime, UV * vec2(1.9, 1.5) + floor(NODE_POSITION_WORLD.xz)).r * 0.6 + texture(grime, UV * 5.3).b * 0.4;
	float corner = (1.0 - smoothstep(0.0, 0.55, length(vec2(e.x * 1.2, 1.0 - UV.y))));
	float frost = 1.0 - smoothstep(0.0, 0.24, near + (rag - 0.42) * 0.22 - corner * 0.16);
	vec3 rime = mix(vec3(0.20, 0.27, 0.38), vec3(0.86, 0.93, 1.0), 0.25 + 0.75 * day) * (0.80 + 0.35 * rag);
	col = mix(col, rime, frost * 0.88);
	ALBEDO = col;
}
