extends RefCounted
## Spielablauf einer Partie: Züge, Reaktionskette, Ziehen, Ausscheiden, Sieg.
##
## Kennt keine Grafik. Entscheidungen fragt er bei `players[i]` an (bot_brain.gd oder
## human_player.gd, gleiche Methoden), Darstellung bei `presenter.show(ev)`. Beide
## dürfen asynchron sein (await auf UI-Eingaben oder Animationen) oder sofort
## antworten (Tests, Simulation).
##
## Entscheider-Schnittstelle:
##   observe(ev)                      sieht jedes Ereignis
##   choose_turn_action() -> Dict     {"type":"draw"} | {"type":"play","cards","target","named"}
##   wants_formfehler(action, nopes) -> bool
##   choose_give(requester) -> int    Index in der eigenen Hand
##   choose_defuse_pos() -> int       0 = oben ... deck.size() = unten
##   choose_from_discard() -> int     Index in der Ablage
##   notify_peek(cards)               Akteneinsicht-Ergebnis

const R := preload("res://src/rules/rules.gd")

## Sicherung gegen Endlosschleifen (z. B. fehlerhafte Entscheider)
const MAX_PLAYS_PER_TURN := 12
const MAX_TURNS := 2000

var rules
var players: Array = []
var presenter = null
var strict := false          # nach jedem Schritt Invarianten prüfen (Tests)
var errors: Array[String] = []
var turn_count := 0


func _init(rules_ref, players_ref: Array, presenter_ref = null) -> void:
	rules = rules_ref
	players = players_ref
	presenter = presenter_ref


func run() -> int:
	await _emit({"type": "start", "players": rules.player_count})
	while rules.winner < 0 and turn_count < MAX_TURNS:
		turn_count += 1
		await _turn()
	if rules.winner < 0:
		errors.append("Partie nach %d Zügen nicht beendet" % MAX_TURNS)
	await _emit({"type": "win", "player": rules.winner})
	return rules.winner


# ------------------------------------------------------------------- Zug
func _turn() -> void:
	var p: int = rules.current
	await _emit({"type": "turn", "player": p, "turns": rules.turns_left,
			"attacked": rules.attacked})
	var plays := 0
	while rules.winner < 0 and rules.current == p and rules.alive[p]:
		var act: Dictionary = await players[p].choose_turn_action()
		if act.get("type", "draw") == "draw" or plays >= MAX_PLAYS_PER_TURN:
			await _draw(p, false)
			return
		var cards: Array = act.get("cards", [])
		if not rules.can_play(p, cards):
			errors.append("Ungültiger Zug von %d: %s" % [p, cards])
			await _draw(p, false)
			return
		plays += 1
		if await _play(p, act):
			return


## Spielt eine Karte/Kombo. true = der Zug ist damit beendet.
func _play(p: int, act: Dictionary) -> bool:
	var cards: Array = act["cards"]
	var kind := R.play_kind(cards)
	var target: int = act.get("target", -1)
	if R.needs_target(kind) and not rules.valid_targets(p).has(target):
		target = rules.valid_targets(p)[0]
	var action: Dictionary = rules.begin_play(p, cards, target, act.get("named", ""))
	await _emit({"type": "play", "player": p, "kind": kind, "cards": cards,
			"target": target, "named": action["named"]})

	var ok := await _reaction(action)
	await _emit({"type": "resolved" if ok else "cancelled", "player": p, "kind": kind})
	if not ok:
		return false

	match kind:
		R.VERTAGEN:
			rules.skip_turn()
			return true
		R.FRIST:
			rules.attack()
			await _emit({"type": "attack", "player": p, "victim": rules.current,
					"turns": rules.turns_left})
			return true
		R.ZUSTAENDIGKEIT:
			rules.shuffle_deck()
			await _emit({"type": "shuffle", "player": p})
		R.EINSICHT:
			var seen: Array[String] = rules.peek(3)
			await players[p].notify_peek(seen)
			await _emit({"type": "peek", "player": p, "count": seen.size()})
		R.ARCHIV:
			await _draw(p, true)
			return true
		R.AMTSHILFE:
			if not rules.hand(target).is_empty():
				var idx: int = await players[target].choose_give(p)
				var c: String = rules.transfer(target, p, idx)
				await _emit({"type": "transfer", "from": target, "to": p, "card": c,
						"reason": kind})
		R.PAAR:
			var c: String = rules.steal_random(target, p)
			await _emit({"type": "transfer", "from": target, "to": p, "card": c,
					"reason": kind})
		R.DRILLING:
			var c: String = rules.demand(target, p, action["named"])
			await _emit({"type": "transfer", "from": target, "to": p, "card": c,
					"reason": kind, "named": action["named"]})
		R.AKTE:
			var idx: int = await players[p].choose_from_discard()
			var c: String = rules.take_from_discard(p, idx)
			await _emit({"type": "from_discard", "player": p, "card": c})
	return false


## Reaktionsfenster: reihum darf Formfehler gespielt werden, auch auf Formfehler.
## Gerade Anzahl -> Aktion wird ausgeführt.
func _reaction(action: Dictionary) -> bool:
	var last: int = action["player"]
	while true:
		var played := false
		for q in rules.order_after(last):
			if rules.count(q, R.FORMFEHLER) == 0:
				continue
			if await players[q].wants_formfehler(action, int(action["nopes"])):
				rules.play_formfehler(q, action)
				await _emit({"type": "formfehler", "player": q, "nopes": action["nopes"],
						"against": action["player"]})
				last = q
				played = true
				break
		if not played:
			break
	return R.goes_through(action)


# ----------------------------------------------------------------- Ziehen
func _draw(p: int, bottom: bool) -> void:
	if rules.refill_if_empty():
		await _emit({"type": "refill"})
	var c: String = rules.draw(p, bottom)
	await _emit({"type": "draw", "player": p, "card": c, "bottom": bottom})
	if c == "":
		rules.finish_turn()
		return
	if c != R.BESCHEID:
		rules.finish_turn()
		return

	await _emit({"type": "bescheid", "player": p})
	if rules.count(p, R.WIDERSPRUCH) > 0:
		rules.defuse(p)
		await _emit({"type": "defuse", "player": p})
		var pos: int = await players[p].choose_defuse_pos()
		pos = rules.insert_bescheid(pos)
		await _emit({"type": "insert", "player": p, "pos": pos})
		rules.finish_turn()
	else:
		rules.eliminate(p)
		await _emit({"type": "out", "player": p})


func _emit(ev: Dictionary) -> void:
	for pl in players:
		pl.observe(ev)
	if strict:
		var err: String = rules.check()
		if err != "":
			errors.append("%s nach %s" % [err, ev])
	if presenter != null:
		await presenter.show(ev)
