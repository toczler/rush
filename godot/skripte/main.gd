extends Node
## Rush – main scene: game state, fixed physics steps, laps, ghosts, police chase, account and garage.
## Port of the browser version. Drawing: welt.gd (world), hud.gd (display), menus: menue.gd, online races: online.gd.

const SIM_DT := 1.0 / 120     # fixed physics step
const REC_DT := 1.0 / 30      # ghost recording rate (the server check expects exactly this)
const KMH := 0.6
const LACKE := ["#ff3b3b", "#f97316", "#facc15", "#22c55e", "#14b8a6", "#3b82f6", "#a855f7", "#ec4899", "#e5e7eb", "#1f2937"]
const POLIZEI := {"id": "polizei", "name": "Polizei", "farbe": "#1e3a8a", "form": "polizei", "L": 38.0, "W": 21.0}
const JAGD_RUNDEN := 2
const JAGD_START := 1.5
const NETZ_ZEIT := 2.0

var api: Api
var klang: Klang
var online: Node          # online.gd
var welt: Node2D          # welt.gd
var hud: Control          # hud.gd
var menue: Control        # menue.gd
var bild: StreckenBild
var kamera: Camera2D
var spuren: Node2D

# settings (local only)
var E := {"auto": "blitz", "lack": {}, "ton": true, "motor": true, "ghosts": true, "mitTuning": true, "grafik": "hoch"}
# account (from the server)
var K := {"angemeldet": false, "name": null, "kennung": null, "rolle": null, "seit": null,
	"garage": {"geld": 0, "autos": ["blitz"], "tuning": {}}, "pokale": null, "season": null}

# game state (like S in the browser version)
var state := "menu"           # menu | countdown | race | paused | fertig (finished)
var screen := "haupt"
var def = null                # {id, name, datei, art}
var track: Strecke = null
var seed := (int(Time.get_unix_time_from_system()) % 90000) + 1000
var locked := false
var auto_def: Dictionary = Physik.AUTOS[0]
var phys: Physik.Werte
var tuning = null
var klasse := "serie"
var countdown := 0.0
var lap_time := 0.0
var lap := 1
var cp_next := 0
var splits := []
var last_gate = null
var rekord = null             # {best, splits, ghost, auto, gemeldet, klasse, tuning}
var gegner = null             # {name, zeit, ghost, auto}
var gegner_wahl = null
var rec := []
var rec_acc := 0.0
var banner = null
var meldung = null
var attract := 0.0
var resume := "race"
var jagd = null
var vorher = null
var car := Physik.Wagen.new()
var skid = null
var partikel := []
var acc := 0.0
var anz := {"x": 0.0, "y": 0.0, "ang": 0.0, "t": 1.0}
var cam := {"x": 0.0, "y": 0.0, "zoom": 1.1}
var tasten := {}
var frei_rekorde := {}
var index = null
var strecken_cache := {}
var liste_def = null
var liste_zurueck := "haupt"
var liste_klasse := "serie"
var liste_season = null


func _ready() -> void:
	Speicher.laden()
	Sprache.laden()
	var gespeichert = Speicher.wert("einst", {})
	if gespeichert is Dictionary:
		E.merge(gespeichert, true)
	Sprache.lang = str(Speicher.wert("lang", "de" if OS.get_locale_language() == "de" else "en"))
	api = Api.new()
	add_child(api)
	klang = Klang.new()
	add_child(klang)
	klang.effekte_an = E.ton
	klang.motor_an = E.motor
	bild = StreckenBild.new()
	var hinter := preload("res://skripte/hintergrund.gd").new()
	hinter.main = self
	add_child(hinter)
	add_child(bild)
	spuren = preload("res://skripte/spuren.gd").new()
	add_child(spuren)
	welt = preload("res://skripte/welt.gd").new()
	welt.main = self
	add_child(welt)
	kamera = Camera2D.new()
	add_child(kamera)
	kamera.make_current()
	var ebene := CanvasLayer.new()
	ebene.layer = 1
	add_child(ebene)
	hud = preload("res://skripte/hud.gd").new()
	hud.main = self
	ebene.add_child(hud)
	var ebene2 := CanvasLayer.new()
	ebene2.layer = 2
	add_child(ebene2)
	menue = preload("res://skripte/menue.gd").new()
	menue.main = self
	ebene2.add_child(menue)
	online = preload("res://skripte/online.gd").new()
	online.main = self
	add_child(online)
	phys = Physik.phys_fuer(auto_def)
	get_window().focus_exited.connect(func():
		tasten.clear()
		if not ist_online() and not test_bot:
			pause())
	menue.zeige("haupt")
	_start_strecke()
	_testoptionen()


## test options (after "--"): --rennen=<datei|frei|jagd:datei> --bot --screenshot=<png> --nach=<s> --seite=<screen> --ende
var test_bot := false

