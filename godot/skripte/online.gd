extends Node
## Online races against a Rush game server (not included in this repository).
##  - ticket via api/ticket.php, WebSocket "/ws" on the same host, clock synchronised by ping.
##  - every tick (60/s, 2 physics steps) sends the keys and predicts the own car immediately.
##  - snapshots from the server: deviation > 1e-6 -> recompute from the server state with the remembered keys.
##  - opponents are extrapolated from their last snapshot with their last keys up to "now".

const NETZ_TICK := 1.0 / 60
const NETZ_SUB := 2
const NETZ_DT := NETZ_TICK / NETZ_SUB
const BIT := {"up": 1, "down": 2, "left": 4, "right": 8, "hand": 16, "respawn": 32, "item": 64}
const ITEM_ICON := {"banane": "🍌", "banane2": "🍌×2", "banane3": "🍌×3", "oel": "🛢", "turbo": "⚡", "turbo2": "⚡×2", "turbo3": "⚡×3", "huetchen": "🔺", "schock": "💥"}
const EXTRA_LAGE := {"banane": {"r": 14, "hinten": 42, "dauer": 60 * 40}, "oel": {"r": 34, "hinten": 60, "dauer": 60 * 25}, "huetchen": {"r": 16, "hinten": 46, "dauer": 60 * 30}}
const ITEM_DANACH := {"banane3": "banane2", "banane2": "banane", "turbo3": "turbo2", "turbo2": "turbo"}

var main
var aktiv := false
var ws: WebSocketPeer = null
var verbunden := false
var id = 0
var zustand = null
var offset = null
var messungen := []
var rennen_nr := 0
var ergebnis_nr := 0
var laeuft := false
var mein_platz = null
var tick := 0
var runden_start := 0.0
var verlauf := {}
var respawn := false
var letzte_sek = null
var glatt := {"dx": 0.0, "dy": 0.0, "da": 0.0}
var andere_autos := {}
var korrekturen := 0
var ersatz_fertig := false
var extras := false
var kollision := false
var basis_objekte := []
var kisten := []
var dyn := []
var lokal := []
var gesehen := {}
var ringe := []
var ringe_gesehen := {}
var mein_item = null
var item_genutzt := -1
var item_vorher := false
var item_druck := false
var vorschau_strecke = null
var _ping_t := 0.0
var _hallo_ok := false
var _warte_hallo := false
var _info: Label = null
var _seite := ""


static func jetzt_ms() -> float:
	return Time.get_unix_time_from_system() * 1000.0


func uhr() -> float:
	return jetzt_ms() + (offset if offset != null else 0.0)


func runden() -> int:
	return int(zustand.raum.runden) if zustand else 3


func ich():
	if not zustand:
		return null
	for s in zustand.spieler:
		if s.id == zustand.ich:
			return s
	return null


func _spieler(sid):
	if not zustand:
		return null
	for s in zustand.spieler:
		if s.id == sid:
			return s
	return null


func info(t: String) -> void:
	if is_instance_valid(_info):
		_info.text = t


# ---------------------------------------------------------------- connection

func _ws_adresse() -> String:
	var eigen := str(Speicher.wert("ws", ""))
	if eigen != "":
		return eigen
	var b := Api.basis()
	return b.replace("https://", "wss://").replace("http://", "ws://") + "ws"


func senden(d: Dictionary) -> void:
	if ws and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(d))


func ticket_erneuern() -> void:
	if not ws or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var tk = await main.api.senden("ticket.php", {})
	if tk is Dictionary and tk.get("ok"):
		senden({"t": "ticket", "ticket": tk.ticket})


## get a ticket, connect, log in; returns "" or an error text
func verbinden() -> String:
	if ws and ws.get_ready_state() == WebSocketPeer.STATE_OPEN and _hallo_ok:
		return ""
	var tk = await main.api.senden("ticket.php", {})
	if not tk is Dictionary or not tk.get("ok"):
		return Sprache.fehler(tk)
	ws = WebSocketPeer.new()
	_hallo_ok = false
	if ws.connect_to_url(_ws_adresse()) != OK:
		return Sprache.t("err.offline")
	var t0 := jetzt_ms()
	while ws.get_ready_state() == WebSocketPeer.STATE_CONNECTING and jetzt_ms() - t0 < 8000:
		ws.poll()
		await get_tree().process_frame
	if ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return Sprache.t("err.offline")
	var a := Physik.auto_von(main.E.auto)
	senden({"t": "hallo", "ticket": tk.ticket, "auto": a.id, "farbe": "#" + main.lack_von(a).to_html(false)})
	_warte_hallo = true
	var fehler_t := ""
	t0 = jetzt_ms()
	while not _hallo_ok and jetzt_ms() - t0 < 8000 and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		await get_tree().process_frame
		if _letzter_fehler != "":
			fehler_t = _letzter_fehler
			break
	_warte_hallo = false
	_letzter_fehler = ""
	if not _hallo_ok:
		return fehler_t if fehler_t != "" else Sprache.t("err.offline")
	return ""


var _letzter_fehler := ""


