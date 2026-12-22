shader_type spatial;
uniform sampler2D noise_fine : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_soft : repeat_enable, filter_linear_mipmap;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = world.xz;
	float big = texture(noise_soft, p * 0.006).r;
	float mid = texture(noise_soft, p * 0.05).r;
	float fine = texture(noise_fine, p * 1.3).r;
	vec3 c = mix(vec3(0.045, 0.085, 0.022), vec3(0.105, 0.135, 0.045), big);
	c = mix(c, vec3(0.15, 0.135, 0.07), smoothstep(0.55, 0.8, mid) * 0.45);
	ALBEDO = c * (0.55 + 0.9 * fine);
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
