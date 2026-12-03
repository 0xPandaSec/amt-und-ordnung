extends SceneTree
## Regeltests + Massensimulation. Aufruf:
##   godot --headless --path . --script res://tests/run_tests.gd
## Exit-Code 0 = alles grün.

const R := preload("res://src/rules/rules.gd")
const Brain := preload("res://src/rules/bot_brain.gd")
const Runner := preload("res://src/rules/match_runner.gd")
const P := preload("res://src/net/perspective.gd")
const Mirror := preload("res://src/net/mirror_rules.gd")

const SIM_GAMES := 2000
const NET_GAMES := 400

var failures: Array[String] = []
var checks := 0


## Entscheider mit vorgegebenen Antworten (für gezielte Tests).
class Scripted:
	extends RefCounted
	var turn_actions: Array = []
	var formfehler := false
	var give := 0
	var defuse_pos := 0
	var discard_pick := 0
	var peeked: Array = []
	func observe(_ev: Dictionary) -> void:
		pass
	func choose_turn_action() -> Dictionary:
		if turn_actions.is_empty():
			return {"type": "draw"}
		return turn_actions.pop_front()
	func wants_formfehler(_a: Dictionary, _n: int) -> bool:
		return formfehler
	func choose_give(_r: int) -> int:
		return give
	func choose_defuse_pos() -> int:
		return defuse_pos
	func choose_from_discard() -> int:
		return discard_pick
	func notify_peek(cards: Array) -> void:
		peeked = cards


func _initialize() -> void:
	_run()


func _run() -> void:
	_test_setup()
	_test_play_kinds()
	_test_attack_stacking()
	_test_skip_under_attack()
	_test_defuse_and_elimination()
	_test_refill()
	await _test_formfehler_chain()
	await _test_amtshilfe_and_combos()
	_test_perspective()
	await _simulate()
	await _simulate_net()

	print("")
	if failures.is_empty():
		print("ALLE TESTS GRÜN (%d Prüfungen)" % checks)
		quit(0)
	else:
		for f in failures:
			print("FEHLER: ", f)
		print("%d von %d Prüfungen fehlgeschlagen" % [failures.size(), checks])
		quit(1)


