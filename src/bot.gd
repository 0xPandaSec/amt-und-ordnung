extends RefCounted
## Gegnerfigur: sitzender Mensch aus Ellipsoiden und Kapseln.
##
## Alles organisch gerundet (keine Kästen), Haut mit Subsurface-Scattering, Stoff mit
## Webstruktur. Die Karten liegen wirklich in den Händen. Bewegung (Atmen, Blinzeln,
## Blickwechsel, Kartenfächer) übernimmt bot_rig.gd.
##
## Koordinaten: Ursprung = Boden unter der Sitzfläche, Blick nach -Z (Tischmitte).

const Kit := preload("res://src/scene_kit.gd")
const Rig := preload("res://src/bot_rig.gd")

const FAN_PIVOT := Vector3(0.0, 0.905, -0.295)


static func build(parent: Node3D, pos: Vector3, yaw_deg: float, look: Dictionary,
		back: Material) -> Node3D:
	var root: Node3D = Rig.new()
	root.name = "Bot"
	parent.add_child(root)
	root.position = pos
	root.rotation_degrees.y = yaw_deg

	var skin_c: Color = look.get("skin", Color("d9ac8a"))
	var skin := Kit.skin_mat(skin_c)
	var lip := Kit.skin_mat(skin_c.darkened(0.28).lerp(Color("9a4a44"), 0.25))
	var hair := Kit.cloth_mat(look.get("hair", Color("3a2a20")), 1.2)
	hair.roughness = 0.75
	var top := Kit.cloth_mat(look.get("top", Color("6a5a46")))
	var shirt := Kit.cloth_mat(look.get("shirt", Color("e6e0d0")), 0.3)
	var trousers := Kit.cloth_mat(look.get("trousers", Color("2e2f33")))
	var shoe := Kit.mat(Color("1d1714"), 0.38)
	var belly: float = look.get("belly", 1.0)

	_legs(root, trousers, shoe)
	var chest := _torso(root, top, shirt, look, belly)
	_arms(root, top, skin)
	var fan := _fan(root, back)
	var head := _head(root, skin, lip, hair, look)

	root.setup(head, chest, fan, look.get("seed", 1), back)
	root.set_card_count(5)
	return root


# ------------------------------------------------------------------- Beine
static func _legs(root: Node3D, trousers: Material, shoe: Material) -> void:
	Kit.blob(root, Vector3(0, 0.535, 0.03), Vector3(0.36, 0.17, 0.32), trousers)
	for s in [-1.0, 1.0]:
		var hip := Vector3(0.095 * s, 0.53, 0.0)
		var knee := Vector3(0.125 * s, 0.525, -0.36)
		var ankle := Vector3(0.13 * s, 0.10, -0.385)
		Kit.capsule(root, hip, knee, 0.074, trousers)
		Kit.capsule(root, knee, ankle, 0.056, trousers)
		Kit.blob(root, knee, Vector3(0.13, 0.13, 0.12), trousers)
		# Schuh: Zehenkappe + Ferse
		Kit.blob(root, Vector3(0.13 * s, 0.045, -0.45), Vector3(0.105, 0.085, 0.24), shoe)
		Kit.blob(root, Vector3(0.13 * s, 0.05, -0.38), Vector3(0.09, 0.09, 0.11), shoe)


# ------------------------------------------------------------------- Rumpf
static func _torso(root: Node3D, top: Material, shirt: Material, look: Dictionary,
		belly: float) -> Node3D:
	# Brustkorb als eigener Knoten, damit das Atmen ihn skalieren kann
	var chest := Node3D.new()
	chest.name = "Chest"
	root.add_child(chest)
	chest.position = Vector3(0, 0.62, 0.03)
	chest.rotation_degrees.x = -7.0

	Kit.blob(chest, Vector3(0, 0.07, -0.01 * belly), Vector3(0.35, 0.30, 0.26 * belly), top)
	Kit.blob(chest, Vector3(0, 0.27, 0.0), Vector3(0.37, 0.40, 0.24), top)
	for s in [-1.0, 1.0]:
		Kit.blob(chest, Vector3(0.14 * s, 0.385, 0.01), Vector3(0.11, 0.08, 0.13), top, Vector3(0, 0, -16.0 * s))

	# Hemd im V-Ausschnitt, Kragen, Krawatte oder Knopfleiste
	Kit.blob(chest, Vector3(0, 0.385, -0.1), Vector3(0.095, 0.13, 0.05), shirt)
	for s in [-1.0, 1.0]:
		Kit.blob(chest, Vector3(0.042 * s, 0.452, -0.088), Vector3(0.07, 0.035, 0.05), shirt,
				Vector3(0, 0, -24.0 * s))
	if look.has("tie"):
		var tie := Kit.cloth_mat(look["tie"], 0.4)
		Kit.blob(chest, Vector3(0, 0.433, -0.128), Vector3(0.032, 0.03, 0.02), tie)
		Kit.capsule(chest, Vector3(0, 0.42, -0.132), Vector3(0, 0.30, -0.134), 0.017, tie)
	else:
		var button := Kit.mat(Color("d8d2c2"), 0.3)
		for i in 3:
			Kit.blob(chest, Vector3(0, 0.41 - i * 0.045, -0.134), Vector3.ONE * 0.011, button)

	# Strickjacke: Knöpfe am Saum
	var knob := Kit.mat(Color("3a2c22"), 0.35)
	for i in 2:
		Kit.blob(chest, Vector3(0.028, 0.20 - i * 0.07, -0.128 * belly + 0.004), Vector3.ONE * 0.014, knob)
	return chest


