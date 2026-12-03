extends RefCounted
## Kartennamen und -texturen für die Darstellung (Quelle: data/cards.json).

static var _names := {}
static var _faces := {}
static var _back: Texture2D


static func name_of(id: String) -> String:
	if _names.is_empty():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/cards.json"))
		for c in data["cards"]:
			_names[c["id"]] = c["name"]
	return _names.get(id, id)


static func face(id: String) -> Texture2D:
	if not _faces.has(id):
		_faces[id] = load("res://assets/faces/%s.png" % id)
	return _faces[id]


static func back() -> Texture2D:
	if _back == null:
		_back = load("res://assets/faces/_back.png")
	return _back


## Anzeigereihenfolge der Hand: Aktionen, Reaktionen, Rettung, dann Dokumente gruppiert.
static func sort_key(id: String) -> int:
	var order := [
		"vorgang-vertagen", "fristverlaengerung", "aus-dem-archiv", "akteneinsicht",
		"zustaendigkeit-wechseln", "amtshilfe", "formfehler", "widerspruch",
		"bauantrag", "laermprotokoll", "grundriss", "statiknachweis", "nachbarschaftsbeschwerde",
	]
	var i := order.find(id)
	return i if i >= 0 else 99
