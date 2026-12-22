shader_type spatial;
// Pavement slabs (UV in metres) and kerb stones (UV2.x = 1).
uniform sampler2D noise_fine : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_soft : repeat_enable, filter_linear_mipmap;
varying vec3 world;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 size = UV2.x > 0.5 ? vec2(1.0, 9.0) : vec2(0.9, 0.6);
	vec2 q = UV / size;
	if (UV2.x < 0.5) { q.x += 0.5 * mod(floor(q.y), 2.0); }
	vec2 cell = floor(q);
	vec2 f = abs(fract(q) - 0.5) * size;
	vec2 fw = fwidth(UV) + 0.004;
	vec2 g = smoothstep(size * 0.5 - 0.012 - fw, size * 0.5 - 0.004, f);
	float joint = max(g.x, UV2.x > 0.5 ? 0.0 : g.y) * clamp(0.05 / max(fw.x, fw.y), 0.0, 1.0);
	float grime = texture(noise_soft, world.xz * 0.05).r;
	float grain = texture(noise_fine, world.xz * 0.8).r;
	vec3 base = UV2.x > 0.5 ? vec3(0.36, 0.355, 0.34) : vec3(0.30, 0.292, 0.275);
	base *= 0.86 + 0.18 * hash(cell) + 0.22 * (grain - 0.5) - 0.28 * smoothstep(0.45, 0.75, grime);
	ALBEDO = COLOR.rgb * mix(base, base * 0.42, joint);
	ROUGHNESS = 0.88;
	SPECULAR = 0.3;
}
