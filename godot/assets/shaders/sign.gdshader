shader_type spatial;
// Raised shop letters, lit at night. COLOR = letter colour.
global uniform float night_amount;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.4;
	EMISSION = COLOR.rgb * (0.08 + 2.6 * night_amount);
}
