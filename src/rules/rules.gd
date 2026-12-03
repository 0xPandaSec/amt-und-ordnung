extends RefCounted
## Regelwerk von Amt & Ordnung (GDD § 4) – reine Logik, keine Darstellung.
##
## Zustand: Deck (Index 0 = oben), Ablage, Hände, wer lebt, wer dran ist, wie viele
## Züge noch offen sind. Alle Operationen sind atomar und synchron; Entscheidungen
## (welche Karte, welches Ziel) trifft der Aufrufer (match_runner.gd).
##
## Aufbau nach GDD § 4.1 (seit v0.3): Auflagenbescheide und übrige Widersprüche kommen
## erst NACH dem Austeilen ins Deck, damit kein Bescheid in einer Starthand landet.

const BESCHEID := "auflagenbescheid"
const WIDERSPRUCH := "widerspruch"
const FORMFEHLER := "formfehler"
const VERTAGEN := "vorgang-vertagen"
const FRIST := "fristverlaengerung"
const AMTSHILFE := "amtshilfe"
const ZUSTAENDIGKEIT := "zustaendigkeit-wechseln"
const EINSICHT := "akteneinsicht"
const ARCHIV := "aus-dem-archiv"
const DOCS: Array[String] = [
	"bauantrag", "laermprotokoll", "grundriss", "statiknachweis", "nachbarschaftsbeschwerde",
]
## Einzeln ausspielbare Aktionskarten
const ACTIONS: Array[String] = [VERTAGEN, FRIST, AMTSHILFE, ZUSTAENDIGKEIT, EINSICHT, ARCHIV]

## Kombinationen aus gleichen Dokumenten (GDD § 4.6)
const PAAR := "paar"
const DRILLING := "drilling"
const AKTE := "volle-akte"

const START_HAND := 4

var rng := RandomNumberGenerator.new()
var player_count := 0
var hands: Array = []              # je Spieler Array[String]
var alive: Array[bool] = []
var deck: Array[String] = []       # [0] = oberste Karte
var discard: Array[String] = []    # letzte = oben
var removed: Array[String] = []    # aus dem Spiel genommen
var revealed := 0                  # gezogener Bescheid, offen auf dem Tisch (0 oder 1)
var current := 0
var turns_left := 1
var attacked := false              # offene Züge stammen aus einer Fristverlängerung
var winner := -1
var total_cards := 0


## Kartenanzahlen aus data/cards.json (eine Quelle für Druck und Spiel).
static func load_copies() -> Dictionary:
	var text := FileAccess.get_file_as_string("res://data/cards.json")
	var data: Dictionary = JSON.parse_string(text)
	var out := {}
	for c in data["cards"]:
		out[c["id"]] = int(c["copies"])
	return out


static func is_doc(id: String) -> bool:
	return DOCS.has(id)


func setup(n: int, seed_v: int, copies: Dictionary = {}) -> void:
	assert(n >= 2 and n <= 5)
	if copies.is_empty():
		copies = load_copies()
	rng.seed = seed_v
	player_count = n
	hands.clear()
	alive.clear()
	deck.clear()
	discard.clear()
	removed.clear()
	revealed = 0
	winner = -1
	current = 0
	turns_left = 1
	attacked = false

	var bescheide := 0
	var widersprueche := 0
	for id in copies:
		var k: int = copies[id]
		if id == BESCHEID:
			bescheide = k
		elif id == WIDERSPRUCH:
			widersprueche = k
		else:
			for i in k:
				deck.append(id)
	total_cards = 0
	for id in copies:
		total_cards += int(copies[id])
	_shuffle(deck)

	for p in n:
		var h: Array[String] = []
		for i in START_HAND:
			h.append(deck.pop_front())
		h.append(WIDERSPRUCH)
		hands.append(h)
		alive.append(true)

	for i in widersprueche - n:
		deck.append(WIDERSPRUCH)
	for i in n - 1:
		deck.append(BESCHEID)
	for i in bescheide - (n - 1):
		removed.append(BESCHEID)
	_shuffle(deck)