# -------------------------------------------------------------------- Arme
## Beide Hände halten den Kartenfächer unten: Handfläche und Finger liegen auf der
## Rückseite (zum Tisch hin sichtbar), der Daumen auf der Bildseite.
const FAN_UP := Vector3(0.0, 0.9135, 0.4067)      # Kartenebene: "oben"
const FAN_OUT := Vector3(0.0, 0.4067, -0.9135)    # Kartenebene: Normale zur Tischmitte


static func _arms(root: Node3D, top: Material, skin: Material) -> void:
	for s in [-1.0, 1.0]:
		var palm := FAN_PIVOT + Vector3(0.05 * s, -0.004, 0.0) + FAN_OUT * 0.016
		var wrist := palm - FAN_UP * 0.045 + FAN_OUT * 0.004 + Vector3(0.012 * s, 0, 0)
		var shoulder := Vector3(0.18 * s, 0.985, 0.035)
		var elbow := Vector3(0.245 * s, 0.79, -0.1)
		Kit.capsule(root, shoulder, elbow, 0.045, top)
		Kit.capsule(root, elbow, wrist, 0.038, top)
		Kit.blob(root, elbow, Vector3(0.082, 0.082, 0.082), top)
		var dir := (wrist - elbow).normalized()
		Kit.capsule(root, wrist - dir * 0.032, wrist - dir * 0.008, 0.039,
				Kit.cloth_mat(Color("d8d0bc"), 0.2))
		Kit.capsule(root, wrist - dir * 0.01, wrist + dir * 0.012, 0.03, skin, 12)
		_hand(root, palm, s, skin)


static func _hand(root: Node3D, palm: Vector3, side: float, skin: Material) -> void:
	Kit.blob(root, palm, Vector3(0.062, 0.072, 0.03), skin, Vector3(24, 0, 14.0 * side))
	for i in 4:
		var fx := side * (0.016 - 0.0115 * float(i))
		var base := palm + Vector3(fx, 0, 0) + FAN_UP * (0.026 - 0.004 * absf(float(i) - 1.5)) 				- FAN_OUT * 0.006
		var tip := base + FAN_UP * (0.03 - 0.004 * float(i == 3)) 				+ Vector3(-side * 0.01, 0, 0) - FAN_OUT * 0.004
		Kit.capsule(root, base, tip, 0.0088, skin, 8)
	# Daumen auf der eigenen Seite der Karten
	var thumb := palm + Vector3(-side * 0.022, 0, 0) - FAN_OUT * 0.03
	Kit.capsule(root, thumb, thumb + FAN_UP * 0.035 + Vector3(-side * 0.008, 0, 0), 0.0098, skin, 8)


# ------------------------------------------------------------- Kartenfächer
static func _fan(root: Node3D, back: Material) -> Node3D:
	var fan := Node3D.new()
	fan.name = "Fan"
	root.add_child(fan)
	fan.position = FAN_PIVOT
	# Rückseite zur Tischmitte, oben leicht zum Gesicht gekippt.
	# Die Karten selbst legt bot_rig.set_card_count() an.
	fan.rotation_degrees = Vector3(-24, 180, 0)
	return fan


