extends Node3D
## Einstiegspunkt: baut Keller, Tisch, Gegner und die eigene Hand; zeigt das Menü und
## startet eine Partie – allein gegen Bots oder im Netz (src/net/).
##
## Steuerung:  Karte anklicken          = ausspielen (Dokumente: sammeln für Kombos)
##             Ziehstapel / Leertaste   = ziehen, Zug beenden
##             F                        = Formfehler (im Reaktionsfenster)
##             Rechte Maustaste halten  = umsehen (auch Pfeiltasten / Q E)
##             R                        = neue Partie (im Netz: nur der Host)
##             M                        = zurück ins Menü (verlässt den Tisch)
##             Esc                      = beenden
##
## Netzspiel (nach `--` übergeben, sonst über das Menü):
##   --host [--port=N] [--name=X] [--wait-players=K] [--no-upnp]
##                    Tisch eröffnen; mit --wait-players startet die Partie von selbst,
##                    sobald K Mitspieler da sind
##   --join=ADRESSE [--name=X]   einem Tisch beitreten (Adresse mit :Port möglich)
##
## Debug-Modi (nach `--` übergeben):
##   --screenshot [--hover=N --yaw=Y --pitch=P --frames=N --out=res://… --hud]
##   --shot-on=TYP[:ART[:SPIELER]] [--shot-delay=S]   Screenshot bei einem Spielereignis,
##                    z. B. --shot-on=bescheid oder --shot-on=play:akteneinsicht:0
##   --selftest       Hover-Raycast auf den Handkarten
##   --smoke          komplette Partie im Zeitraffer, Exit-Code 0 = sauber beendet
##                    (auch mit --host / --join: Netzpartie mit Bots auf allen Plätzen)
##   --autoplay       ein Bot spielt deinen Platz
##   --human-sim      zufällige Klicks spielen deinen Platz (testet die Eingabewege)
##   --sim-delay=S    Bedenkzeit der simulierten Klicks (Standard 0.25 s)
##   --speed=X        Zeitraffer (z. B. 4)
##   --seed=N         reproduzierbare Partie
##   --solo           Menü überspringen, gleich allein spielen
##   --menu           Menü zeigen, auch in Debug-Modi (z. B. Screenshot vom Menü)

const Kit := preload("res://src/scene_kit.gd")
const Room := preload("res://src/room.gd")
const Bot := preload("res://src/bot.gd")
const Hand := preload("res://src/hand.gd")
const Table := preload("res://src/table.gd")
const Hud := preload("res://src/hud.gd")
const View := preload("res://src/game_view.gd")
const Human := preload("res://src/human_player.gd")
const R := preload("res://src/rules/rules.gd")
const Brain := preload("res://src/rules/bot_brain.gd")
const Runner := preload("res://src/rules/match_runner.gd")
const Lobby := preload("res://src/net/lobby_ui.gd")
const HostSession := preload("res://src/net/host_session.gd")
const ClientSession := preload("res://src/net/client_session.gd")
const Mirror := preload("res://src/net/mirror_rules.gd")
const P := preload("res://src/net/perspective.gd")