func _process(dt: float) -> void:
	if ws == null:
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		while ws.get_available_packet_count() > 0:
			var m = JSON.parse_string(ws.get_packet().get_string_from_utf8())
			if m is Dictionary:
				_nachricht(m)
		if _hallo_ok:
			_ping_t += dt
			if _ping_t >= 2.0:
				_ping_t = 0
				_ping()
	elif st == WebSocketPeer.STATE_CLOSED:
		ws = null
		_hallo_ok = false
		if aktiv:
			beenden(Sprache.t("race.raum_weg"))


func _nachricht(m: Dictionary) -> void:
	match m.t:
		"hallo":
			id = m.id
			_hallo_ok = true
			_ping()
			for i in range(1, 5):
				get_tree().create_timer(i * 0.15).timeout.connect(_ping)
		"pong":
			_uhr(m)
		"zustand":
			_verarbeiten(m)
		"s":
			_schnappschuss(m)
		"beigetreten":
			_beigetreten(m)
		"fehler":
			if _warte_hallo or not _hallo_ok:
				_letzter_fehler = Sprache.fehler(m)
			else:
				info(Sprache.fehler(m))


func _ping() -> void:
	senden({"t": "ping", "c": jetzt_ms()})


func _uhr(m: Dictionary) -> void:
	var j := jetzt_ms()
	var rtt: float = j - float(m.c)
	messungen.append({"rtt": rtt, "off": float(m.s) + rtt / 2 - j})
	if messungen.size() > 20:
		messungen.pop_front()
	var best = messungen[0]
	for x in messungen:
		if x.rtt < best.rtt:
			best = x
	offset = best.off if offset == null else offset + (best.off - offset) * 0.2


func beitreten(modus: String, extra := {}) -> void:
	if not main.hat_fahrer():
		info(Sprache.t("online.konto"))
		return
	info(Sprache.t("online.verbinde"))
	var f := await verbinden()
	if f != "":
		info(f)
		return
	var d := {"t": "beitreten", "modus": modus}
	d.merge(extra)
	senden(d)


func _beigetreten(m: Dictionary) -> void:
	info("")
	aktiv = true
	zustand = null
	rennen_nr = 0
	ergebnis_nr = 0
	laeuft = false
	vorschau_strecke = null
	main.menue.zeige("raum")


func verlassen() -> void:
	if not aktiv:
		return
	aktiv = false
	laeuft = false
	zustand = null
	senden({"t": "verlassen"})


func beenden(grund: String) -> void:
	aktiv = false
	laeuft = false
	zustand = null
	if main.state != "menu":
		main.state = "menu"
		main.hud.visible = false
	main.menue.zeige("online")
	info(grund if grund != "" else Sprache.t("race.raum_weg"))


# ---------------------------------------------------------------- room

func im_warteraum() -> bool:
	return main.state == "menu" and aktiv and zustand != null and vorschau_strecke != null \
		and zustand.raum.strecke == vorschau_strecke and main.screen in ["raum", "ergebnis", "garage"]


func warteraum_auto() -> void:
	var i = ich()
	var p: Dictionary = main.track.start_platz(int(i.get("start", 0)) if i else 0)
	main.car.x = p.x
	main.car.y = p.y
	main.car.ang = p.ang
	main.car.vx = 0
	main.car.vy = 0
	main.car.braking = false
	main.anz.x = p.x
	main.anz.y = p.y
	main.anz.ang = p.ang
	if i:
		main.auto_def = Physik.auto_von(i.auto)


func warteraum_kamera(k: float) -> void:
	var m := Vector2.ZERO
	for s in zustand.spieler:
		var p: Dictionary = main.track.start_platz(int(s.get("start", 0)))
		m += Vector2(p.x, p.y)
	m /= maxf(1, zustand.spieler.size())
	main.cam.zoom = 0.95
	var vp: Vector2 = main.get_viewport().get_visible_rect().size
	var sc = (maxf(vp.x, vp.y * 1.2) / 1150) * main.cam.zoom
	var z := Vector2(m.x + (vp.x * 0.24 if vp.x >= 1000 else 0.0) / sc, m.y)
	if Vector2(z.x - main.cam.x, z.y - main.cam.y).length() > 1500:
		main.cam.x = z.x
		main.cam.y = z.y
	else:
		main.cam.x += (z.x - main.cam.x) * k
		main.cam.y += (z.y - main.cam.y) * k


func _verarbeiten(j: Dictionary) -> void:
	zustand = j
	var r: Dictionary = j.raum
	var i = ich()
	if main.state == "menu" and r.status != "rennen" and vorschau_strecke != r.strecke:
		var tr: Strecke = main.strecke_laden(r.strecke)
		if tr:
			main._strecke_zeigen(tr)
			main.def = null
			vorschau_strecke = r.strecke
	if i and r.status != "rennen":
		var a := Physik.auto_von(main.E.auto)
		var farbe = "#" + main.lack_von(a).to_html(false)
		if i.auto != a.id or str(i.farbe).to_lower() != farbe:
			senden({"t": "auto", "auto": a.id, "farbe": farbe})
	if r.status == "rennen" and i and i.dabei and rennen_nr != int(r.rennen_nr):
		rennen_nr = int(r.rennen_nr)
		_rennen_starten(r)
	if r.status == "ergebnis" and laeuft and ergebnis_nr != int(r.rennen_nr):
		ergebnis_nr = int(r.rennen_nr)
		laeuft = false
		main.state = "menu"
		main.hud.visible = false
		main.menue.zeige("ergebnis")
		var vorher_geld = main.K.garage.geld
		await get_tree().create_timer(1.5).timeout
		await main.konto_laden()
		if main.K.garage.geld > vorher_geld and main.screen == "ergebnis" and is_instance_valid(_geld_label):
			_geld_label.text = Sprache.t("geld.online", {"b": main.geld_text(main.K.garage.geld - vorher_geld)})
	if r.status == "warten" and main.screen == "ergebnis":
		main.menue.zeige("raum")
	if main.menue.visible:
		if main.screen == "raum":
			_raum_fuellen()
		elif main.screen == "ergebnis":
			_ergebnis_fuellen()


