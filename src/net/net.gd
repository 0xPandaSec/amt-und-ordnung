extends Node
## Netzwerk-Sitzung (Autoload „Net“): Verbindung, Lobby, Nachrichten.
##
## Transport: ENet über UDP, Standard-Port 24642. Der Host ist Peer 1 und führt die
## Partie allein (Regeln, Mischen, Bots). Clients schicken nur Entscheidungen und
## bekommen Ereignisse samt Schnappschuss ihrer eigenen Sicht (perspective.gd).
##
## Alles läuft über zwei RPCs mit (Art, Daten):
##   Client -> Host:  hello, ready, ack, answer
##   Host -> Client:  welcome, reject, lobby, go, to_lobby, close  (verarbeitet Net selbst)
##                    begin, event, ask, notice                    (landen in `inbox`)
##
## Überlebt das Neuladen der Szene (Neustart einer Partie) – deshalb Autoload.

signal lobby_changed
signal joined
## Sitzung vorbei (abgelehnt, getrennt, Host weg). Leerer Grund = selbst verlassen.
signal left(reason: String)
signal host_message(peer: int, kind: String, data: Dictionary)
signal peer_left(peer: int)
signal inbox_changed
signal upnp_changed

const PORT := 24642
## Bei Änderungen am Nachrichtenformat erhöhen: alte Clients werden abgewiesen.
const PROTOCOL := 1
const MAX_SEATS := 4
const NAME_MAX := 14
const BOT_NAMES: Array[String] = ["", "Pfennig", "Krause", "Brandl"]
const SETTINGS := "user://netz.cfg"

## "" = nichts gewählt (Menü), "solo", "host", "client"
var mode := ""
## Client: "connecting" bis der Host uns angenommen hat, dann "joined"
var state := ""
var my_name := "Gast"
var last_address := ""
var port := PORT
var fill_bots := true
## Sitzreihenfolge: [{peer, name}], Host zuerst
var members: Array = []
var in_game := false
var ready_peers := {}
var inbox: Array = []
## UPnP-Ergebnis: {state: "läuft"|"ok"|"aus"|"fehler", ip, msg}
var upnp_info := {}
var use_upnp := true

var _id := 0
var _upnp: UPNP
var _thread: Thread


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_failed)
	multiplayer.server_disconnected.connect(_on_server_gone)
	_load_settings()


func _notification(what: int) -> void:
	# Fenster geschlossen: Mitspieler sofort informieren, Portfreigabe zurücknehmen
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		leave()


func _exit_tree() -> void:
	_close_peer()
	_remove_upnp()


func is_online() -> bool:
	return mode == "host" or mode == "client"


func next_id() -> int:
	_id += 1
	return _id


# ------------------------------------------------------------- Verbinden
## Tisch eröffnen. Liefert eine Fehlermeldung oder "".
func host(port_v: int = PORT) -> String:
	leave()
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(port_v, MAX_SEATS - 1)
	if err != OK:
		return "Port %d ist belegt oder gesperrt (Fehler %d). Läuft das Spiel schon?" % [port_v, err]
	multiplayer.multiplayer_peer = peer
	mode = "host"
	state = "joined"
	port = port_v
	in_game = false
	members = [{"peer": 1, "name": my_name}]
	ready_peers.clear()
	inbox.clear()
	if use_upnp:
		_start_upnp()
	lobby_changed.emit()
	return ""


## Einem Tisch beitreten. Adresse: IPv4, IPv6, Hostname, optional mit :Port
## (IPv6 mit Port in eckigen Klammern: [2001:db8::1]:24642).
func join(address: String) -> String:
	leave()
	var a := parse_address(address)
	if a["host"] == "":
		return "Bitte die Adresse des Hosts eingeben."
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(a["host"], a["port"])
	if err != OK:
		return "Verbindung zu %s nicht möglich (Fehler %d)." % [address, err]
	# schneller merken, wenn niemand antwortet (Standard wären bis zu 30 s)
	var server := peer.get_peer(1)
	if server != null:
		server.set_timeout(PEER_TIMEOUT[0], PEER_TIMEOUT[1], PEER_TIMEOUT[2])
	multiplayer.multiplayer_peer = peer
	mode = "client"
	state = "connecting"
	in_game = false
	members.clear()
	inbox.clear()
	last_address = address.strip_edges()
	return ""


