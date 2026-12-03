extends RefCounted
## Ein Mitspieler am anderen Rechner – auf dem Host, mit derselben Schnittstelle wie
## bot_brain.gd und human_player.gd (siehe match_runner.gd).
##
## Jede Entscheidung geht als Frage an den Client (host_session.ask) und kommt in
## dessen Sicht zurück (Spieler 0 = er selbst); hier wird sie in absolute Plätze
## übersetzt. Bricht die Verbindung ab, übernimmt ein Bot den Platz. Der Bot sieht
## dafür von Anfang an alle Ereignisse mit, damit sein Wissen stimmt.

const P := preload("res://src/net/perspective.gd")
const Brain := preload("res://src/rules/bot_brain.gd")

## Reaktionsfenster auf dem Client + Polster für Übertragung und Animation
const REACTION_WAIT := 3.5 + 10.0

var host
var rules
var seat := 0
var gone := false
var fallback


func _init(host_ref, rules_ref, seat_v: int, seed_v: int) -> void:
	host = host_ref
	rules = rules_ref
	seat = seat_v
	fallback = Brain.new(rules_ref, seat_v, seed_v, 0.5)


func _n() -> int:
	return rules.player_count


func observe(ev: Dictionary) -> void:
	fallback.observe(ev)


func choose_turn_action() -> Dictionary:
	if not gone:
		var v = await host.ask(seat, "turn", {}, null, 0.0)
		if not gone:
			var act := P.action_from_client(v, seat, _n())
			host.check_action(seat, act)
			return act
	return fallback.choose_turn_action()


func wants_formfehler(action: Dictionary, nopes: int) -> bool:
	if not gone:
		var v = await host.ask(seat, "formfehler",
				{"action": P.action_for(action, seat, _n()), "nopes": nopes}, false, REACTION_WAIT)
		if not gone:
			return v is bool and v
	return fallback.wants_formfehler(action, nopes)


func choose_give(requester: int) -> int:
	if not gone:
		var v = await host.ask(seat, "give", {"requester": P.to_local(requester, seat, _n())}, 0, 0.0)
		if not gone:
			return _int(v)
	return fallback.choose_give(requester)


func choose_defuse_pos() -> int:
	if not gone:
		var v = await host.ask(seat, "defuse", {}, 0, 0.0)
		if not gone:
			return _int(v)
	return fallback.choose_defuse_pos()


func choose_from_discard() -> int:
	if not gone:
		var v = await host.ask(seat, "discard", {}, 0, 0.0)
		if not gone:
			return _int(v)
	return fallback.choose_from_discard()


func notify_peek(cards: Array) -> void:
	fallback.notify_peek(cards)
	if not gone:
		var shown: Array = []
		for c in cards:
			shown.append(str(c))
		await host.ask(seat, "peek", {"cards": shown}, true, 0.0)


static func _int(v) -> int:
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		return int(v)
	return 0
