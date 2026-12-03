extends Node
## Präsentator: macht aus jedem Regelereignis Bewegung, Text und Stempel.
##
## match_runner ruft `await show(ev)` – die Partie läuft erst weiter, wenn die
## Animation durch ist. Spieler 0 ist der Mensch (bzw. im Autoplay ein Bot, dessen
## Karten trotzdem unten in der Hand liegen).

const R := preload("res://src/rules/rules.gd")
const Info := preload("res://src/card_info.gd")
const Table := preload("res://src/table.gd")

signal seat_clicked(player: int)
## Vor jeder Darstellung (für ereignisgesteuerte Screenshots)
signal event_shown(ev: Dictionary)

const GREEN := Color("3f7a4c")
const RED := Color("a8322f")
const YELLOW := Color("e8d44d")

var rules
var table
var hud
var hand
var camera: Camera3D
var seats := {}                 # Spielerindex -> Bot-Node (1..n)
var names: Array[String] = []
var target_mode := false        # Mitspieler sind anklickbar
var tags := {}                  # Spielerindex -> Schild aus hud.make_tag()
var _tag_state := {}            # Spielerindex -> zuletzt gesetzter Stil
var autoplay := false           # Spieler 0 ist ein Bot: auch seine Züge bekommen Pausen
## Am Partieende: Buttons im Dialog und Hinweiszeile (im Netzspiel entscheidet der Host)
var end_buttons: Array = [["Neue Partie", "restart"]]
var end_text := ""
var restart_hint := "R = neue Partie"


func setup(rules_ref, table_ref, hud_ref, hand_ref, camera_ref: Camera3D,
		seats_ref: Dictionary, names_ref: Array[String]) -> void:
	rules = rules_ref
	table = table_ref
	hud = hud_ref
	hand = hand_ref
	camera = camera_ref
	seats = seats_ref
	names = names_ref
	for p in seats:
		var bot: Node3D = seats[p]
		var tag: Dictionary = hud.make_tag()
		var who: int = p
		(tag["panel"] as Control).gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT \
					and target_mode:
				seat_clicked.emit(who))
		tags[p] = tag
		# Klickfläche für Zielauswahl (Ebene 8)
		var area := Area3D.new()
		area.collision_layer = 8
		area.collision_mask = 0
		area.monitoring = false
		area.set_meta("player", p)
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.62, 0.9, 0.55)
		shape.shape = box
		area.add_child(shape)
		area.position = Vector3(0, 1.0, -0.05)
		bot.add_child(area)


# ------------------------------------------------------------------ Ablauf
func show(ev: Dictionary) -> void:
	event_shown.emit(ev)
	match ev["type"]:
		"start":
			_refresh_all()
			hud.log_line("Neue Partie. %d Bescheide liegen im Stapel." % rules.bescheide_in_deck(), true)
			await _wait(0.6)
		"turn":
			await _on_turn(ev)
		"play":
			await _on_play(ev)
		"formfehler":
			await _on_formfehler(ev)
		"resolved":
			pass
		"cancelled":
			hud.log_line("→ %s wurde annulliert." % _kind_name(ev["kind"]), true)
			await _wait(0.4)
		"attack":
			hud.show_stamp("FRIST VERLÄNGERT!", RED, 0.5)
			hud.log_line("%s jetzt %d Züge machen." % [_says(ev["victim"], "muss", "musst"), ev["turns"]], true)
			await _wait(0.9)
		"shuffle":
			hud.log_line("Das Deck wird neu gemischt.")
			await table.shake_deck()
		"peek":
			if ev["player"] != 0:
				hud.log_line("%s sieht sich die obersten %d Karten an." % [_who(ev["player"]), ev["count"]])
				_focus(ev["player"], Table.DECK_POS, 1.6)
				await _wait(0.8)
		"transfer":
			await _on_transfer(ev)
		"from_discard":
			await _fly_from_discard(ev["player"], ev["card"])
			hud.log_line("%s %s aus der Ablage." % [_says(ev["player"], "holt", "holst"), Info.name_of(ev["card"])])
		"refill":
			hud.log_line("Stapel leer – die Ablage wird neu gemischt.", true)
			_refresh_all()
			await table.shake_deck()
		"draw":
			await _on_draw(ev)
		"bescheid":
			table.show_reveal(R.BESCHEID)
			hud.show_stamp("AUFLAGENBESCHEID!", RED, 0.8)
			hud.log_line("%s einen AUFLAGENBESCHEID!" % _says(ev["player"], "zieht", "ziehst"), true)
			_focus_all(Table.REVEAL_POS, 2.0)
			await _wait(1.3)
		"defuse":
			hud.show_stamp("WIDERSPRUCH!", GREEN, 0.6)
			hud.log_line("%s Widerspruch ein – gerettet." % _says(ev["player"], "legt", "legst"))
			await table.fly(R.WIDERSPRUCH, _from_player(ev["player"], R.WIDERSPRUCH),
					table.discard_top_transform(), 0.45)
			_refresh_all()
			await _wait(0.3)
		"insert":
			var where := ""
			if ev["player"] == 0:
				where = " (Position %d von %d)" % [int(ev["pos"]) + 1, rules.deck.size()]
			hud.log_line("%s den Bescheid verdeckt zurück%s." % [_says(ev["player"], "legt", "legst"), where])
			var from: Transform3D = table.reveal_transform()
			table.hide_reveal()
			await table.fly("", from, table.deck_top_transform(), 0.5, 0.08)
			_refresh_all()
		"out":
			await _on_out(ev)
		"win":
			await _on_win(ev)
	_refresh_status()