## Sitzung beenden (Host schließt den Tisch, Client trennt sich).
func leave() -> void:
	if mode == "host":
		broadcast("close")
	_close_peer()
	_remove_upnp()
	mode = ""
	state = ""
	in_game = false
	members.clear()
	ready_peers.clear()
	inbox.clear()


func _close_peer() -> void:
	var peer := multiplayer.multiplayer_peer
	if peer == null or peer is OfflineMultiplayerPeer:
		return
	if peer is ENetMultiplayerPeer \
			and peer.get_connection_status() != MultiplayerPeer.CONNECTION_DISCONNECTED:
		# letzte Nachrichten (z. B. "close") noch rausschicken
		(peer as ENetMultiplayerPeer).host.flush()
	peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


static func parse_address(text: String) -> Dictionary:
	var s := text.strip_edges()
	var p := PORT
	if s.begins_with("["):
		var end := s.find("]")
		if end > 0:
			var rest := s.substr(end + 1)
			s = s.substr(1, end - 1)
			if rest.begins_with(":") and rest.substr(1).is_valid_int():
				p = int(rest.substr(1))
	elif s.count(":") == 1:
		var parts := s.split(":")
		if parts[1].is_valid_int():
			p = int(parts[1])
		s = parts[0]
	return {"host": s, "port": p}


# --------------------------------------------------------------- Lobby
func set_fill_bots(v: bool) -> void:
	fill_bots = v
	if mode == "host":
		_broadcast_lobby()


## Wer an welchem Platz sitzt: [{name, peer}], peer 0 = Bot.
func seat_plan() -> Array:
	var out: Array = []
	for m in members:
		out.append({"name": m["name"], "peer": m["peer"]})
	if fill_bots:
		for s in range(out.size(), MAX_SEATS):
			out.append({"name": BOT_NAMES[s], "peer": 0})
	return out


func can_start() -> bool:
	return mode == "host" and seat_plan().size() >= 2


## Host: Partie (neu) starten. Alle laden die Szene neu und melden sich mit "ready".
func start_game() -> void:
	if mode != "host":
		return
	in_game = true
	ready_peers.clear()
	broadcast("go")
	_reload()


## Host: zurück in die Lobby (dann dürfen neue Leute dazukommen).
func back_to_lobby() -> void:
	if mode != "host":
		return
	in_game = false
	broadcast("to_lobby")
	_broadcast_lobby()
	_reload()


func _reload() -> void:
	get_tree().reload_current_scene.call_deferred()


func _broadcast_lobby() -> void:
	broadcast("lobby", {"members": members, "fill": fill_bots})
	lobby_changed.emit()


static func clean_name(raw: String) -> String:
	var out := ""
	for ch in raw.strip_edges():
		if ch.unicode_at(0) >= 32 and out.length() < NAME_MAX:
			out += ch
	out = out.strip_edges()
	return out if out != "" else "Gast"


func _unique_name(n: String) -> String:
	var taken: Array[String] = []
	for m in members:
		taken.append(str(m["name"]).to_lower())
	for b in BOT_NAMES:
		taken.append(b.to_lower())
	var cand := n
	var k := 2
	while taken.has(cand.to_lower()):
		cand = "%s %d" % [n.substr(0, NAME_MAX - 2), k]
		k += 1
	return cand


# ------------------------------------------------------------ Nachrichten
## Host -> ein Client
func send(peer: int, kind: String, data: Dictionary = {}) -> void:
	if mode == "host" and multiplayer.get_peers().has(peer):
		_h2c.rpc_id(peer, kind, data)


## Host -> alle Clients
func broadcast(kind: String, data: Dictionary = {}) -> void:
	for m in members:
		if int(m["peer"]) != 1:
			send(int(m["peer"]), kind, data)


## Client -> Host
func to_host(kind: String, data: Dictionary = {}) -> void:
	if mode == "client" and multiplayer.get_peers().has(1):
		_c2h.rpc_id(1, kind, data)


