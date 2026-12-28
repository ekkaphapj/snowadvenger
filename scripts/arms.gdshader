shader_type spatial;
// Gloves and sleeves of the first-person view. The sleeve is a patch of its own in the picture and takes the suit's colour.
uniform sampler2D col : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D nor : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D orm : filter_linear_mipmap, repeat_disable;
uniform vec4 cloth_color : source_color = vec4(1.0, 0.5, 0.06, 1.0);

void fragment() {
	vec3 c = texture(col, UV).rgb;
	vec3 o = texture(orm, UV).rgb;
	float l = dot(c, vec3(0.333));
	float sleeve = step(UV.x, 0.345) * step(0.437, UV.y);
	vec3 cloth = cloth_color.rgb * (0.66 + l * 0.75);
	vec3 glove = vec3(0.060, 0.068, 0.082) + c * vec3(0.17, 0.18, 0.20);
	ALBEDO = mix(glove, cloth, sleeve);
	NORMAL_MAP = texture(nor, UV).rgb;
	ROUGHNESS = mix(clamp(o.g, 0.45, 0.95), 0.86, sleeve);
	AO = o.r;
	AO_LIGHT_AFFECT = 0.35;
	SPECULAR = 0.35;
}