## Solospiel: du (Süden), links Pfennig, gegenüber Krause, rechts Brandl.
const NAMES: Array[String] = ["Du", "Pfennig", "Krause", "Brandl"]
const BOLDNESS := {1: 0.35, 2: 0.6, 3: 0.8}
## Sitz am Tisch (Room.SEATS: Norden, Westen, Osten) je Spielerzahl und eigener Sicht
## (1 = der Nächste im Uhrzeigersinn, sitzt links).
const SEAT_LAYOUT := {
	2: {1: 0},
	3: {1: 1, 2: 2},
	4: {1: 1, 2: 0, 3: 2},
}
## Aussehen je Platz (absolut). 1–3 sind die Bots Pfennig, Krause, Brandl; Platz 0
## sehen nur die Mitspieler im Netz (der Host).
const LOOKS := [
	{"top": Color("33476b"), "shirt": Color("ece6d6"), "tie": Color("b08a2e"),
		"hair": Color("6e3b22"), "skin": Color("e6bf9f"), "seed": 51,
		"hairstyle": "short", "eyes": Color("4b6a3c"), "brow": 0.002, "belly": 0.9},
	{"top": Color("3c5a50"), "shirt": Color("dcd6c4"), "glasses": true,
		"hair": Color("8a8378"), "skin": Color("e2b99c"), "seed": 23,
		"hairstyle": "bald", "brow": 0.006, "eyes": Color("3d5560")},
	{"top": Color("7a6242"), "shirt": Color("e4ddcc"), "tie": Color("5a2e36"),
		"hat": true, "hair": Color("2b2119"), "skin": Color("dcae8c"), "seed": 11,
		"belly": 1.12, "mustache": true, "hairstyle": "short"},
	{"top": Color("6b3a42"), "shirt": Color("e8e2d2"), "tie": Color("2f4a44"),
		"hair": Color("2a1d16"), "skin": Color("b98563"), "seed": 37,
		"hairstyle": "parted", "brow": -0.004, "belly": 0.95},
]

const LOOK_SENS := 0.22
const SMOKE_LIMIT := 900.0               # Sekunden Spielzeit, dann gilt der Smoke-Test als hängend
## So lange wartet der Host, bis alle Mitspieler die Szene geladen haben
const READY_TIMEOUT := 60.0

## Netz-Argumente nur beim ersten Start auswerten, nicht nach jedem Neuladen
static var _net_args_used := false

var rig: Node3D
var camera: Camera3D
var hand
var table
var hud
var view
var human
var rules
var runner
var lobby
var host_session
var client_session
var seat_bots := {}                       # Spielerindex (eigene Sicht) -> Bot-Node
var _opp_key := ""
var _back_mat: Material

var yaw := 0.0
var pitch := -7.0
var dragging := false

var shot := false
var shot_frames := 0
var shot_wait := 90
var shot_path := "res://out/game/screenshot.png"
var shot_done := false
var forced_hover := -1
var show_hud := false

var selftest := false
var selftest_frames := 0
var smoke := false
var smoke_time := 0.0
var autoplay := false
var speed := 1.0
var seed_arg := -1
var human_sim := false
var sim_delay := 0.25
var shot_on := ""
var shot_delay := 0.6
var solo_arg := false
var menu_arg := false
var host_arg := false
var join_arg := ""
var name_arg := ""
var port_arg := Net.PORT
var wait_players := 0
var no_upnp := false
var _shot_clock := 0.0
var _sim_clock := 0.0
var _sim_rng := RandomNumberGenerator.new()
var sim_stats := {}
var _client_won := false


func _ready() -> void:
	_parse_args()
	var online_args := host_arg or join_arg != ""
	if smoke and not human_sim:
		autoplay = true
		speed = maxf(speed, 6.0)
	Engine.time_scale = speed
	_build_environment()
	_build_world()
	_pose_camera()
	hud = Hud.new()
	add_child(hud)
	hud.set_banner("AMT & ORDNUNG", "Wer zuletzt keinen Bescheid kassiert, gewinnt.", true)
	hud.set_hint("Rechte Maustaste halten = umsehen")
	hud.pressed.connect(_on_hud_pressed)
	if shot and not show_hud:
		hud.visible = false
	lobby = Lobby.new()
	lobby.visible = false
	hud.root.add_child(lobby)
	lobby.setup(hud)
	lobby.solo_requested.connect(_on_menu_solo)
	lobby.host_requested.connect(_on_menu_host)
	lobby.join_requested.connect(_on_menu_join)
	lobby.start_requested.connect(func(): Net.start_game())
	lobby.leave_requested.connect(_on_menu_leave)
	Net.left.connect(_on_net_left)
	Net.lobby_changed.connect(_maybe_autostart)
	# Debug-Modi ohne Netz spielen sofort allein
	if not online_args and not menu_arg and (shot or selftest or smoke or autoplay or human_sim or solo_arg):
		Net.mode = "solo"
	_enter.call_deferred()


