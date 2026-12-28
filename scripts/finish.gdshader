shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Furniture, fittings and trim: painted metal, plastic, wood, cloth, brushed steel and leather from one small relief map,
// laid on by position, so no part needs texture coordinates and all of them share one program.
#include "res://assets/shaders/cabin_light.gdshaderinc"

uniform vec3 tint : source_color = vec3(0.8);
uniform float rough = 0.5;
uniform float metal = 0.0;
uniform vec3 pick = vec3(0.0, 0.0, 1.0); // which relief: wood, cloth, leather
uniform vec2 repeat = vec2(3.0, 3.0);     // per metre
uniform float relief = 0.25;
uniform vec2 shade = vec2(0.92, 1.08);    // tint in the hollows and on the ridges
uniform float indoor = 0.0;               // 0 under the sky, 1 in a building, 2 in the vehicle
uniform float level = 1.0;                // how much light there is to mirror: next to none in the derelict places
uniform sampler2D detail : filter_linear_mipmap_anisotropic, repeat_enable;

varying vec3 lp;
varying vec3 ln;
varying vec3 eye;

void vertex() {
	lp = VERTEX;
	ln = NORMAL;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
}

void fragment() {
	vec3 n = normalize(ln);
	vec3 a = abs(n);
	vec3 t = vec3(1.0, 0.0, 0.0);
	vec3 b = vec3(0.0, 1.0, 0.0);
	vec2 uv = lp.xy;
	if (a.y > a.x && a.y > a.z) {
		uv = lp.zx;
		t = vec3(0.0, 0.0, 1.0);
		b = vec3(1.0, 0.0, 0.0);
	} else if (a.x > a.z) {
		uv = lp.zy;
		t = vec3(0.0, 0.0, 1.0);
	}
	uv *= repeat;
	const float STEP = 1.5 / 1024.0;
	float h = dot(texture(detail, uv, -0.2).rgb, pick);
	float hu = dot(texture(detail, uv + vec2(STEP, 0.0), -0.2).rgb, pick);
	float hv = dot(texture(detail, uv + vec2(0.0, STEP), -0.2).rgb, pick);
	vec3 m = normalize(n - (t * (hu - h) + b * (hv - h)) * relief);
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(m, 0.0)).xyz);
	float r = clamp(rough + (0.5 - h) * 0.22 * (1.0 - rough), 0.05, 1.0);
	ALBEDO = tint * mix(shade.x, shade.y, h);
	METALLIC = metal;
	ROUGHNESS = r;
	SPECULAR = 0.45;
	if (indoor > 0.5) {
		vec3 ray = reflect(normalize(lp - eye), m);
		if (indoor > 1.5) {
			RADIANCE = vec4(cabin_reflection(lp, ray, r), 1.0);
			IRRADIANCE = vec4(cabin_ambient(lp, m), 1.0);
		} else {
			float up = ray.y;
			vec3 c = mix(vec3(0.16, 0.15, 0.14), vec3(0.42, 0.41, 0.39), smoothstep(-0.5, 0.1, up));
			c += vec3(1.0, 0.93, 0.82) * 0.75 * smoothstep(0.80 - r * 0.6, 1.0, up);
			RADIANCE = vec4(c * level, 1.0);
			IRRADIANCE = vec4(0.0);
		}
	} else {
		RADIANCE = vec4(0.0);
		IRRADIANCE = vec4(0.0);
	}
}
