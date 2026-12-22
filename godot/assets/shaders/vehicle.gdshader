shader_type spatial;
// One material for every vehicle. Vertex data comes from MeshKit, instance data from
// VehicleFleetView: INSTANCE_CUSTOM = (wheel roll, steering angle, lamp bits, visibility),
// COLOR.a = dirt.
// Lamp bits: 1 brake, 2 left indicator, 4 right indicator, 8 night lights.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

varying flat int material;
varying flat int lamp;
varying flat int bits;
varying vec3 local_pos;
varying vec3 tint;
varying flat float dirt;
varying flat float presence;

void vertex() {
	material = int(UV.x + 0.5);
	lamp = int(UV.y + 0.5);
	bits = int(INSTANCE_CUSTOM.z + 0.5);
	dirt = COLOR.a;
	presence = INSTANCE_CUSTOM.w;
	tint = material == 0 ? COLOR.rgb : CUSTOM1.rgb;
	local_pos = VERTEX;
	if (CUSTOM0.w > 0.5) {
		vec3 p = VERTEX - CUSTOM0.xyz;
		float c = cos(INSTANCE_CUSTOM.x), s = sin(INSTANCE_CUSTOM.x);
		mat3 roll = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, c, s), vec3(0.0, -s, c));
		p = roll * p;
		NORMAL = roll * NORMAL;
		if (CUSTOM0.w > 1.5) {
			float cs = cos(INSTANCE_CUSTOM.y), sn = sin(INSTANCE_CUSTOM.y);
			mat3 steer = mat3(vec3(cs, 0.0, -sn), vec3(0.0, 1.0, 0.0), vec3(sn, 0.0, cs));
			p = steer * p;
			NORMAL = steer * NORMAL;
		}
		VERTEX = p + CUSTOM0.xyz;
	}
}

void fragment() {
	// ordered dither while a vehicle enters or leaves the network
	if (presence < 0.999 && fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715)))) >= presence) { discard; }
	ALBEDO = tint;
	if (material == 0) {            // paint: clear coat over a slightly metallic base
		float grime = dirt * smoothstep(0.75, 0.2, local_pos.y);
		ALBEDO = mix(tint, vec3(0.16, 0.14, 0.12), grime * 0.5);
		METALLIC = 0.35;
		ROUGHNESS = 0.34 + grime * 0.4;
		CLEARCOAT = 1.0 - grime;
		CLEARCOAT_ROUGHNESS = 0.05;
	} else if (material == 1) {     // tinted glass
		ALBEDO = vec3(0.012, 0.016, 0.020);
		METALLIC = 0.0;
		SPECULAR = 0.9;
		ROUGHNESS = 0.04;
	} else if (material == 2) {     // plastic
		ROUGHNESS = 0.62;
		SPECULAR = 0.35;
	} else if (material == 3) {     // metal
		METALLIC = 0.9;
		ROUGHNESS = 0.32;
	} else if (material == 5) {     // rubber
		ROUGHNESS = 0.88;
		SPECULAR = 0.25;
	} else if (material == 6) {
		ROUGHNESS = 0.65;
	} else {                        // lamps: lens colour plus light when on
		bool night = (bits & 8) != 0;
		vec3 lens = vec3(0.75);
		vec3 glow = vec3(0.0);
		if (lamp == 1) {
			glow = vec3(1.0, 0.95, 0.85) * (night ? 9.0 : 0.6);
		} else if (lamp == 2) {
			lens = vec3(0.30, 0.008, 0.008);
			glow = vec3(1.0, 0.03, 0.015) * ((bits & 1) != 0 ? 7.0 : (night ? 1.3 : 0.0));
		} else if (lamp == 3) {
			lens = vec3(0.42, 0.16, 0.02);
			glow = vec3(1.0, 0.36, 0.02) * ((bits & 2) != 0 ? 7.0 : 0.0);
		} else if (lamp == 4) {
			lens = vec3(0.42, 0.16, 0.02);
			glow = vec3(1.0, 0.36, 0.02) * ((bits & 4) != 0 ? 7.0 : 0.0);
		} else {
			lens = vec3(0.55, 0.40, 0.12);
			glow = vec3(1.0, 0.62, 0.18) * (night ? 1.6 : 0.5);
		}
		ALBEDO = lens;
		ROUGHNESS = 0.12;
		SPECULAR = 0.8;
		EMISSION = glow;
	}
}
