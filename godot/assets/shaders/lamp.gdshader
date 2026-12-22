shader_type spatial;
render_mode unshaded;
// Signal lamps: COLOR = lens colour, INSTANCE_CUSTOM.x = 1 when lit.
varying vec3 tone;
void vertex() { tone = COLOR.rgb * mix(0.05, 5.5, INSTANCE_CUSTOM.x) + vec3(0.01); }
void fragment() { ALBEDO = tone; }