# ---------------------------------------------------------------- Abfragen
func hand(p: int) -> Array:
	return hands[p]


func count(p: int, id: String) -> int:
	return hands[p].count(id)


func alive_count() -> int:
	return alive.count(true)


func next_alive(p: int) -> int:
	for i in range(1, player_count + 1):
		var q := (p + i) % player_count
		if alive[q]:
			return q
	return p


## Alle Lebenden ab dem Spieler nach p, im Uhrzeigersinn, ohne p selbst.
func order_after(p: int) -> Array[int]:
	var out: Array[int] = []
	for i in range(1, player_count):
		var q := (p + i) % player_count
		if alive[q]:
			out.append(q)
	return out


func bescheide_in_deck() -> int:
	return deck.count(BESCHEID)


## Was eine Auswahl von Handkarten als Zug bedeutet ("" = nicht spielbar).
static func play_kind(cards: Array) -> String:
	if cards.is_empty():
		return ""
	if cards.size() == 1 and ACTIONS.has(cards[0]):
		return cards[0]
	var first: String = cards[0]
	if not is_doc(first):
		return ""
	for c in cards:
		if c != first:
			return ""
	match cards.size():
		2: return PAAR
		3: return DRILLING
		5: return AKTE
	return ""


static func needs_target(kind: String) -> bool:
	return kind == AMTSHILFE or kind == PAAR or kind == DRILLING


## Mögliche Ziele: andere Lebende mit mindestens einer Karte.
func valid_targets(p: int) -> Array[int]:
	var out: Array[int] = []
	for q in player_count:
		if q != p and alive[q] and not hands[q].is_empty():
			out.append(q)
	return out


func has_cards(p: int, cards: Array) -> bool:
	var h: Array = hands[p].duplicate()
	for c in cards:
		var i := h.find(c)
		if i < 0:
			return false
		h.remove_at(i)
	return true


func can_play(p: int, cards: Array) -> bool:
	if winner >= 0 or p != current or not alive[p]:
		return false
	var kind := play_kind(cards)
	if kind == "" or not has_cards(p, cards):
		return false
	if needs_target(kind) and valid_targets(p).is_empty():
		return false
	return true


# ------------------------------------------------------------ Ausspielen
## Nimmt die Karten aus der Hand und legt sie ab. Liefert die Aktion für die
## Reaktionskette: {kind, player, cards, target, named, nopes}.
func begin_play(p: int, cards: Array, target: int = -1, named: String = "") -> Dictionary:
	assert(can_play(p, cards))
	for c in cards:
		hands[p].erase(c)
		discard.append(c)
	return {
		"kind": play_kind(cards), "player": p, "cards": cards.duplicate(),
		"target": target, "named": named, "nopes": 0,
	}


func play_formfehler(p: int, action: Dictionary) -> void:
	assert(count(p, FORMFEHLER) > 0)
	hands[p].erase(FORMFEHLER)
	discard.append(FORMFEHLER)
	action["nopes"] = int(action["nopes"]) + 1


static func goes_through(action: Dictionary) -> bool:
	return int(action["nopes"]) % 2 == 0


# --------------------------------------------------------------- Effekte
## Vorgang vertagen: ein Zug endet ohne Ziehen.
func skip_turn() -> void:
	finish_turn()


## Fristverlängerung: eigener Zug (alle offenen) endet, der Nächste muss 2 Züge
## machen. Unter Fristverlängerung addiert sich das (2 + 2 = 4).
func attack() -> void:
	var n := (turns_left + 2) if attacked else 2
	current = next_alive(current)
	turns_left = n
	attacked = true


func shuffle_deck() -> void:
	_shuffle(deck)


func peek(n: int = 3) -> Array[String]:
	var out: Array[String] = []
	for i in mini(n, deck.size()):
		out.append(deck[i])
	return out


