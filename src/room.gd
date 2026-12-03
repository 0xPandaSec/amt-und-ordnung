extends RefCounted
## Baut den Kellerraum: Hülle, Lampe, Möbel, Tisch, Kartenstapel, Staub.

const Kit := preload("res://src/scene_kit.gd")

const W := 5.4
const H := 2.7
const D := 6.2

const TABLE_H := 0.77
const TABLE_R := 0.74

## Sitzplätze der Gegner (Weltkoordinaten, Tischmitte = Ursprung).
const SEATS: Array[Vector3] = [
	Vector3(0.0, 0.0, -1.12),
	Vector3(-1.00, 0.0, -0.68),
	Vector3(1.00, 0.0, -0.68),
]
const PLAYER_SEAT := Vector3(0.0, 0.0, 1.60)


static func seat_yaw(pos: Vector3) -> float:
	# Stuhl schaut nach -Z; wir wollen, dass -Z zur Tischmitte zeigt.
	return rad_to_deg(atan2(pos.x, pos.z))


static func build(parent: Node3D) -> void:
	var wood := Kit.wood_mat(Color("7a5434"), Color("4a3020"), 0.6)
	var wood_dark := Kit.wood_mat(Color("4e3522"), Color("2c1d12"), 0.65, false, 8)
	_shell(parent)
	_window(parent)
	_lamp(parent)
	_furniture(parent)
	_clutter(parent)
	_table(parent, wood, wood_dark)
	_chairs(parent, wood, wood_dark)
	_dust(parent)


# ---------------------------------------------------------------------- Hülle
static func _shell(parent: Node3D) -> void:
	# Estrich mit Flecken, gekalkter Putz oben, Ölfarbe-Sockel unten (typischer Altbaukeller)
	var floor_m := Kit.surface(Color("6a645a"), Color("3a3630"), 1.1, 0.45, 0.86, 3.5, 5, 0.55)
	var plaster := Kit.surface(Color("c2b8a2"), Color("a89e88"), 0.9, 0.4, 0.95, 2.0, 9, 0.3)
	var paint := Kit.surface(Color("56664f"), Color("3e4b3a"), 1.8, 0.7, 0.38, 2.0, 13, 0.35)
	var stripe := Kit.mat(Color("2e3329"), 0.45)
	var ceil_m := Kit.surface(Color("8a8478"), Color("57534b"), 1.3, 0.5, 0.97, 2.5, 21, 0.4)
	var beam := Kit.wood_mat(Color("5b4430"), Color("2f2216"), 0.8, true, 12)

	Kit.box(parent, Vector3(W, 0.3, D), Vector3(0, -0.15, 0), floor_m)
	Kit.box(parent, Vector3(W, 0.2, D), Vector3(0, H + 0.1, 0), ceil_m)
	Kit.box(parent, Vector3(W, H, 0.2), Vector3(0, H * 0.5, -D * 0.5), plaster)
	Kit.box(parent, Vector3(W, H, 0.2), Vector3(0, H * 0.5, D * 0.5), plaster)
	Kit.box(parent, Vector3(0.2, H, D), Vector3(-W * 0.5, H * 0.5, 0), plaster)
	Kit.box(parent, Vector3(0.2, H, D), Vector3(W * 0.5, H * 0.5, 0), plaster)

	# Ölsockel bis 1,15 m mit dunkler Abschlusslinie
	var ix := W * 0.5 - 0.1
	var iz := D * 0.5 - 0.1
	var dado := 1.15
	for side in [-1.0, 1.0]:
		Kit.box(parent, Vector3(W - 0.2, dado, 0.012), Vector3(0, dado * 0.5, side * (iz - 0.006)), paint)
		Kit.box(parent, Vector3(W - 0.2, 0.022, 0.016), Vector3(0, dado, side * (iz - 0.008)), stripe)
		Kit.box(parent, Vector3(0.012, dado, D - 0.2), Vector3(side * (ix - 0.006), dado * 0.5, 0), paint)
		Kit.box(parent, Vector3(0.016, 0.022, D - 0.2), Vector3(side * (ix - 0.008), dado, 0), stripe)

	# Teppich: abgetretener Läufer mit Bordüre
	Kit.box(parent, Vector3(2.95, 0.012, 2.65), Vector3(0, 0.006, 0.05),
			Kit.surface(Color("5a2f2a"), Color("3a1d1a"), 3.0, 1.2, 0.98, 2.0, 31, 0.5))
	Kit.box(parent, Vector3(2.6, 0.014, 2.3), Vector3(0, 0.007, 0.05),
			Kit.surface(Color("7a4535"), Color("4d2a22"), 2.2, 0.9, 0.98, 2.0, 33, 0.5))

	# Deckenbalken
	Kit.box(parent, Vector3(W - 0.2, 0.17, 0.21), Vector3(0, H - 0.085, -1.75), beam)
	Kit.box(parent, Vector3(W - 0.2, 0.17, 0.21), Vector3(0, H - 0.085, 1.45), beam)

	# Rohre an der linken Wand, mit Schellen
	var copper := Kit.mat(Color("8a6447"), 0.38, 0.75)
	var iron := Kit.mat(Color("4a4a46"), 0.55, 0.6)
	Kit.cyl(parent, 0.052, D - 0.3, Vector3(-2.35, 2.36, 0), iron, Vector3(90, 0, 0), -1.0, 20)
	Kit.cyl(parent, 0.026, D - 0.3, Vector3(-2.2, 2.49, 0), copper, Vector3(90, 0, 0), -1.0, 16)
	for z in [-2.4, -1.2, 0.0, 1.2, 2.4]:
		Kit.box(parent, Vector3(0.24, 0.025, 0.03), Vector3(-2.38, 2.43, z), iron)
		Kit.torus(parent, 0.052, 0.062, Vector3(-2.35, 2.36, z), iron, Vector3(90, 0, 0))
	Kit.torus(parent, 0.062, 0.085, Vector3(-2.27, 2.42, 0.4), copper, Vector3(90, 0, 0))

	# Stromleitung auf Putz zum Lichtschalter neben der Tür
	var cable := Kit.mat(Color("d8d2c4"), 0.6)
	Kit.cyl(parent, 0.008, 1.2, Vector3(-0.85, 1.85, -2.985), cable, Vector3.ZERO, -1.0, 8)
	Kit.box(parent, Vector3(0.08, 0.08, 0.03), Vector3(-0.85, 1.22, -2.985), cable)
	Kit.cyl(parent, 0.018, 0.02, Vector3(-0.85, 1.22, -2.965), Kit.mat(Color("bdb6a6"), 0.4),
			Vector3(90, 0, 0), -1.0, 16)