# -------------------------------------------------------------------- Kopf
static func _head(root: Node3D, skin: Material, lip: Material, hair: Material,
		look: Dictionary) -> Node3D:
	Kit.capsule(root, Vector3(0, 1.0, 0.03), Vector3(0, 1.1, 0.012), 0.048, skin)

	var head := Node3D.new()
	head.name = "Head"
	root.add_child(head)
	head.position = Vector3(0, 1.085, 0.0)

	# Schädel, Wangen/Kiefer, Kinn
	Kit.blob(head, Vector3(0, 0.12, 0.004), Vector3(0.185, 0.215, 0.205), skin, Vector3.ZERO, 32)
	Kit.blob(head, Vector3(0, 0.062, -0.022), Vector3(0.165, 0.135, 0.17), skin, Vector3.ZERO, 28)
	Kit.blob(head, Vector3(0, 0.022, -0.06), Vector3(0.075, 0.05, 0.07), skin)

	# Nase: Rücken + Spitze + Flügel
	Kit.capsule(head, Vector3(0, 0.128, -0.094), Vector3(0, 0.088, -0.112), 0.011, skin, 10)
	Kit.blob(head, Vector3(0, 0.083, -0.113), Vector3(0.03, 0.026, 0.028), skin)
	for s in [-1.0, 1.0]:
		Kit.blob(head, Vector3(0.012 * s, 0.081, -0.104), Vector3(0.018, 0.016, 0.018), skin)

	# Ohren
	for s in [-1.0, 1.0]:
		Kit.blob(head, Vector3(0.093 * s, 0.11, 0.014), Vector3(0.022, 0.058, 0.04), skin,
				Vector3(0, -15.0 * s, 0))

	# Augen: Lid-Wulst, Augapfel, Iris, Pupille. Eigene Knoten fürs Blinzeln.
	var white := Kit.mat(Color("ece6dc"), 0.18)
	var iris := Kit.mat(look.get("eyes", Color("4a3524")), 0.15)
	var pupil := Kit.mat(Color("0d0b0a"), 0.1)
	var eyes: Array[Node3D] = []
	for s in [-1.0, 1.0]:
		var eye := Node3D.new()
		eye.name = "Eye"
		head.add_child(eye)
		eye.position = Vector3(0.036 * s, 0.13, -0.084)
		Kit.blob(eye, Vector3.ZERO, Vector3(0.03, 0.022, 0.022), white)
		Kit.blob(eye, Vector3(0, 0, -0.0105), Vector3(0.0135, 0.0135, 0.004), iris, Vector3.ZERO, 16)
		Kit.blob(eye, Vector3(0, 0, -0.0125), Vector3(0.006, 0.006, 0.002), pupil, Vector3.ZERO, 12)
		eyes.append(eye)
		# Oberlid-Wulst und Tränensack
		Kit.blob(head, Vector3(0.036 * s, 0.142, -0.083), Vector3(0.036, 0.014, 0.024), skin)
		Kit.blob(head, Vector3(0.036 * s, 0.117, -0.084), Vector3(0.032, 0.01, 0.02), skin)
		# Augenbraue
		Kit.capsule(head, Vector3(0.016 * s, 0.156, -0.094), Vector3(0.056 * s, 0.153 + look.get("brow", 0.0), -0.084),
				0.0055, hair, 8)
	head.set_meta("eyes", eyes)

	# Mund
	Kit.capsule(head, Vector3(-0.021, 0.051, -0.099), Vector3(0.021, 0.051, -0.099), 0.0065, lip, 8)
	Kit.blob(head, Vector3(0, 0.042, -0.096), Vector3(0.03, 0.012, 0.014), lip)

	_hair(head, hair, look)

	if look.get("mustache", false):
		for s in [-1.0, 1.0]:
			Kit.capsule(head, Vector3(0.004 * s, 0.067, -0.106), Vector3(0.03 * s, 0.058, -0.096), 0.0085, hair, 8)

	if look.get("glasses", false):
		var frame := Kit.mat(Color("2a2622"), 0.3, 0.6)
		for s in [-1.0, 1.0]:
			Kit.torus(head, 0.022, 0.026, Vector3(0.037 * s, 0.13, -0.105), frame, Vector3(90, 0, 0))
			Kit.capsule(head, Vector3(0.061 * s, 0.132, -0.1), Vector3(0.088 * s, 0.13, -0.02), 0.0022, frame, 6)
		Kit.capsule(head, Vector3(-0.013, 0.133, -0.107), Vector3(0.013, 0.133, -0.107), 0.0025, frame, 6)

	if look.get("hat", false):
		var felt := Kit.cloth_mat(look.get("hat_color", Color("2c2620")), 0.5)
		Kit.cyl(head, 0.155, 0.012, Vector3(0, 0.198, 0.008), felt, Vector3(-4, 0, 0), -1.0, 40)
		Kit.cyl(head, 0.098, 0.095, Vector3(0, 0.25, 0.006), felt, Vector3(-4, 0, 0), 0.09, 40)
		Kit.cyl(head, 0.1, 0.022, Vector3(0, 0.215, 0.007), Kit.cloth_mat(Color("5a2a26"), 0.3),
				Vector3(-4, 0, 0), -1.0, 40)
	return head


static func _hair(head: Node3D, hair: Material, look: Dictionary) -> void:
	match look.get("hairstyle", "short"):
		"bald":
			# Haarkranz um Hinterkopf und Schläfen
			Kit.blob(head, Vector3(0, 0.108, 0.026), Vector3(0.198, 0.085, 0.2), hair)
		"parted":
			Kit.blob(head, Vector3(0, 0.165, 0.026), Vector3(0.202, 0.17, 0.22), hair)
			Kit.blob(head, Vector3(0.03, 0.205, -0.052), Vector3(0.13, 0.05, 0.08), hair, Vector3(0, 0, -12))
			for s in [-1.0, 1.0]:
				Kit.blob(head, Vector3(0.088 * s, 0.13, -0.022), Vector3(0.028, 0.07, 0.04), hair)
		_:
			Kit.blob(head, Vector3(0, 0.163, 0.028), Vector3(0.2, 0.165, 0.215), hair)
			for s in [-1.0, 1.0]:
				Kit.blob(head, Vector3(0.088 * s, 0.13, -0.022), Vector3(0.026, 0.065, 0.04), hair)