func _testoptionen() -> void:
	var o := {}
	for a in OS.get_cmdline_user_args():
		var t := a.trim_prefix("--").split("=", true, 1)
		o[t[0]] = t[1] if t.size() > 1 else ""
	test_bot = o.has("bot")
	if o.has("server"):
		Speicher.setzen("server", o.server)
	if o.has("ws"):
		Speicher.setzen("ws", o.ws)
	if o.has("listentest"):
		var j = await api.senden("konto.php", {"aktion": "neu"})
		konto_setzen(j)
		j = await api.senden("konto.php", {"aktion": "name", "name": "Liste%d" % (randi() % 1000)})
		konto_setzen(j)
		for d in alle_defs():
			if d.datei == o.listentest:
				rennen_starten(d)
		var alt_meldung = null
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 60000:
			await get_tree().process_frame
			if meldung and meldung != alt_meldung:
				alt_meldung = meldung
				print("Meldung: ", meldung.text)
			if lap >= 3:
				break
		var kk = await api.holen("konto.php")
		print("GET konto angemeldet: ", kk.get("angemeldet") if kk is Dictionary else kk, " Sitzung ", str(Speicher.wert("sitzung", "")).substr(0, 8))
		var b = await api.holen("bestenliste.php?strecke=%s&klasse=serie" % o.listentest)
		print("Rekord lokal ", rekord.best if rekord else null, " Bestenliste: ", JSON.stringify(b.get("eintraege") if b is Dictionary else b))
		get_tree().quit()
		return
	if o.has("onlinetest"):
		_online_test(o)
		return
	if o.has("seite"):
		menue.zeige(o.seite)
	if o.has("rennen"):
		var r: String = o.rennen
		if r == "frei":
			rennen_starten({"art": "frei"})
		elif r.begins_with("jagd:"):
			rennen_starten({"id": null, "name": "Jagd", "datei": r.substr(5), "art": "jagd"})
		else:
			for d in alle_defs():
				if d.datei == r:
					rennen_starten(d)
	if o.has("screenshot"):
		await get_tree().create_timer(float(o.get("nach", "4"))).timeout
		get_viewport().get_texture().get_image().save_png(o.screenshot)
		print("Menü ", menue.visible, " ", menue.size, " ", menue._box.size, " Kinder ", menue._box.get_child_count(), " Screenshot: ", o.screenshot, "  FPS ", Engine.get_frames_per_second())
		if o.has("ende") or true:
			get_tree().quit()


func _online_test(o: Dictionary) -> void:
	var j = await api.senden("konto.php", {"aktion": "neu"})
	print("Konto: ", j.get("ok") if j is Dictionary else j)
	if not (j is Dictionary and j.get("ok")):
		get_tree().quit(1)
		return
	konto_setzen(j)
	j = await api.senden("konto.php", {"aktion": "name", "name": "Godot%d" % (randi() % 1000)})
	konto_setzen(j)
	print("Name: ", K.name)
	await online.beitreten("erstellen", {"strecke": o.get("onlinetest", "") if o.onlinetest != "" else "ringstrasse", "tuning": false, "extras": o.has("extras"), "kollision": o.has("kollision")})
	await get_tree().create_timer(1.0).timeout
	online.senden({"t": "bot", "aktion": "dazu"})
	await get_tree().create_timer(0.5).timeout
	online.senden({"t": "bereit", "wert": true})
	var t0 := Time.get_ticks_msec()
	while not online.laeuft and Time.get_ticks_msec() - t0 < 40000:
		await get_tree().process_frame
	print("Rennen läuft: ", online.laeuft, " Strecke ", online.zustand.raum.strecke if online.zustand else "?")
	await get_tree().create_timer(float(o.get("nach", "20"))).timeout
	if o.has("screenshot"):
		get_viewport().get_texture().get_image().save_png(o.screenshot)
	print("Tick ", online.tick, " Korrekturen ", online.korrekturen, " Runde ", lap, " CP ", cp_next, " Andere ", online.andere().size(), " FPS ", Engine.get_frames_per_second())
	if o.has("ganz"):
		t0 = Time.get_ticks_msec()
		while online.laeuft and Time.get_ticks_msec() - t0 < 240000:
			await get_tree().process_frame
		await get_tree().create_timer(2.0).timeout
		print("Ende: Korrekturen ", online.korrekturen, " Ergebnis ", JSON.stringify(online.zustand.get("ergebnis") if online.zustand else null))
		if o.has("screenshot"):
			get_viewport().get_texture().get_image().save_png(o.screenshot.replace(".png", "_ende.png"))
	get_tree().quit()


func _bot_tasten() -> int:
	track.nearest(car.x, car.y)
	var zi := (track.n_i + 14) % track.n
	var da := atan2(track.py[zi] - car.y, track.px[zi] - car.x) - car.ang
	while da > PI:
		da -= TAU
	while da < -PI:
		da += TAU
	var sp := Vector2(car.vx, car.vy).length()
	return (Physik.UP if (absf(da) < 0.35 or sp < 150) else 0) | (Physik.DOWN if (absf(da) > 0.6 and sp > 200) else 0) 		| (Physik.LEFT if da < -0.05 else 0) | (Physik.RIGHT if da > 0.05 else 0)


func _start_strecke() -> void:
	var idx = index_laden()
	if idx == null:
		return
	var tr := strecke_laden(idx.feste[0].id)
	if tr and state == "menu" and track == null:
		_strecke_zeigen(tr)
		def = null


func einst_speichern() -> void:
	Speicher.setzen("einst", E)


# ---------------------------------------------------------------- cars, garage

func lack_von(a: Dictionary) -> Color:
	return Color(E.lack.get(a.id, a.farbe))


## without a server (the default) there is no garage economy: all cars are available
func besitzt(id: String) -> bool:
	return id == "blitz" or Api.basis() == "" or (K.angemeldet and id in K.garage.autos)


func tuning_von(id: String) -> Array:
	var tu = K.garage.tuning.get(id) if K.garage.get("tuning") is Dictionary else null
	return tu if Physik.tuning_ok(tu) else [0, 0, 0, 0]


## tuning for time trials: only with an account, when switched on and the car is tuned
func fahr_tuning(a: Dictionary):
	if K.angemeldet and E.mitTuning and Physik.ist_getunt(tuning_von(a.id)):
		return tuning_von(a.id)
	return null


