shader_type spatial;
// People and their suits. The alpha of `base` marks cloth that takes the chosen colour; `over` is a layer of hair.
render_mode diffuse_burley, specular_schlick_ggx;
uniform sampler2D base : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D over : source_color, filter_linear_mipmap, repeat_disable, hint_default_transparent;
uniform sampler2D bumps : hint_normal, filter_linear_mipmap, repeat_disable;
uniform vec4 cloth_color : source_color = vec4(1.0);
uniform vec4 hair_color : source_color = vec4(0.1, 0.07, 0.05, 1.0);
uniform float dyed = 0.0;
uniform float bump = 0.0;

void fragment() {
	vec4 b = texture(base, UV);
	vec4 o = texture(over, UV);
	vec3 c = mix(b.rgb, b.rgb * cloth_color.rgb, smoothstep(0.25, 0.95, b.a) * dyed);
	ALBEDO = mix(c, min(o.rgb * hair_color.rgb * 3.4, vec3(1.0)), o.a);
	NORMAL_MAP = texture(bumps, UV).rgb;
	NORMAL_MAP_DEPTH = bump;
	ROUGHNESS = mix(0.82, 0.62, o.a);
	SPECULAR = 0.35;
}