func _rennen_starten(r: Dictionary) -> void:
	var name: String = main.strecken_name(r.strecke)
	laeuft = true
	mein_platz = null
	tick = 0
	runden_start = 0.0
	respawn = false
	letzte_sek = null
	korrekturen = 0
	ersatz_fertig = false
	verlauf.clear()
	andere_autos.clear()
	glatt = {"dx": 0.0, "dy": 0.0, "da": 0.0}
	main.rennen_starten({"id": null, "name": name, "datei": r.strecke, "art": "online"})
	extras = bool(r.get("extras", false))
	kollision = bool(r.get("kollision", false))
	var i = ich()
	if i:
		var p: Dictionary = main.track.start_platz(int(i.get("start", 0)))
		main.car.x = p.x
		main.car.y = p.y
		main.car.ang = p.ang
		Physik.untergrund(main.car, main.track)
		main.cam.x = main.car.x
		main.cam.y = main.car.y
	if basis_objekte.is_empty() or not extras:
		basis_objekte = main.track.objekte.filter(func(o): return not o.has("ab"))
	main.track.objekte = basis_objekte.duplicate()
	if extras:
		kisten = []
		for k in main.track.extra_kisten():
			k.weg = 0
			kisten.append(k)
		dyn = []
		lokal = []
		gesehen = {}
		ringe = []
		ringe_gesehen = {}
		mein_item = null
		item_genutzt = -1
		item_vorher = false
		item_druck = false
	var dabei := 0
	for s in zustand.spieler:
		if s.dabei:
			dabei += 1
	main.zeige_meldung(Sprache.t("race.mp_start", {"r": r.runden, "n": dabei}), Color("ffd23f"), 3)


func _objekte_setzen() -> void:
	var neu := basis_objekte.duplicate()
	neu.append_array(dyn)
	neu.append_array(lokal)
	main.track.objekte = neu


# ---------------------------------------------------------------- ticks

func _eigener_tick() -> void:
	var M = main
	var bits = 0 if M.state == "fertig" else M.eingabe()
	if respawn:
		bits |= BIT.respawn
		respawn = false
	var turbo := false
	if extras:
		var taste: bool = M.tasten.has(KEY_E) or item_druck
		item_druck = false
		if taste:
			bits |= BIT.item
		if taste and not item_vorher and mein_item and M.state != "fertig":
			var art := str(mein_item).trim_suffix("2").trim_suffix("3")
			turbo = art == "turbo"
			if art == "schock":
				ringe.append({"x": M.car.x, "y": M.car.y, "t0": Time.get_ticks_msec()})
			if EXTRA_LAGE.has(art):
				var e: Dictionary = EXTRA_LAGE[art]
				var fx := cos(M.car.ang)
				var fy := sin(M.car.ang)
				var o := {"id": "l%d" % tick, "a": art, "x": Strecke.js_round((M.car.x - fx * e.hinten) * 10) / 10,
					"y": Strecke.js_round((M.car.y - fy * e.hinten) * 10) / 10, "ang": Strecke.js_round(M.car.ang * 1000) / 1000,
					"r": float(e.r), "ab": tick + 1, "bis": tick + 1 + e.dauer}
				o.c = cos(o.ang)
				o.s = sin(o.ang)
				lokal.append(o)
				_objekte_setzen()
			mein_item = ITEM_DANACH.get(mein_item)
			item_genutzt = tick
			M.klang.cp(true)
		item_vorher = taste
	senden({"t": "e", "n": tick, "k": bits})
	_tick_rechnen(bits, true, turbo)
	verlauf[tick] = {"bits": bits, "turbo": turbo, "car": M.car.kopie(), "lap": M.lap, "cp_next": M.cp_next, "last_gate": M.last_gate,
		"runden_start": runden_start, "fertig": M.state == "fertig"}
	tick += 1