func _parse_args() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--screenshot":
			shot = true
		elif arg == "--selftest":
			selftest = true
		elif arg == "--hud":
			show_hud = true
		elif arg == "--smoke":
			smoke = true
		elif arg == "--human-sim":
			human_sim = true
		elif arg == "--autoplay":
			autoplay = true
		elif arg == "--solo":
			solo_arg = true
		elif arg == "--menu":
			menu_arg = true
		elif arg == "--host":
			host_arg = true
		elif arg == "--no-upnp":
			no_upnp = true
		elif arg.begins_with("--join="):
			join_arg = arg.get_slice("=", 1)
		elif arg.begins_with("--name="):
			name_arg = arg.get_slice("=", 1)
		elif arg.begins_with("--port="):
			port_arg = int(arg.get_slice("=", 1))
		elif arg.begins_with("--wait-players="):
			wait_players = int(arg.get_slice("=", 1))
		elif arg.begins_with("--sim-delay="):
			sim_delay = float(arg.get_slice("=", 1))
		elif arg.begins_with("--shot-on="):
			shot_on = arg.get_slice("=", 1)
		elif arg.begins_with("--shot-delay="):
			shot_delay = float(arg.get_slice("=", 1))
		elif arg.begins_with("--speed="):
			speed = clampf(float(arg.get_slice("=", 1)), 0.1, 20.0)
		elif arg.begins_with("--seed="):
			seed_arg = int(arg.get_slice("=", 1))
		elif arg.begins_with("--frames="):
			shot_wait = int(arg.get_slice("=", 1))
		elif arg.begins_with("--hover="):
			forced_hover = int(arg.get_slice("=", 1))
		elif arg.begins_with("--yaw="):
			yaw = float(arg.get_slice("=", 1))
		elif arg.begins_with("--pitch="):
			pitch = float(arg.get_slice("=", 1))
		elif arg.begins_with("--out="):
			shot_path = arg.get_slice("=", 1)


## Was nach dem (Neu-)Laden der Szene passiert.
func _enter() -> void:
	if not _net_args_used and (host_arg or join_arg != ""):
		_net_args_used = true
		if name_arg != "":
			Net.my_name = Net.clean_name(name_arg)
		Net.use_upnp = not no_upnp and not smoke and DisplayServer.get_name() != "headless"
		if host_arg:
			var err: String = Net.host(port_arg)
			if err != "":
				_fail_or_menu(err)
				return
			lobby.show_host()
			_maybe_autostart()
		else:
			var err: String = Net.join(join_arg)
			if err != "":
				_fail_or_menu(err)
				return
			lobby.show_client()
		return
	match Net.mode:
		"solo":
			_start_solo()
		"host":
			if Net.in_game:
				_start_host_match()
			else:
				lobby.show_host()
		"client":
			if Net.in_game:
				_start_client()
			else:
				lobby.show_client()
		_:
			lobby.show_menu()


func _fail_or_menu(message: String) -> void:
	if smoke:
		print("Smoke-Test: FEHLGESCHLAGEN – ", message)
		get_tree().quit(1)
		return
	lobby.show_menu(message)