# ---------------------------------------------------------------- Kellerfenster
## Kleines Fenster oben in der rechten Wand: kühles Straßenlicht fällt schräg herein.
static func _window(parent: Node3D) -> void:
	var wx := W * 0.5 - 0.1
	var c := Vector3(wx - 0.005, 2.22, 0.75)
	var frame := Kit.wood_mat(Color("e2ddd0"), Color("b8b2a2"), 0.6, false, 44)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.32, 0.38, 0.46)
	glass.emission_enabled = true
	glass.emission = Color(0.42, 0.52, 0.72)
	glass.emission_energy_multiplier = 1.4
	glass.roughness = 0.15
	Kit.box(parent, Vector3(0.02, 0.38, 0.72), c, glass)
	Kit.box(parent, Vector3(0.06, 0.05, 0.82), c + Vector3(-0.02, 0.215, 0), frame)
	Kit.box(parent, Vector3(0.06, 0.05, 0.82), c + Vector3(-0.02, -0.215, 0), frame)
	Kit.box(parent, Vector3(0.06, 0.48, 0.05), c + Vector3(-0.02, 0, 0.385), frame)
	Kit.box(parent, Vector3(0.06, 0.48, 0.05), c + Vector3(-0.02, 0, -0.385), frame)
	Kit.box(parent, Vector3(0.05, 0.38, 0.035), c + Vector3(-0.02, 0, 0), frame)
	# Fensterbank, Gitterstäbe davor
	Kit.box(parent, Vector3(0.2, 0.035, 0.86), c + Vector3(-0.09, -0.26, 0),
			Kit.surface(Color("9a958a"), Color("6a665e"), 2.0, 1.0, 0.9, 3.0, 45))
	var bar := Kit.mat(Color("2a2826"), 0.5, 0.7)
	for i in 5:
		Kit.cyl(parent, 0.009, 0.46, c + Vector3(-0.06, 0, -0.3 + i * 0.15), bar, Vector3.ZERO, -1.0, 8)
	# Blumentopf mit vertrockneter Pflanze
	Kit.cyl(parent, 0.05, 0.09, c + Vector3(-0.1, -0.2, 0.22), Kit.mat(Color("9a5a3a"), 0.85),
			Vector3.ZERO, 0.04, 16)
	for i in 4:
		var a := float(i) * 1.7
		Kit.capsule(parent, c + Vector3(-0.1, -0.16, 0.22),
				c + Vector3(-0.1 + sin(a) * 0.05, -0.06 - 0.02 * float(i % 2), 0.22 + cos(a) * 0.05),
				0.005, Kit.mat(Color("6b6a3a"), 0.9), 6)

	var spot := SpotLight3D.new()
	spot.light_color = Color(0.62, 0.72, 1.0)
	spot.light_energy = 6.0
	spot.spot_range = 6.0
	spot.spot_angle = 24.0
	spot.spot_attenuation = 0.8
	spot.shadow_enabled = true
	spot.light_volumetric_fog_energy = 2.2
	parent.add_child(spot)
	spot.position = c + Vector3(-0.08, 0.0, 0.0)
	spot.look_at(Vector3(0.9, 0.0, 1.1), Vector3.UP)


