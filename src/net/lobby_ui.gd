extends CenterContainer
## Startmenü und Lobby im Comic-Stil, über dem Kellertisch.
##
##   Menü         Name, „Allein gegen 3 Bots“, „Tisch eröffnen“, Adresse + „Beitreten“
##   Host-Lobby   Adressen zum Weitergeben, Sitzplätze, Bots an/aus, „Partie starten“
##   Client-Lobby Sitzplätze, „Warte auf den Host“, „Trennen“
##
## Liest den Zustand aus dem Autoload Net und meldet Wünsche über Signale; was dann
## passiert, entscheidet main.gd.

signal solo_requested
signal host_requested
signal join_requested(address: String)
signal start_requested
signal leave_requested

const PAPER := Color("f4f1e8")
const INK := Color("1c1b18")
const RED := Color("a8322f")
const GREEN := Color("3f7a4c")
const MUTED := Color(0.11, 0.1, 0.09, 0.62)

var hud
var screen := ""
var _panel: PanelContainer
var _box: VBoxContainer
var _name_edit: LineEdit
var _addr_edit: LineEdit


func setup(hud_ref) -> void:
	hud = hud_ref
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = hud.make_panel(PAPER)
	_panel.custom_minimum_size = Vector2(700, 0)
	add_child(_panel)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	_panel.add_child(_box)
	Net.lobby_changed.connect(_refresh)
	Net.upnp_changed.connect(_refresh)
	Net.joined.connect(_refresh)


func _refresh() -> void:
	# verzögert: der Auslöser kann ein Button sein, der dabei ersetzt wird
	if visible and (screen == "host" or screen == "client"):
		_build.call_deferred(screen, "")


# ----------------------------------------------------------------- Seiten
func show_menu(message: String = "") -> void:
	_build("menu", message)


func show_host(message: String = "") -> void:
	_build("host", message)


func show_client(message: String = "") -> void:
	_build("client", message)


func _build(which: String, message: String) -> void:
	screen = which
	visible = true
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	match which:
		"menu": _menu(message)
		"host": _host(message)
		"client": _client(message)
	_panel.reset_size()


func _menu(message: String) -> void:
	_title("WIE WILLST DU SPIELEN?")
	var row := _row()
	row.add_child(_label("Dein Name", 20))
	_name_edit = LineEdit.new()
	_name_edit.text = Net.my_name
	_name_edit.max_length = Net.NAME_MAX
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_name_edit)

	var solo := _button("ALLEIN GEGEN 3 BOTS", _on_solo)
	solo.custom_minimum_size.y = 52
	_box.add_child(solo)

	_box.add_child(_section("MIT FREUNDEN"))
	_box.add_child(_button("TISCH ERÖFFNEN (HOST)", _on_host))
	var jr := _row()
	_addr_edit = LineEdit.new()
	_addr_edit.placeholder_text = "Adresse des Hosts, z. B. 192.168.178.23"
	_addr_edit.text = Net.last_address
	_addr_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_addr_edit.text_submitted.connect(func(_t): _join())
	jr.add_child(_addr_edit)
	jr.add_child(_button("BEITRETEN", _join))
	if message != "":
		_box.add_child(_label(message, 19, RED))
	_box.add_child(_label("Alle brauchen denselben Spielstand.   ·   Esc = beenden", 16, MUTED))