static func klasse_von(tu) -> String:
	return "getunt" if tu else "serie"


func hat_fahrer() -> bool:
	return K.angemeldet and K.name != null


func geld_text(n) -> String:
	var s := str(int(round(float(n))))
	var aus := ""
	var trenner := "." if Sprache.lang == "de" else ","
	while s.length() > 3:
		aus = trenner + s.substr(s.length() - 3) + aus
		s = s.substr(0, s.length() - 3)
	return s + aus + " €"


# ---------------------------------------------------------------- tracks

func index_laden():
	if index == null:
		var f := FileAccess.open("res://daten/strecken/index.json", FileAccess.READ)
		if f:
			index = JSON.parse_string(f.get_as_text())
	return index


func strecke_laden(datei: String) -> Strecke:
	if not strecken_cache.has(datei):
		var tr := Strecke.laden(datei)
		if tr == null:
			return null
		strecken_cache[datei] = tr
	return strecken_cache[datei]


static func tages_datum(heute: String) -> String:
	var t := heute.split("-")
	if Sprache.lang == "de":
		return "%s.%s." % [t[2], t[1]]
	var monate := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
	return "%d %s" % [int(t[2]), monate[int(t[1]) - 1]]


func tages_def() -> Dictionary:
	var heute := Strecke.heute_utc()
	return {"id": "tag-" + heute, "name": Sprache.t("tag.name", {"datum": tages_datum(heute)}),
		"datei": "pool-%02d" % Strecke.tag_index(heute, int(index_laden().pool)), "art": "tag"}


func alle_defs() -> Array:
	var idx = index_laden()
	var defs := []
	for f in idx.feste:
		defs.append({"id": f.id, "name": f.name, "datei": f.id, "art": "strecke", "cps": f.cps, "laenge": f.laenge,
			"empfohlen": f.empfohlen, "schotter": f.schotter, "frei_ab": f.frei_ab, "preis": f.preis, "jagd": f.jagd, "nacht": f.nacht})
	defs.append(tages_def())
	return defs


func strecke_gesperrt(d: Dictionary) -> bool:
	if d.get("frei_ab") == null or str(d.frei_ab) == "":
		return false
	return Strecke.heute_utc() < str(d.frei_ab) and not (K.angemeldet and d.id in K.garage.get("strecken", []))


func strecken_name(id: String) -> String:
	for f in index_laden().feste:
		if f.id == id:
			return f.name
	return id


func _strecke_zeigen(tr: Strecke) -> void:
	if track == tr:
		return
	track = tr
	bild.setzen(tr)
	spuren.leeren()
	welt.strecke_gewechselt(tr)


# ---------------------------------------------------------------- best times (local)

func _rekord_schluessel(d: Dictionary, kl: String) -> String:
	return "zeit:" + str(d.id) + (":getunt" if kl == "getunt" else "")


func rekord_laden(d: Dictionary, kl := ""):
	if kl == "":
		kl = klasse
	if d.art == "online" or d.art == "jagd":
		return null
	if d.id == null:
		return frei_rekorde.get(seed)
	return Speicher.wert(_rekord_schluessel(d, kl))


func rekord_speichern(d: Dictionary, r: Dictionary) -> void:
	if d.id == null:
		frei_rekorde[seed] = r
		return
	Speicher.setzen(_rekord_schluessel(d, r.klasse), r)


# ---------------------------------------------------------------- race

func rennen_starten(d: Dictionary) -> void:
	if d.art == "strecke" and strecke_gesperrt(d):
		zeige_meldung(Sprache.t("strecken.frei_ab", {"datum": tages_datum(str(d.frei_ab))}), Color("f87171"))
		return
	var tr: Strecke
	if d.art == "frei":
		tr = Strecke.zufall(seed)
		tr.land = StreckenBild.LAENDER[seed % StreckenBild.LAENDER.size()]
		d = {"id": null, "name": Sprache.t("frei.name", {"seed": seed}), "art": "frei"}
	else:
		tr = strecke_laden(d.datei)
		if tr == null:
			zeige_meldung(Sprache.t("race.strecke_fehler"), Color("f87171"))
			return
	_strecke_zeigen(tr)
	def = d
	if d.art == "online":
		var ich = online.ich()
		auto_def = Physik.auto_von(ich.auto if ich else E.auto)
		tuning = ich.get("tu") if ich else null
	else:
		auto_def = Physik.auto_von(E.auto if besitzt(E.auto) else "blitz")
		tuning = fahr_tuning(auto_def)
	klasse = klasse_von(tuning)
	phys = Physik.phys_fuer(auto_def, tuning)
	rekord = rekord_laden(d)
	gegner = null
	partikel.clear()
	menue.verstecken()
	hud.visible = true
	start_run()
	cam.x = car.x
	cam.y = car.y
	if d.id != null:
		_gegner_laden(d)
		_nachmelden(d)


func _gegner_laden(d: Dictionary) -> void:
	var wahl = gegner_wahl if gegner_wahl and gegner_wahl.strecke == d.id else null
	gegner_wahl = null
	var pfad := ("ghost.php?id=%d" % wahl.id) if wahl else ("ghost.php?strecke=%s&klasse=%s" % [str(d.id).uri_encode(), klasse])
	var j = await api.holen(pfad)
	if not j is Dictionary or not j.get("ok") or j.get("ghost") == null or def != d:
		return
	if not wahl and j.get("ich"):
		return
	gegner = {"name": j.name, "zeit": j.zeit_ms / 1000.0, "ghost": j.ghost, "auto": j.auto}
	zeige_meldung(Sprache.t("race.gegner", {"name": j.name, "zeit": fmt(j.zeit_ms / 1000.0)}), Color("ffd23f"))