# ---------------------------------------------------------------------- Lampe
static func _lamp(parent: Node3D) -> void:
	var lamp := Node3D.new()
	lamp.position = Vector3(0, 0, -0.15)
	parent.add_child(lamp)

	var cord := Kit.mat(Color("17150f"), 0.9)
	var shade := Kit.mat(Color("2b3a33"), 0.35, 0.25)
	var brass := Kit.mat(Color("8a6a3a"), 0.4, 0.7)

	Kit.cyl(lamp, 0.008, 0.92, Vector3(0, 2.25, 0), cord, Vector3.ZERO, -1.0, 8)
	Kit.cyl(lamp, 0.052, 0.07, Vector3(0, 2.0, 0), brass, Vector3.ZERO, -1.0, 16)
	Kit.cyl(lamp, 0.30, 0.22, Vector3(0, 1.86, 0), shade, Vector3.ZERO, 0.05, 32)
	Kit.torus(lamp, 0.288, 0.302, Vector3(0, 1.752, 0), shade)

	var bulb_m := StandardMaterial3D.new()
	bulb_m.albedo_color = Color("fff3da")
	bulb_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bulb_m.emission_enabled = true
	bulb_m.emission = Color("ffd49a")
	bulb_m.emission_energy_multiplier = 7.0
	Kit.sphere(lamp, 0.052, Vector3(0, 1.715, 0), bulb_m)

	var main_light := Kit.omni(lamp, Vector3(0, 1.69, 0), Color(1.0, 0.86, 0.66), 2.3, 7.5, true)
	main_light.light_volumetric_fog_energy = 0.6
	main_light.shadow_blur = 1.6

	# Zweite, schwache Funzel an der rechten Wand
	var bulb2 := Kit.sphere(parent, 0.038, Vector3(2.42, 2.03, 1.55), bulb_m)
	bulb2.scale = Vector3.ONE
	Kit.cyl(parent, 0.006, 0.55, Vector3(2.42, 2.32, 1.55), cord, Vector3.ZERO, -1.0, 6)
	Kit.omni(parent, Vector3(2.42, 2.0, 1.55), Color(1.0, 0.83, 0.6), 1.1, 4.2, false)

	# Kühles Gegenlicht, damit die Figuren sich vom Hintergrund lösen
	var rim := Kit.omni(parent, Vector3(0, 2.15, -2.55), Color(0.52, 0.62, 0.9), 1.2, 5.5, false)
	rim.light_volumetric_fog_energy = 0.0


