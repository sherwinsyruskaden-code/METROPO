shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 2.0, clamp(1.0 - UV.y, 0.0, 1.0));   // y = 0 at the bumper
	float spread = mix(0.45, 1.0, p.y);
	float side = 1.0 - smoothstep(0.25, 1.0, abs(p.x) / spread);
	float lengthwise = smoothstep(0.0, 0.12, p.y) * pow(1.0 - p.y, 1.3);
	ALBEDO = COLOR.rgb * side * lengthwise * 0.30 * COLOR.a;
}