func _nachmelden(d: Dictionary) -> void:
	var r = rekord
	if not hat_fahrer() or r == null or r.get("ghost") == null or r.get("gemeldet") == K.kennung:
		return
	var j = await einreichen(d, r)
	if j is Dictionary and j.get("ok"):
		zeige_meldung(Sprache.t("race.nachgetragen", {"p": j.platz, "n": j.anzahl}), Color("4ade80"))


func einreichen(d: Dictionary, r: Dictionary):
	if not hat_fahrer() or d.id == null:
		return null
	var j = await api.senden("eintragen.php", {"strecke": d.id, "auto": r.get("auto", "blitz"), "zeit_ms": int(Strecke.js_round(r.best * 1000)),
		"ghost": r.ghost, "tuning": r.get("tuning", "0000")})
	geld_melden(j)
	erfolge_melden(j)
	if j is Dictionary and j.get("ok"):
		r.gemeldet = K.kennung
		if def == d and rekord == r:
			rekord_speichern(d, r)
		else:
			var akt = rekord_laden(d)
			if akt and akt.best == r.best:
				akt.gemeldet = K.kennung
				rekord_speichern(d, akt)
	return j


func geld_melden(j) -> void:
	if not j is Dictionary or not j.get("geld") is Array or j.geld.is_empty():
		return
	K.garage.geld = j.stand
	var summe := 0
	var gruende := []
	for g in j.geld:
		summe += int(g.betrag)
		gruende.append(Sprache.t("geld." + str(g.grund)))
	await get_tree().create_timer(2.6).timeout
	zeige_meldung(Sprache.t("geld.plus", {"b": geld_text(summe), "grund": ", ".join(gruende)}), Color("facc15"), 4)
	klang.cp(true)


func erfolge_melden(j, verzoegerung := 5.0) -> void:
	if not j is Dictionary or not j.get("erfolge") is Array or j.erfolge.is_empty():
		return
	var i := 0
	for e in j.erfolge:
		var warte := verzoegerung + i * 4.8
		get_tree().create_timer(warte).timeout.connect(func():
			zeige_meldung(Sprache.t("erfolg.neu", {"name": Sprache.t("erfolg." + str(e)), "b": geld_text(200)}), Color("facc15"), 4.5)
			klang.finish(true))
		i += 1
	konto_laden()


func place_at(g: Dictionary, back: float) -> void:
	car.x = g.x - g.tx * back
	car.y = g.y - g.ty * back
	car.ang = atan2(g.ty, g.tx)
	car.vx = 0; car.vy = 0; car.ang_vel = 0; car.v_f = 0
	skid = null
	Physik.untergrund(car, track)


func start_run() -> void:
	place_at(track.start, 45)
	jagd = null
	if def and def.art == "jagd":
		_jagd_start()
	state = "countdown"
	countdown = 3.0
	lap_time = 0.0
	lap = 1
	cp_next = 0
	splits = []
	last_gate = null
	rec = []
	rec_acc = 0.0
	banner = null
	vorher = null
	klang.count()


func ist_online() -> bool:
	return def != null and def.art == "online"


func pause() -> void:
	if state != "race" and state != "countdown" and state != "fertig":
		return
	if not ist_online():
		resume = state
		state = "paused"
	menue.zeige("pause")


func weiter() -> void:
	if ist_online():
		menue.verstecken()
		return
	if state != "paused":
		return
	menue.verstecken()
	state = resume


func zum_hauptmenue() -> void:
	if online.aktiv:
		online.verlassen()
	state = "menu"
	hud.visible = false
	jagd = null
	klang.sirene(0)
	menue.zeige("haupt")


func show_banner(text: String, sub := "", farbe := Color("e8eef5"), dauer := 1.8) -> void:
	banner = {"text": text, "sub": sub, "farbe": farbe, "t": 0.0, "dur": dauer}


func zeige_meldung(text: String, farbe := Color("e8eef5"), dauer := 3.5) -> void:
	meldung = {"text": text, "farbe": farbe, "t": 0.0, "dur": dauer}


static func fmt(t: float) -> String:
	var m := int(floorf(t / 60))
	var s := t - m * 60
	var st := "%.3f" % s
	if m:
		return "%d:%s%s" % [m, "0" if s < 10 else "", st]
	return st


static func fmt_delta(d: float) -> String:
	return ("−" if d < 0 else "+") + fmt(absf(d))


# ---------------------------------------------------------------- input

