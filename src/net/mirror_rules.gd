extends "res://src/rules/rules.gd"
## Spiegel der Partie auf einem Client – aus der eigenen Sicht (Spieler 0 = ich).
##
## Wird aus den Schnappschüssen des Hosts befüllt (perspective.gd). Fremde Hände und
## das Deck bestehen aus Platzhaltern in der richtigen Anzahl; so funktionieren
## Darstellung (game_view), Eingabe (human_player) und auch ein Bot (bot_brain)
## unverändert, ohne dass der Client etwas Geheimes kennt.

const HIDDEN := "?"

var _bescheide := 0


func apply(s: Dictionary) -> void:
	player_count = int(s["n"])
	hands.clear()
	var sizes: Array = s["sizes"]
	for l in player_count:
		var h: Array[String] = []
		if l == 0:
			for c in s["own"]:
				h.append(str(c))
		else:
			for i in int(sizes[l]):
				h.append(HIDDEN)
		hands.append(h)
	alive.clear()
	for a in s["alive"]:
		alive.append(bool(a))
	deck.clear()
	for i in int(s["deck"]):
		deck.append(HIDDEN)
	_bescheide = int(s["bescheide"])
	discard.clear()
	for c in s["discard"]:
		discard.append(str(c))
	current = int(s["current"])
	turns_left = int(s["turns_left"])
	attacked = bool(s["attacked"])
	winner = int(s["winner"])
	revealed = int(s["revealed"])


func bescheide_in_deck() -> int:
	return _bescheide