func _tick_rechnen(bits: int, mit_effekten: bool, turbo := false) -> void:
	var M = main
	var tr: Strecke = M.track
	var car: Physik.Wagen = M.car
	if extras:
		tr.tick = tick
	var fertig_jetzt: bool = M.state == "fertig" if mit_effekten else ersatz_fertig
	if (bits & BIT.respawn) and not fertig_jetzt:
		var g: Dictionary = M.last_gate if M.last_gate else tr.start
		car.x = g.x + g.tx * 12
		car.y = g.y + g.ty * 12
		car.ang = atan2(g.ty, g.tx)
		car.vx = 0; car.vy = 0; car.ang_vel = 0; car.v_f = 0
		Physik.untergrund(car, tr)
		if mit_effekten:
			M.skid = null
			M.show_banner(Sprache.t("race.respawn"), Sprache.t("race.zeit_laeuft"), Color("8a9aab"), 0.8)
	if turbo:
		Physik.turbo(car, M.phys)
	var tasten := bits & 31
	for k in NETZ_SUB:
		var fertig: bool = M.state == "fertig" if mit_effekten else ersatz_fertig
		var inp := Physik.auslauf(car, tr) if fertig else tasten
		var px := car.x
		var py := car.y
		if mit_effekten:
			M.physics_step(NETZ_DT, inp)
		else:
			Physik.schritt(car, inp, M.phys, tr, NETZ_DT)
		if fertig:
			continue
		var zeit := (tick * NETZ_SUB + k + 1) * NETZ_DT
		if M.cp_next < tr.cps.size():
			var f := Strecke.cross_gate(px, py, car.x, car.y, tr.cps[M.cp_next])
			if f >= 0:
				M.last_gate = tr.cps[M.cp_next]
				M.cp_next += 1
				if mit_effekten:
					M.show_banner("CP %d  %s" % [M.cp_next, M.fmt(zeit - runden_start)], "", Color("e8eef5"), 1.2)
					M.klang.cp(true)
		else:
			var f := Strecke.cross_gate(px, py, car.x, car.y, tr.start)
			if f >= 0:
				var durch := zeit - NETZ_DT * (1 - f)
				var runde_zeit := durch - runden_start
				runden_start = durch
				M.cp_next = 0
				M.last_gate = tr.start
				if mit_effekten:
					_runde_fertig(runde_zeit)
				else:
					M.lap += 1
					if M.lap > runden():
						ersatz_fertig = true


func _runde_fertig(tm: float) -> void:
	var M = main
	var nr: int = M.lap
	var n := runden()
	if nr >= n:
		var fertige := 0
		var alle := andere()
		for o in alle:
			if o.fertig:
				fertige += 1
		mein_platz = {"platz": fertige + 1, "von": alle.size() + 1}
		M.state = "fertig"
		M.klang.finish(mein_platz.platz == 1)
		M.show_banner(Sprache.t("race.ziel"), Sprache.t("race.ziel_sub", {"p": mein_platz.platz, "n": mein_platz.von, "zeit": M.fmt(tm)}), Color("4ade80"), 5)
		return
	M.klang.finish(false)
	M.show_banner(Sprache.t("race.mp_runde", {"nr": nr, "n": n, "zeit": M.fmt(tm)}), Sprache.t("race.letzte") if nr == n - 1 else "", Color("e8eef5"), 2)
	M.lap += 1


func _schnappschuss(m: Dictionary) -> void:
	if not laeuft or main.track == null:
		return
	var tr: Strecke = main.track
	if extras and m.get("o") != null:
		dyn = []
		for e in m.o:
			var o := {"id": e[0], "a": e[1], "x": float(e[2]), "y": float(e[3]), "ang": float(e[4]), "r": float(e[5]), "ab": int(e[6]), "bis": int(e[7])}
			o.x = Strecke.zehntel(o.x)
			o.y = Strecke.zehntel(o.y)
			o.ang = Strecke.tausendstel(o.ang)
			o.c = cos(o.ang)
			o.s = sin(o.ang)
			dyn.append(o)
		lokal = lokal.filter(func(l):
			if l.ab + 120 <= tick:
				return false
			for o in dyn:
				if o.a == l.a and absf(o.x - l.x) < 2 and absf(o.y - l.y) < 2:
					gesehen[o.id] = gesehen.get(l.id, 0)
					return false
			return true)
		_objekte_setzen()
		var kw: Array = m.get("kw", [])
		for i in kw.size():
			if i < kisten.size():
				kisten[i].weg = int(kw[i])
		for s in m.get("sw", []):
			var k := "%s:%s" % [s[0], s[3]]
			if s[0] != id and not ringe_gesehen.has(k):
				ringe_gesehen[k] = true
				ringe.append({"x": float(s[1]), "y": float(s[2]), "t0": Time.get_ticks_msec()})
		var meins = null
		for x in m.get("it", []):
			if x[0] == id:
				meins = x
		var eigen = null
		for f in m.f:
			if f[0] == id:
				eigen = f
		if meins and eigen and int(eigen[1]) > item_genutzt + 1:
			if meins[1] and not mein_item:
				main.klang.cp(true)
				main.zeige_meldung(Sprache.t("extra.neu", {"icon": ITEM_ICON.get(meins[1], "?")}), Color("facc15"), 1.6)
			mein_item = meins[1]
	for f in m.f:
		var w := Physik.Wagen.new()
		w.x = float(f[2]); w.y = float(f[3]); w.ang = float(f[4]); w.vx = float(f[5]); w.vy = float(f[6]); w.ang_vel = float(f[7])
		w.grass = bool(f[8])
		tr.nearest(w.x, w.y)
		w.belag = tr.belag_an(tr.n_i)
		if f[0] == id:
			_abgleich(int(f[1]), w, int(f[10]), int(f[11]))
		else:
			_anderer(f[0], int(f[1]), w, int(f[9]), int(f[10]), int(f[11]), bool(f[12]))


