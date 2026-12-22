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
varying vec3 world_normal;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() { world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; info = UV2; world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL); }

// Looks into a box-shaped room through its open front ("interior mapping"): no geometry is
// needed, the view ray is intersected with walls, floor and ceiling. p = entry point,
// d = ray (x along the wall, y up, z into the building). Returns colour, a = depth 0..1.
vec4 room(vec3 p, vec3 d, vec3 size, float seed, bool shop) {
	vec3 far = mix(vec3(0.0), size, step(0.0, d));
	vec3 t3 = (far - p) / (d + sign(d + 1e-6) * 1e-5);
	float t = min(min(t3.x, t3.y), t3.z);
	vec3 h = p + d * t;
	float r = hash(vec2(seed, 3.1));
	vec3 walls = mix(vec3(0.52, 0.46, 0.38), vec3(0.44, 0.50, 0.53), r) * (0.7 + 0.5 * hash(vec2(seed, 8.7)));
	vec3 c;
	if (t == t3.y) {
		c = d.y > 0.0 ? vec3(0.62) : mix(vec3(0.22, 0.14, 0.08), vec3(0.24), step(0.6, r));
		if (d.y > 0.0 && abs(h.x / size.x - 0.5) < 0.16 && fract(h.z * 0.6) < 0.7) { c = vec3(2.2); }
	} else if (t == t3.z) {
		c = walls;
		vec2 q = h.xy / size.xy;
		if (shop) {                                   // shelves with goods
			vec2 s = vec2(h.x * (2.5 + 4.0 * hash(vec2(floor(h.y * 2.3), seed))), h.y * 2.3);
			vec2 k = floor(s);
			vec3 goods = vec3(hash(k + seed), hash(k + seed + 5.0), hash(k + seed + 9.0));
			if (q.y < 0.72 && fract(s.y) > 0.12 && fract(s.x) > 0.08) { c = mix(vec3(0.30, 0.22, 0.15), goods, 0.45) * (0.35 + 0.5 * goods.x); }
			else if (q.y < 0.74) { c = vec3(0.12, 0.09, 0.07); }
		} else if (abs(q.x - 0.3 - 0.4 * r) < 0.13 && abs(q.y - 0.58) < 0.16) {
			c = vec3(hash(vec2(seed, 1.0)), hash(vec2(seed, 2.0)), hash(vec2(seed, 4.0))) * 0.6;   // picture
		} else if (q.y < 0.30 && abs(q.x - 0.5) < 0.32) { c *= 0.35; }                         // furniture
	} else {
		c = walls * 0.82;
	}
	return vec4(c * mix(1.0, 0.55, h.z / size.z), h.z / size.z);
}
void fragment() {
	float dirt = texture(noise_soft, vec2(world.x + world.z, world.y * 0.35) * 0.03).r;
	vec3 wall = COLOR.rgb * (0.90 + 0.16 * (texture(noise_fine, vec2(world.x + world.z, world.y) * 0.5).r - 0.5)) * (1.06 - 0.28 * dirt);
	ALBEDO = wall;
	ROUGHNESS = 0.86;
	SPECULAR = 0.3;
	if (world_normal.y > 0.7) {          // roofs: gravel, membrane joints, puddle stains
		float gravel = texture(noise_fine, world.xz * 1.7).r;
		vec2 seam = abs(fract(world.xz / vec2(7.0, 5.0)) - 0.5) * vec2(7.0, 5.0);
		float joint = smoothstep(0.06, 0.02, min(3.5 - seam.x, 2.5 - seam.y));
		ALBEDO = mix(vec3(0.20, 0.195, 0.185), COLOR.rgb, 0.22) * (0.65 + 0.6 * gravel) * (1.0 - 0.4 * joint) * (1.15 - 0.5 * smoothstep(0.45, 0.7, texture(noise_soft, world.xz * 0.02).r));
	}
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
		SPECULAR = mix(SPECULAR, shop ? 0.42 : 0.7, glass);
		float lit = shop ? step(0.25, r) : step(style == 1 ? 0.78 : 0.68, hash(id * 3.1 + info.y * 5.0));
		vec3 inside = pane;
		if (glass > 0.01 && fw.x < 0.25) {
			vec3 n = normalize(world_normal);
			vec3 along = normalize(cross(vec3(0.0, 1.0, 0.0), n));
			float turn = dFdx(UV.x) * dot(dFdx(world), along) + dFdy(UV.x) * dot(dFdy(world), along);
			vec3 view = normalize(world - CAMERA_POSITION_WORLD);
			vec3 d = vec3(dot(view, along) * (turn < 0.0 ? -1.0 : 1.0), view.y, max(-dot(view, n), 0.02));
			vec3 size = vec3(cell, shop ? 6.0 : 4.2);
			vec4 seen = room(vec3(f * cell, 0.0), d, size, hash(id + info.y * 3.7) * 91.0, shop);
			inside = mix(seen.rgb, pane, smoothstep(0.10, 0.25, fw.x)) * (1.0 - curtain * 0.75);
			ALBEDO = mix(ALBEDO, inside * (shop ? 0.42 : 0.20) + pane * 0.4, glass * (1.0 - reveal * 0.7) * (1.0 - bar * 0.8) * (1.0 - curtain * 0.7) * (style == 2 && !shop ? 0.45 : 1.0));
		}
		vec3 lamp = mix(vec3(1.0, 0.62, 0.30), vec3(0.85, 0.92, 1.0), step(0.75, hash(id + 9.0)) * 0.8);
		EMISSION = lamp * mix(vec3(0.75), inside * 1.7, fw.x < 0.25 ? 1.0 : 0.0) * glass * lit * (shop ? 1.0 : 0.6) * (0.55 + 0.45 * r) * night_amount * (1.0 - reveal) * (1.0 - 0.5 * bar);
	}
}