func eingabe() -> int:
	if test_bot and track:
		return _bot_tasten()
	var b := 0
	if tasten.has(KEY_W) or tasten.has(KEY_UP):
		b |= Physik.UP
	if tasten.has(KEY_S) or tasten.has(KEY_DOWN):
		b |= Physik.DOWN
	if tasten.has(KEY_A) or tasten.has(KEY_LEFT):
		b |= Physik.LEFT
	if tasten.has(KEY_D) or tasten.has(KEY_RIGHT):
		b |= Physik.RIGHT
	if tasten.has(KEY_SPACE):
		b |= Physik.HAND
	# gamepad
	var pads := Input.get_connected_joypads()
	if not pads.is_empty():
		var p: int = pads[0]
		var x := Input.get_joy_axis(p, JOY_AXIS_LEFT_X)
		if x < -0.35 or Input.is_joy_button_pressed(p, JOY_BUTTON_DPAD_LEFT):
			b |= Physik.LEFT
		if x > 0.35 or Input.is_joy_button_pressed(p, JOY_BUTTON_DPAD_RIGHT):
			b |= Physik.RIGHT
		if Input.get_joy_axis(p, JOY_AXIS_TRIGGER_RIGHT) > 0.3 or Input.is_joy_button_pressed(p, JOY_BUTTON_A):
			b |= Physik.UP
		if Input.get_joy_axis(p, JOY_AXIS_TRIGGER_LEFT) > 0.3 or Input.is_joy_button_pressed(p, JOY_BUTTON_B):
			b |= Physik.DOWN
		if Input.is_joy_button_pressed(p, JOY_BUTTON_X) or Input.is_joy_button_pressed(p, JOY_BUTTON_RIGHT_SHOULDER):
			b |= Physik.HAND
	return b


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey:
		var k: int = ev.physical_keycode
		if ev.pressed:
			if not ev.echo:
				_taste(k)
			tasten[k] = true
		else:
			tasten.erase(k)
	elif ev is InputEventJoypadButton and ev.pressed:
		match ev.button_index:
			JOY_BUTTON_START:
				_taste(KEY_ESCAPE)
			JOY_BUTTON_Y:
				_taste(KEY_ENTER)
			JOY_BUTTON_BACK:
				_taste(KEY_R)
			JOY_BUTTON_LEFT_SHOULDER:
				_taste(KEY_E)


func _taste(code: int) -> void:
	if code == KEY_E and online.laeuft:
		online.item_druck = true
	if code == KEY_F or code == KEY_F11:
		vollbild_umschalten()
		return
	if state == "menu" or state == "paused":
		if code == KEY_ESCAPE or code == KEY_P:
			menue.zurueck_taste()
		return
	if code == KEY_T:
		show_banner(Sprache.t("race.ton_an" if ton_umschalten() else "race.ton_aus"), "", Color("e8eef5"), 0.9)
		return
	if code == KEY_M:
		show_banner(Sprache.t("race.motor_an" if motor_umschalten() else "race.motor_aus"), "", Color("e8eef5"), 0.9)
		return
	if code == KEY_G:
		E.ghosts = not E.ghosts
		einst_speichern()
		show_banner(Sprache.t("race.ghosts_an" if E.ghosts else "race.ghosts_aus"), "", Color("7fb2ff"), 0.9)
		return
	if code == KEY_P or code == KEY_ESCAPE:
		if ist_online() and menue.visible:
			weiter()
		else:
			pause()
		return
	if code == KEY_R and not ist_online():
		start_run()
		return
	if (code == KEY_ENTER or code == KEY_BACKSPACE or code == KEY_R or code == KEY_KP_ENTER) and state == "race" and ist_online():
		online.respawn = true
		return
	if (code == KEY_ENTER or code == KEY_BACKSPACE or code == KEY_KP_ENTER) and state == "race":
		if last_gate:
			place_at(last_gate, -12)
			show_banner(Sprache.t("race.respawn"), Sprache.t("race.zeit_laeuft"), Color("8a9aab"), 0.8)
		else:
			start_run()
		return
	if def and def.art == "frei":
		if code == KEY_N:
			seed += 1
			klang.click()
			rennen_starten({"art": "frei"})
		if code == KEY_L:
			locked = not locked
			show_banner(Sprache.t("race.behalten" if locked else "race.neu_pro_runde"), "", Color("ffd23f"), 1.2)


func vollbild_umschalten() -> void:
	var w := get_window()
	if w.mode == Window.MODE_EXCLUSIVE_FULLSCREEN or w.mode == Window.MODE_FULLSCREEN:
		w.mode = Window.MODE_WINDOWED
	else:
		w.current_screen = DisplayServer.window_get_current_screen()
		w.mode = Window.MODE_EXCLUSIVE_FULLSCREEN


func ton_umschalten() -> bool:
	E.ton = not E.ton
	einst_speichern()
	klang.effekte_an = E.ton
	return E.ton


func motor_umschalten() -> bool:
	E.motor = not E.motor
	einst_speichern()
	klang.motor_an = E.motor
	return E.motor


# ---------------------------------------------------------------- physics + effects

func physics_step(dt: float, inp: int) -> void:
	var aufprall := Physik.schritt(car, inp, phys, track, dt)
	if aufprall > 60:
		klang.thud(aufprall)
	_effekte(inp)


## skid marks (asphalt) or dust (grass, gravel) – display only
func _effekte(inp: int) -> void:
	var vf := car.v_f
	var sp := absf(vf)
	var L: float = auto_def.L
	var W: float = auto_def.W
	var slip := absf(car.vx * -sin(car.ang) + car.vy * cos(car.ang))
	var hx := cos(car.ang)
	var hy := sin(car.ang)
	var rear_x := car.x - hx * L * 0.3
	var rear_y := car.y - hy * L * 0.3
	var wl := Vector2(rear_x + hy * (W / 2 - 2), rear_y - hx * (W / 2 - 2))
	var wr := Vector2(rear_x - hy * (W / 2 - 2), rear_y + hx * (W / 2 - 2))
	var skidding := not car.grass and car.belag != 1 and (slip > 70 or ((inp & Physik.HAND) and sp > 60) or ((inp & Physik.DOWN) and vf > 150))
	if skidding:
		if skid:
			spuren.strich(skid.l, wl)
			spuren.strich(skid.r, wr)
		skid = {"l": wl, "r": wr}
	else:
		skid = null
	if (car.grass or car.belag == 1) and sp > 40 and randf() < sp / (900.0 if car.grass else 600.0) and partikel.size() < 220 * welt.partikel_faktor():
		partikel.append({"x": rear_x, "y": rear_y, "vx": -hx * sp * 0.2 + (randf() - 0.5) * 40, "vy": -hy * sp * 0.2 + (randf() - 0.5) * 40,
			"life": 0.0, "max": 0.5 + randf() * 0.4, "r": 3 + randf() * 4})