# ------------------------------------------------------------------- Möbel
static func _furniture(parent: Node3D) -> void:
	var metal := Kit.surface(Color("4a5a50"), Color("34403a"), 1.6, 0.8, 0.48, 1.5, 51, 0.3)
	metal.metallic = 0.45
	var metal_dark := Kit.surface(Color("36423b"), Color("232b26"), 1.6, 0.8, 0.52, 1.5, 52, 0.3)
	metal_dark.metallic = 0.4
	var cardboard := Kit.surface(Color("9a7449"), Color("72532f"), 2.6, 1.4, 0.95, 2.0, 53, 0.5)
	var cardboard2 := Kit.surface(Color("ad8754"), Color("85643a"), 2.6, 1.4, 0.95, 2.0, 54, 0.5)
	var paper := Kit.mat(Color("ded5bf"), 0.9)
	var wood := Kit.wood_mat(Color("6e4a2c"), Color("3e2818"), 0.55, false, 55)

	# Tür an der Stirnwand
	Kit.box(parent, Vector3(1.04, 2.08, 0.06), Vector3(-1.55, 1.04, -2.97), wood)
	# Türfüllungen
	for fy in [0.55, 1.5]:
		Kit.box(parent, Vector3(0.78, 0.72, 0.012), Vector3(-1.55, fy, -2.936),
				Kit.wood_mat(Color("62412a"), Color("3a2617"), 0.55, false, 56))
	Kit.box(parent, Vector3(1.18, 0.09, 0.10), Vector3(-1.55, 2.12, -2.96), Kit.mat(Color("3a2a1a"), 0.8))
	Kit.box(parent, Vector3(0.09, 2.12, 0.10), Vector3(-2.10, 1.06, -2.96), Kit.mat(Color("3a2a1a"), 0.8))
	Kit.box(parent, Vector3(0.09, 2.12, 0.10), Vector3(-1.00, 1.06, -2.96), Kit.mat(Color("3a2a1a"), 0.8))
	Kit.sphere(parent, 0.035, Vector3(-1.12, 1.02, -2.92), Kit.mat(Color("8a6a3a"), 0.35, 0.75))

	# Aktenschrank
	Kit.box(parent, Vector3(0.95, 1.42, 0.55), Vector3(1.52, 0.71, -2.67), metal)
	for i in 3:
		var y := 0.26 + float(i) * 0.44
		Kit.box(parent, Vector3(0.86, 0.40, 0.035), Vector3(1.52, y, -2.385), metal_dark)
		Kit.box(parent, Vector3(0.26, 0.032, 0.04), Vector3(1.52, y + 0.10, -2.365),
				Kit.mat(Color("b9b3a2"), 0.4, 0.5))
		Kit.box(parent, Vector3(0.12, 0.045, 0.012), Vector3(1.52, y + 0.02, -2.362), paper)

	# Kartons oben drauf
	Kit.box(parent, Vector3(0.52, 0.36, 0.44), Vector3(1.46, 1.60, -2.66), cardboard, Vector3(0, 9, 0))
	Kit.box(parent, Vector3(0.40, 0.30, 0.34), Vector3(1.54, 1.93, -2.68), cardboard2, Vector3(0, -14, 0))
	Kit.box(parent, Vector3(0.20, 0.02, 0.24), Vector3(1.46, 1.787, -2.66), paper, Vector3(0, 9, 0))

	# Kistenstapel links hinten
	Kit.box(parent, Vector3(0.55, 0.40, 0.48), Vector3(-2.05, 0.20, -2.55), cardboard, Vector3(0, -8, 0))
	Kit.box(parent, Vector3(0.46, 0.34, 0.40), Vector3(-2.10, 0.57, -2.52), cardboard2, Vector3(0, 12, 0))

	# Regal an der linken Wand
	for shelf_y in [1.30, 1.74]:
		Kit.box(parent, Vector3(0.32, 0.035, 1.05), Vector3(-2.44, shelf_y, -0.35), wood)
		for bz in [-0.80, 0.10]:
			Kit.box(parent, Vector3(0.022, 0.20, 0.045), Vector3(-2.585, shelf_y - 0.115, bz),
					Kit.mat(Color("33302a"), 0.7))
			Kit.box(parent, Vector3(0.30, 0.024, 0.045), Vector3(-2.44, shelf_y - 0.026, bz),
					Kit.mat(Color("33302a"), 0.7))

	Kit.box(parent, Vector3(0.24, 0.10, 0.30), Vector3(-2.44, 1.37, -0.62), paper, Vector3(0, 6, 0))
	Kit.box(parent, Vector3(0.22, 0.07, 0.26), Vector3(-2.45, 1.355, -0.58), paper, Vector3(0, -4, 0))
	Kit.cyl(parent, 0.05, 0.13, Vector3(-2.44, 1.385, 0.05), Kit.mat(Color("5d6f7a"), 0.25))
	Kit.cyl(parent, 0.042, 0.035, Vector3(-2.44, 1.468, 0.05), Kit.mat(Color("2f3a40"), 0.3))
	Kit.box(parent, Vector3(0.02, 0.26, 0.32), Vector3(-2.52, 1.87, -0.45),
			Kit.mat(Color("7a4436"), 0.8), Vector3(0, 0, 4))

	# Heizkörper
	Kit.box(parent, Vector3(0.11, 0.56, 1.30), Vector3(-2.52, 0.62, 1.15), metal_dark)
	for i in 10:
		var z := 0.55 + float(i) * 0.135
		Kit.box(parent, Vector3(0.14, 0.50, 0.055), Vector3(-2.52, 0.62, z), metal)

	# Schwarzes Brett an der rechten Wand
	Kit.box(parent, Vector3(0.05, 0.68, 0.88), Vector3(2.56, 1.46, -0.45),
			Kit.mat(Color("4a3a26"), 0.8))
	var pin := Vector3(2.53, 0, 0)
	var sheets := [
		{"p": Vector3(pin.x, 1.58, -0.68), "rot": 4.0},
		{"p": Vector3(pin.x, 1.44, -0.40), "rot": -7.0},
		{"p": Vector3(pin.x, 1.62, -0.26), "rot": 11.0},
	]
	for s in sheets:
		Kit.quad(parent, Vector2(0.20, 0.28), s["p"], paper,
				Vector3(0, -90, s["rot"]))
		Kit.quad(parent, Vector2(0.13, 0.022), Vector3(pin.x - 0.002, s["p"].y + 0.10, s["p"].z),
				Kit.mat(Color("9c3128"), 0.7), Vector3(0, -90, s["rot"]))

	# Wanduhr an der Stirnwand
	var brass := Kit.mat(Color("8a6a3a"), 0.4, 0.7)
	var clock_face := Kit.mat(Color("e6dfcb"), 0.85)
	var clock_ink := Kit.mat(Color("232019"), 0.6)
	Kit.torus(parent, 0.150, 0.174, Vector3(0, 2.02, -2.972), brass, Vector3(90, 0, 0))
	Kit.cyl(parent, 0.150, 0.018, Vector3(0, 2.02, -2.982), clock_face,
			Vector3(90, 0, 0), -1.0, 40)
	for i in 12:
		var a := TAU * float(i) / 12.0
		Kit.box(parent, Vector3(0.007, 0.014, 0.004),
				Vector3(sin(a) * 0.128, 2.02 + cos(a) * 0.128, -2.968), clock_ink,
				Vector3(0, 0, -rad_to_deg(a)))
	var hour_hand := Node3D.new()
	hour_hand.position = Vector3(0, 2.02, -2.966)
	hour_hand.rotation_degrees.z = -52.0
	parent.add_child(hour_hand)
	Kit.box(hour_hand, Vector3(0.011, 0.082, 0.004), Vector3(0, 0.034, 0), clock_ink)
	var minute_hand := Node3D.new()
	minute_hand.position = Vector3(0, 2.02, -2.962)
	minute_hand.rotation_degrees.z = 58.0
	parent.add_child(minute_hand)
	Kit.box(minute_hand, Vector3(0.008, 0.115, 0.004), Vector3(0, 0.052, 0), clock_ink)

	# Kalender neben der Uhr
	Kit.quad(parent, Vector2(0.30, 0.42), Vector3(0.82, 1.84, -2.968), paper, Vector3.ZERO)
	Kit.quad(parent, Vector2(0.30, 0.075), Vector3(0.82, 2.01, -2.966),
			Kit.mat(Color("9c3128"), 0.8), Vector3.ZERO)
	for row in 3:
		for col in 4:
			Kit.box(parent, Vector3(0.048, 0.048, 0.004),
					Vector3(0.72 + float(col) * 0.066, 1.90 - float(row) * 0.068, -2.965),
					Kit.mat(Color("cdc5ad"), 0.9))