func _abgleich(t: int, srv: Physik.Wagen, runden_zahl: int, cp: int) -> void:
	var M = main
	var n := t - 1
	var v = verlauf.get(n)
	for k in verlauf.keys():
		if k < n:
			verlauf.erase(k)
	if v == null or n >= tick:
		return
	var c: Physik.Wagen = v.car
	if absf(c.x - srv.x) < 1e-6 and absf(c.y - srv.y) < 1e-6 and absf(c.ang - srv.ang) < 1e-6 and absf(c.vx - srv.vx) < 1e-6 \
			and absf(c.vy - srv.vy) < 1e-6 and absf(c.ang_vel - srv.ang_vel) < 1e-6 and c.grass == srv.grass:
		return
	korrekturen += 1
	var car: Physik.Wagen = M.car
	var alt := Vector3(car.x, car.y, car.ang)
	var sich := {"tick": tick, "lap": M.lap}
	var vf := car.v_f
	car.setze(srv)
	car.v_f = vf
	M.cp_next = cp
	M.lap = runden_zahl + 1
	M.last_gate = M.track.cps[cp - 1] if cp > 0 else (M.track.start if runden_zahl > 0 else null)
	runden_start = v.runden_start
	ersatz_fertig = runden_zahl >= runden()
	v.car = car.kopie()
	for i in range(n + 1, sich.tick):
		var e = verlauf.get(i)
		if e == null:
			continue
		tick = i
		_tick_rechnen(e.bits, false, e.turbo)
		e.car = car.kopie()
		e.lap = M.lap
		e.cp_next = M.cp_next
		e.last_gate = M.last_gate
		e.runden_start = runden_start
	tick = sich.tick
	if M.state == "fertig":
		M.lap = sich.lap
	glatt.dx += alt.x - car.x
	glatt.dy += alt.y - car.y
	var da := alt.z - car.ang
	while da > PI:
		da -= TAU
	while da < -PI:
		da += TAU
	glatt.da += da


func _anderer(sid, t: int, srv: Physik.Wagen, bits: int, runden_zahl: int, cp: int, fertig: bool) -> void:
	var o = andere_autos.get(sid)
	var sp = _spieler(sid)
	if sp == null:
		sp = {}
	if o == null:
		o = {"car": null, "tick": 0, "bits": 0, "r": 0, "c": 0, "fertig": false, "glatt": {"dx": 0.0, "dy": 0.0, "da": 0.0},
			"phys": Physik.phys_fuer(Physik.auto_von(sp.get("auto", "blitz")), sp.get("tu")), "vorher": null}
		andere_autos[sid] = o
	var alt = Vector3(o.car.x, o.car.y, o.car.ang) if o.car else null
	o.car = srv
	o.tick = t
	o.bits = bits
	o.r = runden_zahl
	o.c = cp
	o.fertig = fertig
	_andere_voran(o, 30)
	if alt != null:
		o.glatt.dx += alt.x - o.car.x
		o.glatt.dy += alt.y - o.car.y
		var da: float = alt.z - o.car.ang
		while da > PI:
			da -= TAU
		while da < -PI:
			da += TAU
		o.glatt.da += da


func _andere_voran(o: Dictionary, mx: int) -> void:
	var tr: Strecke = main.track
	var n := 0
	while o.tick < tick and n < mx:
		o.vorher = {"x": o.car.x, "y": o.car.y, "ang": o.car.ang}
		if extras:
			tr.tick = o.tick
		for k in NETZ_SUB:
			Physik.schritt(o.car, Physik.auslauf(o.car, tr) if o.fertig else (o.bits & 31), o.phys, tr, NETZ_DT)
		n += 1
		o.tick += 1


func andere() -> Array:
	var out := []
	if not zustand:
		return out
	for sid in andere_autos:
		var o: Dictionary = andere_autos[sid]
		var s = _spieler(sid)
		if s == null or not s.dabei or o.car == null:
			continue
		var p: Dictionary = main.mischen(o.vorher, o.car, main.anz.t) if o.tick == tick else {"x": o.car.x, "y": o.car.y, "ang": o.car.ang}
		out.append({"x": p.x + o.glatt.dx, "y": p.y + o.glatt.dy, "a": p.ang + o.glatt.da, "r": o.r, "c": o.c, "id": sid,
			"name": s.name, "auto": s.auto, "farbe": Color(s.farbe), "fertig": o.fertig})
	return out


## own car as drawn (interpolated between the last two ticks)
func anzeige():
	var f: float = (uhr() - float(zustand.raum.start_ms)) / (NETZ_TICK * 1000)
	main.anz.t = clampf(f - (tick - 1), 0, 1)
	var v0 = verlauf.get(tick - 2)
	var v1 = verlauf.get(tick - 1)
	if v0 and v1:
		return main.mischen(v0.car, v1.car, main.anz.t)
	return null


