shader_type spatial;
// Street furniture built with MeshKit: UV.x = material id, CUSTOM1 = tint.
global uniform float night_amount;
varying flat int material;
varying vec3 tint;
void vertex() { material = int(UV.x + 0.5); tint = CUSTOM1.rgb; }
void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.7;
	if (material == 1) { ALBEDO = vec3(0.05, 0.07, 0.08); ROUGHNESS = 0.05; SPECULAR = 0.8; }
	else if (material == 3) { METALLIC = 0.6; ROUGHNESS = 0.45; }
	else if (material == 4) { ALBEDO = vec3(0.6); EMISSION = tint * night_amount * 6.0; ROUGHNESS = 0.3; }
}