func expect(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		failures.append(what)


# ------------------------------------------------------------------ Aufbau
func _test_setup() -> void:
	for n in range(2, 6):
		var r := R.new()
		r.setup(n, 7)
		expect(r.total_cards == 65, "Deck hat 65 Karten (n=%d)" % n)
		expect(r.card_total() == 65, "nach Aufbau 65 Karten (n=%d)" % n)
		expect(r.bescheide_in_deck() == n - 1, "%d Bescheide im Deck bei %d Spielern" % [n - 1, n])
		expect(r.removed.count(R.BESCHEID) == 4 - (n - 1), "überzählige Bescheide aus dem Spiel")
		for p in n:
			expect(r.hand(p).size() == 5, "Starthand 5 Karten")
			expect(r.count(p, R.WIDERSPRUCH) >= 1, "Starthand mit Widerspruch")
			expect(not r.hand(p).has(R.BESCHEID), "kein Bescheid in der Starthand")
		expect(r.check() == "", "Invarianten nach Aufbau: " + r.check())


func _test_play_kinds() -> void:
	expect(R.play_kind([R.VERTAGEN]) == R.VERTAGEN, "Aktion einzeln")
	expect(R.play_kind([R.FORMFEHLER]) == "", "Formfehler nicht als Zug")
	expect(R.play_kind([R.WIDERSPRUCH]) == "", "Widerspruch nicht als Zug")
	expect(R.play_kind(["bauantrag"]) == "", "Dokument einzeln wirkungslos")
	expect(R.play_kind(["bauantrag", "bauantrag"]) == R.PAAR, "Paar")
	expect(R.play_kind(["grundriss", "grundriss", "grundriss"]) == R.DRILLING, "Drilling")
	expect(R.play_kind(["grundriss", "grundriss", "grundriss", "grundriss"]) == "", "kein Vierling")
	expect(R.play_kind(["bauantrag", "bauantrag", "bauantrag", "bauantrag", "bauantrag"]) == R.AKTE, "Volle Akte")
	expect(R.play_kind(["bauantrag", "grundriss"]) == "", "keine gemischten Dokumente")


# ---------------------------------------------------------- Fristverlängerung
func _test_attack_stacking() -> void:
	var r := R.new()
	r.setup(3, 1)
	r.attack()
	expect(r.current == 1 and r.turns_left == 2, "Frist: Nächster hat 2 Züge")
	r.attack()
	expect(r.current == 2 and r.turns_left == 4, "Frist auf Frist: 2 + 2 = 4")
	r.finish_turn()
	expect(r.current == 2 and r.turns_left == 3, "nach einem Zug noch 3")


func _test_skip_under_attack() -> void:
	var r := R.new()
	r.setup(3, 2)
	r.attack()
	r.skip_turn()
	expect(r.current == 1 and r.turns_left == 1, "Vertagen beendet nur einen von zwei Zügen")
	r.skip_turn()
	expect(r.current == 2 and r.turns_left == 1, "danach ist der Nächste dran")


# --------------------------------------------------------- Bescheid
func _test_defuse_and_elimination() -> void:
	var r := R.new()
	r.setup(3, 3)
	r.defuse(0)
	var pos := r.insert_bescheid(2)
	expect(pos == 2 and r.deck[2] == R.BESCHEID, "Bescheid an Position 2")
	expect(r.insert_bescheid(999) == r.deck.size() - 1, "zu große Position = unten")
	# die zwei Test-Bescheide wieder heraus (Kartensumme bleibt stimmig)
	r.deck.erase(R.BESCHEID)
	r.deck.erase(R.BESCHEID)
	expect(r.check() == "", "Invarianten nach Zurücklegen: " + r.check())
	var hand_n := r.hand(1).size()
	var discard_n := r.discard.size()
	r.eliminate(1)
	expect(not r.alive[1] and r.hand(1).is_empty(), "Ausgeschiedener ohne Karten")
	expect(r.discard.size() == discard_n + hand_n, "Hand geht offen auf die Ablage")
	expect(r.winner == -1, "mit 2 Lebenden noch kein Sieger")
	r.eliminate(2)
	expect(r.winner == 0, "Letzter gewinnt")


func _test_refill() -> void:
	var r := R.new()
	r.setup(2, 4)
	for c in r.deck:
		r.discard.append(c)
	r.deck.clear()
	# Bescheide gehören nie in die Ablage: für den Test aus dem Spiel nehmen
	while r.discard.has(R.BESCHEID):
		r.discard.erase(R.BESCHEID)
		r.removed.append(R.BESCHEID)
	var before := r.discard.size()
	var c := r.draw(0)
	expect(c != "" and r.deck.size() == before - 1, "leeres Deck wird aus der Ablage gemischt")
	expect(r.discard.is_empty(), "Ablage danach leer")
	expect(r.check() == "", "Invarianten nach Nachmischen: " + r.check())


# ------------------------------------------------------- Reaktionskette
func _chain_game(nopers: Array[bool]) -> Dictionary:
	var r := R.new()
	r.setup(3, 5)
	# genau ein Formfehler pro Spieler, sonst entscheidet das Austeilen mit
	for p in 3:
		r.hands[p] = [R.FORMFEHLER, R.WIDERSPRUCH]
	r.hands[0].append(R.ZUSTAENDIGKEIT)
	_rebalance(r)
	var ps: Array = []
	for p in 3:
		var s := Scripted.new()
		s.formfehler = nopers[p]
		ps.append(s)
	ps[0].turn_actions = [{"type": "play", "cards": [R.ZUSTAENDIGKEIT]}]
	var log: Array = []
	var pres := Recorder.new(log)
	var run := Runner.new(r, ps, pres)
	await run._turn()
	return {"log": log, "rules": r}


## Zählt Ereignisse und gespielte Kartenarten über alle Simulationen.
class Counter:
	extends RefCounted
	var tally := {}
	func show(ev: Dictionary) -> void:
		var key: String = ev["type"]
		if key == "play":
			key = "play:" + str(ev["kind"])
		elif key == "attack" and int(ev["turns"]) > 2:
			key = "attack:gestapelt"
		tally[key] = tally.get(key, 0) + 1


class Recorder:
	extends RefCounted
	var log: Array
	func _init(l: Array) -> void:
		log = l
	func show(ev: Dictionary) -> void:
		log.append(ev)


func _types(log: Array) -> Array:
	return log.map(func(e): return e["type"])


func _test_formfehler_chain() -> void:
	var res := await _chain_game([false, true, false])
	var t := _types(res["log"])
	expect(t.has("cancelled") and not t.has("shuffle"), "ein Formfehler annulliert")

	res = await _chain_game([true, true, false])
	t = _types(res["log"])
	expect(t.count("formfehler") == 2 and t.has("shuffle"), "Formfehler auf Formfehler: Aktion läuft")

	res = await _chain_game([true, true, true])
	t = _types(res["log"])
	expect(t.count("formfehler") == 3 and t.has("cancelled"), "drei Formfehler: annulliert")


func _test_amtshilfe_and_combos() -> void:
	var r := R.new()
	r.setup(2, 6)
	r.hands[0] = [R.AMTSHILFE, "grundriss", "grundriss", "grundriss", R.WIDERSPRUCH]
	r.hands[1] = [R.WIDERSPRUCH, R.FORMFEHLER, "bauantrag"]
	_rebalance(r)
	var a := Scripted.new()
	var b := Scripted.new()
	b.give = 2
	a.turn_actions = [
		{"type": "play", "cards": [R.AMTSHILFE], "target": 1},
		{"type": "play", "cards": ["grundriss", "grundriss", "grundriss"], "target": 1,
			"named": R.WIDERSPRUCH},
	]
	var run := Runner.new(r, [a, b])
	run.strict = true
	await run._turn()
	expect(r.hand(0).has("bauantrag"), "Amtshilfe: Ziel gibt gewählte Karte")
	expect(r.count(0, R.WIDERSPRUCH) == 2 or r.deck.is_empty(), "Drilling holt benannten Widerspruch")
	expect(run.errors.is_empty(), "keine Fehler: %s" % [run.errors])


## Nach manuellem Umbau der Hände die Kartensumme über die Ablage ausgleichen.
func _rebalance(r) -> void:
	var diff: int = r.total_cards - r.card_total()
	if diff > 0:
		for i in diff:
			r.removed.append("ausgleich")
	else:
		for i in -diff:
			r.deck.pop_back()


# ----------------------------------------------------------- Simulation
func _simulate() -> void:
	var wins := {}
	var turns_total := 0
	var errors := 0
	var bad_games := 0
	var counter := Counter.new()
	for g in SIM_GAMES:
		var n := 2 + g % 4
		var r := R.new()
		r.setup(n, 1000 + g)
		var ps: Array = []
		for p in n:
			ps.append(Brain.new(r, p, g * 31 + p, 0.3 + 0.15 * p))
		var run := Runner.new(r, ps, counter)
		run.strict = true
		var w: int = await run.run()
		turns_total += run.turn_count
		if not run.errors.is_empty():
			bad_games += 1
			errors += run.errors.size()
			if failures.size() < 10:
				failures.append("Spiel %d: %s" % [g, run.errors[0]])
		var key := "%d Spieler, Platz %d" % [n, w]
		wins[key] = wins.get(key, 0) + 1
	checks += SIM_GAMES
	print("Simulation: %d Partien, Ø %.1f Züge, %d fehlerhafte Partien" % [
		SIM_GAMES, float(turns_total) / SIM_GAMES, bad_games])
	for n in range(2, 6):
		var line := "  %d Spieler – Siege nach Sitzplatz:" % n
		for p in n:
			line += " %d" % wins.get("%d Spieler, Platz %d" % [n, p], 0)
		print(line)
	var keys: Array = counter.tally.keys()
	keys.sort()
	print("Ereignisse:")
	for k in keys:
		print("  %-28s %d" % [k, counter.tally[k]])
	for must in ["play:paar", "play:drilling", "play:volle-akte", "play:amtshilfe",
			"play:akteneinsicht", "play:aus-dem-archiv", "play:vorgang-vertagen",
			"play:fristverlaengerung", "play:zustaendigkeit-wechseln", "formfehler",
			"cancelled", "defuse", "out", "attack:gestapelt"]:
		expect(counter.tally.get(must, 0) > 0, "Simulation nutzt " + must)


# ------------------------------------------------------------- Netz-Sicht
const SNAPSHOT_KEYS := ["n", "own", "sizes", "alive", "deck", "bescheide", "discard",
	"current", "turns_left", "attacked", "winner", "revealed"]


func _test_perspective() -> void:
	for n in range(2, 6):
		for seat in n:
			for p in n:
				expect(P.to_abs(P.to_local(p, seat, n), seat, n) == p, "Drehung umkehrbar")
			expect(P.to_local(seat, seat, n) == 0, "eigener Platz ist 0")
			expect(P.to_local(-1, seat, n) == -1, "kein Spieler bleibt -1")

	# Geheimes bleibt geheim
	var d := P.event_for({"type": "draw", "player": 2, "card": "grundriss", "bottom": false}, 1, 4)
	expect(d["card"] == P.HIDDEN and d["player"] == 1, "fremdes Ziehen verdeckt, Index gedreht")
	d = P.event_for({"type": "draw", "player": 1, "card": "grundriss", "bottom": false}, 1, 4)
	expect(d["card"] == "grundriss" and d["player"] == 0, "eigenes Ziehen sichtbar")
	d = P.event_for({"type": "draw", "player": 2, "card": R.BESCHEID, "bottom": false}, 1, 4)
	expect(d["card"] == R.BESCHEID, "gezogener Bescheid ist für alle sichtbar")
	d = P.event_for({"type": "transfer", "from": 2, "to": 3, "card": R.WIDERSPRUCH, "reason": R.PAAR}, 0, 4)
	expect(d["card"] == P.HIDDEN, "Kartentausch zwischen anderen verdeckt")
	d = P.event_for({"type": "transfer", "from": 2, "to": 0, "card": R.WIDERSPRUCH, "reason": R.PAAR}, 0, 4)
	expect(d["card"] == R.WIDERSPRUCH and d["from"] == 2, "eigener Kartentausch sichtbar")
	d = P.event_for({"type": "insert", "player": 3, "pos": 0}, 1, 4)
	expect(int(d["pos"]) == -1, "fremde Bescheid-Position verdeckt")
	d = P.event_for({"type": "insert", "player": 1, "pos": 2}, 1, 4)
	expect(int(d["pos"]) == 2, "eigene Bescheid-Position sichtbar")

	# Schnappschuss: eigene Hand ja, fremde Hände und Deck nur als Anzahl
	var r := R.new()
	r.setup(4, 11)
	var s := P.snapshot(r, 2)
	expect(s.keys().all(func(k): return SNAPSHOT_KEYS.has(k)), "Schnappschuss nur mit erlaubten Feldern")
	expect(s["own"] == Array(r.hand(2)), "Schnappschuss enthält die eigene Hand")
	expect(typeof(s["deck"]) == TYPE_INT, "Deck nur als Anzahl")
	expect(int(s["sizes"][1]) == r.hand(3).size(), "Kartenzahlen gedreht")

	# Spiegel auf dem Client rechnet wie die echten Regeln
	var m := Mirror.new()
	m.apply(s)
	var mine: Array = m.valid_targets(0).map(func(t): return P.to_abs(t, 2, 4))
	var real: Array = Array(r.valid_targets(2))
	mine.sort()
	real.sort()
	expect(mine == real, "Spiegel: gleiche Ziele")
	expect(m.bescheide_in_deck() == r.bescheide_in_deck(), "Spiegel: gleiche Bescheidzahl")
	expect(m.deck.size() == r.deck.size() and not m.deck.has(R.BESCHEID), "Spiegel: Deck ohne Inhalt")
	expect(m.hand(1).all(func(c): return c == Mirror.HIDDEN), "Spiegel: fremde Hand verdeckt")


## Spieler „hinter dem Netz“: entscheidet auf einem Spiegel (wie ein Client) und
## bekommt nur, was der Host einem Client schicken würde.
class Loopback:
	extends RefCounted
	var rules
	var seat := 0
	var mirror
	var brain
	var problems: Array[String] = []

	func _init(r, s: int, seed_v: int) -> void:
		rules = r
		seat = s
		mirror = Mirror.new()
		brain = Brain.new(mirror, 0, seed_v, 0.5)

	func _n() -> int:
		return rules.player_count

	func _sync() -> void:
		mirror.apply(P.snapshot(rules, seat))

	func observe(ev: Dictionary) -> void:
		_sync()
		var e := P.event_for(ev, seat, _n())
		var c := str(e.get("card", ""))
		match str(e["type"]):
			"draw":
				if int(e["player"]) != 0 and not ["", P.HIDDEN, R.BESCHEID].has(c):
					problems.append("sieht fremde gezogene Karte %s" % c)
			"transfer":
				if int(e["from"]) != 0 and int(e["to"]) != 0 and not ["", P.HIDDEN].has(c):
					problems.append("sieht fremden Kartentausch %s" % c)
			"insert":
				if int(e["player"]) != 0 and int(e["pos"]) != -1:
					problems.append("sieht fremde Bescheid-Position")
		brain.observe(e)

	func choose_turn_action() -> Dictionary:
		_sync()
		var act := P.action_from_client(brain.choose_turn_action(), seat, _n())
		if act["type"] == "play":
			var kind := R.play_kind(act["cards"])
			if R.needs_target(kind) and not rules.valid_targets(seat).has(int(act["target"])):
				problems.append("ungültiges Ziel %d" % act["target"])
		return act

	func wants_formfehler(action: Dictionary, nopes: int) -> bool:
		_sync()
		return brain.wants_formfehler(P.action_for(action, seat, _n()), nopes)

	func choose_give(requester: int) -> int:
		_sync()
		return brain.choose_give(P.to_local(requester, seat, _n()))

	func choose_defuse_pos() -> int:
		_sync()
		return brain.choose_defuse_pos()

	func choose_from_discard() -> int:
		_sync()
		return brain.choose_from_discard()

	func notify_peek(cards: Array) -> void:
		brain.notify_peek(cards)


func _simulate_net() -> void:
	var bad := 0
	var turns := 0
	var counter := Counter.new()
	for g in NET_GAMES:
		var n := 2 + g % 4
		var r := R.new()
		r.setup(n, 5000 + g)
		var ps: Array = [Brain.new(r, 0, g, 0.5)]
		var loops: Array = []
		for p in range(1, n):
			var lb := Loopback.new(r, p, g * 17 + p)
			ps.append(lb)
			loops.append(lb)
		var run := Runner.new(r, ps, counter)
		run.strict = true
		await run.run()
		turns += run.turn_count
		var errs: Array[String] = []
		errs.append_array(run.errors)
		for lb in loops:
			errs.append_array(lb.problems)
		if not errs.is_empty():
			bad += 1
			if failures.size() < 10:
				failures.append("Netzspiel %d: %s" % [g, errs[0]])
	checks += NET_GAMES
	print("Netz-Simulation: %d Partien über Spiegel, Ø %.1f Züge, %d fehlerhafte Partien" % [
		NET_GAMES, float(turns) / NET_GAMES, bad])
	for must in ["play:paar", "play:drilling", "play:amtshilfe", "formfehler", "defuse", "out"]:
		expect(counter.tally.get(must, 0) > 0, "Netz-Simulation nutzt " + must)
