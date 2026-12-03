extends Node
## Client-Seite einer Netzpartie.
##
## Arbeitet die Nachrichten des Hosts der Reihe nach ab (Net.inbox):
##   begin   wer wo sitzt -> main baut Gegner, Ansicht und Spieler auf
##   event   Schnappschuss übernehmen, Ereignis zeigen, dann "ack" an den Host
##   ask     Schnappschuss übernehmen, Entscheidung abfragen, dann "answer"
##   notice  Protokollzeile
##
## Alles ist aus eigener Sicht: Spieler 0 = ich. Die Übersetzung in absolute Plätze
## macht der Host.

signal begun(info: Dictionary)
signal event_done(ev: Dictionary)

var rules                      # mirror_rules.gd
var view                       # game_view.gd
var decider                    # human_player.gd oder bot_brain.gd (Autoplay)
var hud
var _busy := false


func _ready() -> void:
	Net.inbox_changed.connect(_pump)
	_pump.call_deferred()


func _pump() -> void:
	if _busy:
		return
	_busy = true
	while not Net.inbox.is_empty() and is_inside_tree():
		var m: Dictionary = Net.inbox.pop_front()
		await _handle(str(m["kind"]), m["data"])
	_busy = false


func _handle(kind: String, data: Dictionary) -> void:
	match kind:
		"begin":
			begun.emit(data)
		"event":
			if view == null:
				return
			rules.apply(data["snap"])
			var ev: Dictionary = data["ev"]
			decider.observe(ev)
			await view.show(ev)
			Net.to_host("ack", {"id": data["id"]})
			event_done.emit(ev)
		"ask":
			if decider == null:
				return
			rules.apply(data["snap"])
			var v = await _decide(str(data["what"]), data.get("args", {}))
			Net.to_host("answer", {"id": data["id"], "value": v})
		"notice":
			if hud != null:
				hud.log_line(str(data.get("text", "")), true)


func _decide(what: String, args: Dictionary):
	match what:
		"turn":
			return _plain(await decider.choose_turn_action())
		"formfehler":
			return bool(await decider.wants_formfehler(args["action"], int(args["nopes"])))
		"give":
			return int(await decider.choose_give(int(args["requester"])))
		"defuse":
			return int(await decider.choose_defuse_pos())
		"discard":
			return int(await decider.choose_from_discard())
		"peek":
			await decider.notify_peek(args.get("cards", []))
			return true
	return null


## Zug als einfache Daten (typisierte Arrays werden nicht überall gleich übertragen)
static func _plain(act: Dictionary) -> Dictionary:
	var cards: Array = []
	for c in act.get("cards", []):
		cards.append(str(c))
	return {
		"type": str(act.get("type", "draw")),
		"cards": cards,
		"target": int(act.get("target", -1)),
		"named": str(act.get("named", "")),
	}
