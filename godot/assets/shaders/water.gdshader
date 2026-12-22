shader_type spatial;
uniform sampler2D noise_soft : repeat_enable, filter_linear_mipmap;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float height(vec2 p) {
	return texture(noise_soft, p * 0.11 + TIME * 0.006).r + texture(noise_soft, p * 0.17 - TIME * 0.008).r;
}
void fragment() {
	vec2 p = world.xz;
	float h = height(p);
	vec3 n = normalize(vec3((h - height(p + vec2(0.15, 0.0))) * 0.9, 1.0, (h - height(p + vec2(0.0, 0.15))) * 0.9));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	ALBEDO = vec3(0.018, 0.040, 0.042);
	ROUGHNESS = 0.05;
	SPECULAR = 0.7;
}
