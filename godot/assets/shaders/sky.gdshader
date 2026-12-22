shader_type sky;
// Gradient sky with drifting clouds, sun disc, moon light and stars. Also the source of
// all reflections, so the lower half is a neutral city grey rather than green.
uniform vec3 zenith : source_color = vec3(0.13, 0.30, 0.62);
uniform vec3 horizon : source_color = vec3(0.62, 0.73, 0.84);
uniform vec3 ground : source_color = vec3(0.20, 0.20, 0.20);
uniform vec3 cloud_light : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_dark : source_color = vec3(0.55, 0.60, 0.68);
uniform float cloud_cover = 0.5;
uniform float energy = 1.0;
uniform float stars = 0.0;
uniform sampler2D noise_soft : repeat_enable, filter_linear;
float hash(vec3 p) { return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453); }
void sky() {
	float h = EYEDIR.y;
	vec3 col = mix(horizon, zenith, pow(clamp(h, 0.0, 1.0), 0.48));
	if (LIGHT0_ENABLED) {
		float d = max(dot(EYEDIR, LIGHT0_DIRECTION), 0.0);
		col += LIGHT0_COLOR * (pow(d, 9.0) * 0.16 + pow(d, 180.0) * 0.5) * (1.0 - stars);
		if (!AT_CUBEMAP_PASS) { col += LIGHT0_COLOR * smoothstep(0.99965, 0.99985, d) * 14.0 * (1.0 - stars * 0.9); }
	}
	if (h > 0.01) {
		vec2 p = EYEDIR.xz / (h + 0.10);
		float n = texture(noise_soft, p * 0.055 + TIME * 0.00035).r * 0.66 + texture(noise_soft, p * 0.19 - TIME * 0.0002).r * 0.34;
		float n2 = texture(noise_soft, p * 0.055 + TIME * 0.00035 + LIGHT0_DIRECTION.xz * 0.012).r;
		float c = smoothstep(1.0 - cloud_cover, 1.18 - cloud_cover * 0.75, n) * smoothstep(0.01, 0.22, h);
		col = mix(col, mix(cloud_light, cloud_dark, clamp((n2 - 0.35) * 1.7, 0.0, 1.0)), c * 0.86);
		vec3 cell = floor(EYEDIR * 260.0);
		col += vec3(step(0.9988, hash(cell))) * hash(cell + 3.0) * stars * (1.0 - c) * 0.9;
	} else {
		col = AT_CUBEMAP_PASS ? mix(horizon * 0.8, ground, smoothstep(0.0, -0.12, h)) : horizon;
	}
	COLOR = col * energy;
}
