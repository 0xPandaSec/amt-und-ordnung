extends RefCounted
## Baukasten für den Graukasten: Primitive, Materialien, Lampen, Stühle.
## Wird per preload eingebunden (kein class_name, damit das Projekt ohne
## vorherigen Editor-Scan startet).

const CARD_W := 0.086
const CARD_H := 0.120


# ---------------------------------------------------------------- Materialien
static func mat(color: Color, roughness: float = 0.85, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


## Haut: Subsurface-Scattering, damit Gesichter nicht wie Plastik wirken.
static func skin_mat(color: Color) -> StandardMaterial3D:
	var m := mat(color, 0.58)
	m.subsurf_scatter_enabled = true
	m.subsurf_scatter_strength = 0.45
	m.subsurf_scatter_skin_mode = true
	m.rim_enabled = true
	m.rim = 0.18
	m.rim_tint = 0.6
	m.normal_enabled = true
	m.normal_texture = noise_tex(0.9, 256, true, 1.2, 3, 41)
	m.normal_scale = 0.25
	m.uv1_scale = Vector3(6, 6, 6)
	return m


## Stoff: feines Rauschen als Normal Map, kein Glanz.
static func cloth_mat(color: Color, weave: float = 0.55) -> StandardMaterial3D:
	var m := mat(color, 0.96)
	m.normal_enabled = true
	m.normal_texture = noise_tex(1.6, 256, true, 3.0, 2, 17)
	m.normal_scale = weave
	m.uv1_scale = Vector3(9, 9, 9)
	m.rim_enabled = true
	m.rim = 0.08
	m.rim_tint = 0.8
	return m


static var _noise_cache := {}


## Kachelbare Rauschtextur, gecacht nach Parametern.
static func noise_tex(freq: float, size: int = 512, normal: bool = false, bump: float = 4.0,
		octaves: int = 5, seed_v: int = 1) -> NoiseTexture2D:
	var key := "%s|%d|%s|%s|%d|%d" % [freq, size, normal, bump, octaves, seed_v]
	if _noise_cache.has(key):
		return _noise_cache[key]
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq / float(size) * 8.0
	n.fractal_octaves = octaves
	n.seed = seed_v
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.noise = n
	t.as_normal_map = normal
	t.bump_strength = bump
	_noise_cache[key] = t
	return t


## Flächenmaterial mit Farbvariation (Ramp dunkel -> hell) und Relief.
## Triplanar in Weltkoordinaten: keine UVs nötig, nichts verzerrt an Box-Kanten.
static func surface(light: Color, dark: Color, freq: float, uv_scale: float,
		roughness: float = 0.9, bump: float = 3.0, seed_v: int = 1,
		normal_strength: float = 0.6, axis_scale: Vector3 = Vector3.ONE) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var albedo := noise_tex(freq, 512, false, 0.0, 6, seed_v)
	var ramp := Gradient.new()
	ramp.set_color(0, dark)
	ramp.set_color(1, light)
	var colored := albedo.duplicate() as NoiseTexture2D
	colored.color_ramp = ramp
	m.albedo_texture = colored
	m.normal_enabled = true
	m.normal_texture = noise_tex(freq * 1.7, 512, true, bump, 5, seed_v + 7)
	m.normal_scale = normal_strength
	m.roughness = roughness
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = axis_scale * uv_scale
	return m


## Holz mit Maserung: Rauschen stark entlang einer Achse gestreckt.
static func wood_mat(light: Color, dark: Color, roughness: float = 0.55,
		grain_along_x: bool = false, seed_v: int = 3) -> StandardMaterial3D:
	var axis := Vector3(0.35, 0.35, 3.2) if not grain_along_x else Vector3(3.2, 0.35, 0.35)
	var m := surface(light, dark, 2.4, 1.0, roughness, 1.6, seed_v, 0.35, axis)
	return m


static func card_mat(tex: Texture2D, glow: float = 0.07,
		tint: Color = Color(1, 1, 1)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = tint
	# matt wie Karton: Glanzlichter der Lampe würden die Karte auswaschen
	m.roughness = 0.82
	m.metallic_specular = 0.25
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	# Karten sollen auch im Halbschatten lesbar bleiben.
	m.emission_enabled = glow > 0.001
	m.emission = Color(1.0, 1.0, 1.0)
	m.emission_texture = tex
	m.emission_energy_multiplier = glow
	return m


# -------------------------------------------------------------------- Meshes
static func box(parent: Node3D, size: Vector3, pos: Vector3, material: Material,
		rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	parent.add_child(mi)
	mi.position = pos
	mi.rotation_degrees = rot
	return mi


static func quad(parent: Node3D, size: Vector2, pos: Vector3, material: Material,
		rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := QuadMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	parent.add_child(mi)
	mi.position = pos
	mi.rotation_degrees = rot
	return mi


static func cyl(parent: Node3D, radius: float, height: float, pos: Vector3, material: Material,
		rot: Vector3 = Vector3.ZERO, top_radius: float = -1.0, segments: int = 24) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = radius if top_radius < 0.0 else top_radius
	mesh.height = height
	mesh.radial_segments = segments
	mesh.rings = 1
	mi.mesh = mesh
	mi.material_override = material
	parent.add_child(mi)
	mi.position = pos
	mi.rotation_degrees = rot
	return mi


static func sphere(parent: Node3D, radius: float, pos: Vector3, material: Material,
		scale_v: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 20
	mesh.rings = 10
	mi.mesh = mesh
	mi.material_override = material
	parent.add_child(mi)
	mi.position = pos
	mi.scale = scale_v
	return mi


static func torus(parent: Node3D, inner: float, outer: float, pos: Vector3, material: Material,
		rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := TorusMesh.new()
	mesh.inner_radius = inner
	mesh.outer_radius = outer
	mesh.rings = 28
	mesh.ring_segments = 12
	mi.mesh = mesh
	mi.material_override = material
	parent.add_child(mi)
	mi.position = pos
	mi.rotation_degrees = rot
	return mi


## Ellipsoid mit Außenmaß size (Kugel mit Radius 0.5, skaliert). Grundform für alles Organische.
static func blob(parent: Node3D, center: Vector3, size: Vector3, material: Material,
		rot: Vector3 = Vector3.ZERO, segments: int = 24) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = segments
	mesh.rings = segments / 2
	mi.mesh = mesh
	mi.material_override = material
	parent.add_child(mi)
	mi.position = center
	mi.rotation_degrees = rot
	mi.scale = size
	return mi


## Kapsel zwischen zwei Punkten: runde Arme, Beine, Finger, Rohre.
static func capsule(parent: Node3D, a: Vector3, b: Vector3, radius: float,
		material: Material, segments: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = a.distance_to(b) + radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = 6
	mi.mesh = mesh
	mi.material_override = material
	parent.add_child(mi)
	mi.position = (a + b) * 0.5
	var y := (b - a).normalized()
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	mi.basis = Basis(x, y, x.cross(y).normalized())
	return mi


## Balken/Körperteil zwischen zwei Punkten (für Arme und Beine).
static func limb(parent: Node3D, a: Vector3, b: Vector3, thickness: float, material: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(thickness, thickness, a.distance_to(b))
	mi.mesh = mesh
	mi.material_override = material
	parent.add_child(mi)
	mi.position = (a + b) * 0.5
	mi.basis = Basis.looking_at((b - a).normalized(), Vector3.UP)
	return mi


# --------------------------------------------------------------------- Licht
static func omni(parent: Node3D, pos: Vector3, color: Color, energy: float, range_m: float,
		shadows: bool = false) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = range_m
	l.omni_attenuation = 1.4
	l.shadow_enabled = shadows
	l.light_size = 0.08
	parent.add_child(l)
	return l


# ------------------------------------------------------------------- Möbel
## Stuhl, standardmäßig mit Blick nach -Z (Lehne bei +Z).
static func chair(parent: Node3D, pos: Vector3, yaw_deg: float, wood: Material, dark: Material) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	root.position = pos
	root.rotation_degrees.y = yaw_deg

	box(root, Vector3(0.44, 0.05, 0.44), Vector3(0, 0.44, 0), wood)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(root, Vector3(0.045, 0.44, 0.045), Vector3(0.185 * sx, 0.22, 0.185 * sz), dark)
	box(root, Vector3(0.045, 0.52, 0.045), Vector3(-0.185, 0.71, 0.20), dark)
	box(root, Vector3(0.045, 0.52, 0.045), Vector3(0.185, 0.71, 0.20), dark)
	box(root, Vector3(0.40, 0.15, 0.035), Vector3(0, 0.88, 0.205), wood)
	box(root, Vector3(0.34, 0.07, 0.028), Vector3(0, 0.72, 0.205), wood)
	return root


## Kartenstapel: ein Papierblock plus Deckblatt.
static func card_stack(parent: Node3D, pos: Vector3, count: int, back: Material,
		yaw_deg: float = 0.0) -> void:
	var h := 0.0017 * float(count)
	box(parent, Vector3(CARD_W, h, CARD_H), pos + Vector3(0, h * 0.5, 0),
			mat(Color("ded7c6"), 0.9), Vector3(0, yaw_deg, 0))
	quad(parent, Vector2(CARD_W, CARD_H), pos + Vector3(0, h + 0.0009, 0), back,
			Vector3(-90, yaw_deg, 0))


## Einzelne Karte flach auf dem Tisch.
static func card_flat(parent: Node3D, pos: Vector3, yaw_deg: float, face: Material,
		edge: Material) -> void:
	box(parent, Vector3(CARD_W, 0.0012, CARD_H), pos + Vector3(0, 0.0006, 0),
			edge, Vector3(0, yaw_deg, 0))
	quad(parent, Vector2(CARD_W, CARD_H), pos + Vector3(0, 0.0014, 0), face,
			Vector3(-90, yaw_deg, 0))