# --------------------------------------------------------------- Umgebung
func _build_environment() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.02, 0.018, 0.016)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.40, 0.37)
	env.ambient_light_energy = 0.06
	# AgX: weichere Lichter, natürlichere Hauttöne als Filmic
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	# Indirektes Licht in Echtzeit: Lampenlicht prallt von Tisch und Wänden zurück
	env.sdfgi_enabled = true
	env.sdfgi_use_occlusion = true
	env.sdfgi_cascades = 4
	env.sdfgi_min_cell_size = 0.05
	env.sdfgi_energy = 1.1
	env.sdfgi_bounce_feedback = 0.55
	env.ssao_enabled = true
	env.ssao_radius = 0.4
	env.ssao_intensity = 1.4
	env.ssil_enabled = true
	env.ssil_intensity = 0.6
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.2
	# Staubige Kellerluft: Lichtkegel von Lampe und Fenster werden sichtbar
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.022
	env.volumetric_fog_albedo = Color(0.92, 0.88, 0.80)
	env.volumetric_fog_anisotropy = 0.45
	env.volumetric_fog_length = 9.0
	env.volumetric_fog_ambient_inject = 0.08
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.1
	we.environment = env
	add_child(we)


# ------------------------------------------------------------------ Welt
func _build_world() -> void:
	Room.build(self)
	table = Table.new()
	table.name = "Table"
	add_child(table)

	rig = Node3D.new()
	rig.name = "PlayerRig"
	add_child(rig)
	rig.position = Vector3(0.0, 1.17, 1.26)

	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 62.0
	camera.near = 0.02
	camera.far = 60.0
	var attrs := CameraAttributesPractical.new()
	attrs.dof_blur_far_enabled = true
	attrs.dof_blur_far_distance = 2.6
	attrs.dof_blur_far_transition = 2.2
	attrs.dof_blur_amount = 0.04
	camera.attributes = attrs
	rig.add_child(camera)

	# Aufhelllicht für die Handkarten, damit sie nicht im Schatten liegen
	Kit.omni(camera, Vector3(0, 0.03, 0.02), Color(1.0, 0.94, 0.84), 0.25, 1.6, false)

	hand = Hand.new()
	hand.name = "Hand"
	camera.add_child(hand)
	hand.position = Vector3(0.0, -0.086, -0.395)
	if shot:
		hand.forced = forced_hover

	var back: Texture2D = load("res://assets/faces/_back.png")
	_back_mat = Kit.card_mat(back, 0.02, Color(0.64, 0.64, 0.64))
	_build_opponents(4, {1: 1, 2: 2, 3: 3})


## Gegnerfiguren für n Spieler. looks: Spielerindex (eigene Sicht) -> LOOKS-Index.
func _build_opponents(n: int, looks: Dictionary) -> void:
	var key := "%d:%s" % [n, looks]
	if key == _opp_key:
		return
	_opp_key = key
	for b in seat_bots.values():
		b.queue_free()
	seat_bots.clear()
	var layout: Dictionary = SEAT_LAYOUT[n]
	for p in layout:
		var seat: Vector3 = Room.SEATS[layout[p]]
		var b := Bot.build(self, seat, Room.seat_yaw(seat), LOOKS[int(looks[p]) % LOOKS.size()], _back_mat)
		seat_bots[p] = b

	# Blickziele: eigene Karten (Index 0), Spieler, Mitspieler, Stapel
	var player_eye := rig.position
	var deck := Table.DECK_POS + Vector3(0, 0.05, 0)
	for p in seat_bots:
		var b: Node3D = seat_bots[p]
		var others: Array[Vector3] = []
		others.append(b.to_global(Bot.FAN_PIVOT + Vector3(0, 0.05, 0)))
		others.append(player_eye)
		others.append(player_eye)
		for q in seat_bots:
			if q != p:
				others.append(seat_bots[q].to_global(Vector3(0, 1.25, 0)))
		others.append(deck)
		others.append(Table.DISCARD_POS)
		b.set("targets", others)


func _pose_camera() -> void:
	if rig == null or camera == null:
		return
	rig.rotation_degrees.y = yaw
	camera.rotation_degrees.x = pitch


# ---------------------------------------------------------------- Menü
func _on_menu_solo() -> void:
	Net.mode = "solo"
	lobby.visible = false
	_start_solo()


func _on_menu_host() -> void:
	var err: String = Net.host(Net.PORT)
	if err != "":
		lobby.show_menu(err)
	else:
		lobby.show_host()


