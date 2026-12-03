extends RefCounted
## Sicht eines Platzes auf die Partie – für das Netzspiel.
##
## Der Host führt die Partie mit absoluten Plätzen (0 = Host). Jeder Client sieht sich
## selbst als Spieler 0, die anderen im Uhrzeigersinn dahinter – genau wie im
## Solospiel. Diese Helfer drehen Spielerindizes in die Sicht eines Platzes und
## entfernen, was dieser Platz nicht wissen darf:
##   - gezogene Karten anderer Spieler (außer Bescheiden, die liegen offen)
##   - Karten, die zwischen zwei anderen Spielern wandern
##   - die Position, an die jemand anderes einen Bescheid zurücklegt
##   - fremde Hände und die Reihenfolge des Decks (nur Anzahlen)

const R := preload("res://src/rules/rules.gd")

## Platzhalter für eine verdeckte Karte
const HIDDEN := "?"
## Felder eines Ereignisses, die einen Spielerindex enthalten
const PLAYER_KEYS: Array[String] = ["player", "target", "victim", "from", "to", "against"]


static func to_local(p: int, seat: int, n: int) -> int:
	return p if p < 0 else (p - seat + n) % n


static func to_abs(p: int, seat: int, n: int) -> int:
	return p if p < 0 else (p + seat) % n


## Ereignis aus Sicht von `seat`: Indizes gedreht, Geheimes entfernt.
static func event_for(ev: Dictionary, seat: int, n: int) -> Dictionary:
	var out := ev.duplicate(true)
	for k in PLAYER_KEYS:
		if out.has(k):
			out[k] = to_local(int(out[k]), seat, n)
	match str(ev.get("type", "")):
		"draw":
			var c: String = ev.get("card", "")
			if int(ev["player"]) != seat and c != "" and c != R.BESCHEID:
				out["card"] = HIDDEN
		"transfer":
			var c: String = ev.get("card", "")
			if seat != int(ev["from"]) and seat != int(ev["to"]) and c != "":
				out["card"] = HIDDEN
		"insert":
			if int(ev["player"]) != seat:
				out["pos"] = -1
	return out


## Aktion in der Reaktionskette (für die Formfehler-Frage) aus Sicht von `seat`.
static func action_for(action: Dictionary, seat: int, n: int) -> Dictionary:
	return {
		"kind": str(action.get("kind", "")),
		"player": to_local(int(action.get("player", -1)), seat, n),
		"cards": (action.get("cards", []) as Array).duplicate(),
		"target": to_local(int(action.get("target", -1)), seat, n),
		"named": str(action.get("named", "")),
		"nopes": int(action.get("nopes", 0)),
	}


## Öffentlicher Zustand plus die eigene Hand – mehr bekommt ein Client nie.
static func snapshot(rules, seat: int) -> Dictionary:
	var n: int = rules.player_count
	var sizes: Array = []
	var alive: Array = []
	for l in n:
		var p := to_abs(l, seat, n)
		sizes.append(rules.hand(p).size())
		alive.append(bool(rules.alive[p]))
	var own: Array = []
	for c in rules.hand(seat):
		own.append(str(c))
	var discard: Array = []
	for c in rules.discard:
		discard.append(str(c))
	return {
		"n": n,
		"own": own,
		"sizes": sizes,
		"alive": alive,
		"deck": rules.deck.size(),
		"bescheide": rules.bescheide_in_deck(),
		"discard": discard,
		"current": to_local(rules.current, seat, n),
		"turns_left": rules.turns_left,
		"attacked": rules.attacked,
		"winner": to_local(rules.winner, seat, n),
		"revealed": rules.revealed,
	}


## Zug, den ein Client geschickt hat, zurück in absolute Plätze – und gesäubert:
## nur Strings als Karten, höchstens 5, Ziel als Zahl.
static func action_from_client(v, seat: int, n: int) -> Dictionary:
	if typeof(v) != TYPE_DICTIONARY or str(v.get("type", "draw")) != "play":
		return {"type": "draw"}
	var cards: Array = []
	var raw = v.get("cards", [])
	if typeof(raw) == TYPE_ARRAY:
		for c in raw:
			if typeof(c) == TYPE_STRING and cards.size() < 5:
				cards.append(c)
	var t := -1
	var raw_t = v.get("target", -1)
	if typeof(raw_t) == TYPE_INT or typeof(raw_t) == TYPE_FLOAT:
		t = int(raw_t)
	if t >= n:
		t = -1
	return {
		"type": "play",
		"cards": cards,
		"target": to_abs(t, seat, n),
		"named": str(v.get("named", "")),
	}
