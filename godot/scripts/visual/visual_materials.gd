class_name VisualMaterials
extends RefCounted
## Shared shader materials and the noise textures they use. Everything is generated at
## start-up, so the repository holds no image files.

static var _cache: Dictionary = {}
static var _noise: Dictionary = {}


static func shader(name: String) -> ShaderMaterial:
	if not _cache.has(name):
		var m := ShaderMaterial.new()
		m.shader = load("res://assets/shaders/%s.gdshader" % name)
		for u: Dictionary in m.shader.get_shader_uniform_list():
			if u["name"] == "noise_fine":
				m.set_shader_parameter("noise_fine", noise("fine", 0.06, 4))
			elif u["name"] == "noise_soft":
				m.set_shader_parameter("noise_soft", noise("soft", 0.012, 5))
			elif u["name"] == "noise_cells":
				m.set_shader_parameter("noise_cells", noise("cells", 0.02, 1, FastNoiseLite.TYPE_CELLULAR))
			elif u["name"] == "leaves":
				m.set_shader_parameter("leaves", _leaf_texture())
		_cache[name] = m
	return _cache[name]


## A cluster of leaves: brightness in the colour channels, shape in alpha.
static func _leaf_texture() -> ImageTexture:
	const SIZE: int = 128
	var img: Image = Image.create_empty(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.8, 0.8, 0.8, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i: int in 46:
		var ang: float = rng.randf() * TAU
		var c: Vector2 = Vector2(SIZE, SIZE) * 0.5 + Vector2.from_angle(ang) * sqrt(rng.randf()) * SIZE * 0.40
		var axis: Vector2 = Vector2.from_angle(ang + rng.randf_range(-0.9, 0.9))
		var shade: float = rng.randf_range(0.62, 1.0)
		for y: int in range(-11, 12):
			for x: int in range(-11, 12):
				var p := Vector2(x, y)
				var a: float = p.dot(axis) / 10.5
				var b: float = p.dot(axis.orthogonal()) / 4.8
				var at := Vector2i(c + p)
				if absf(b) < 1.0 - a * a and at.x >= 0 and at.y >= 0 and at.x < SIZE and at.y < SIZE:
					var v: float = shade * (0.82 if absf(b) < 0.12 else 1.0)
					img.set_pixelv(at, Color(v, v, v, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## Materials are shared between sessions; drop them when the app shuts down.
static func clear() -> void:
	_cache.clear()
	_noise.clear()


static func noise(key: String, frequency: float, octaves: int, type: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> ImageTexture:
	if not _noise.has(key):
		var n := FastNoiseLite.new()
		n.seed = 7
		n.noise_type = type
		n.frequency = frequency
		n.fractal_octaves = octaves
		if type == FastNoiseLite.TYPE_CELLULAR:
			n.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		var img: Image = n.get_seamless_image(512, 512)
		img.generate_mipmaps()
		_noise[key] = ImageTexture.create_from_image(img)
	return _noise[key]


static func plain(key: String, albedo: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	if not _cache.has("plain_" + key):
		var m := StandardMaterial3D.new()
		m.albedo_color = albedo
		m.roughness = roughness
		m.metallic = metallic
		_cache["plain_" + key] = m
	return _cache["plain_" + key]
