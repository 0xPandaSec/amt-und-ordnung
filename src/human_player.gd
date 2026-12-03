extends RefCounted
## Der Mensch am Tisch – gleiche Schnittstelle wie bot_brain.gd, aber jede
## Entscheidung wartet auf Eingaben (Handkarte, Ziehstapel, Mitspieler, Dialog-Button).
##
## Alle Eingaben laufen über das Signal `ui` als Dictionary:
##   {"kind":"card","index":i}  Klick auf Handkarte (Anzeigeindex)
##   {"kind":"deck"}            Klick auf Ziehstapel oder Leertaste
##   {"kind":"seat","player":p} Klick auf einen Mitspieler
##   {"kind":"button","value":v} Dialog-Button oder "timeout"

signal ui(ev: Dictionary)

const R := preload("res://src/rules/rules.gd")
const Info := preload("res://src/card_info.gd")

const REACTION_TIME := 3.5

var rules
var me := 0
var hand
var hud
var names: Array[String] = []
var view                         # game_view.gd: Ziel-Modus für Mitspieler-Klicks
## Worauf gerade gewartet wird: "", "turn", "reaction", "give", "target", "dialog"
var awaiting := ""
## letzte Zeile des Zughinweises (im Netzspiel ohne Neustart-Taste)
var extra_hint := "Rechte Maustaste halten = umsehen   ·   R = neue Partie"

var _rng := RandomNumberGenerator.new()


func _init(rules_ref, index: int, hand_ref, hud_ref, names_ref: Array[String], view_ref) -> void:
	rules = rules_ref
	me = index
	hand = hand_ref
	hud = hud_ref
	names = names_ref
	view = view_ref
	_rng.randomize()
	hand.card_clicked.connect(func(i): ui.emit({"kind": "card", "index": i}))
	hud.pressed.connect(func(v): ui.emit({"kind": "button", "value": v}))


func observe(_ev: Dictionary) -> void:
	pass


## Handkarten in Anzeigereihenfolge (sortiert) – die Hand zeigt genau diese.
func display_ids() -> Array[String]:
	var ids: Array[String] = []
	for c in rules.hand(me):
		ids.append(c)
	ids.sort_custom(func(a, b): return Info.sort_key(a) < Info.sort_key(b))
	return ids


func refresh_hand() -> void:
	var ids := display_ids()
	if ids != hand.ids:
		hand.set_cards(ids)


## Karten abdunkeln, die gerade nichts bewirken.
func _dim(playable: Callable) -> void:
	var flags: Array[bool] = []
	for id in hand.ids:
		flags.append(not playable.call(id))
	hand.set_dimmed(flags)


# ------------------------------------------------------------------- Zug
func choose_turn_action() -> Dictionary:
	var res := await _turn_loop()
	awaiting = ""
	_dim(func(_id): return true)
	return res


func _turn_loop() -> Dictionary:
	refresh_hand()
	_dim(func(id): return id != R.WIDERSPRUCH and id != R.FORMFEHLER)
	_update_turn_hint()
	while true:
		awaiting = "turn"
		var e: Dictionary = await ui
		match e["kind"]:
			"deck":
				hand.clear_selection()
				hud.close_prompt()
				return {"type": "draw"}
			"card":
				var res := await _on_card(int(e["index"]))
				if not res.is_empty():
					hand.clear_selection()
					hud.close_prompt()
					return res
			"button":
				if e["value"] == "combo":
					var res := await _play_selection()
					if not res.is_empty():
						hand.clear_selection()
						hud.close_prompt()
						return res
				elif e["value"] == "clear":
					hand.clear_selection()
					hud.close_prompt()
					_update_turn_hint()
	return {"type": "draw"}