func _aufnehmen() -> void:
	rec.append(Strecke.js_round(lap_time * 1000) / 1000)
	rec.append(Strecke.js_round(car.x * 10) / 10)
	rec.append(Strecke.js_round(car.y * 10) / 10)
	rec.append(Strecke.js_round(car.ang * 1000) / 1000)


func _step(dt: float) -> void:
	if state == "countdown":
		var vorher_s := int(ceilf(countdown))
		countdown -= dt
		var nachher := int(ceilf(countdown))
		if nachher != vorher_s and nachher > 0:
			klang.count()
		if countdown <= 0:
			state = "race"
			klang.go()
			show_banner(Sprache.t("race.go"), "", Color("4ade80"), 0.7)
		physics_step(dt, Physik.HAND)
		return
	var px := car.x
	var py := car.y
	physics_step(dt, eingabe() if state == "race" else 0)
	lap_time += dt
	if jagd and def and def.art == "jagd":
		_jagd_schritt(dt)
	rec_acc += dt
	if rec_acc >= REC_DT - 1e-9 or rec.is_empty():
		rec_acc = 0.0
		_aufnehmen()
	var tr := track
	if cp_next < tr.cps.size():
		var g: Dictionary = tr.cps[cp_next]
		var t := Strecke.cross_gate(px, py, car.x, car.y, g)
		if t >= 0:
			var tm := lap_time - dt * (1 - t)
			var i := cp_next
			while splits.size() <= i:
				splits.append(null)
			splits[i] = tm
			cp_next += 1
			last_gate = g
			var ref = rekord.splits[i] if rekord and rekord.get("splits") is Array and rekord.splits.size() > i else null
			if ref != null:
				var d := tm - float(ref)
				show_banner("CP %d  %s" % [i + 1, fmt(tm)], fmt_delta(d), Color("4ade80") if d < 0 else Color("f87171"), 1.6)
				klang.cp(d < 0)
			else:
				show_banner("CP %d  %s" % [i + 1, fmt(tm)], "", Color("e8eef5"), 1.2)
				klang.cp(true)
	else:
		var t := Strecke.cross_gate(px, py, car.x, car.y, tr.start)
		if t >= 0:
			_aufnehmen()
			_finish_lap(lap_time - dt * (1 - t))


func _finish_lap(tm: float) -> void:
	if def and def.art == "jagd":
		_jagd_runde_fertig(tm)
		return
	var prev = rekord.best if rekord else null
	var is_best: bool = prev == null or tm < prev
	if prev == null:
		show_banner(Sprache.t("race.runde", {"zeit": fmt(tm)}), Sprache.t("race.erste"), Color("ffd23f"), 2.4)
	elif is_best:
		show_banner(Sprache.t("race.runde", {"zeit": fmt(tm)}), Sprache.t("race.neue_best", {"d": fmt_delta(tm - prev)}), Color("4ade80"), 2.4)
	else:
		show_banner(Sprache.t("race.runde", {"zeit": fmt(tm)}), Sprache.t("race.zur_best", {"d": fmt_delta(tm - prev)}), Color("f87171"), 2.4)
	klang.finish(is_best)
	var d: Dictionary = def
	if is_best:
		rekord = {"best": tm, "splits": splits.duplicate(), "ghost": rec.duplicate(), "auto": auto_def.id, "gemeldet": null,
			"klasse": klasse, "tuning": "".join(tuning.map(func(s): return str(int(s)))) if tuning else "0000"}
		rekord_speichern(d, rekord)
		if d.id != null and api.aktiv():   # leaderboard only with a server
			if not hat_fahrer():
				zeige_meldung(Sprache.t("race.tipp_konto"), Color("8a9aab"), 4.5)
			else:
				_einreichen_melden(d, rekord)
	if d.art == "frei" and not locked:
		var b = banner
		var l := lap + 1
		seed += 1
		rennen_starten({"art": "frei"})
		lap = l
		banner = b
		return
	lap += 1
	lap_time -= tm
	cp_next = 0
	splits = []
	last_gate = track.start
	rec = []
	_aufnehmen()
	rec_acc = 0.0


func _einreichen_melden(d: Dictionary, r: Dictionary) -> void:
	var j = await einreichen(d, r)
	if j == null:
		zeige_meldung(Sprache.t("race.liste_weg"), Color("f87171"))
	elif not j.get("ok"):
		zeige_meldung(Sprache.fehler(j), Color("f87171"), 5)
	elif j.get("verbessert"):
		zeige_meldung(Sprache.t("race.platz", {"p": j.platz, "n": j.anzahl}), Color("4ade80"), 4.5)
	else:
		zeige_meldung(Sprache.t("race.online_schneller", {"zeit": fmt(j.zeit_ms / 1000.0), "p": j.platz}), Color("8a9aab"), 4.5)


# ---------------------------------------------------------------- police chase
# Three police cars start behind you and give chase after 1.5 s. If one sticks to you while you are almost
# standing still, the arrest bar fills up. 2 laps done = escaped. Far away, the police drive faster.