func bild(dt: float) -> void:
	var M = main
	if not laeuft or not zustand or M.track == null:
		return
	var ms: float = uhr() - float(zustand.raum.start_ms)
	if ms < 0:
		M.state = "countdown"
		M.countdown = -ms / 1000
		var sek := int(ceilf(M.countdown))
		if letzte_sek != null and sek != letzte_sek and sek > 0 and sek <= 3:
			M.klang.count()
		letzte_sek = sek
		M.physics_step(0, Physik.HAND)
		return
	if M.state == "countdown":
		M.state = "race"
		M.klang.go()
		M.show_banner(Sprache.t("race.go"), "", Color("4ade80"), 0.7)
	var ziel := int(floorf(ms / (NETZ_TICK * 1000)))
	var n := 0
	while tick <= ziel and n < 30:
		_eigener_tick()
		n += 1
	M.lap_time = tick * NETZ_TICK - runden_start
	for o in andere_autos.values():
		_andere_voran(o, 4)
	var abkl := exp(-dt * 10)
	var abkl_g := exp(-dt * 5)
	glatt.dx *= abkl
	glatt.dy *= abkl
	glatt.da *= abkl
	for o in andere_autos.values():
		o.glatt.dx *= abkl_g
		o.glatt.dy *= abkl_g
		o.glatt.da *= abkl_g


func _fortschritt(x: float, y: float, r: int, cp: int) -> float:
	var tr: Strecke = main.track
	var bi := 0
	var bd := INF
	for i in range(0, tr.n, 2):
		var d := (tr.px[i] - x) * (tr.px[i] - x) + (tr.py[i] - y) * (tr.py[i] - y)
		if d < bd:
			bd = d
			bi = i
	var along := bi * tr.step
	if cp == 0 and along > tr.total * 0.5:
		along -= tr.total
	return r * tr.total + along


func platz():
	var M = main
	if not zustand or M.track == null:
		return null
	if M.state == "fertig" and mein_platz:
		return mein_platz
	var meins := _fortschritt(M.car.x, M.car.y, M.lap - 1, M.cp_next)
	var alle := andere()
	if M.state == "countdown" or alle.is_empty():
		var dabei = zustand.spieler.filter(func(s): return s.dabei)
		var mich = ich()
		if dabei.size() > 1 and mich:
			return {"platz": int(mich.get("start", 0)) + 1, "von": dabei.size()}
	var vor := 0
	for o in alle:
		if o.fertig or _fortschritt(o.x, o.y, o.r, o.c) > meins:
			vor += 1
	return {"platz": vor + 1, "von": alle.size() + 1}


# ---------------------------------------------------------------- drawing

func andere_zeichnen(ci: Node2D) -> void:
	if zustand:
		for s in zustand.spieler:
			if s.dabei and s.id != zustand.ich and not andere_autos.has(s.id):
				_startplatz_malen(ci, s)
	for o in andere():
		ci._auto(o.x, o.y, o.a, Physik.auto_von(o.auto), o.farbe, 1.0 if kollision else 0.6, false, false)
		Zeichner.text(ci, o.name, Vector2(o.x, o.y - 30), 13, Color(o.farbe, 0.9))


func startplaetze_zeichnen(ci: Node2D) -> void:
	for s in zustand.spieler:
		if s.id != zustand.ich:
			_startplatz_malen(ci, s)


func _startplatz_malen(ci: Node2D, s: Dictionary) -> void:
	var p: Dictionary = main.track.start_platz(int(s.get("start", 0)))
	var farbe := Color(s.farbe)
	ci._auto(p.x, p.y, p.ang, Physik.auto_von(s.auto), farbe, 1, false, false)
	var lx: float = p.x + p.nx * p.seite * 34
	var ly: float = p.y + p.ny * p.seite * 34
	var links: bool = p.nx * p.seite < 0
	Zeichner.text(ci, s.name, Vector2(lx, ly + 4), 11, Color(farbe, 0.9), HORIZONTAL_ALIGNMENT_RIGHT if links else HORIZONTAL_ALIGNMENT_LEFT)


func extras_zeichnen(ci: Node2D) -> void:
	var jetzt := Time.get_ticks_msec()
	var alle := dyn.duplicate()
	alle.append_array(lokal)
	for o in alle:
		if o.ab > tick or tick >= o.bis:
			continue
		if not gesehen.has(o.id):
			gesehen[o.id] = 0 if str(o.id).begins_with("l") else jetzt
		var k := minf(1, 0.35 + (jetzt - gesehen[o.id]) / 200.0 * 0.65)
		if k >= 1:
			Zeichner.objekt(ci, o, main.track.half)
		else:
			var kl: Dictionary = o.duplicate()
			kl.r = o.r * k
			Zeichner.objekt(ci, kl, main.track.half)
	for k in kisten:
		if k.weg <= tick:
			Zeichner.kiste(ci, k, jetzt / 1000.0)
	ringe = ringe.filter(func(rg): return jetzt - rg.t0 < 450)
	for rg in ringe:
		var f: float = (jetzt - rg.t0) / 450.0
		ci.draw_arc(Vector2(rg.x, rg.y), 30 + f * 250, 0, TAU, 48, Color(250 / 255.0, 204 / 255.0, 21 / 255.0, 0.8 * (1 - f)), 10 * (1 - f) + 2)


func item_feld(ci: Control, W: float, oben: float) -> void:
	Zeichner.rrect(ci, W / 2 - 28, oben + 50, 56, 56, 12, Color(250 / 255.0, 204 / 255.0, 21 / 255.0, 0.25) if mein_item else Color(8 / 255.0, 12 / 255.0, 18 / 255.0, 0.6))
	if mein_item:
		var ic: String = ITEM_ICON.get(mein_item, "?")
		Zeichner.text(ci, ic, Vector2(W / 2, oben + 78), 17 if ic.length() > 2 else 30, Color.WHITE)
		Zeichner.text(ci, "E", Vector2(W / 2 + 22, oben + 100), 11, Color("facc15"))
	else:
		Zeichner.text(ci, "?", Vector2(W / 2, oben + 78), 24, Color(1, 1, 1, 0.35))