func _on_card(i: int) -> Dictionary:
	if i < 0 or i >= hand.ids.size():
		return {}
	var id: String = hand.ids[i]
	if R.is_doc(id):
		# Dokumente sammeln: nur gleiche Sorte, dann "Kombo spielen"
		var sel: Array[String] = hand.selected_ids()
		if not sel.is_empty() and sel[0] != id:
			hand.clear_selection()
		hand.toggle_selected(i)
		_offer_combo()
		return {}
	hand.clear_selection()
	hud.close_prompt()
	match id:
		R.FORMFEHLER:
			hud.log_line("Formfehler spielst du, wenn jemand anderes etwas ausspielt.")
			return {}
		R.WIDERSPRUCH:
			hud.log_line("Der Widerspruch rettet dich automatisch beim Ziehen eines Bescheids.")
			return {}
	if not rules.can_play(me, [id]):
		hud.log_line("%s geht gerade nicht – niemand hat Karten." % Info.name_of(id))
		return {}
	var target := -1
	if R.needs_target(R.play_kind([id])):
		target = await _choose_target("Amtshilfe", "Wer muss dir eine Karte geben?")
		if target < 0:
			_update_turn_hint()
			return {}
	return {"type": "play", "cards": [id], "target": target}


func _offer_combo() -> void:
	var sel: Array[String] = hand.selected_ids()
	if sel.is_empty():
		hud.close_prompt()
		_update_turn_hint()
		return
	var kind := R.play_kind(sel)
	var name := Info.name_of(sel[0])
	var opts: Array = [["Auswahl aufheben", "clear"]]
	var text := ""
	match kind:
		R.PAAR:
			text = "2× %s: zufällige Karte von einem Mitspieler klauen." % name
			opts.push_front(["Paar spielen", "combo"])
		R.DRILLING:
			text = "3× %s: Karte benennen und von einem Mitspieler fordern." % name
			opts.push_front(["Drilling spielen", "combo"])
		R.AKTE:
			text = "5× %s: Karte deiner Wahl aus der Ablage nehmen." % name
			opts.push_front(["Volle Akte spielen", "combo"])
		_:
			text = "%d× %s gewählt. Spielbar sind 2, 3 oder 5 gleiche Dokumente." % [sel.size(), name]
	hud.ask("Kombination", text, opts)


func _play_selection() -> Dictionary:
	var sel: Array[String] = hand.selected_ids()
	if not rules.can_play(me, sel):
		hud.log_line("Diese Kombination geht gerade nicht.")
		return {}
	var kind := R.play_kind(sel)
	var target := -1
	var named := ""
	if kind == R.DRILLING:
		named = await _choose_named()
		if named == "":
			_offer_combo()
			return {}
	if R.needs_target(kind):
		target = await _choose_target("Ziel wählen", "Von wem willst du eine Karte?")
		if target < 0:
			_offer_combo()
			return {}
	return {"type": "play", "cards": sel, "target": target, "named": named}


func _choose_target(title: String, text: String) -> int:
	var opts: Array = []
	for t in rules.valid_targets(me):
		opts.append(["%s (%d)" % [names[t], rules.hand(t).size()], t])
	opts.append(["Abbrechen", -1])
	hud.ask(title, text + "\nKlick auf einen Mitspieler oder wähle unten.", opts)
	view.target_mode = true
	awaiting = "target"
	while true:
		var e: Dictionary = await ui
		if e["kind"] == "seat" and rules.valid_targets(me).has(int(e["player"])):
			view.target_mode = false
			hud.close_prompt()
			return int(e["player"])
		if e["kind"] == "button":
			view.target_mode = false
			hud.close_prompt()
			return int(e["value"]) if typeof(e["value"]) == TYPE_INT else -1
	return -1


func _choose_named() -> String:
	var opts: Array = []
	for id in [R.WIDERSPRUCH, R.FORMFEHLER, R.VERTAGEN, R.FRIST, R.AMTSHILFE,
			R.EINSICHT, R.ARCHIV, R.ZUSTAENDIGKEIT]:
		opts.append([Info.name_of(id), id])
	opts.append(["Abbrechen", ""])
	hud.ask("Drilling", "Welche Karte forderst du?", opts)
	awaiting = "dialog"
	while true:
		var e: Dictionary = await ui
		if e["kind"] == "button":
			hud.close_prompt()
			return str(e["value"])
	return ""


func _update_turn_hint() -> void:
	hud.set_hint("Karte anklicken = ausspielen   ·   gleiche Dokumente sammeln = Kombo\n"
			+ "Ziehstapel anklicken oder LEERTASTE = ziehen und Zug beenden\n"
			+ extra_hint)