func _host(message: String) -> void:
	_title("DEIN TISCH")
	_box.add_child(_label("Deine Freunde tragen eine dieser Adressen ein:", 19))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	_box.add_child(grid)
	var u: Dictionary = Net.upnp_info
	match str(u.get("state", "")):
		"läuft":
			_addr_line(grid, "Internet", "Router wird gefragt …", false)
		"ok":
			_addr_line(grid, "Internet", str(u.get("ip", "")), true)
		"aus", "fehler":
			_addr_line(grid, "Internet", "– " + str(u.get("msg", "nicht verfügbar")), false)
	for a in Net.own_addresses():
		_addr_line(grid, str(a[0]), str(a[1]), true)
	if Net.port != Net.PORT:
		_box.add_child(_label("Port %d – Freunde hängen „:%d“ an die Adresse." % [Net.port, Net.port], 17, MUTED))
	if str(u.get("state", "")) != "ok":
		_box.add_child(_label("Übers Internet ohne UPnP: UDP-Port %d im Router freigeben oder alle in dasselbe Tailscale-Netz." % Net.port, 16, MUTED))

	_box.add_child(_section("AM TISCH"))
	_seats(true)
	var fill := _button("", func(): Net.set_fill_bots(not Net.fill_bots))
	fill.text = "LEERE PLÄTZE MIT BOTS FÜLLEN: %s" % ("AN" if Net.fill_bots else "AUS")
	_box.add_child(fill)

	var row := _row()
	var start := _button("PARTIE STARTEN", func(): start_requested.emit())
	start.disabled = not Net.can_start()
	start.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(start)
	row.add_child(_button("TISCH SCHLIESSEN", func(): leave_requested.emit()))
	if not Net.can_start():
		_box.add_child(_label("Mindestens 2 Plätze: warte auf jemanden oder schalte die Bots an.", 17, MUTED))
	if message != "":
		_box.add_child(_label(message, 19, RED))


func _client(message: String) -> void:
	if Net.state == "connecting":
		_title("VERBINDE …")
		_box.add_child(_label("Mit %s. Das kann ein paar Sekunden dauern." % Net.last_address, 19))
	else:
		_title("AM TISCH")
		_box.add_child(_label("Warte, bis der Host die Partie startet.", 19))
		_box.add_child(_section("PLÄTZE"))
		_seats(false)
	if message != "":
		_box.add_child(_label(message, 19, RED))
	_box.add_child(_button("TRENNEN", func(): leave_requested.emit()))


# ----------------------------------------------------------------- Bausteine
func _seats(is_host: bool) -> void:
	var plan: Array = []
	for m in Net.members:
		plan.append({"name": m["name"], "peer": m["peer"]})
	var bots := Net.fill_bots
	for i in Net.MAX_SEATS:
		var text := ""
		var col := INK
		if i < plan.size():
			var me: bool = (is_host and i == 0) or (not is_host and int(plan[i]["peer"]) == multiplayer.get_unique_id())
			text = "%d   %s%s" % [i + 1, plan[i]["name"], "  (du)" if me else ""]
			if i == 0:
				text += "  · Host"
		elif bots:
			text = "%d   %s  (Bot)" % [i + 1, Net.BOT_NAMES[i]]
			col = MUTED
		else:
			text = "%d   frei" % (i + 1)
			col = MUTED
		_box.add_child(_label(text, 21, col))


func _addr_line(grid: GridContainer, label: String, addr: String, copyable: bool) -> void:
	grid.add_child(_label(label, 18, MUTED))
	var a := _label(addr, 21, INK if copyable else MUTED)
	a.autowrap_mode = TextServer.AUTOWRAP_OFF
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(a)
	if copyable:
		var b := _button("KOPIEREN", func(): DisplayServer.clipboard_set(addr))
		b.add_theme_font_size_override("font_size", 17)
		grid.add_child(b)
	else:
		grid.add_child(Control.new())


func _on_solo() -> void:
	_take_name()
	solo_requested.emit()


func _on_host() -> void:
	_take_name()
	host_requested.emit()


func _take_name() -> void:
	if _name_edit != null:
		Net.my_name = Net.clean_name(_name_edit.text)
		Net.save_settings()


func _join() -> void:
	_take_name()
	join_requested.emit(_addr_edit.text.strip_edges())


func _title(text: String) -> void:
	_box.add_child(hud.make_title(36, RED, text))


func _section(text: String) -> Label:
	var l: Label = hud.make_title(24, INK, text)
	return l


func _row() -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	_box.add_child(r)
	return r


func _label(text: String, size: int, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 120
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	return b
