class_name SkyView
extends Node3D
## Sun, sky and post-processing with three times of day. Rendering only.

const NAMES: Array[String] = ["Day", "Sunset", "Night"]

var index: int = 0
var environment: Environment

var _high: bool = false
var _sun: DirectionalLight3D
var _sky: ShaderMaterial


func build(shadow_distance_m: float) -> void:
	_sun = DirectionalLight3D.new()
	_sun.name = "Sun"
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	_sun.directional_shadow_max_distance = shadow_distance_m
	_sun.directional_shadow_split_1 = 0.06
	_sun.directional_shadow_split_2 = 0.16
	_sun.directional_shadow_split_3 = 0.42
	_sun.directional_shadow_fade_start = 0.85
	_sun.shadow_normal_bias = 2.2
	_sun.shadow_bias = 0.09
	_sun.light_angular_distance = 0.6
	add_child(_sun)
	_sky = VisualMaterials.shader("sky")
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	environment.ssao_enabled = true
	environment.ssao_radius = 1.6
	environment.ssao_intensity = 2.2
	environment.glow_enabled = true
	environment.glow_intensity = 0.55
	environment.glow_bloom = 0.02
	environment.glow_hdr_threshold = 1.3
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_depth_begin = 320.0
	environment.fog_depth_end = 1500.0
	environment.fog_depth_curve = 1.2
	environment.fog_sky_affect = 0.0
	environment.adjustment_enabled = true
	environment.adjustment_contrast = 1.08
	environment.adjustment_saturation = 1.12
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = environment
	add_child(we)
	set_time(0)


## High adds bounced light (SSIL), light shafts in thin haze and finer edges; Balanced is
## for weaker graphics chips. Changes the picture only.
func set_quality(high: bool) -> void:
	_high = high
	environment.ssil_enabled = high
	environment.ssil_radius = 5.0
	environment.ssil_intensity = 0.9
	RenderingServer.directional_shadow_atlas_set_size(8192 if high else 4096, true)
	get_viewport().msaa_3d = Viewport.MSAA_4X if high else Viewport.MSAA_2X
	_update_haze()


func _update_haze() -> void:
	environment.volumetric_fog_enabled = _high and index > 0
	environment.volumetric_fog_density = 0.0012 if index == 1 else 0.0045
	environment.volumetric_fog_albedo = Color(0.9, 0.92, 1.0)
	environment.volumetric_fog_length = 140.0
	environment.volumetric_fog_ambient_inject = 0.1
	environment.volumetric_fog_sky_affect = 0.0


## 0 = day, 1 = sunset, 2 = night. Returns how dark it is (0..1).
func set_time(i: int) -> float:
	index = posmod(i, NAMES.size())
	var p: Dictionary = [
		{"rot": Vector3(-47, 38, 0), "fill": Color(0.80, 0.80, 0.78), "col": Color(1.0, 0.955, 0.88), "e": 2.1, "amb": 0.85, "exp": 1.0,
			"zen": Color(0.13, 0.30, 0.62), "hor": Color(0.62, 0.74, 0.86), "cl": Color(1, 0.99, 0.97), "cd": Color(0.60, 0.65, 0.73), "se": 1.0, "st": 0.0, "fog": 1.0, "night": 0.0},
		{"rot": Vector3(-12, 62, 0), "fill": Color(0.50, 0.50, 0.62), "col": Color(1.0, 0.70, 0.43), "e": 2.1, "amb": 0.85, "exp": 1.05,
			"zen": Color(0.12, 0.20, 0.42), "hor": Color(0.86, 0.60, 0.42), "cl": Color(1.0, 0.74, 0.55), "cd": Color(0.38, 0.30, 0.40), "se": 0.8, "st": 0.0, "fog": 1.0, "night": 0.35},
		{"rot": Vector3(-38, -40, 0), "fill": Color(0.30, 0.36, 0.55), "col": Color(0.55, 0.68, 1.0), "e": 0.16, "amb": 1.5, "exp": 1.2,
			"zen": Color(0.012, 0.020, 0.050), "hor": Color(0.085, 0.085, 0.115), "cl": Color(0.06, 0.07, 0.10), "cd": Color(0.02, 0.025, 0.04), "se": 1.0, "st": 1.0, "fog": 1.0, "night": 1.0},
	][index]
	_sun.rotation_degrees = p["rot"]
	_sun.light_color = p["col"]
	_sun.light_energy = p["e"]
	environment.ambient_light_sky_contribution = 0.72
	environment.ambient_light_color = p["fill"]
	environment.ambient_light_energy = p["amb"]
	environment.tonemap_exposure = p["exp"]
	environment.fog_density = p["fog"]
	environment.fog_light_color = p["hor"]
	environment.fog_light_energy = p["se"]
	for u: Array in [["zenith", "zen"], ["horizon", "hor"], ["cloud_light", "cl"], ["cloud_dark", "cd"], ["energy", "se"], ["stars", "st"]]:
		_sky.set_shader_parameter(u[0], p[u[1]])
	_sky.set_shader_parameter("ground", (p["hor"] as Color) * 0.32)
	RenderingServer.global_shader_parameter_set(&"night_amount", p["night"])
	_update_haze()
	return p["night"]