# --------------------------------------------------------------------- Tisch
static func _table(parent: Node3D, wood: Material, dark: Material) -> void:
	var top_m := Kit.wood_mat(Color("6a4429"), Color("3a2315"), 0.42, true, 61)
	Kit.cyl(parent, TABLE_R, 0.05, Vector3(0, TABLE_H - 0.025, 0), top_m,
			Vector3.ZERO, -1.0, 48)
	Kit.torus(parent, TABLE_R - 0.02, TABLE_R + 0.022, Vector3(0, TABLE_H - 0.03, 0), dark)
	Kit.cyl(parent, 0.095, 0.70, Vector3(0, 0.36, 0), dark, Vector3.ZERO, -1.0, 20)
	Kit.box(parent, Vector3(0.86, 0.07, 0.15), Vector3(0, 0.035, 0), dark)
	Kit.box(parent, Vector3(0.15, 0.07, 0.86), Vector3(0, 0.035, 0), dark)
	Kit.cyl(parent, 0.20, 0.05, Vector3(0, 0.055, 0), dark, Vector3.ZERO, -1.0, 24)

	# Kaffeetasse
	var mug := Kit.mat(Color("d9d1bd"), 0.35)
	Kit.cyl(parent, 0.043, 0.10, Vector3(0.40, TABLE_H + 0.05, 0.36), mug, Vector3.ZERO, -1.0, 20)
	Kit.cyl(parent, 0.036, 0.008, Vector3(0.40, TABLE_H + 0.096, 0.36),
			Kit.mat(Color("2a1a12"), 0.25), Vector3.ZERO, -1.0, 20)
	Kit.torus(parent, 0.020, 0.031, Vector3(0.445, TABLE_H + 0.055, 0.36), mug, Vector3(0, 0, 90))

	# Stift und loses Papier
	Kit.cyl(parent, 0.0045, 0.16, Vector3(-0.22, TABLE_H + 0.005, 0.40),
			Kit.mat(Color("c9a227"), 0.5), Vector3(0, 16, 90), -1.0, 8)
	Kit.box(parent, Vector3(0.21, 0.0016, 0.297), Vector3(0.06, TABLE_H + 0.002, 0.20),
			Kit.mat(Color("e2dac6"), 0.92), Vector3(0, -13, 0))
	Kit.box(parent, Vector3(0.21, 0.0016, 0.297), Vector3(0.02, TABLE_H + 0.004, 0.24),
			Kit.mat(Color("d6cdb7"), 0.92), Vector3(0, 8, 0))