@rpc("authority", "call_remote", "reliable")
func _h2c(kind: String, data: Dictionary) -> void:
	if mode != "client":
		return
	match kind:
		"welcome":
			state = "joined"
			joined.emit()
		"reject":
			var reason := str(data.get("reason", "Abgelehnt."))
			leave()
			left.emit(reason)
		"lobby":
			members = data.get("members", [])
			fill_bots = bool(data.get("fill", true))
			lobby_changed.emit()
		"go":
			in_game = true
			inbox.clear()
			_reload()
		"to_lobby":
			in_game = false
			inbox.clear()
			_reload()
		"close":
			leave()
			left.emit("Der Host hat den Tisch geschlossen.")
		_:
			inbox.append({"kind": kind, "data": data})
			inbox_changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _c2h(kind: String, data: Dictionary) -> void:
	if mode != "host":
		return
	var peer := multiplayer.get_remote_sender_id()
	if kind == "hello":
		_on_hello(peer, data)
		return
	if not _is_member(peer):
		return
	if kind == "ready":
		ready_peers[peer] = true
	host_message.emit(peer, kind, data)


func _on_hello(peer: int, data: Dictionary) -> void:
	if _is_member(peer):
		return
	var reason := ""
	if int(data.get("proto", 0)) != PROTOCOL:
		reason = "Andere Spielversion als beim Host. Beide brauchen denselben Stand."
	elif in_game:
		reason = "Die Partie läuft schon. Der Host muss erst zurück in die Lobby."
	elif members.size() >= MAX_SEATS:
		reason = "Der Tisch ist voll (4 Plätze)."
	if reason != "":
		send(peer, "reject", {"reason": reason})
		_kick_later(peer)
		return
	members.append({"peer": peer, "name": _unique_name(clean_name(str(data.get("name", ""))))})
	send(peer, "welcome", {"peer": peer})
	_broadcast_lobby()


func _kick_later(peer: int) -> void:
	await get_tree().create_timer(0.5, true, false, true).timeout
	var p := multiplayer.multiplayer_peer
	if p is ENetMultiplayerPeer and multiplayer.get_peers().has(peer):
		(p as ENetMultiplayerPeer).disconnect_peer(peer)


func _is_member(peer: int) -> bool:
	for m in members:
		if int(m["peer"]) == peer:
			return true
	return false


# ------------------------------------------------------------- Ereignisse
## Verbindungsabbruch nach höchstens 20 s ohne Antwort erkennen (ENet-Standard: 30 s).
## Nicht kürzer: beim Laden der Szene steht ein Client ein paar Sekunden.
const PEER_TIMEOUT := [0, 6000, 20000]


func _on_peer_connected(peer: int) -> void:
	var mp := multiplayer.multiplayer_peer
	if mode == "host" and mp is ENetMultiplayerPeer:
		var pp := (mp as ENetMultiplayerPeer).get_peer(peer)
		if pp != null:
			pp.set_timeout(PEER_TIMEOUT[0], PEER_TIMEOUT[1], PEER_TIMEOUT[2])


func _on_peer_disconnected(peer: int) -> void:
	if mode != "host":
		return
	var was := _is_member(peer)
	members = members.filter(func(m): return int(m["peer"]) != peer)
	ready_peers.erase(peer)
	if was:
		peer_left.emit(peer)
		_broadcast_lobby()


func _on_connected() -> void:
	to_host("hello", {"name": my_name, "proto": PROTOCOL})


func _on_failed() -> void:
	if mode != "client":
		return
	leave()
	left.emit("Keine Verbindung. Stimmt die Adresse, läuft der Host, ist der Port frei?")


func _on_server_gone() -> void:
	if mode != "client":
		return
	leave()
	left.emit("Die Verbindung zum Host ist abgebrochen.")


## Name einer Peer-ID (für Meldungen)
func name_of(peer: int) -> String:
	for m in members:
		if int(m["peer"]) == peer:
			return str(m["name"])
	return "Jemand"


