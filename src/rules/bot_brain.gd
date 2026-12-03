extends RefCounted
## Entscheidungen eines Computer-Gegners.
##
## Schummelt nicht: nutzt nur die eigene Hand, öffentliche Informationen (Kartenzahlen,
## Ablage, Deckgröße) und was er selbst gesehen hat (Akteneinsicht, eigener
## zurückgelegter Bescheid). Dieses Wissen hält `known` fest: Deckposition -> Karte.
##
## Gleiche Schnittstelle wie der menschliche Spieler (human_player.gd), damit der
## match_runner beide gleich behandelt.

const R := preload("res://src/rules/rules.gd")

var rules
var me := 0
var rng := RandomNumberGenerator.new()
var known := {}             # Deckposition -> Karten-ID, nur sicheres Wissen
var _plays_this_turn := 0

## 0..1: wie gern der Bot angreift / stiehlt
var boldness := 0.5


func _init(rules_ref, index: int, seed_v: int, boldness_v: float = 0.5) -> void:
	rules = rules_ref
	me = index
	rng.seed = seed_v
	boldness = boldness_v


# ------------------------------------------------------------- Beobachten
func observe(ev: Dictionary) -> void:
	match ev.get("type", ""):
		"turn":
			if ev["player"] == me:
				_plays_this_turn = 0
		"draw":
			if ev.get("bottom", false):
				known.erase(rules.deck.size())
			else:
				_shift_known(-1, 0)
		"shuffle", "refill":
			known.clear()
		"insert":
			if ev["player"] == me:
				_shift_known(1, int(ev["pos"]))
				known[int(ev["pos"])] = R.BESCHEID
			else:
				known.clear()


func notify_peek(cards: Array) -> void:
	for i in cards.size():
		known[i] = cards[i]


func _shift_known(delta: int, from_pos: int) -> void:
	var out := {}
	for k in known:
		var pos: int = k
		if delta < 0:
			if pos > 0:
				out[pos - 1] = known[k]
		elif pos >= from_pos:
			out[pos + 1] = known[k]
		else:
			out[pos] = known[k]
	known = out


# ---------------------------------------------------------------- Zug
## {"type":"draw"} oder {"type":"play", "cards":[...], "target":i, "named":id}
func choose_turn_action() -> Dictionary:
	var h: Array = rules.hand(me)
	if _plays_this_turn >= 4:
		return {"type": "draw"}
	var has_w: bool = h.has(R.WIDERSPRUCH)
	var top: String = known.get(0, "")
	var risk := _risk()

	# 1. Bescheid liegt sicher oben -> ausweichen
	if top == R.BESCHEID:
		var escape := _escape_card(h, not has_w)
		if escape != "":
			return _play([escape])
		if has_w:
			return {"type": "draw"}

	# 2. Unbekannt, aber gefährlich -> erst nachsehen, sonst ausweichen
	if top == "" and risk > (0.22 if has_w else 0.12):
		if h.has(R.EINSICHT) and rng.randf() < 0.8:
			return _play([R.EINSICHT])
		if not has_w and rng.randf() < 0.75:
			var escape := _escape_card(h, true)
			if escape != "":
				return _play([escape])

	# 3. Ohne Widerspruch: einen holen (Volle Akte, Drilling, Amtshilfe, Paar)
	var greed := 0.85 if not has_w else boldness * 0.6
	if rng.randf() < greed:
		var steal := _steal_move(h, has_w)
		if not steal.is_empty():
			return steal

	# 4. Nächsten Spieler unter Druck setzen, wenn es oben brennt
	if risk > 0.3 and h.has(R.FRIST) and rng.randf() < boldness:
		return _play([R.FRIST])

	return {"type": "draw"}


func _risk() -> float:
	var n: int = rules.deck.size()
	if n == 0:
		return 0.0
	var b: int = rules.bescheide_in_deck()
	for k in known:
		if known[k] == R.BESCHEID:
			b -= 1
			n -= 1
		else:
			n -= 1
	return clampf(float(b) / maxf(1.0, float(n)), 0.0, 1.0)