## Amtshilfe: from gibt to die Karte an Index idx.
func transfer(from: int, to: int, idx: int) -> String:
	if hands[from].is_empty():
		return ""
	idx = clampi(idx, 0, hands[from].size() - 1)
	var c: String = hands[from][idx]
	hands[from].remove_at(idx)
	hands[to].append(c)
	return c


## Paar: zufällige Karte vom Ziel.
func steal_random(from: int, to: int) -> String:
	if hands[from].is_empty():
		return ""
	return transfer(from, to, rng.randi_range(0, hands[from].size() - 1))


## Drilling: benannte Karte fordern. Liefert die Karte oder "".
func demand(from: int, to: int, id: String) -> String:
	var i: int = hands[from].find(id)
	if i < 0:
		return ""
	return transfer(from, to, i)


## Volle Akte: Karte nach Wahl aus der Ablage.
func take_from_discard(p: int, idx: int) -> String:
	if discard.is_empty():
		return ""
	idx = clampi(idx, 0, discard.size() - 1)
	var c: String = discard[idx]
	discard.remove_at(idx)
	hands[p].append(c)
	return c


# ---------------------------------------------------------------- Ziehen
## Leeres Deck wird aus der Ablage neu gemischt (GDD § 4.7).
func refill_if_empty() -> bool:
	if not deck.is_empty() or discard.is_empty():
		return false
	for c in discard:
		deck.append(c)
	discard.clear()
	_shuffle(deck)
	return true


## Zieht oben (oder unten). Ein Bescheid kommt NICHT auf die Hand; den behandelt
## der Aufrufer (defuse/eliminate). Leeres Deck und leere Ablage -> "".
func draw(p: int, bottom: bool = false) -> String:
	refill_if_empty()
	if deck.is_empty():
		return ""
	var c: String = deck.pop_back() if bottom else deck.pop_front()
	if c == BESCHEID:
		revealed += 1
	else:
		hands[p].append(c)
	return c


func defuse(p: int) -> void:
	assert(count(p, WIDERSPRUCH) > 0)
	hands[p].erase(WIDERSPRUCH)
	discard.append(WIDERSPRUCH)


## Bescheid verdeckt zurücklegen: 0 = oben, deck.size() = unten.
func insert_bescheid(pos: int) -> int:
	pos = clampi(pos, 0, deck.size())
	revealed = maxi(revealed - 1, 0)
	deck.insert(pos, BESCHEID)
	return pos


func eliminate(p: int) -> void:
	alive[p] = false
	for c in hands[p]:
		discard.append(c)
	hands[p].clear()
	revealed = maxi(revealed - 1, 0)
	removed.append(BESCHEID)
	if alive_count() == 1:
		winner = alive.find(true)
		return
	if p == current:
		current = next_alive(p)
		turns_left = 1
		attacked = false


## Normales Zugende nach dem Ziehen (oder Vertagen).
func finish_turn() -> void:
	turns_left -= 1
	if turns_left <= 0:
		current = next_alive(current)
		turns_left = 1
		attacked = false


# --------------------------------------------------------------- Prüfung
## Keine Karte darf verschwinden oder doppelt auftauchen.
func card_total() -> int:
	var n := deck.size() + discard.size() + removed.size() + revealed
	for h in hands:
		n += h.size()
	return n


func check() -> String:
	if card_total() != total_cards:
		return "Kartenzahl %d statt %d" % [card_total(), total_cards]
	for p in player_count:
		if not alive[p] and not hands[p].is_empty():
			return "Ausgeschiedener %d hat noch Karten" % p
		if hands[p].has(BESCHEID):
			return "Bescheid auf der Hand von %d" % p
	if discard.has(BESCHEID):
		return "Bescheid in der Ablage"
	if winner < 0 and not alive[current]:
		return "Ausgeschiedener %d ist am Zug" % current
	return ""


func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