func _on_menu_join(address: String) -> void:
	var err: String = Net.join(address)
	if err != "":
		lobby.show_menu(err)
	else:
		Net.save_settings()
		lobby.show_client()


func _on_menu_leave() -> void:
	Net.leave()
	lobby.show_menu()


## Sitzung vorbei (abgelehnt, Host weg, Verbindung tot).
func _on_net_left(reason: String) -> void:
	if smoke:
		if _client_won:
			return
		print("Smoke-Test: FEHLGESCHLAGEN – ", reason)
		get_tree().quit(1)
		return
	if lobby.visible:
		lobby.show_menu(reason)
		return
	hud.ask("Verbindung beendet", reason, [["Zum Menü", "menu"]])
	hud.set_hint("M = Menü   ·   Esc = beenden")


func _on_hud_pressed(v) -> void:
	match str(v):
		"restart":
			_restart()
		"lobby":
			Net.back_to_lobby()
		"menu":
			_to_menu()


func _to_menu() -> void:
	Net.leave()
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()


## Testhilfe: Partie starten, sobald genug Mitspieler am Tisch sitzen.
func _maybe_autostart() -> void:
	if wait_players > 0 and Net.mode == "host" and not Net.in_game \
			and Net.members.size() - 1 >= wait_players:
		Net.start_game()


# ---------------------------------------------------------------- Partie
func _new_view(n_names: Array[String]) -> void:
	view = View.new()
	view.name = "GameView"
	add_child(view)
	view.setup(rules, table, hud, hand, camera, seat_bots, n_names)
	view.autoplay = autoplay
	view.seat_clicked.connect(func(p): _human_ui({"kind": "seat", "player": p}))
	if shot and shot_on != "":
		view.event_shown.connect(_shot_on_event)


func _start_solo() -> void:
	var seed_v := seed_arg if seed_arg >= 0 else randi() % 1000000
	rules = R.new()
	rules.setup(NAMES.size(), seed_v)
	_build_opponents(4, {1: 1, 2: 2, 3: 3})
	_new_view(NAMES)

	var players: Array = []
	if autoplay:
		players.append(Brain.new(rules, 0, seed_v + 1, 0.5))
	else:
		human = Human.new(rules, 0, hand, hud, NAMES, view)
		human.extra_hint = "Rechte Maustaste halten = umsehen   ·   R = neue Partie   ·   M = Menü"
		players.append(human)
	for p in range(1, NAMES.size()):
		players.append(Brain.new(rules, p, seed_v * 7 + p, BOLDNESS[p]))

	runner = Runner.new(rules, players, view)
	runner.strict = smoke
	print("Partie gestartet (Seed %d)" % seed_v)
	var winner: int = await runner.run()
	print("Partie beendet nach %d Zügen, Sieger: %s" % [runner.turn_count, NAMES[winner] if winner >= 0 else "-"])
	_finish_smoke(winner >= 0, runner.errors)


