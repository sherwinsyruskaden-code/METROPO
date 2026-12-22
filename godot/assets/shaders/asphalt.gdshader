shader_type spatial;
// Road surface. UV = (metres across from the road centre, metres along); UV2.x = 1 inside a
// junction, where no wheel tracks are drawn.
uniform sampler2D noise_fine : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_soft : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_cells : repeat_enable, filter_linear_mipmap;
varying vec3 world;
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = world.xz;
	float grain = texture(noise_fine, p * 0.9).r;
	float speck = texture(noise_fine, p * 3.7 + 0.31).r;
	float patches = texture(noise_soft, p * 0.018).r;
	float stains = texture(noise_soft, p * 0.075 + 0.4).r;
	float crack = 1.0 - smoothstep(0.0, 0.035, texture(noise_cells, p * 0.022 + stains * 0.02).r);
	float in_lane = fract(abs(UV.x) / 3.5) * 3.5;
	float track = exp(-pow((in_lane - 0.95) / 0.28, 2.0)) + exp(-pow((in_lane - 2.55) / 0.28, 2.0));
	float oil = exp(-pow((in_lane - 1.75) / 0.35, 2.0)) * smoothstep(0.45, 0.8, stains);
	float roads = 1.0 - UV2.x;
	vec3 base = mix(vec3(0.060, 0.061, 0.064), vec3(0.092, 0.091, 0.090), patches);
	base *= 0.80 + 0.42 * grain;
	base += vec3(0.05) * smoothstep(0.62, 0.85, speck);
	base *= 1.0 - roads * (0.16 * track + 0.35 * oil);
	base *= 1.0 - 0.55 * crack * smoothstep(0.45, 0.65, patches);
	ALBEDO = base;
	ROUGHNESS = clamp(0.90 - roads * 0.13 * track - 0.25 * oil * roads + 0.1 * (grain - 0.5), 0.45, 1.0);
	SPECULAR = 0.4;
	vec2 e = vec2(0.02, 0.0);
	float hx = texture(noise_fine, (p + e.xy) * 0.9).r - grain;
	float hz = texture(noise_fine, (p + e.yx) * 0.9).r - grain;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-hx * 1.2, 1.0, -hz * 1.2)), 0.0)).xyz);
}