func _jagd_start() -> void:
	var basis := Physik.phys_fuer(Physik.auto_von("blitz"))
	jagd = {"polizei": [], "zeit": 0.0, "netz": 0.0, "ende": null, "naechste": 9999.0}
	for i in 3:
		var p := track.start_platz(3 + i)
		var c := Physik.Wagen.new()
		c.x = p.x; c.y = p.y; c.ang = p.ang
		Physik.untergrund(c, track)
		var ph := Physik.phys_fuer(Physik.auto_von("blitz"))
		jagd.polizei.append({"car": c, "vorher": null, "phys": ph, "basis_max": basis.asphalt.max, "naechster": 0,
			"spur": (i - 1) * 0.35, "voraus": 13 + i * 2})


func _jagd_tasten(po: Dictionary) -> int:
	var tr := track
	var c: Physik.Wagen = po.car
	var bi: int = po.naechster
	var bd := INF
	for j in range(-25, 26):
		var i := posmod(po.naechster + j, tr.n)
		var d := (tr.px[i] - c.x) * (tr.px[i] - c.x) + (tr.py[i] - c.y) * (tr.py[i] - c.y)
		if d < bd:
			bd = d
			bi = i
	if bd > 250 * 250:
		for i in tr.n:
			var d := (tr.px[i] - c.x) * (tr.px[i] - c.x) + (tr.py[i] - c.y) * (tr.py[i] - c.y)
			if d < bd:
				bd = d
				bi = i
	po.naechster = bi
	var abstand := Vector2(car.x - c.x, car.y - c.y).length()
	var z: Vector2
	if abstand < 170:
		z = Vector2(car.x + car.vx * 0.2, car.y + car.vy * 0.2)
	else:
		var zi := (bi + int(po.voraus)) % tr.n
		var z0 := Vector2(tr.px[zi], tr.py[zi])
		var z1 := Vector2(tr.px[(zi + 1) % tr.n], tr.py[(zi + 1) % tr.n])
		var tl := z0.distance_to(z1)
		if tl == 0:
			tl = 1
		var quer: float = po.spur * tr.half
		z = Vector2(z0.x - (z1.y - z0.y) / tl * quer, z0.y + (z1.x - z0.x) / tl * quer)
	var da := atan2(z.y - c.y, z.x - c.x) - c.ang
	while da > PI:
		da -= TAU
	while da < -PI:
		da += TAU
	var sp := Vector2(c.vx, c.vy).length()
	po.phys.asphalt.max = po.basis_max * (1.22 if abstand > 700 else (1.0 if abstand < 200 else 1.12))
	return (Physik.UP if (absf(da) < 0.4 or sp < 150) else 0) | (Physik.DOWN if (absf(da) > 0.7 and sp > 220) else 0) \
		| (Physik.LEFT if da < -0.05 else 0) | (Physik.RIGHT if da > 0.05 else 0)


func _jagd_schritt(dt: float) -> void:
	var J: Dictionary = jagd
	J.zeit += dt
	if J.ende:
		return
	var los := lap_time > JAGD_START or lap > 1
	for po in J.polizei:
		po.vorher = {"x": po.car.x, "y": po.car.y, "ang": po.car.ang}
		Physik.schritt(po.car, _jagd_tasten(po) if los else Physik.HAND, po.phys, track, dt)
	for po in J.polizei:
		var j := Physik.kollision(car, auto_def, po.car, POLIZEI)
		if j > 80:
			klang.thud(j)
	for i in J.polizei.size():
		for k in range(i + 1, J.polizei.size()):
			Physik.kollision(J.polizei[i].car, POLIZEI, J.polizei[k].car, POLIZEI)
	var nah := INF
	for po in J.polizei:
		nah = minf(nah, Vector2(po.car.x - car.x, po.car.y - car.y).length())
	var sp := Vector2(car.vx, car.vy).length()
	if los and nah < 62 and sp < 140:
		J.netz = minf(1, J.netz + dt / NETZ_ZEIT)
	else:
		J.netz = maxf(0, J.netz - dt / 1.5)
	J.naechste = nah
	if J.netz >= 1:
		_jagd_ende(false)
	klang.sirene(1 - nah / 900 if los and nah < 900 else 0.0)


func _jagd_ende(entkommen: bool) -> void:
	var J: Dictionary = jagd
	J.ende = "entkommen" if entkommen else "festgenommen"
	klang.sirene(0)
	state = "fertig"
	if entkommen:
		var schluessel := "jagd:" + str(def.datei)
		var alt = Speicher.wert(schluessel)
		var neu: bool = alt == null or J.zeit < alt.zeit
		if neu:
			Speicher.setzen(schluessel, {"zeit": J.zeit})
		klang.finish(true)
		show_banner(Sprache.t("jagd.entkommen"), Sprache.t("jagd.neue_best" if neu else "jagd.zeit", {"zeit": fmt(J.zeit), "best": fmt(alt.zeit) if alt else ""}), Color("4ade80"), 99)
	else:
		klang.thud(300)
		show_banner(Sprache.t("jagd.festgenommen"), Sprache.t("jagd.nochmal"), Color("f87171"), 99)


func _jagd_runde_fertig(tm: float) -> void:
	if lap >= JAGD_RUNDEN:
		_jagd_ende(true)
		return
	klang.finish(false)
	show_banner(Sprache.t("jagd.runde", {"nr": lap, "n": JAGD_RUNDEN, "zeit": fmt(tm)}), Sprache.t("race.letzte") if lap == JAGD_RUNDEN - 1 else "", Color("e8eef5"), 2)
	lap += 1
	lap_time -= tm
	cp_next = 0
	splits = []
	last_gate = track.start


# ---------------------------------------------------------------- interpolation, ghosts

static func winkel_mix(a: float, b: float, t: float) -> float:
	var d := b - a
	while d > PI:
		d -= TAU
	while d < -PI:
		d += TAU
	return a + d * t


