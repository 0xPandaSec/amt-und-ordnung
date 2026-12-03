extends Node
## Host-Seite einer Netzpartie.
##
## Steht für match_runner an der Stelle des Präsentators: jedes Ereignis geht an alle
## Clients (in deren Sicht, mit Schnappschuss) und wird gleichzeitig hier gezeigt.
## Weiter geht es erst, wenn alle Clients die Animation fertig haben (ack) – so
## sehen alle dasselbe zur selben Zeit, und eine Frage an einen Client kommt nie vor
## den Ereignissen davor an.
##
## Fragen an Clients (ask) warten auf die Antwort, höchstens `timeout` Sekunden
## (0 = ohne Limit). Verlässt jemand den Tisch, werden seine offenen Fragen sofort
## beantwortet und ein Bot übernimmt (remote_player.gd).

const R := preload("res://src/rules/rules.gd")
const P := preload("res://src/net/perspective.gd")
const Remote := preload("res://src/net/remote_player.gd")

## Längste Wartezeit auf die Animation eines Clients
const ACK_TIMEOUT := 12.0


class Pending:
	extends RefCounted
	signal finished
	var waiting := {}          # Peer -> true
	var fallback = null
	var value = null
	var done := false

	func resolve(v) -> void:
		if done:
			return
		done = true
		value = v
		finished.emit()


var rules
var view
var names: Array[String] = []
var seat_peer := {}            # Platz -> Peer-ID (verbundene Mitspieler)
var remotes := {}              # Platz -> remote_player
var errors: Array[String] = []
var _pending := {}             # Frage-/Ereignis-ID -> Pending


func _ready() -> void:
	Net.host_message.connect(_on_message)
	Net.peer_left.connect(_on_peer_left)


## plan: [{name, peer}] in Sitzreihenfolge (Net.seat_plan), peer 0 = Bot, Platz 0 = Host.
func setup(rules_ref, view_ref, plan: Array, seed_v: int) -> void:
	rules = rules_ref
	view = view_ref
	names.clear()
	for s in plan:
		names.append(str(s["name"]))
	for i in plan.size():
		var peer: int = int(plan[i]["peer"])
		if i == 0 or peer == 0:
			continue
		if not multiplayer.get_peers().has(peer):
			continue
		seat_peer[i] = peer
		remotes[i] = Remote.new(self, rules, i, seed_v * 13 + i)


## Startnachricht an jeden Client: wer wo sitzt.
func send_begin(match_seed: int) -> void:
	for seat in seat_peer:
		Net.send(seat_peer[seat], "begin", {
			"seat": seat, "n": rules.player_count, "names": names, "match": match_seed,
		})


func player_for(seat: int):
	return remotes.get(seat)


# --------------------------------------------------------------- Präsentator
func show(ev: Dictionary) -> void:
	var id := Net.next_id()
	var p: Pending = null
	if not seat_peer.is_empty():
		p = _new_pending(id, seat_peer.values(), null, ACK_TIMEOUT)
		for seat in seat_peer:
			Net.send(seat_peer[seat], "event", {
				"id": id,
				"ev": P.event_for(ev, seat, rules.player_count),
				"snap": P.snapshot(rules, seat),
			})
	await view.show(ev)
	if p != null and not p.done:
		await p.finished


# -------------------------------------------------------------------- Fragen
func ask(seat: int, what: String, args: Dictionary, default, timeout: float):
	if not seat_peer.has(seat):
		return default
	var id := Net.next_id()
	var p := _new_pending(id, [seat_peer[seat]], default, timeout)
	Net.send(seat_peer[seat], "ask", {
		"id": id, "what": what, "args": args, "snap": P.snapshot(rules, seat),
	})
	if not p.done:
		await p.finished
	return p.value


func _new_pending(id: int, peers: Array, fallback, timeout: float) -> Pending:
	var p := Pending.new()
	for peer in peers:
		p.waiting[peer] = true
	p.fallback = fallback
	_pending[id] = p
	if timeout > 0.0:
		get_tree().create_timer(timeout, true, false, true).timeout.connect(func():
			if _pending.get(id) == p:
				_pending.erase(id)
				p.resolve(p.fallback))
	return p


func _on_message(peer: int, kind: String, data: Dictionary) -> void:
	var id := int(data.get("id", -1))
	var p: Pending = _pending.get(id)
	if p == null or not p.waiting.has(peer):
		return
	match kind:
		"ack":
			p.waiting.erase(peer)
			if p.waiting.is_empty():
				_pending.erase(id)
				p.resolve(null)
		"answer":
			_pending.erase(id)
			p.resolve(data.get("value"))


func _on_peer_left(peer: int) -> void:
	for seat in seat_peer.keys():
		if seat_peer[seat] != peer:
			continue
		seat_peer.erase(seat)
		remotes[seat].gone = true
		notice("%s hat die Verbindung verloren – ein Bot spielt weiter." % names[seat])
	for id in _pending.keys():
		var p: Pending = _pending[id]
		if p.waiting.erase(peer) and p.waiting.is_empty():
			_pending.erase(id)
			p.resolve(p.fallback)


## Meldung für alle (Protokollzeile)
func notice(text: String) -> void:
	print(text)
	if view != null and view.hud != null:
		view.hud.log_line(text, true)
	for seat in seat_peer:
		Net.send(seat_peer[seat], "notice", {"text": text})


## Zielangaben eines Clients prüfen – match_runner würde ein falsches Ziel still
## ersetzen; im Smoke-Test soll das auffallen.
func check_action(seat: int, act: Dictionary) -> void:
	if act.get("type", "") != "play":
		return
	var kind := R.play_kind(act["cards"])
	if R.needs_target(kind) and not rules.valid_targets(seat).has(int(act["target"])):
		errors.append("Platz %d: ungültiges Ziel %d für %s" % [seat, act["target"], kind])