# ------------------------------------------------------------- Adressen
## Eigene Adressen, die Freunde zum Beitreten eingeben können: [[Beschriftung, Adresse]].
static func own_addresses() -> Array:
	var out: Array = []
	var v6 := 0
	for itf in IP.get_local_interfaces():
		var friendly := str(itf.get("friendly", itf.get("name", "")))
		var low := friendly.to_lower()
		if low.contains("vethernet") or low.contains("virtualbox") or low.contains("vmware") \
				or low.contains("loopback") or low.contains("bluetooth") or low.contains("wsl"):
			continue
		for a in itf.get("addresses", []):
			var addr := str(a)
			var label := _addr_label(addr, low)
			if label == "":
				continue
			if label == "IPv6":
				if v6 >= 2:
					continue
				v6 += 1
			out.append([label, addr])
	return out


static func _addr_label(addr: String, itf: String) -> String:
	if addr.contains(":"):
		var a := addr.to_lower()
		if a.begins_with("2") or a.begins_with("3"):
			return "IPv6"
		return ""
	var o := addr.split(".")
	if o.size() != 4 or addr.begins_with("127.") or addr.begins_with("169.254."):
		return ""
	var b := int(o[1])
	if itf.contains("tailscale") or (o[0] == "100" and b >= 64 and b <= 127):
		return "Tailscale"
	if itf.contains("zerotier"):
		return "ZeroTier"
	if (o[0] == "192" and b == 168) or o[0] == "10" or (o[0] == "172" and b >= 16 and b <= 31):
		return "Heimnetz"
	return "VPN/weitere"


# ----------------------------------------------------------------- UPnP
## Fragt den Router nach einer Portfreigabe und der öffentlichen IPv4. Läuft im
## Hintergrund, weil die Suche ein paar Sekunden blockiert.
func _start_upnp() -> void:
	if _thread != null:
		return
	upnp_info = {"state": "läuft"}
	upnp_changed.emit()
	_thread = Thread.new()
	_thread.start(_upnp_work.bind(port))


func _upnp_work(p: int) -> void:
	var u := UPNP.new()
	var info := {}
	var mapped := false
	var err := u.discover(2000, 2, "InternetGatewayDevice")
	var gw := u.get_gateway() if err == UPNP.UPNP_RESULT_SUCCESS else null
	if gw == null or not gw.is_valid_gateway():
		info = {"state": "aus", "msg": "Router ohne UPnP"}
	else:
		var ext := u.query_external_address()
		var m := u.add_port_mapping(p, p, "Amt & Ordnung", "UDP")
		mapped = m == UPNP.UPNP_RESULT_SUCCESS
		if mapped and ext == "":
			info = {"state": "fehler", "msg": "Port freigegeben, aber der Router nennt keine öffentliche IP"}
		elif mapped:
			info = {"state": "ok", "ip": ext}
		else:
			info = {"state": "fehler", "ip": ext, "msg": "Router lehnt die Portfreigabe ab"}
		if _is_cgnat(ext):
			info["msg"] = "Anschluss ohne eigene IPv4 (CGNAT)"
			info["state"] = "fehler"
	_upnp_finished.call_deferred(info, u if mapped else null)


func _upnp_finished(info: Dictionary, u: UPNP) -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if mode != "host":
		if u != null:
			u.delete_port_mapping(port, "UDP")
		return
	_upnp = u
	upnp_info = info
	upnp_changed.emit()


func _remove_upnp() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null
	if _upnp != null:
		_upnp.delete_port_mapping(port, "UDP")
		_upnp = null
	upnp_info = {}


static func _is_cgnat(ip: String) -> bool:
	var o := ip.split(".")
	if o.size() != 4:
		return false
	var b := int(o[1])
	return (o[0] == "100" and b >= 64 and b <= 127) or o[0] == "10" \
			or (o[0] == "192" and b == 168) or (o[0] == "172" and b >= 16 and b <= 31)


# ------------------------------------------------------------- Einstellungen
func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS) == OK:
		my_name = clean_name(str(cfg.get_value("netz", "name", "Gast")))
		last_address = str(cfg.get_value("netz", "adresse", ""))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("netz", "name", my_name)
	cfg.set_value("netz", "adresse", last_address)
	cfg.save(SETTINGS)