# ---------------------------------------------------------------- screens

var _raum_box: VBoxContainer = null
var _geld_label: Label = null


func online_seite(mn) -> void:
	var b: VBoxContainer = mn.box()
	mn._kopf(Sprache.t("online.titel"), func(): mn.zeige("haupt"))
	mn._leise(b, Sprache.t("online.text"), true)
	var k: VBoxContainer = mn._knoepfe(b)
	mn._knopf(k, Sprache.t("online.schnell") + "   " + Sprache.t("online.schnell_klein"), func(): beitreten("schnell"), true)
	var z: HFlowContainer = mn._zeile(k)
	var sel := OptionButton.new()
	sel.add_item(Sprache.t("online.zufall"))
	sel.set_item_metadata(0, "")
	for f in main.index_laden().feste:
		if not main.strecke_gesperrt(f):
			sel.add_item(f.name)
			sel.set_item_metadata(sel.item_count - 1, f.id)
	z.add_child(sel)
	var opt := {"tuning": false, "extras": false, "kollision": false}
	mn._knopf(z, Sprache.t("online.erstellen"), func():
		beitreten("erstellen", {"strecke": sel.get_item_metadata(sel.selected), "tuning": opt.tuning, "extras": opt.extras, "kollision": opt.kollision}))
	var oz: HFlowContainer = mn._zeile(k)
	for o in ["tuning", "extras", "kollision"]:
		mn._haken(oz, Sprache.t("online.mit_" + o), false, func(an): opt[o] = an)
	var cz: HFlowContainer = mn._zeile(k)
	var code := LineEdit.new()
	code.max_length = 4
	code.placeholder_text = "CODE"
	code.custom_minimum_size.x = 120
	cz.add_child(code)
	mn._knopf(cz, Sprache.t("online.code"), func():
		var c := code.text.strip_edges().to_upper()
		if not RegEx.create_from_string("^[A-Z0-9]{4}$").search(c):
			info(Sprache.t("online.code_laenge"))
			return
		beitreten("code", {"code": c}))
	_info = mn._leise(b, "" if main.hat_fahrer() else Sprache.t("online.konto"), true)


func raum_seite(mn) -> void:
	_raum_box = VBoxContainer.new()
	mn.box().add_child(_raum_box)
	_raum_fuellen()