static func mischen(a, b, t: float) -> Dictionary:
	var bx: float = b.x
	var by: float = b.y
	if a == null or Vector2(bx - a.x, by - a.y).length() > 120:
		return {"x": bx, "y": by, "ang": b.ang}
	return {"x": a.x + (bx - a.x) * t, "y": a.y + (by - a.y) * t, "ang": winkel_mix(a.ang, b.ang, t)}


func _anzeige_rechnen() -> void:
	var p = null
	if ist_online() and online.laeuft and state != "countdown" and online.zustand:
		p = online.anzeige()
	elif (state == "race" or state == "fertig") and vorher != null and not ist_online():
		anz.t = minf(1, acc / SIM_DT)
		p = mischen(vorher, car, anz.t)
	else:
		anz.t = 1.0
	if p == null:
		p = {"x": car.x, "y": car.y, "ang": car.ang}
	anz.x = p.x
	anz.y = p.y
	anz.ang = p.ang


func ghost_pose(g, t: float):
	if g == null or not E.ghosts:
		return null
	var n: int = g.size() / 4
	if n < 2 or t < g[0] or t > g[(n - 1) * 4]:
		return null
	var lo := 0
	var hi := n - 1
	while hi - lo > 1:
		var m := (lo + hi) >> 1
		if g[m * 4] <= t:
			lo = m
		else:
			hi = m
	var i := lo * 4
	var j := hi * 4
	var u: float = (t - g[i]) / maxf(1e-6, g[j] - g[i])
	var da: float = g[j + 3] - g[i + 3]
	while da > PI:
		da -= TAU
	while da < -PI:
		da += TAU
	return {"x": g[i + 1] + (g[j + 1] - g[i + 1]) * u, "y": g[i + 2] + (g[j + 2] - g[i + 2]) * u, "ang": g[i + 3] + da * u}


func ghost_zeit() -> float:
	return lap_time + (0.0 if ist_online() else (anz.t - 1) * SIM_DT)


# ---------------------------------------------------------------- main loop

func _process(dt_roh: float) -> void:
	var dt := minf(0.25, dt_roh)
	if ist_online() and online.laeuft:
		acc = 0
		online.bild(dt)
	elif state == "race" or state == "countdown":
		acc += dt
		var n := 0
		while acc >= SIM_DT and n < 60:
			vorher = {"x": car.x, "y": car.y, "ang": car.ang}
			_step(SIM_DT)
			acc -= SIM_DT
			n += 1
		if n >= 60:
			acc = 0
	else:
		acc = 0
	if not (jagd and state == "race" and not jagd.ende):
		klang.sirene(0)
	_anzeige_rechnen()
	_update_frame(dt)
	welt.queue_redraw()
	hud.queue_redraw()
	hud.pillen()


func _update_frame(dt: float) -> void:
	for k in ["banner", "meldung"]:
		var b = get(k)
		if b:
			b.t += dt
			if b.t >= b.dur:
				set(k, null)
	if online.im_warteraum():
		online.warteraum_auto()
	elif state == "menu" and track:
		attract += 260 * dt
		var f := track.frame_at(attract)
		car.x = f.x
		car.y = f.y
		car.ang = atan2(f.ty, f.tx)
		car.vx = f.tx * 260
		car.vy = f.ty * 260
		car.braking = false
		anz.x = car.x
		anz.y = car.y
		anz.ang = car.ang
	if state != "paused":
		var i := partikel.size() - 1
		while i >= 0:
			var p: Dictionary = partikel[i]
			p.life += dt
			p.x += p.vx * dt
			p.y += p.vy * dt
			p.vx *= 0.96
			p.vy *= 0.96
			if p.life >= p.max:
				partikel.remove_at(i)
			i -= 1
	var speed := Vector2(car.vx, car.vy).length()
	var k := minf(1, 5 * dt)
	if online.im_warteraum():
		online.warteraum_kamera(k)
	else:
		var tx: float = anz.x + car.vx * 0.35
		var ty: float = anz.y + car.vy * 0.35
		cam.x += (tx - cam.x) * k
		cam.y += (ty - cam.y) * k
		cam.zoom += ((1.1 - 0.25 * minf(1, speed / 380)) - cam.zoom) * minf(1, 2 * dt)
	var vp := get_viewport().get_visible_rect().size
	var s = (maxf(vp.x, vp.y * 1.2) / 1150) * cam.zoom
	kamera.position = Vector2(cam.x, cam.y)
	kamera.zoom = Vector2(s, s)
	var running := state == "race" or state == "countdown"
	klang.motor(speed, 1.0 if running and (eingabe() & Physik.UP) else 0.0, running, auto_def.id)


# ---------------------------------------------------------------- account

func konto_laden():
	var j = await api.holen("konto.php")
	if j is Dictionary and j.get("ok"):
		konto_setzen(j)
	return j


func konto_setzen(j: Dictionary) -> void:
	var k: Dictionary = j.get("konto", {}) if j.get("konto") is Dictionary else {}
	K.angemeldet = bool(j.get("angemeldet", false))
	K.name = k.get("name")
	K.kennung = k.get("kennung")
	K.rolle = k.get("rolle")
	K.seit = k.get("seit")
	K.garage = k.get("garage") if k.get("garage") is Dictionary else {"geld": 0, "autos": ["blitz"], "tuning": {}}
	if not K.garage.get("tuning") is Dictionary:
		K.garage.tuning = {}
	K.pokale = k.get("pokale")
	if j.get("season") is Dictionary:
		K.season = j.season
	if not besitzt(E.auto):
		E.auto = "blitz"
		einst_speichern()
	menue.konto_anzeigen()
