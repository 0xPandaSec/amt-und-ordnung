extends Node3D
## Lebendigkeit für eine Gegnerfigur: Atmen, Blinzeln, Blickwechsel, Kartenfächer.
##
## Alles läuft mit eigener Zufallsfolge pro Figur, damit die drei nie synchron wirken.
## Blickziele sind Weltpunkte (Spieler, Mitspieler, eigene Karten, Stapel); der Kopf
## dreht sich weich dorthin, mit kleinen Mikrobewegungen obendrauf.

const Kit := preload("res://src/scene_kit.gd")

var head: Node3D
var chest: Node3D
var fan: Node3D
var eyes: Array = []
var out := false
var _back: Material
var _edge: Material
var _focus_until := 0.0

## Weltpunkte, zu denen die Figur schauen kann. Index 0 = eigene Karten.
var targets: Array[Vector3] = []

var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _blink_at := 0.0
var _blink := 0.0
var _gaze_at := 0.0
var _gaze := Vector2.ZERO          # Ziel (Gier, Neigung) in Grad
var _look := Vector2.ZERO          # aktuell
var _fan_base := Vector3.ZERO
var _fan_rot := Vector3.ZERO
var _breath_rate := 0.25


func setup(head_n: Node3D, chest_n: Node3D, fan_n: Node3D, seed_v: int, back: Material) -> void:
	_back = back
	_edge = Kit.mat(Color("e9e2cf"), 0.9)
	head = head_n
	chest = chest_n
	fan = fan_n
	eyes = head.get_meta("eyes", [])
	_rng.seed = seed_v
	_t = _rng.randf_range(0.0, 10.0)
	_blink_at = _rng.randf_range(0.5, 3.0)
	_gaze_at = _rng.randf_range(0.3, 1.5)
	_breath_rate = _rng.randf_range(0.21, 0.28)
	_fan_base = fan.position
	_fan_rot = fan.rotation_degrees


func _process(delta: float) -> void:
	_t += delta
	_breathe()
	_blinking(delta)
	if out:
		_look = _look.lerp(Vector2(0, -24), 1.0 - exp(-2.0 * delta))
		head.rotation_degrees = Vector3(_look.y, _look.x + sin(_t * 0.3) * 2.0, 4.0)
		return
	_gazing(delta)
	_fidget()


## Kartenfächer mit n Karten (Rückseite nach außen), höchstens 9 sichtbar.
func set_card_count(n: int) -> void:
	for c in fan.get_children():
		c.queue_free()
	var shown := mini(n, 9)
	var step := 11.0 if shown <= 5 else 55.0 / float(shown - 1) * 1.2
	for i in shown:
		var t := float(i) - float(shown - 1) * 0.5
		var a := deg_to_rad(t * step)
		var r := Kit.CARD_H * 0.40
		var card := Kit.quad(fan, Vector2(Kit.CARD_W, Kit.CARD_H),
				Vector3(-sin(a) * r, cos(a) * r, t * 0.0016), _back,
				Vector3(0, 0, t * step))
		Kit.box(card, Vector3(Kit.CARD_W, Kit.CARD_H, 0.0012), Vector3(0, 0, -0.0008), _edge)
	fan.visible = n > 0 and not out


## Ausgeschieden: Karten weg, Kopf sinkt, Schultern hängen.
func set_out() -> void:
	out = true
	fan.visible = false
	var tw := create_tween()
	tw.tween_property(chest, "rotation_degrees:x", 6.0, 0.8)


## Für hold Sekunden gezielt auf einen Weltpunkt schauen (Stapel, Ziel, Spieler).
func focus(world: Vector3, hold: float = 1.5) -> void:
	_gaze = _angles_to(world)
	_focus_until = _t + hold
	_gaze_at = _t + hold


func _breathe() -> void:
	var b := sin(_t * TAU * _breath_rate)
	chest.scale = Vector3(1.0 + b * 0.006, 1.0 + b * 0.012, 1.0 + b * 0.022)
	chest.position.y = 0.62 + b * 0.0025


func _blinking(delta: float) -> void:
	if _t >= _blink_at:
		_blink = 0.16
		# ab und zu ein Doppelblinzeln
		_blink_at = _t + (0.28 if _rng.randf() < 0.15 else _rng.randf_range(2.0, 5.5))
	_blink = maxf(_blink - delta, 0.0)
	var closed := 0.0
	if _blink > 0.0:
		closed = sin((_blink / 0.16) * PI)
	for e in eyes:
		(e as Node3D).scale = Vector3(1.0, lerpf(1.0, 0.08, closed), 1.0)


func _gazing(delta: float) -> void:
	if _t >= _gaze_at and _t >= _focus_until and not targets.is_empty():
		var pick := _rng.randi_range(0, targets.size() - 1)
		# Meistens in die eigenen Karten, sonst Mitspieler und Stapel
		if _rng.randf() < 0.4:
			pick = 0
		_gaze = _angles_to(targets[pick])
		_gaze_at = _t + _rng.randf_range(1.2, 4.0)
	# weich nachführen (kritisch gedämpft wirkt menschlicher als lineares Lerp)
	_look = _look.lerp(_gaze, 1.0 - exp(-3.2 * delta))
	var micro := Vector2(sin(_t * 0.7) * 0.8 + sin(_t * 1.9) * 0.3, sin(_t * 0.53 + 1.0) * 0.6)
	head.rotation_degrees = Vector3(_look.y + micro.y, _look.x + micro.x, sin(_t * 0.31) * 1.6)


func _angles_to(world: Vector3) -> Vector2:
	var local := global_transform.affine_inverse() * world - head.position
	var yaw := rad_to_deg(atan2(-local.x, -local.z))
	var pitch := rad_to_deg(atan2(local.y, Vector2(local.x, local.z).length()))
	return Vector2(clampf(yaw, -55.0, 55.0), clampf(pitch, -32.0, 18.0))


func _fidget() -> void:
	fan.position = _fan_base + Vector3(sin(_t * 0.4) * 0.0012, sin(_t * 0.9) * 0.0008, 0.0)
	fan.rotation_degrees = _fan_rot + Vector3(sin(_t * 0.6) * 0.5, 0.0, sin(_t * 0.37) * 0.7)