## Host: warten, bis alle die Szene geladen haben, dann die Partie führen.
func _start_host_match() -> void:
	lobby.visible = false
	var t := 0.0
	while t < READY_TIMEOUT:
		var missing: Array[String] = []
		for m in Net.members:
			if int(m["peer"]) != 1 and not Net.ready_peers.has(int(m["peer"])):
				missing.append(str(m["name"]))
		if missing.is_empty():
			break
		hud.set_banner("WARTE AUF MITSPIELER", ", ".join(missing), false)
		await get_tree().create_timer(0.2, true, false, true).timeout
		t += 0.2

	var plan: Array = Net.seat_plan()
	if plan.size() < 2:
		plan.append({"name": Net.BOT_NAMES[1], "peer": 0})
	var n := plan.size()
	var seed_v := seed_arg if seed_arg >= 0 else randi() % 1000000
	rules = R.new()
	rules.setup(n, seed_v)
	var looks := {}
	for p in range(1, n):
		looks[p] = p
	_build_opponents(n, looks)
	var names: Array[String] = []
	for s in plan:
		names.append(str(s["name"]))
	_new_view(names)
	view.end_buttons = [["Neue Partie", "restart"], ["Zur Lobby", "lobby"]]
	view.restart_hint = "R = neue Partie   ·   M = Tisch schließen"

	host_session = HostSession.new()
	host_session.name = "HostSession"
	add_child(host_session)
	host_session.setup(rules, view, plan, seed_v)

	var players: Array = []
	if autoplay:
		players.append(Brain.new(rules, 0, seed_v + 1, 0.5))
	else:
		human = Human.new(rules, 0, hand, hud, names, view)
		human.extra_hint = "Rechte Maustaste halten = umsehen   ·   R = neue Partie   ·   M = Tisch schließen"
		players.append(human)
	for p in range(1, n):
		var remote = host_session.player_for(p)
		players.append(remote if remote != null else Brain.new(rules, p, seed_v * 7 + p, BOLDNESS.get(p, 0.5)))

	host_session.send_begin(seed_v)
	runner = Runner.new(rules, players, host_session)
	runner.strict = smoke
	print("Netzpartie gestartet (Seed %d, %d Plätze, %d Mitspieler im Netz)" % [
		seed_v, n, host_session.seat_peer.size()])
	var winner: int = await runner.run()
	print("Partie beendet nach %d Zügen, Sieger: %s" % [runner.turn_count, names[winner] if winner >= 0 else "-"])
	var errs: Array[String] = []
	errs.append_array(runner.errors)
	errs.append_array(host_session.errors)
	_finish_smoke(winner >= 0, errs)


## Client: Szene steht – beim Host melden und auf „begin“ warten.
func _start_client() -> void:
	lobby.visible = false
	hud.set_banner("AM TISCH", "Warte auf den Host …", false)
	client_session = ClientSession.new()
	client_session.name = "ClientSession"
	client_session.begun.connect(_on_client_begin)
	client_session.event_done.connect(_on_client_event)
	add_child(client_session)
	Net.to_host("ready")


func _on_client_begin(info: Dictionary) -> void:
	var seat := int(info["seat"])
	var n := int(info["n"])
	var abs_names: Array = info["names"]
	var names: Array[String] = []
	var looks := {}
	for l in n:
		var a := P.to_abs(l, seat, n)
		names.append(str(abs_names[a]))
		if l > 0:
			looks[l] = a
	rules = Mirror.new()
	var blank_alive: Array = []
	var blank_sizes: Array = []
	for l in n:
		blank_alive.append(true)
		blank_sizes.append(0)
	rules.apply({"n": n, "own": [], "sizes": blank_sizes, "alive": blank_alive, "deck": 0,
			"bescheide": 0, "discard": [], "current": -1, "turns_left": 1, "attacked": false,
			"winner": -1, "revealed": 0})
	_build_opponents(n, looks)
	_new_view(names)
	view.end_buttons = []
	view.end_text = "Der Host entscheidet, wie es weitergeht."
	view.restart_hint = "Neue Partie startet der Host   ·   M = Tisch verlassen"

	var decider
	if autoplay:
		decider = Brain.new(rules, 0, int(info.get("match", 0)) + seat, 0.5)
	else:
		human = Human.new(rules, 0, hand, hud, names, view)
		human.extra_hint = "Rechte Maustaste halten = umsehen   ·   M = Tisch verlassen"
		decider = human
	client_session.rules = rules
	client_session.view = view
	client_session.decider = decider
	client_session.hud = hud
	print("Am Tisch: Platz %d von %d" % [seat + 1, n])


