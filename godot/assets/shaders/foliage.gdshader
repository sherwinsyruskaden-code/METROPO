shader_type spatial;
render_mode cull_disabled;
// Tree crown made of leaf cards. Normals point away from the crown, so the whole crown is
// shaded like one soft volume. UV2.x = depth inside the crown (0 inner, 1 outer),
// UV2.y = random per card. The instance colour is the leaf colour.
uniform sampler2D leaves : filter_linear_mipmap_anisotropic, repeat_disable;
varying flat vec3 tone;
void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	tone = COLOR.rgb * mix(0.72, 1.28, UV2.y);
	float sway = sin(TIME * 1.2 + origin.x * 0.7 + origin.z) * 0.04;
	float flutter = sin(TIME * 3.1 + VERTEX.x * 2.3 + VERTEX.z * 3.1 + UV2.y * 6.0) * 0.02;
	VERTEX.xz += (sway + flutter) * smoothstep(1.5, 6.0, VERTEX.y);
}
void fragment() {
	vec4 leaf = texture(leaves, UV);
	ALPHA = leaf.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }   // keep the outward crown normal on both sides
	ALBEDO = tone * leaf.r * mix(0.42, 1.12, UV2.x);
	AO = mix(0.45, 1.0, UV2.x);
	BACKLIGHT = tone * 0.55;
	ROUGHNESS = 0.8;
	SPECULAR = 0.15;
}