func _raum_fuellen() -> void:
	if not is_instance_valid(_raum_box) or main.screen != "raum":
		return
	var mn = main.menue
	for c in _raum_box.get_children():
		c.queue_free()
	var b := _raum_box
	var h := HBoxContainer.new()
	b.add_child(h)
	mn._knopf(h, Sprache.t("raum.verlassen"), func():
		verlassen()
		mn.zeige("online"), false, true)
	if not zustand:
		mn._label(h, Sprache.t("raum.titel"), 24)
		return
	var j: Dictionary = zustand
	var r: Dictionary = j.raum
	var i = ich()
	mn._label(h, Sprache.t("raum.titel") + " " + str(r.code), 24)
	var n: int = j.spieler.size()
	var status: String
	if r.status == "warten":
		if n < 2:
			status = Sprache.t("raum.warte", {"n": n, "max": r.max})
		elif r.get("warte_ms"):
			status = Sprache.t("raum.start_in", {"s": maxi(0, int(ceilf((float(r.warte_ms) - uhr()) / 1000)))})
		else:
			status = Sprache.t("raum.gleich")
	elif r.status == "rennen":
		status = Sprache.t("raum.startet" if i and i.dabei else "raum.laeuft")
	else:
		status = Sprache.t("raum.vorbei")
	mn._label(b, status, 18, Color("ffd23f"))
	var tab: GridContainer = mn._tabelle(b, 3)
	for k in [Sprache.t("th.fahrer"), Sprache.t("th.auto"), Sprache.t("th.status")]:
		mn._zelle(tab, k, mn.MUTED, 13)
	for s in j.spieler:
		var st: String
		if r.status == "warten":
			st = Sprache.t("raum.st_bereit") if s.bereit else Sprache.t("raum.st_wartet")
		elif not s.dabei:
			st = Sprache.t("raum.st_zu")
		elif s.get("ungueltig"):
			st = Sprache.t("raum.st_ungueltig")
		elif s.get("fertig"):
			st = Sprache.t("raum.st_ziel")
		else:
			st = Sprache.t("raum.st_runde", {"a": mini(int(s.runden) + 1, int(r.runden)), "b": r.runden})
		var ich_s: bool = s.id == j.ich
		mn._zelle(tab, str(s.name) + (" " + Sprache.t("liste.du") if ich_s else ""), mn.ACCENT if ich_s else mn.TEXT)
		mn._zelle(tab, "● " + Physik.auto_von(s.auto).name + (" 🔧" if s.get("tu") is Array else ""), Color(s.farbe))
		mn._zelle(tab, st, mn.GOOD if r.status == "warten" and s.bereit else mn.TEXT)
	var hinweis := Sprache.t("raum.hinweis", {"strecke": main.strecken_name(r.strecke), "zufall": "" if r.get("wahl") else Sprache.t("raum.zufall"),
		"runden": r.runden, "art": Sprache.t("raum.offen") if r.oeffentlich else Sprache.t("raum.privat", {"code": r.code})})
	hinweis += Sprache.t("raum.mit_tuning" if r.get("tuning") else "raum.serie")
	if r.get("extras"):
		hinweis += Sprache.t("raum.mit_extras")
	if r.get("kollision"):
		hinweis += Sprache.t("raum.mit_kollision")
	mn._leise(b, hinweis)
	var bots_erlaubt: bool = not r.oeffentlich and r.status == "warten"
	var darf: bool = bots_erlaubt and r.get("ersteller") == j.ich
	if darf:
		var z: HFlowContainer = mn._zeile(b, true)
		mn._label(z, Sprache.t("raum.strecke"), 14)
		var sel := OptionButton.new()
		sel.add_item(Sprache.t("online.zufall"))
		sel.set_item_metadata(0, "")
		for f in main.index_laden().feste:
			if not main.strecke_gesperrt(f):
				sel.add_item(f.name)
				sel.set_item_metadata(sel.item_count - 1, f.id)
				if f.id == r.get("wahl"):
					sel.select(sel.item_count - 1)
		sel.item_selected.connect(func(k): senden({"t": "strecke", "strecke": sel.get_item_metadata(k)}))
		z.add_child(sel)
		var oz: HFlowContainer = mn._zeile(b, true)
		for o in ["tuning", "extras", "kollision"]:
			mn._haken(oz, Sprache.t("online.mit_" + o), bool(r.get(o, false)), func(an): senden({"t": "optionen", o: an}))
	var kz: HFlowContainer = mn._zeile(b, true)
	var bk: Button = mn._knopf(kz, Sprache.t("raum.nicht_bereit" if i and i.bereit else "raum.bereit"), func():
		senden({"t": "bereit", "wert": not (i and i.bereit)}), true)
	bk.disabled = r.status != "warten"
	mn._knopf(kz, Sprache.t("raum.auto"), func(): mn.zeige("garage"))
	if not r.oeffentlich:
		var hat_bot := false
		for s in j.spieler:
			if s.get("bot"):
				hat_bot = true
		mn._knopf(kz, Sprache.t("raum.bot_dazu"), func(): senden({"t": "bot", "aktion": "dazu"})).disabled = not bots_erlaubt or n >= int(r.max)
		mn._knopf(kz, Sprache.t("raum.bot_weg"), func(): senden({"t": "bot", "aktion": "weg"})).disabled = not bots_erlaubt or not hat_bot
	_info = mn._leise(b, "", true)


func ergebnis_seite(mn) -> void:
	_raum_box = VBoxContainer.new()
	mn.box().add_child(_raum_box)
	_ergebnis_fuellen()


func _ergebnis_fuellen() -> void:
	if not is_instance_valid(_raum_box) or main.screen != "ergebnis" or not zustand:
		return
	var mn = main.menue
	var alt_geld := _geld_label.text if is_instance_valid(_geld_label) else ""
	for c in _raum_box.get_children():
		c.queue_free()
	var b := _raum_box
	var r: Dictionary = zustand.raum
	mn._label(b, Sprache.t("ergebnis.titel"), 48, mn.TEXT, true)
	var tab: GridContainer = mn._tabelle(b, 5)
	for k in ["#", Sprache.t("th.fahrer"), Sprache.t("th.auto"), Sprache.t("th.zeit"), Sprache.t("th.beste")]:
		mn._zelle(tab, k, mn.MUTED, 13)
	var ich_s = ich()
	var mein_name = ich_s.name if ich_s else ""
	for e in zustand.get("ergebnis", []):
		var zeit: String
		if e.get("ungueltig"):
			zeit = Sprache.t("raum.st_ungueltig")
		elif e.get("gesamt_ms") != null:
			zeit = main.fmt(e.gesamt_ms / 1000.0)
		else:
			zeit = Sprache.t("ergebnis.nicht_ziel", {"a": e.runden, "b": r.runden})
		var ich_e: bool = e.name == mein_name
		var f: Color = mn.ACCENT if ich_e else mn.TEXT
		mn._zelle(tab, str(e.platz), f)
		mn._zelle(tab, str(e.name) + (" " + Sprache.t("liste.du") if ich_e else ""), f)
		mn._zelle(tab, "● " + Physik.auto_von(e.auto).name, Color(e.farbe))
		mn._zelle(tab, zeit, f)
		mn._zelle(tab, main.fmt(e.beste_ms / 1000.0) if e.get("beste_ms") else "—", f)
	_geld_label = mn._label(b, alt_geld, 16, Color("facc15"), true)
	if r.status == "ergebnis":
		mn._leise(b, Sprache.t("ergebnis.zurueck_in", {"s": maxi(0, int(ceilf((float(r.warte_ms) - uhr()) / 1000)))}), true)
	var z: HFlowContainer = mn._zeile(b, true)
	mn._knopf(z, Sprache.t("ergebnis.verlassen"), func():
		verlassen()
		mn.zeige("online"))
