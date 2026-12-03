extends Node3D
## Kartenfächer in der Hand (Kameraraum). Karten heben sich unter dem Zeiger,
## ausgewählte Karten (für Kombos) stehen deutlich höher.
##
## Die Hand zeigt IDs in Anzeigereihenfolge; was ein Klick bedeutet, entscheidet
## human_player.gd über das Signal card_clicked.

signal card_clicked(index: int)

const Kit := preload("res://src/scene_kit.gd")
const Info := preload("res://src/card_info.gd")

const MAX_WIDTH := 0.36
## Ruhelage unterhalb, damit Stapel und Tisch sichtbar bleiben; Maus drauf = ganze Hand hoch
const REST_DROP := 0.05
const BASE_SPREAD := 0.050
const HOVER_LIFT := 0.030
const HOVER_RAISE := 0.024
const SELECT_RAISE := 0.042

var cards: Array[MeshInstance3D] = []
var base_pos: Array[Vector3] = []
var base_rot: Array[Vector3] = []
var ids: Array[String] = []
var selected: Array[int] = []

var hover := -1
var forced := -1
var group_y := 0.0
var enabled := true
## Karten, die gerade nicht spielbar sind, werden abgedunkelt
var dimmed: Array[bool] = []


func build(card_ids: Array) -> void:
	set_cards(card_ids)


func set_cards(card_ids: Array) -> void:
	for c in cards:
		c.queue_free()
	cards.clear()
	base_pos.clear()
	base_rot.clear()
	ids.clear()
	selected.clear()
	dimmed.clear()
	for id in card_ids:
		ids.append(str(id))

	var n := ids.size()
	var spread := BASE_SPREAD if n <= 1 else minf(BASE_SPREAD, MAX_WIDTH / float(n - 1))
	var tilt := 7.5 * spread / BASE_SPREAD
	for i in n:
		var t := float(i) - (float(n) - 1.0) * 0.5
		var mi := MeshInstance3D.new()
		var mesh := QuadMesh.new()
		mesh.size = Vector2(Kit.CARD_W, Kit.CARD_H)
		mi.mesh = mesh
		mi.material_override = Kit.card_mat(Info.face(ids[i]))
		mi.name = "Card%d" % i
		add_child(mi)

		var p := Vector3(t * spread, -absf(t) * 0.006 * spread / BASE_SPREAD, -absf(t) * 0.009 + float(i) * 0.0004)
		var r := Vector3(-11.0, 0.0, -t * tilt)
		mi.position = p + Vector3(0, -0.06, 0)
		mi.rotation_degrees = r
		base_pos.append(p)
		base_rot.append(r)
		dimmed.append(false)

		# Kartenkante, damit die Karte im Raum steht
		var edge := MeshInstance3D.new()
		var edge_mesh := BoxMesh.new()
		edge_mesh.size = Vector3(Kit.CARD_W, Kit.CARD_H, 0.002)
		edge.mesh = edge_mesh
		edge.material_override = Kit.mat(Color("efe9d8"), 0.9)
		edge.position = Vector3(0, 0, -0.0012)
		mi.add_child(edge)

		var area := Area3D.new()
		area.collision_layer = 2
		area.collision_mask = 0
		area.monitoring = false
		area.set_meta("card", i)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		# nach unten verlängert: hebt sich die Hand, bleibt die Maus trotzdem "drauf"
		box.size = Vector3(Kit.CARD_W * 0.92, Kit.CARD_H * 0.92 + REST_DROP * 1.4, 0.02)
		shape.shape = box
		shape.position = Vector3(0, -REST_DROP * 0.7, 0)
		area.add_child(shape)
		mi.add_child(area)

		cards.append(mi)


func toggle_selected(i: int) -> void:
	if selected.has(i):
		selected.erase(i)
	else:
		selected.append(i)


func clear_selection() -> void:
	selected.clear()


func selected_ids() -> Array[String]:
	var out: Array[String] = []
	for i in selected:
		out.append(ids[i])
	return out


func set_dimmed(flags: Array[bool]) -> void:
	for i in mini(flags.size(), cards.size()):
		dimmed[i] = flags[i]
		var m := cards[i].material_override as StandardMaterial3D
		m.albedo_color = Color(0.5, 0.5, 0.5) if flags[i] else Color(1, 1, 1)
		m.emission_energy_multiplier = 0.0 if flags[i] else 0.07


## Weltposition einer Handkarte (Start für Flug-Animationen).
func card_transform(i: int) -> Transform3D:
	if i >= 0 and i < cards.size():
		return cards[i].global_transform
	return global_transform


func _process(delta: float) -> void:
	var target := forced
	if target < 0 and enabled and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		target = _pick()
	hover = target

	var rise := 1.0 if hover >= 0 else 0.0
	group_y = lerpf(group_y, rise, 1.0 - exp(-9.0 * delta))
	var easing := 1.0 - exp(-15.0 * delta)

	for i in cards.size():
		var c := cards[i]
		var up := 0.0
		var lift := 0.0
		var tilt := 0.0
		var grow := 1.0
		if selected.has(i):
			up = SELECT_RAISE
			lift = HOVER_LIFT * 0.6
		if i == hover:
			up = maxf(up, HOVER_RAISE) + (0.006 if selected.has(i) else 0.0)
			lift = HOVER_LIFT
			tilt = -5.0
			grow = 1.05

		var goal := base_pos[i] + Vector3(0, up + group_y * REST_DROP - REST_DROP - 0.004, lift)
		c.position = c.position.lerp(goal, easing)
		c.rotation_degrees = c.rotation_degrees.lerp(base_rot[i] + Vector3(tilt, 0, 0), easing)
		c.scale = c.scale.lerp(Vector3.ONE * grow, easing)


func _pick() -> int:
	return pick_at(get_viewport().get_mouse_position())


## Trifft die Karte unter einer Bildschirmposition (Viewport-Pixel).
func pick_at(screen_pos: Vector2) -> int:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return -1
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 2.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 2)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return -1
	var col = hit.get("collider")
	if col != null and col.has_meta("card"):
		return int(col.get_meta("card"))
	return -1


func play_hovered() -> void:
	if enabled and hover >= 0 and hover < ids.size():
		card_clicked.emit(hover)