# ------------------------------------------------------------- Reaktionen
func wants_formfehler(action: Dictionary, nopes: int) -> bool:
	var who: String = names[action["player"]]
	var what := _describe(action)
	var text := ""
	if nopes % 2 == 0:
		text = "%s spielt %s." % [who, what]
	else:
		text = "%s wird gerade annulliert. Formfehler auf den Formfehler?" % what
	hud.ask("Formfehler?", text, [["Formfehler!", true], ["Passen", false]], REACTION_TIME)
	hud.set_hint("F = Formfehler spielen   ·   Passen: einfach warten")
	refresh_hand()
	_dim(func(id): return id == R.FORMFEHLER)
	awaiting = "reaction"
	var answer := false
	while true:
		var e: Dictionary = await ui
		if e["kind"] == "button":
			answer = e["value"] is bool and e["value"]
			break
		if e["kind"] == "card" and hand.ids[int(e["index"])] == R.FORMFEHLER:
			answer = true
			break
	hud.close_prompt()
	hud.set_hint("")
	awaiting = ""
	_dim(func(_id): return true)
	return answer


func _describe(action: Dictionary) -> String:
	var kind: String = action["kind"]
	var t: int = action["target"]
	var tname: String = "dich" if t == me else (names[t] if t >= 0 else "")
	match kind:
		R.PAAR: return "ein Paar gegen %s" % tname
		R.DRILLING: return "einen Drilling gegen %s (fordert %s)" % [tname, Info.name_of(action["named"])]
		R.AKTE: return "eine Volle Akte"
		R.AMTSHILFE: return "Amtshilfe gegen %s" % tname
		R.FRIST:
			var victim: int = rules.next_alive(action["player"])
			return "Fristverlängerung (trifft %s)" % ("dich" if victim == me else names[victim])
	return Info.name_of(kind)


func choose_give(requester: int) -> int:
	refresh_hand()
	hud.ask("Amtshilfe", "%s will eine Karte von dir. Klick auf die Karte, die du abgibst." % names[requester], [])
	hud.set_hint("Karte anklicken = abgeben")
	_dim(func(_id): return true)
	awaiting = "give"
	while true:
		var e: Dictionary = await ui
		if e["kind"] == "card":
			hud.close_prompt()
			hud.set_hint("")
			awaiting = ""
			var id: String = hand.ids[int(e["index"])]
			return rules.hand(me).find(id)
	return 0


func choose_defuse_pos() -> int:
	var n: int = rules.deck.size()
	var opts: Array = [["Ganz oben", 0]]
	if n >= 2:
		opts.append(["2. von oben", 1])
	if n >= 3:
		opts.append(["3. von oben", 2])
	opts.append(["Zufällig", -1])
	opts.append(["Ganz unten", n])
	hud.ask("Bescheid zurücklegen", "Dein Widerspruch hat dich gerettet. Wohin kommt der Bescheid? Die anderen sehen es nicht.", opts)
	awaiting = "dialog"
	while true:
		var e: Dictionary = await ui
		if e["kind"] == "button" and typeof(e["value"]) == TYPE_INT:
			hud.close_prompt()
			var v: int = e["value"]
			return _rng.randi_range(0, n) if v < 0 else v
	return 0


func choose_from_discard() -> int:
	var seen := {}
	var opts: Array = []
	for i in range(rules.discard.size() - 1, -1, -1):
		var id: String = rules.discard[i]
		if not seen.has(id):
			seen[id] = true
			opts.append([Info.name_of(id), i])
	hud.ask("Volle Akte", "Welche Karte holst du aus der Ablage?", opts)
	awaiting = "dialog"
	while true:
		var e: Dictionary = await ui
		if e["kind"] == "button" and typeof(e["value"]) == TYPE_INT:
			hud.close_prompt()
			return int(e["value"])
	return 0


func notify_peek(cards: Array) -> void:
	var tex: Array = []
	for c in cards:
		tex.append(Info.face(c))
	var text := "Die obersten %d Karten, von links (oben) nach rechts:" % cards.size()
	if cards.is_empty():
		text = "Der Stapel ist leer."
	hud.ask("Akteneinsicht", text, [["Verstanden", "ok"]], 0.0, tex)
	awaiting = "dialog"
	while true:
		var e: Dictionary = await ui
		if e["kind"] == "button":
			hud.close_prompt()
			return