func _on_turn(ev: Dictionary) -> void:
	var p: int = ev["player"]
	var sub := ""
	if int(ev["turns"]) > 1:
		sub = "noch %d Züge (Fristverlängerung)" % ev["turns"]
	if p == 0:
		hud.set_banner("DU BIST DRAN", sub, true)
	else:
		hud.set_banner("%s IST DRAN" % names[p].to_upper(), sub, false)
		hud.set_hint("")
	_refresh_tags()
	if p != 0 or autoplay:
		await _wait(0.55)


func _on_play(ev: Dictionary) -> void:
	var p: int = ev["player"]
	var kind: String = ev["kind"]
	var text := "%s %s" % [_says(p, "spielt", "spielst"), _kind_name(kind)]
	var t: int = ev["target"]
	if t >= 0:
		text += " gegen %s" % ("dich" if t == 0 else names[t])
	if kind == R.DRILLING:
		text += " und fordert %s" % Info.name_of(ev["named"])
	hud.log_line(text + ".")
	if t >= 0:
		_focus_all_on(t, 1.4)
	var cards: Array = ev["cards"]
	var flights: Array = []
	for i in cards.size():
		flights.append(_from_player(p, cards[i], i))
	_refresh_hand()
	for i in cards.size():
		var dst: Transform3D = table.discard_top_transform()
		if i < cards.size() - 1:
			table.fly(cards[i], flights[i], dst, 0.42 + 0.05 * i)
		else:
			await table.fly(cards[i], flights[i], dst, 0.42 + 0.05 * i)
	_refresh_all()
	await _wait(0.25)


func _on_formfehler(ev: Dictionary) -> void:
	var p: int = ev["player"]
	hud.show_stamp("FORMFEHLER!", Color("1c1b18") if int(ev["nopes"]) % 2 == 0 else RED, 0.5)
	hud.log_line("%s: FORMFEHLER!" % _who(p), true)
	var from := _from_player(p, R.FORMFEHLER)
	_refresh_hand()
	await table.fly(R.FORMFEHLER, from, table.discard_top_transform(), 0.35)
	_refresh_all()
	await _wait(0.35)


func _on_transfer(ev: Dictionary) -> void:
	var from: int = ev["from"]
	var to: int = ev["to"]
	var c: String = ev["card"]
	var reason: String = ev["reason"]
	if c == "":
		if reason == R.DRILLING:
			hud.log_line("%s keine Karte „%s“. Pech gehabt." % [_says(from, "hat", "hast"), Info.name_of(ev["named"])])
		else:
			hud.log_line("%s keine Karten mehr." % _says(from, "hat", "hast"))
		await _wait(0.4)
		return
	var visible := from == 0 or to == 0
	var shown := c if visible else ""
	var a := _from_player(from, c)
	_refresh_hand()
	await table.fly(shown, a, _to_player(to), 0.55, 0.18)
	var what := Info.name_of(c) if visible else "eine Karte"
	match reason:
		R.AMTSHILFE:
			hud.log_line("%s %s %s." % [_says(from, "gibt", "gibst"), _whom(to), what])
		R.PAAR:
			hud.log_line("%s %s %s." % [_says(to, "zieht", "ziehst"), _whom(from), what])
		R.DRILLING:
			hud.log_line("%s %s abgeben." % [_says(from, "muss", "musst"), Info.name_of(c)])
	_refresh_all()