## Karte, mit der man dem Ziehen von oben entgeht. Archiv nur, wenn unten nicht
## bekanntermaßen ein Bescheid liegt.
func _escape_card(h: Array, desperate: bool) -> String:
	if h.has(R.VERTAGEN):
		return R.VERTAGEN
	if h.has(R.FRIST):
		return R.FRIST
	if h.has(R.ARCHIV) and known.get(rules.deck.size() - 1, "") != R.BESCHEID:
		return R.ARCHIV
	if desperate and h.has(R.ZUSTAENDIGKEIT):
		return R.ZUSTAENDIGKEIT
	return ""


func _steal_move(h: Array, has_w: bool) -> Dictionary:
	var targets: Array[int] = rules.valid_targets(me)
	# Volle Akte: gezielt aus der Ablage
	for d in R.DOCS:
		if h.count(d) >= 5 and _best_discard_index() >= 0:
			return _play([d, d, d, d, d])
	if targets.is_empty():
		return {}
	var victim := _richest(targets)
	for d in R.DOCS:
		if h.count(d) >= 3:
			return _play([d, d, d], victim, R.WIDERSPRUCH if not has_w else R.FORMFEHLER)
	if h.has(R.AMTSHILFE):
		return _play([R.AMTSHILFE], victim)
	for d in R.DOCS:
		if h.count(d) >= 2:
			return _play([d, d], victim)
	return {}


func _richest(targets: Array[int]) -> int:
	var best := targets[0]
	for t in targets:
		if rules.hand(t).size() > rules.hand(best).size():
			best = t
	return best


func _play(cards: Array, target: int = -1, named: String = "") -> Dictionary:
	_plays_this_turn += 1
	return {"type": "play", "cards": cards, "target": target, "named": named}


# ------------------------------------------------------------- Reaktionen
## Formfehler spielen? Nur wenn das aktuelle Ergebnis der Kette schlecht für mich ist.
func wants_formfehler(action: Dictionary, nopes: int) -> bool:
	var executes := nopes % 2 == 0
	var mine: bool = action["player"] == me
	if executes and not mine and _hurts_me(action):
		return rng.randf() < 0.8
	if not executes and mine:
		return rng.randf() < 0.75
	return false


func _hurts_me(action: Dictionary) -> bool:
	if action["target"] == me:
		return true
	if action["kind"] == R.FRIST and rules.next_alive(action["player"]) == me:
		return true
	return false


## Amtshilfe: Welche Karte gebe ich ab? Die unwichtigste.
func choose_give(_requester: int) -> int:
	var h: Array = rules.hand(me)
	var best := 0
	var best_v := 1e9
	for i in h.size():
		var v := _value(h, h[i])
		if v < best_v:
			best_v = v
			best = i
	return best


func _value(h: Array, id: String) -> float:
	match id:
		R.WIDERSPRUCH: return 100.0
		R.FORMFEHLER: return 40.0
		R.VERTAGEN, R.FRIST: return 30.0
		R.EINSICHT, R.ARCHIV: return 20.0
		R.AMTSHILFE: return 18.0
		R.ZUSTAENDIGKEIT: return 12.0
	# Dokumente: einzeln wertlos, als Paar etwas wert
	return 4.0 + 8.0 * float(h.count(id) - 1)


## Wohin mit dem entschärften Bescheid? Meist nah oben, damit es den Nächsten trifft.
func choose_defuse_pos() -> int:
	var n: int = rules.deck.size()
	if n == 0:
		return 0
	var roll := rng.randf()
	if roll < 0.35:
		return 0
	if roll < 0.7:
		return mini(rng.randi_range(1, 3), n)
	return rng.randi_range(0, n)


func choose_from_discard() -> int:
	var i := _best_discard_index()
	return maxi(i, 0)


func _best_discard_index() -> int:
	for want in [R.WIDERSPRUCH, R.FORMFEHLER, R.VERTAGEN, R.FRIST, R.EINSICHT]:
		var i: int = rules.discard.rfind(want)
		if i >= 0:
			return i
	return -1
