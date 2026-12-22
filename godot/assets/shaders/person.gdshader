shader_type spatial;
// Walking people (decoration). INSTANCE_CUSTOM = (speed m/s, start 0..1, path length m,
// clothing seed). CUSTOM0 = limb joint, w = swing direction and size.
uniform float clock_s = 0.0;
varying flat int part;
varying flat vec3 top_color;
varying flat float seed;
varying flat float presence;
void vertex() {
	part = int(UV.x + 0.5);
	top_color = COLOR.rgb;
	seed = INSTANCE_CUSTOM.w;
	float len = INSTANCE_CUSTOM.z;
	float d = mod(clock_s * INSTANCE_CUSTOM.x + INSTANCE_CUSTOM.y * len, len);
	presence = clamp(min(d, len - d) / 1.5, 0.0, 1.0);
	float stride = d * 4.3;                       // steps follow the distance walked
	float angle = sin(stride) * CUSTOM0.w;
	vec3 p = VERTEX - CUSTOM0.xyz;
	float c = cos(angle), s = sin(angle);
	if (abs(CUSTOM0.w) > 0.001) {
		mat3 swing = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
		p = swing * p;
		NORMAL = swing * NORMAL;
		VERTEX = p + CUSTOM0.xyz;
	}
	VERTEX.y += abs(cos(stride)) * 0.025 - 0.025;
	VERTEX.z -= d / length(MODEL_MATRIX[2].xyz);
}
void fragment() {
	if (presence < 0.999 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) >= presence) { discard; }
	vec3 skin = mix(vec3(0.62, 0.40, 0.29), vec3(0.13, 0.07, 0.045), fract(seed * 7.3));
	vec3 trousers = mix(vec3(0.035, 0.05, 0.09), vec3(0.20, 0.17, 0.13), step(0.6, fract(seed * 13.7)));
	vec3 hair = mix(vec3(0.02, 0.015, 0.012), vec3(0.22, 0.13, 0.06), fract(seed * 23.1) * fract(seed * 5.0));
	ALBEDO = part == 0 ? top_color : part == 1 ? trousers : part == 2 ? skin : part == 3 ? hair : vec3(0.04);
	ROUGHNESS = part == 2 ? 0.55 : 0.9;
	SPECULAR = 0.25;
}