# ---------------------------------------------------------------------- Staub
static func _dust(parent: Node3D) -> void:
	var p := GPUParticles3D.new()
	p.amount = 150
	p.lifetime = 16.0
	p.preprocess = 10.0
	p.local_coords = false
	p.position = Vector3(0, 1.45, -0.2)
	p.visibility_aabb = AABB(Vector3(-3.4, -2.0, -3.6), Vector3(6.8, 4.0, 7.2))

	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(2.3, 1.05, 2.6)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 90.0
	pm.initial_velocity_min = 0.006
	pm.initial_velocity_max = 0.045
	pm.gravity = Vector3(0, -0.004, 0)
	pm.scale_min = 0.4
	pm.scale_max = 1.4
	pm.color = Color(1.0, 0.93, 0.78, 0.5)
	p.process_material = pm

	var quad := QuadMesh.new()
	quad.size = Vector2(0.007, 0.007)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1, 1, 1, 1)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.vertex_color_use_as_albedo = true
	m.disable_receive_shadows = true
	quad.material = m
	p.draw_pass_1 = quad
	parent.add_child(p)


# -------------------------------------------------------------------- Stühle
static func _chairs(parent: Node3D, wood: Material, dark: Material) -> void:
	Kit.chair(parent, PLAYER_SEAT, 0.0, wood, dark)
	for seat in SEATS:
		Kit.chair(parent, seat, seat_yaw(seat), wood, dark)


