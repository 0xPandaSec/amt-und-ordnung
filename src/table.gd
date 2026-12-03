extends Node3D
## Was auf dem Tisch passiert: Ziehstapel, Ablage, aufgedeckter Bescheid, fliegende Karten.

const Kit := preload("res://src/scene_kit.gd")
const Info := preload("res://src/card_info.gd")

const TABLE_H := 0.77
const DECK_POS := Vector3(-0.60, TABLE_H, -0.10)
const DISCARD_POS := Vector3(0.59, TABLE_H, -0.07)
## Weltpunkt, auf den die Figuren beim Bescheid schauen (vor dem Spieler)
const REVEAL_POS := Vector3(0.0, 1.08, 0.50)
## Lage im Kameraraum: mittig, leicht über der Hand
const REVEAL_CAM_POS := Vector3(0.0, 0.035, -0.55)
const REVEAL_SCALE := 2.3
const CARD_THICK := 0.0009

var deck_root: Node3D
var deck_block: MeshInstance3D
var deck_top: MeshInstance3D
var discard_root: Node3D
var reveal: Node3D
var deck_area: Area3D

var _edge_mat: StandardMaterial3D
var _back_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()
var _discard_shown: Array[String] = []


func _ready() -> void:
	_rng.seed = 99
	_edge_mat = Kit.mat(Color("ded7c6"), 0.9)
	_back_mat = Kit.card_mat(Info.back())

	deck_root = Node3D.new()
	add_child(deck_root)
	deck_root.position = DECK_POS
	deck_root.rotation_degrees.y = 7.0
	deck_block = Kit.box(deck_root, Vector3(Kit.CARD_W, 0.01, Kit.CARD_H), Vector3.ZERO, _edge_mat)
	deck_top = Kit.quad(deck_root, Vector2(Kit.CARD_W, Kit.CARD_H), Vector3.ZERO, _back_mat,
			Vector3(-90, 0, 0))

	# Klickfläche zum Ziehen (Ebene 4)
	deck_area = Area3D.new()
	deck_area.collision_layer = 4
	deck_area.collision_mask = 0
	deck_area.monitoring = false
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(Kit.CARD_W * 1.4, 0.12, Kit.CARD_H * 1.3)
	shape.shape = box
	deck_area.add_child(shape)
	deck_root.add_child(deck_area)
	deck_area.position = Vector3(0, 0.05, 0)

	discard_root = Node3D.new()
	add_child(discard_root)
	discard_root.position = DISCARD_POS


# ---------------------------------------------------------------- Stapel
func set_deck_count(n: int) -> void:
	var h := maxf(CARD_THICK * float(n), 0.0005)
	deck_block.visible = n > 0
	deck_top.visible = n > 0
	deck_block.scale = Vector3(1, h / 0.01, 1)
	deck_block.position = Vector3(0, h * 0.5, 0)
	deck_top.position = Vector3(0, h + 0.0008, 0)


func deck_top_transform() -> Transform3D:
	return deck_top.global_transform


## Ablage: Sockel nach Größe, oben die letzten drei Karten leicht verdreht.
func set_discard(cards: Array) -> void:
	var tail: Array[String] = []
	for i in range(maxi(0, cards.size() - 3), cards.size()):
		tail.append(cards[i])
	if tail == _discard_shown and discard_root.get_child_count() > 0:
		return
	_discard_shown = tail
	for c in discard_root.get_children():
		c.queue_free()
	var under := maxi(0, cards.size() - tail.size())
	var h := CARD_THICK * float(under)
	if under > 0:
		Kit.box(discard_root, Vector3(Kit.CARD_W * 1.02, h, Kit.CARD_H * 1.02),
				Vector3(0, h * 0.5, 0), _edge_mat, Vector3(0, 4, 0))
	for i in tail.size():
		var yaw := float(hash(tail[i] + str(cards.size() - tail.size() + i)) % 40) - 20.0
		var p := Vector3(0.012 * float(i % 2) - 0.006, h + 0.0012 * float(i + 1), 0.006 * float(i) - 0.006)
		Kit.card_flat(discard_root, p, yaw, Kit.card_mat(Info.face(tail[i]), 0.04), _edge_mat)


func discard_top_transform() -> Transform3D:
	var t := Transform3D(Basis.from_euler(Vector3(deg_to_rad(-90), deg_to_rad(_rng.randf_range(-20, 20)), 0)),
			DISCARD_POS + Vector3(0, 0.03, 0))
	return global_transform * t


# ------------------------------------------------------- Aufgedeckter Bescheid
## Der Bescheid hängt vor der Kamera (wie die Hand): so liegt er vor dem Lampennebel
## und im Aufhelllicht, statt im Lichtkegel auszubleichen.
func show_reveal(id: String) -> void:
	hide_reveal()
	reveal = Node3D.new()
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		cam.add_child(reveal)
		reveal.position = REVEAL_CAM_POS
	else:
		add_child(reveal)
		reveal.position = REVEAL_POS
	var card := _make_card(id, true)
	reveal.add_child(card)
	card.scale = Vector3.ONE * REVEAL_SCALE
	reveal.scale = Vector3.ONE * 0.2
	var tw := create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(reveal, "scale", Vector3.ONE, 0.35)


func hide_reveal() -> void:
	if reveal != null:
		reveal.queue_free()
		reveal = null


func reveal_transform() -> Transform3D:
	if reveal != null:
		return reveal.get_child(0).global_transform
	var basis := Basis().scaled(Vector3.ONE * REVEAL_SCALE)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		return cam.global_transform * Transform3D(basis, REVEAL_CAM_POS)
	return global_transform * Transform3D(basis, REVEAL_POS)


# -------------------------------------------------------------- Kartenflug
## Karte fliegt von a nach b (Welt-Transforms). face_id "" = Rückseite oben.
func fly(face_id: String, a: Transform3D, b: Transform3D, duration: float = 0.45,
		arc: float = 0.12) -> void:
	var card := _make_card(face_id, face_id != "")
	add_child(card)
	card.global_transform = a
	var start := a
	var tw := create_tween()
	tw.tween_method(func(t: float):
		var e := t * t * (3.0 - 2.0 * t)
		var pos := start.origin.lerp(b.origin, e) + Vector3(0, sin(t * PI) * arc, 0)
		var q := start.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), e)
		var s := start.basis.get_scale().lerp(b.basis.get_scale(), e)
		card.global_transform = Transform3D(Basis(q).scaled(s), pos)
	, 0.0, 1.0, duration)
	await tw.finished
	card.queue_free()


## Zweiseitige Karte: Vorderseite (Motiv oder Rückseite) und Rückseite.
func _make_card(face_id: String, face_up: bool, glow: float = 0.12) -> Node3D:
	var root := Node3D.new()
	var front_tex := Info.face(face_id) if face_up else Info.back()
	var size := Vector2(Kit.CARD_W, Kit.CARD_H)
	Kit.quad(root, size, Vector3(0, 0, 0.0006), Kit.card_mat(front_tex, glow), Vector3.ZERO)
	Kit.quad(root, size, Vector3(0, 0, -0.0006), _back_mat, Vector3(0, 180, 0))
	return root


## Ziehstapel kurz wackeln lassen (Mischen).
func shake_deck() -> void:
	var tw := create_tween()
	for i in 6:
		tw.tween_property(deck_root, "rotation_degrees:y", 7.0 + (8.0 if i % 2 == 0 else -8.0), 0.06)
	tw.tween_property(deck_root, "rotation_degrees:y", 7.0, 0.08)
	await tw.finished