func _on_client_event(ev: Dictionary) -> void:
	if str(ev.get("type", "")) != "win":
		return
	_client_won = true
	var w := int(ev.get("player", -1))
	print("Partie beendet, Sieger: %s" % (view.names[w] if w >= 0 else "-"))
	if smoke:
		if human_sim:
			print("Simulierte Eingaben: ", sim_stats)
		print("Smoke-Test: OK")
		# kurz warten, damit die letzte Bestätigung beim Host ankommt
		await get_tree().create_timer(1.0, true, false, true).timeout
		get_tree().quit(0)


func _finish_smoke(won: bool, errors: Array) -> void:
	if not smoke:
		return
	var ok: bool = errors.is_empty() and won
	for e in errors:
		print("FEHLER: ", e)
	if human_sim:
		print("Simulierte Eingaben: ", sim_stats)
	print("Smoke-Test: %s" % ("OK" if ok else "FEHLGESCHLAGEN"))
	get_tree().quit(0 if ok else 1)


func _restart() -> void:
	match Net.mode:
		"host":
			Net.start_game()
		"client":
			hud.log_line("Eine neue Partie startet der Host.")
		_:
			Engine.time_scale = 1.0
			get_tree().reload_current_scene()


func _quit() -> void:
	Net.leave()
	get_tree().quit()


func _human_ui(ev: Dictionary) -> void:
	if human != null:
		human.ui.emit(ev)


# ---------------------------------------------------------------- Ablauf
func _process(delta: float) -> void:
	if human_sim:
		_sim_step(delta)
	if selftest and not shot:
		selftest_frames += 1
		if selftest_frames == 40:
			_run_selftest()
		return
	if shot and shot_on != "":
		_shot_clock += delta
		if _shot_clock > SMOKE_LIMIT and not shot_done:
			print("Screenshot: Ereignis '%s' kam nicht vor" % shot_on)
			get_tree().quit(1)
		return
	if shot:
		shot_frames += 1
		if shot_frames > shot_wait and not shot_done:
			shot_done = true
			_capture()
		return
	_keyboard_look(delta)
	if smoke:
		smoke_time += delta
		if smoke_time > SMOKE_LIMIT:
			print("Smoke-Test: FEHLGESCHLAGEN – Partie nach %.0f s nicht beendet" % smoke_time)
			get_tree().quit(1)


func _keyboard_look(delta: float) -> void:
	# Tippen im Namens- oder Adressfeld soll die Kamera nicht drehen
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var turn := 0.0
	if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_Q):
		turn += 1.0
	if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_E):
		turn -= 1.0
	var tilt := 0.0
	if Input.is_physical_key_pressed(KEY_UP):
		tilt += 1.0
	if Input.is_physical_key_pressed(KEY_DOWN):
		tilt -= 1.0
	if turn != 0.0 or tilt != 0.0:
		# Zeitraffer soll das Umsehen nicht beschleunigen
		var d := delta / maxf(Engine.time_scale, 0.01)
		yaw += turn * 78.0 * d
		pitch = clampf(pitch + tilt * 60.0 * d, -72.0, 66.0)
		_pose_camera()


func _unhandled_input(event: InputEvent) -> void:
	if shot:
		return

	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				if dragging:
					dragging = false
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				else:
					_quit()
			KEY_R:
				if not lobby.visible:
					_restart()
			KEY_M:
				if not lobby.visible:
					_to_menu()
			KEY_SPACE:
				if human != null and human.awaiting == "turn":
					_human_ui({"kind": "deck"})
			KEY_F:
				if human != null and human.awaiting == "reaction":
					_human_ui({"kind": "button", "value": true})
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed and not dragging:
				dragging = true
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			elif not event.pressed and dragging:
				dragging = false
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed and not dragging:
			_left_click(event.position)
	elif event is InputEventMouseMotion and dragging:
		yaw -= event.relative.x * LOOK_SENS
		pitch = clampf(pitch - event.relative.y * LOOK_SENS, -72.0, 66.0)
		_pose_camera()