func _on_draw(ev: Dictionary) -> void:
	var p: int = ev["player"]
	var c: String = ev["card"]
	if c == "":
		hud.log_line("Nichts mehr zu ziehen – der Zug endet.")
		return
	_focus(p, Table.DECK_POS, 1.0)
	var src: Transform3D = table.deck_top_transform()
	if ev["bottom"]:
		src.origin.y = Table.DECK_POS.y + 0.004
	_refresh_deck_only()
	if c == R.BESCHEID:
		await table.fly(R.BESCHEID, src, table.reveal_transform(), 0.5, 0.25)
		return
	var shown := c if p == 0 else ""
	await table.fly(shown, src, _to_player(p), 0.45, 0.12)
	if p == 0:
		hud.log_line("Du ziehst %s%s." % [Info.name_of(c), " (von unten)" if ev["bottom"] else ""])
	else:
		hud.log_line("%s zieht eine Karte%s." % [_who(p), " von unten" if ev["bottom"] else ""])
	_refresh_all()


func _on_out(ev: Dictionary) -> void:
	var p: int = ev["player"]
	table.hide_reveal()
	if p == 0:
		hud.show_stamp("RAUS!", RED, 1.2)
		hud.log_line("Du bist raus. Die anderen spielen weiter.", true)
		hud.set_banner("DU BIST RAUS", restart_hint, false)
	else:
		hud.show_stamp("%s IST RAUS!" % names[p].to_upper(), RED, 0.9)
		hud.log_line("%s ist raus!" % names[p], true)
		seats[p].set_out()
	_refresh_all()
	await _wait(1.4)


