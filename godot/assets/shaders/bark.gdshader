shader_type spatial;
uniform sampler2D noise_fine : repeat_enable, filter_linear_mipmap;
varying vec3 local_pos;
void vertex() { local_pos = VERTEX; }
void fragment() {
	ALBEDO = vec3(0.115, 0.085, 0.06) * (0.6 + 0.8 * texture(noise_fine, vec2(local_pos.x + local_pos.z, local_pos.y * 0.15) * 1.4).r);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
}