func _left_click(pos: Vector2) -> void:
	if view == null:
		return
	if view.target_mode:
		var s: int = view.pick_seat(pos)
		if s >= 0:
			_human_ui({"kind": "seat", "player": s})
			return
	if hand.hover >= 0:
		hand.play_hovered()
		return
	if view.pick_deck(pos) and human != null and human.awaiting == "turn":
		_human_ui({"kind": "deck"})


# ------------------------------------------------------------ Diagnose
## Zufällige Eingaben für den Menschen-Platz – gleiche Wege wie Maus und Tastatur.
func _sim_step(delta: float) -> void:
	_sim_clock += delta
	if human == null or human.awaiting == "" or _sim_clock < sim_delay:
		return
	_sim_clock = 0.0
	var mode: String = human.awaiting
	var buttons: Array = []
	if hud.prompt.visible:
		for b in hud.prompt_buttons.get_children():
			if not b.is_queued_for_deletion():
				buttons.append(b)
	var roll := _sim_rng.randf()
	var what := ""
	match mode:
		"turn":
			if not buttons.is_empty() and roll < 0.35:
				var b: Button = buttons[_sim_rng.randi_range(0, buttons.size() - 1)]
				what = "button:" + b.text
				b.pressed.emit()
			elif roll < 0.8 and not hand.ids.is_empty():
				what = "card"
				_human_ui({"kind": "card", "index": _sim_rng.randi_range(0, hand.ids.size() - 1)})
			else:
				what = "deck"
				_human_ui({"kind": "deck"})
		"target":
			var ts: Array = rules.valid_targets(0)
			if roll < 0.6 and not ts.is_empty():
				what = "seat"
				_human_ui({"kind": "seat", "player": ts[_sim_rng.randi_range(0, ts.size() - 1)]})
			elif not buttons.is_empty():
				var b: Button = buttons[_sim_rng.randi_range(0, buttons.size() - 1)]
				what = "button:" + b.text
				b.pressed.emit()
		"reaction":
			if roll < 0.3:
				what = "F-Taste"
				_human_ui({"kind": "button", "value": true})
			elif roll < 0.5 and not buttons.is_empty():
				var b: Button = buttons[_sim_rng.randi_range(0, buttons.size() - 1)]
				what = "button:" + b.text
				b.pressed.emit()
			else:
				what = "warten"
		"give":
			what = "give"
			_human_ui({"kind": "card", "index": _sim_rng.randi_range(0, hand.ids.size() - 1)})
		_:
			if not buttons.is_empty():
				var b: Button = buttons[_sim_rng.randi_range(0, buttons.size() - 1)]
				what = "button:" + b.text
				b.pressed.emit()
	if what != "":
		var key := mode + "/" + (what.split(" ")[0] if what.begins_with("button:") else what)
		sim_stats[key] = sim_stats.get(key, 0) + 1


func _shot_on_event(ev: Dictionary) -> void:
	if shot_done:
		return
	var parts := shot_on.split(":")
	if str(ev["type"]) != parts[0]:
		return
	if parts.size() > 1 and str(ev.get("kind", "")) != parts[1]:
		return
	if parts.size() > 2 and int(ev.get("player", -1)) != int(parts[2]):
		return
	shot_done = true
	await get_tree().create_timer(shot_delay).timeout
	_capture()


func _run_selftest() -> void:
	var ok := 0
	var n: int = hand.cards.size()
	for i in n:
		var c: Node3D = hand.cards[i]
		var sp: Vector2 = camera.unproject_position(c.global_position)
		var idx: int = hand.pick_at(sp)
		print("Karte %d @ %s -> getroffen: %d" % [i, sp, idx])
		if idx == i:
			ok += 1
	print("Hover-Test: %d von %d Karten korrekt getroffen" % [ok, n])
	get_tree().quit()


func _capture() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var abs_path := ProjectSettings.globalize_path(shot_path)
	DirAccess.make_dir_recursive_absolute(abs_path.get_base_dir())
	img.save_png(abs_path)
	print("Screenshot: ", abs_path)
	get_tree().quit()