func _on_win(ev: Dictionary) -> void:
	var p: int = ev["player"]
	_refresh_tags()
	var extra := ("
" + end_text) if end_text != "" else ""
	if p == 0:
		hud.show_stamp("GEWONNEN!", GREEN, 2.0)
		hud.set_banner("GEWONNEN!", "Du hast das Amt überlebt.", true)
		hud.ask("Gewonnen!", "Alle anderen sind an ihren Bescheiden gescheitert." + extra,
				end_buttons)
	elif p >= 0:
		hud.show_stamp("%s GEWINNT" % names[p].to_upper(), RED, 1.5)
		hud.set_banner("%s GEWINNT" % names[p].to_upper(), restart_hint, false)
		hud.ask("Partie vorbei", "%s hat als Letzter durchgehalten." % names[p] + extra,
				end_buttons)
	hud.set_hint(restart_hint + "   ·   Esc = beenden")
	await _wait(0.2)


# -------------------------------------------------------------- Positionen
## Start einer Karte bei Spieler p (Handkarte des Menschen oder Fächer des Bots).
func _from_player(p: int, id: String, nth: int = 0) -> Transform3D:
	if p == 0:
		var idx := -1
		var seen := 0
		for i in hand.ids.size():
			if hand.ids[i] == id:
				if seen == nth or idx < 0:
					idx = i
				seen += 1
		return hand.card_transform(idx)
	return seats[p].fan.global_transform


func _to_player(p: int) -> Transform3D:
	if p == 0:
		return hand.global_transform
	return seats[p].fan.global_transform


func _fly_from_discard(p: int, c: String) -> void:
	await table.fly(c, table.discard_top_transform(), _to_player(p), 0.5, 0.15)
	_refresh_all()


# ------------------------------------------------------------- Aktualisieren
func _refresh_all() -> void:
	_refresh_hand()
	table.set_deck_count(rules.deck.size())
	table.set_discard(rules.discard)
	for p in seats:
		if rules.alive[p]:
			seats[p].set_card_count(rules.hand(p).size())
	_refresh_tags()
	_refresh_status()


func _refresh_deck_only() -> void:
	table.set_deck_count(rules.deck.size())


func _refresh_hand() -> void:
	var ids: Array[String] = []
	for c in rules.hand(0):
		ids.append(c)
	ids.sort_custom(func(a, b): return Info.sort_key(a) < Info.sort_key(b))
	if ids != hand.ids:
		hand.set_cards(ids)


func _refresh_tags() -> void:
	for p in tags:
		var tag: Dictionary = tags[p]
		tag["name"].text = names[p].to_upper()
		if not rules.alive[p]:
			tag["info"].text = "RAUS"
		else:
			var n: int = rules.hand(p).size()
			tag["info"].text = "%d %s" % [n, "Karte" if n == 1 else "Karten"]
	_style_tags()


## Farbe der Schilder: gelb = am Zug, rot = wählbares Ziel, grau = raus.
func _style_tags() -> void:
	var targets: Array = rules.valid_targets(0) if target_mode else []
	for p in tags:
		var state := "normal"
		if not rules.alive[p]:
			state = "out"
		elif targets.has(p):
			state = "target"
		elif rules.current == p and rules.winner < 0:
			state = "active"
		if _tag_state.get(p, "") == state:
			continue
		_tag_state[p] = state
		var tag: Dictionary = tags[p]
		var sb: StyleBoxFlat = tag["box"]
		var ink := Color("1c1b18")
		match state:
			"active": sb.bg_color = YELLOW
			"target": sb.bg_color = Color("e9a39a")
			"out":
				sb.bg_color = Color("b9b3a6")
				ink = RED
			_: sb.bg_color = Color("f4f1e8")
		tag["name"].add_theme_color_override("font_color", ink)
		tag["info"].add_theme_color_override("font_color", ink)
		(tag["panel"] as Control).modulate.a = 0.75 if state == "out" else 1.0


## Schilder über den Köpfen mitführen (Kamera kann sich drehen).
func _process(_delta: float) -> void:
	if camera == null or rules == null:
		return
	_style_tags()
	var t := Time.get_ticks_msec() * 0.001
	for p in tags:
		var panel: Control = tags[p]["panel"]
		var world: Vector3 = seats[p].to_global(Vector3(0, 1.47, 0))
		if camera.is_position_behind(world):
			panel.visible = false
			continue
		panel.visible = true
		var sp := camera.unproject_position(world)
		panel.position = sp - Vector2(panel.size.x * 0.5, panel.size.y)
		var pulse := 1.0
		if _tag_state.get(p, "") == "target":
			pulse = 1.0 + 0.06 * sin(t * 7.0)
		panel.pivot_offset = panel.size * 0.5
		panel.scale = Vector2.ONE * pulse


func _refresh_status() -> void:
	hud.set_status("Stapel: %d   ·   Bescheide darin: %d   ·   Ablage: %d" % [
		rules.deck.size(), rules.bescheide_in_deck(), rules.discard.size()])


# ------------------------------------------------------------------ Hilfen
func _who(p: int) -> String:
	return "Du" if p == 0 else names[p]


## Subjekt mit passend gebeugtem Verb: "Krause legt" / "Du legst".
func _says(p: int, verb_3rd: String, verb_2nd: String) -> String:
	return "Du %s" % verb_2nd if p == 0 else "%s %s" % [names[p], verb_3rd]


func _whom(p: int) -> String:
	return "dir" if p == 0 else names[p]


func _kind_name(kind: String) -> String:
	match kind:
		R.PAAR: return "ein Paar"
		R.DRILLING: return "einen Drilling"
		R.AKTE: return "eine Volle Akte"
	return Info.name_of(kind)


func _focus(p: int, world: Vector3, hold: float) -> void:
	if seats.has(p) and rules.alive[p]:
		seats[p].focus(world, hold)


func _focus_all(world: Vector3, hold: float) -> void:
	for p in seats:
		if rules.alive[p]:
			seats[p].focus(world, hold)


## Alle schauen zu Spieler t (bei Angriffen auf jemanden).
func _focus_all_on(t: int, hold: float) -> void:
	var point: Vector3 = camera.global_position if t == 0 else seats[t].to_global(Vector3(0, 1.2, 0))
	for p in seats:
		if p != t and rules.alive[p]:
			seats[p].focus(point, hold)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


## Mitspieler unter einer Bildschirmposition (für Zielauswahl), sonst -1.
func pick_seat(screen_pos: Vector2) -> int:
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * 6.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 8)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	var hit := camera.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return -1
	var col = hit.get("collider")
	return int(col.get_meta("player")) if col != null and col.has_meta("player") else -1


func pick_deck(screen_pos: Vector2) -> bool:
	var from := camera.project_ray_origin(screen_pos)
	var to := from + camera.project_ray_normal(screen_pos) * 6.0
	var q := PhysicsRayQueryParameters3D.create(from, to, 4)
	q.collide_with_areas = true
	q.collide_with_bodies = false
	return not camera.get_world_3d().direct_space_state.intersect_ray(q).is_empty()