# ---------------------------------------------------------------- Kleinkram
## Was einen Keller bewohnt wirken lässt: Einmachgläser, Getränkekiste, Mantel, Zeitungen.
static func _clutter(parent: Node3D) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.85, 0.9, 0.88, 0.28)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic_specular = 0.9
	var lid := Kit.mat(Color("8a7a4a"), 0.35, 0.8)
	var fills := [Color("8a2a24"), Color("c78a2a"), Color("6a7a2a"), Color("4a1a2a"), Color("b8642a")]

	# Einmachgläser auf dem oberen Regalbrett
	for i in 5:
		var p := Vector3(-2.44 + (0.04 if i % 2 else -0.03), 1.758, -0.75 + i * 0.11)
		Kit.cyl(parent, 0.04, 0.11, p + Vector3(0, 0.055, 0), glass, Vector3.ZERO, -1.0, 20)
		Kit.cyl(parent, 0.036, 0.08, p + Vector3(0, 0.042, 0), Kit.mat(fills[i], 0.4),
				Vector3.ZERO, -1.0, 20)
		Kit.cyl(parent, 0.042, 0.014, p + Vector3(0, 0.116, 0), lid, Vector3.ZERO, -1.0, 20)

	# Getränkekiste mit Flaschen neben den Kartons
	var crate_p := Vector3(-1.55, 0.0, -2.62)
	var crate := Kit.mat(Color("2f5a3a"), 0.6)
	Kit.box(parent, Vector3(0.40, 0.30, 0.30), crate_p + Vector3(0, 0.15, 0), crate, Vector3(0, 6, 0))
	var bottle := StandardMaterial3D.new()
	bottle.albedo_color = Color(0.22, 0.32, 0.12, 0.85)
	bottle.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bottle.roughness = 0.1
	var cap := Kit.mat(Color("b8a040"), 0.3, 0.8)
	for row in 2:
		for col in 4:
			var bp := crate_p + Vector3(-0.135 + col * 0.09, 0.3, -0.065 + row * 0.13)
			Kit.cyl(parent, 0.031, 0.12, bp + Vector3(0, 0.0, 0), bottle, Vector3.ZERO, -1.0, 14)
			Kit.cyl(parent, 0.013, 0.07, bp + Vector3(0, 0.09, 0), bottle, Vector3.ZERO, 0.011, 10)
			Kit.cyl(parent, 0.014, 0.012, bp + Vector3(0, 0.13, 0), cap, Vector3.ZERO, -1.0, 10)

	# Mantel und Hut am Haken neben der Tür
	var hook := Vector3(-0.78, 1.75, -2.94)
	Kit.capsule(parent, hook, hook + Vector3(0, 0.02, 0.06), 0.008, Kit.mat(Color("8a6a3a"), 0.35, 0.8), 8)
	var coat := Kit.cloth_mat(Color("5a5244"), 0.8)
	Kit.blob(parent, hook + Vector3(0, -0.12, 0.08), Vector3(0.36, 0.2, 0.12), coat)
	Kit.blob(parent, hook + Vector3(0, -0.5, 0.07), Vector3(0.40, 0.78, 0.11), coat, Vector3(0, 0, 2))
	Kit.blob(parent, hook + Vector3(0.0, -0.02, 0.085), Vector3(0.14, 0.08, 0.1), Kit.cloth_mat(Color("3a2f28"), 0.6))
	for s in [-1.0, 1.0]:
		Kit.capsule(parent, hook + Vector3(0.15 * s, -0.16, 0.07), hook + Vector3(0.18 * s, -0.62, 0.06), 0.045, coat)

	# Zeitungsstapel am Heizkörper, verschnürt
	var news := Kit.surface(Color("d8cfb8"), Color("b4a98e"), 4.0, 3.0, 0.92, 2.0, 71, 0.4)
	for i in 6:
		Kit.box(parent, Vector3(0.3, 0.018, 0.42), Vector3(-2.2, 0.01 + i * 0.019, 2.15),
				news, Vector3(0, float(i * 37 % 11) - 5.0, 0))
	Kit.box(parent, Vector3(0.008, 0.125, 0.43), Vector3(-2.2, 0.062, 2.15), Kit.mat(Color("8a7a5a"), 0.9))

	# Sicherungskasten an der Stirnwand rechts der Tür
	Kit.box(parent, Vector3(0.34, 0.44, 0.08), Vector3(-0.42, 1.72, -2.96),
			Kit.surface(Color("bdb6a4"), Color("948d7c"), 3.0, 2.0, 0.6, 2.0, 73, 0.3))
	for i in 4:
		Kit.box(parent, Vector3(0.03, 0.06, 0.03), Vector3(-0.53 + i * 0.07, 1.74, -2.915),
				Kit.mat(Color("2a2826"), 0.4))
