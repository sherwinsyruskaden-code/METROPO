shader_type spatial;
render_mode depth_draw_never;
// Thermoplastic road paint, worn off where the noise is high. COLOR = paint colour.
uniform sampler2D noise_fine : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_soft : repeat_enable, filter_linear_mipmap;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float wear = texture(noise_fine, world.xz * 0.55).r * 0.62 + texture(noise_soft, world.xz * 0.06).r * 0.38;
	ALBEDO = COLOR.rgb * (0.80 + 0.25 * texture(noise_fine, world.xz * 1.9).r);
	ALPHA = 0.95 - 0.5 * smoothstep(0.58, 0.76, wear);
	ROUGHNESS = 0.62;
}
