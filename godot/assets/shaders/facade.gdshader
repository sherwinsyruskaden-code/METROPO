shader_type spatial;
// Building walls. UV = metres (along the wall, height above ground), UV2 = (style, seed),
// COLOR = wall colour. UV.x < 0 marks plain surfaces (roofs, cornices, slabs).
// Styles: 0 masonry with single windows, 1 office with ribbon windows, 2 glass tower,
// 3 apartments with wide windows.
uniform sampler2D noise_soft : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_fine : repeat_enable, filter_linear_mipmap;
global uniform float night_amount;
varying vec3 world;
varying flat vec2 info;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; info = UV2; }
void fragment() {
	float dirt = texture(noise_soft, vec2(world.x + world.z, world.y * 0.35) * 0.03).r;
	vec3 wall = COLOR.rgb * (0.90 + 0.16 * (texture(noise_fine, vec2(world.x + world.z, world.y) * 0.5).r - 0.5)) * (1.06 - 0.28 * dirt);
	ALBEDO = wall;
	ROUGHNESS = 0.86;
	SPECULAR = 0.3;
	if (UV.x >= 0.0) {
		int style = int(info.x + 0.5);
		float ground_h = 4.2;
		bool shop = UV.y < ground_h;
		vec2 cell = style == 0 ? vec2(2.7, 3.2) : style == 1 ? vec2(1.6, 3.5) : style == 2 ? vec2(1.5, 3.6) : vec2(3.8, 3.1);
		vec4 win = style == 0 ? vec4(0.24, 0.76, 0.22, 0.80) : style == 1 ? vec4(0.03, 0.97, 0.30, 0.86) : style == 2 ? vec4(0.025, 0.975, 0.03, 0.97) : vec4(0.12, 0.88, 0.10, 0.84);
		vec2 q = vec2(UV.x / cell.x, (UV.y - ground_h) / cell.y);
		if (shop) {
			cell = vec2(4.2, ground_h);
			q = UV / cell;
			win = vec4(0.05, 0.95, 0.10, 0.70);
		}
		vec2 id = floor(q);
		vec2 f = fract(q);
		vec2 fw = clamp(fwidth(q), vec2(0.0005), vec2(0.5));
		float in_x = smoothstep(win.x - fw.x, win.x + fw.x, f.x) * (1.0 - smoothstep(win.y - fw.x, win.y + fw.x, f.x));
		float in_y = smoothstep(win.z - fw.y, win.z + fw.y, f.y) * (1.0 - smoothstep(win.w - fw.y, win.w + fw.y, f.y));
		float glass = in_x * in_y;
		// recessed look: dark reveal on the top and one side, light sill below
		vec2 g = (f - win.xz) / (win.yw - win.xz);
		float reveal = max(smoothstep(0.90, 0.95, g.y), smoothstep(0.07, 0.03, g.x)) * glass;
		float bar = style == 2 ? 0.0 : smoothstep(0.035, 0.015, abs(g.x - 0.5)) * glass * (fw.x < 0.03 ? 1.0 : 0.0);
		float sill = (1.0 - smoothstep(0.0, 0.05, abs(f.y - win.z + 0.03))) * in_x * (style == 0 ? 1.0 : 0.3);
		float r = hash(id + info.y * 17.0);
		float curtain = style == 2 ? 0.0 : step(0.62, hash(id * 1.7 + info.y)) * smoothstep(0.35 + 0.5 * r, 0.40 + 0.5 * r, g.y);
		vec3 pane = mix(vec3(0.035, 0.045, 0.055), vec3(0.24, 0.23, 0.21), curtain * 0.7);
		if (style == 2) { pane = mix(vec3(0.03, 0.06, 0.08), vec3(0.05, 0.09, 0.11), r); }
		if (shop) { pane = mix(vec3(0.05), vec3(0.20, 0.16, 0.10), r); wall = mix(wall, wall * 0.45, 0.7); ALBEDO = wall; }
		if (style == 1 && !shop) { ALBEDO = mix(ALBEDO, ALBEDO * 0.8, 1.0 - in_y); }
		ALBEDO = mix(ALBEDO * (1.0 + 0.25 * sill), pane, glass);
		ALBEDO = mix(ALBEDO, vec3(0.02), reveal * 0.7);
		ALBEDO = mix(ALBEDO, COLOR.rgb * 0.55, bar * 0.8);
		ROUGHNESS = mix(ROUGHNESS, 0.06, glass * (1.0 - curtain * 0.5));
		SPECULAR = mix(SPECULAR, 0.75, glass);
		float lit = shop ? step(0.25, r) : step(style == 1 ? 0.78 : 0.68, hash(id * 3.1 + info.y * 5.0));
		vec3 lamp = mix(vec3(1.0, 0.62, 0.30), vec3(0.85, 0.92, 1.0), step(0.75, hash(id + 9.0)) * 0.8);
		EMISSION = lamp * glass * lit * (shop ? 1.0 : 0.6) * (0.55 + 0.45 * r) * night_amount * (1.0 - reveal) * (1.0 - 0.5 * bar);
	}
}
