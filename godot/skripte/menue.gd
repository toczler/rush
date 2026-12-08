extends Control
## Menus (like the screens of the browser version).
## Every screen is rebuilt when opened; server data is loaded afterwards and filled in.

const BG := Color("0a0e13")
const PANEL := Color(12 / 255.0, 18 / 255.0, 26 / 255.0, 0.92)
const PANEL2 := Color("131c27")
const LINE := Color("243244")
const TEXT := Color("e8eef5")
const MUTED := Color("8a9aab")
const ACCENT := Color("ffd23f")
const GOOD := Color("4ade80")
const BAD := Color("f87171")

var main
var _scroll: ScrollContainer
var _box: VBoxContainer
var _nr := 0          # number of the screen (discards outdated responses)
var _felder := {}
var neuer_code := ""
var code_ziel := "fahrername"


func T(k: String, w = null) -> String:
	return Sprache.t(k, w)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = _theme()
	var hg := ColorRect.new()
	hg.color = Color(5 / 255.0, 8 / 255.0, 12 / 255.0, 0.7)
	hg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(hg)
	_scroll = ScrollContainer.new()
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	var rand := MarginContainer.new()
	rand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rand.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for s in ["left", "right", "top", "bottom"]:
		rand.add_theme_constant_override("margin_" + s, 18)
	_scroll.add_child(rand)
	var mitte := CenterContainer.new()
	mitte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mitte.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rand.add_child(mitte)
	_box = VBoxContainer.new()
	_box.custom_minimum_size.x = 900
	_box.add_theme_constant_override("separation", 10)
	mitte.add_child(_box)


func _theme() -> Theme:
	var th := Theme.new()
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans", "Arial", "sans-serif"])
	th.default_font = f
	th.default_font_size = 16
	for z in ["normal", "hover", "pressed", "disabled", "focus"]:
		var b := StyleBoxFlat.new()
		b.set_corner_radius_all(12)
		b.set_border_width_all(1)
		b.content_margin_left = 16
		b.content_margin_right = 16
		b.content_margin_top = 10
		b.content_margin_bottom = 10
		b.bg_color = PANEL2
		b.border_color = LINE
		if z == "hover" or z == "focus":
			b.bg_color = Color("1a2533")
			b.border_color = ACCENT
		if z == "pressed":
			b.bg_color = Color("223044")
			b.border_color = ACCENT
		if z == "disabled":
			b.bg_color = Color(PANEL2, 0.45)
		th.set_stylebox(z, "Button", b)
	th.set_color("font_color", "Button", TEXT)
	th.set_color("font_hover_color", "Button", TEXT)
	th.set_color("font_focus_color", "Button", TEXT)
	th.set_color("font_disabled_color", "Button", Color(TEXT, 0.4))
	th.set_color("font_color", "Label", TEXT)
	th.set_color("default_color", "RichTextLabel", TEXT)
	var le := StyleBoxFlat.new()
	le.bg_color = PANEL2
	le.border_color = LINE
	le.set_border_width_all(1)
	le.set_corner_radius_all(10)
	le.set_content_margin_all(10)
	th.set_stylebox("normal", "LineEdit", le)
	var lf := le.duplicate()
	lf.border_color = ACCENT
	th.set_stylebox("focus", "LineEdit", lf)
	th.set_stylebox("normal", "OptionButton", th.get_stylebox("normal", "Button"))
	th.set_stylebox("hover", "OptionButton", th.get_stylebox("hover", "Button"))
	var p := StyleBoxFlat.new()
	p.bg_color = PANEL
	p.border_color = LINE
	p.set_border_width_all(1)
	p.set_corner_radius_all(14)
	p.set_content_margin_all(12)
	th.set_stylebox("panel", "PanelContainer", p)
	return th


# ---------------------------------------------------------------- building blocks

func _label(parent: Node, t: String, groesse := 16, farbe := TEXT, mittig := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", groesse)
	l.add_theme_color_override("font_color", farbe)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if mittig:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(l)
	return l


func _leise(parent: Node, t: String, mittig := false) -> Label:
	return _label(parent, t, 13, MUTED, mittig)


func _knopf(parent: Node, t: String, cb: Callable, gross := false, klein := false) -> Button:
	var b := Button.new()
	b.text = t
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT if not klein else HORIZONTAL_ALIGNMENT_CENTER
	if gross:
		b.add_theme_font_size_override("font_size", 18)
	if klein:
		b.add_theme_font_size_override("font_size", 13)
		for z in ["normal", "hover", "pressed", "disabled", "focus"]:
			var sb: StyleBoxFlat = theme.get_stylebox(z, "Button").duplicate()
			sb.set_corner_radius_all(999)
			sb.content_margin_left = 12
			sb.content_margin_right = 12
			sb.content_margin_top = 5
			sb.content_margin_bottom = 5
			b.add_theme_stylebox_override(z, sb)
	b.pressed.connect(func():
		main.klang.click()
		cb.call())
	parent.add_child(b)
	return b


func _zeile(parent: Node, mittig := false) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 8)
	h.add_theme_constant_override("v_separation", 8)
	if mittig:
		h.alignment = FlowContainer.ALIGNMENT_CENTER
	parent.add_child(h)
	return h


func _knoepfe(parent: Node) -> VBoxContainer:
	var c := CenterContainer.new()
	parent.add_child(c)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 420
	v.add_theme_constant_override("separation", 10)
	c.add_child(v)
	return v


func _kopf(titel: String, zurueck: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	_box.add_child(h)
	_knopf(h, T("zurueck"), zurueck, false, true).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := _label(h, titel, 24)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return h


func _haken(parent: Node, t: String, an: bool, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = t
	c.button_pressed = an
	c.toggled.connect(cb)
	parent.add_child(c)
	return c


func _eingabe(parent: Node, ph := "", max_l := 40) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = ph
	e.max_length = max_l
	e.custom_minimum_size.x = 420
	var c := CenterContainer.new()
	parent.add_child(c)
	c.add_child(e)
	return e


func _tabelle(parent: Node, spalten: int) -> GridContainer:
	var pc := PanelContainer.new()
	parent.add_child(pc)
	var g := GridContainer.new()
	g.columns = spalten
	g.add_theme_constant_override("h_separation", 18)
	g.add_theme_constant_override("v_separation", 6)
	pc.add_child(g)
	return g


func _zelle(g: GridContainer, t: String, farbe := TEXT, groesse := 14) -> Label:
	var l := _label(g, t, groesse, farbe)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


func _bestaetigen(frage: String, ja: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.dialog_text = frage
	d.confirmed.connect(ja)
	add_child(d)
	d.popup_centered()


# ---------------------------------------------------------------- flow

func verstecken() -> void:
	visible = false


func zeige(name: String) -> void:
	visible = true
	main.screen = name
	_nr += 1
	for c in _box.get_children():
		c.queue_free()
	_felder.clear()
	_scroll.scroll_vertical = 0
	_box.custom_minimum_size.x = 900 if name in ["strecken", "garage", "liste", "raum", "ergebnis", "online"] else 520
	match name:
		"haupt": _haupt()
		"code": _code()
		"anmelden": _anmelden()
		"fahrername": _fahrername()
		"konto": _konto()
		"strecken": _strecken()
		"garage": _garage()
		"liste": _liste()
		"pause": _pause()
		"hilfe": _hilfe()
		"online": main.online.online_seite(self)
		"raum": main.online.raum_seite(self)
		"ergebnis": main.online.ergebnis_seite(self)


func box() -> VBoxContainer:
	return _box


func nr() -> int:
	return _nr


func zurueck_taste() -> void:
	var s: String = main.screen
	if main.state == "paused" and s == "pause":
		main.weiter()
	elif s == "liste":
		zeige(main.liste_zurueck)
	elif s == "garage":
		zeige("raum" if main.online.aktiv else "haupt")
	elif s in ["online", "strecken", "hilfe", "anmelden", "fahrername", "konto"]:
		zeige("haupt")


func konto_anzeigen() -> void:
	if visible and main.screen == "haupt" and _felder.has("konto"):
		_konto_feld()


# ---------------------------------------------------------------- main menu

func _haupt() -> void:
	var logo := _label(_box, "RUSH", 78, TEXT, true)
	var fett := SystemFont.new()
	fett.font_names = PackedStringArray(["Segoe UI Black", "Segoe UI", "Arial Black", "sans-serif"])
	fett.font_weight = 900
	logo.add_theme_font_override("font", fett)
	_leise(_box, T("app.untertitel"), true)
	var mit_server: bool = main.api.aktiv()   # default: no server -> no account, online races or leaderboard
	var kf := VBoxContainer.new()
	_box.add_child(kf)
	_felder.konto = kf
	if mit_server:
		_konto_feld()
	var k := _knoepfe(_box)
	_knopf(k, T("menu.rennen"), func(): zeige("strecken"), true)
	_knopf(k, T("menu.tag", {"datum": main.tages_datum(Strecke.heute_utc())}), func(): main.rennen_starten(main.tages_def()), true)
	if mit_server:
		_knopf(k, T("menu.online") + "   " + T("menu.online_klein"), func(): zeige("online"), true)
	_knopf(k, T("menu.frei"), func():
		main.seed += 1
		main.locked = false
		main.rennen_starten({"art": "frei"}))
	_knopf(k, T("menu.garage") + "   (" + Physik.auto_von(main.E.auto).name + ")", func(): zeige("garage"))
	var fz := _zeile(_box, true)
	_knopf(fz, T("menu.ton_an" if main.E.ton else "menu.ton_aus"), func():
		main.ton_umschalten()
		zeige("haupt"), false, true)
	_knopf(fz, T("menu.motor_an" if main.E.motor else "menu.motor_aus"), func():
		main.motor_umschalten()
		zeige("haupt"), false, true)
	_knopf(fz, T("menu.steuerung"), func(): zeige("hilfe"), false, true)
	_knopf(fz, T("menu.sprache"), func():
		Sprache.lang = "en" if Sprache.lang == "de" else "de"
		Speicher.setzen("lang", Sprache.lang)
		zeige("haupt"), false, true)
	_knopf(fz, "⛶ " + ("Vollbild" if Sprache.lang == "de" else "Fullscreen"), main.vollbild_umschalten, false, true)
	_knopf(fz, "✕ " + ("Beenden" if Sprache.lang == "de" else "Quit"), func(): get_tree().quit(), false, true)
	if not mit_server:
		return
	var info := _leise(_box, "", true)
	var n := _nr
	await main.konto_laden()
	if n == _nr and is_instance_valid(info):
		info.text = T("menu.online_ok" if main.api.ok else "menu.online_nein")


func _konto_feld() -> void:
	var kf: VBoxContainer = _felder.konto
	if not is_instance_valid(kf):
		return
	for c in kf.get_children():
		c.queue_free()
	var K: Dictionary = main.K
	if not K.angemeldet:
		_leise(kf, T("konto.ohne"), true)
		var z := _zeile(kf, true)
		_knopf(z, T("konto.anlegen"), _konto_neu)
		_knopf(z, T("konto.anmelden"), func(): zeige("anmelden"))
	else:
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r.text = "%s [b]%s[/b]  [color=#facc15]💰 %s[/color]" % [T("konto.als" if K.name else "konto.ohne_name"), str(K.name if K.name else ""), main.geld_text(K.garage.geld)]
		kf.add_child(r)
		var z := _zeile(kf, true)
		if not K.name:
			_knopf(z, T("konto.name_waehlen"), func(): zeige("fahrername"))
		_knopf(z, T("konto.verwalten"), func(): zeige("konto"), false, true)
	if K.season:
		_leise(kf, T("season.info", {"nr": K.season.nr, "tage": K.season.rest_tage}), true)


func _konto_neu() -> void:
	var j = await main.api.senden("konto.php", {"aktion": "neu"})
	if not j is Dictionary or not j.get("ok") or not j.get("code"):
		main.zeige_meldung(Sprache.fehler(j), BAD)
		if _felder.has("konto"):
			_leise(_felder.konto, Sprache.fehler(j), true)
		return
	main.konto_setzen(j)
	code_zeigen(j.code, "fahrername")


func code_zeigen(code: String, ziel: String) -> void:
	neuer_code = code
	code_ziel = ziel
	zeige("code")


func _code() -> void:
	_label(_box, T("code.titel"), 24)
	_leise(_box, T("code.text"))
	var c := _label(_box, neuer_code, 30, ACCENT, true)
	c.add_theme_font_override("font", SystemFont.new())
	var z := _zeile(_box, true)
	var kop: Button
	kop = _knopf(z, T("code.kopieren"), func():
		DisplayServer.clipboard_set(neuer_code)
		kop.text = T("code.kopiert"))
	_knopf(z, T("code.datei"), func():
		var pfad := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join("rush-zugangscode.txt")
		var f := FileAccess.open(pfad, FileAccess.WRITE)
		if f:
			f.store_string(T("code.datei_text", {"spiel": "Rush", "url": Api.basis(), "code": neuer_code}))
			main.zeige_meldung(pfad, GOOD))
	var weiter: Button
	_haken(_box, T("code.notiert"), false, func(an: bool): weiter.disabled = not an)
	var k := _zeile(_box, true)
	weiter = _knopf(k, T("code.weiter"), func():
		neuer_code = ""
		zeige(code_ziel), true)
	weiter.disabled = true


func _anmelden() -> void:
	_kopf(T("anmelden.titel"), func(): zeige("haupt"))
	_leise(_box, T("anmelden.text"))
	var e := _eingabe(_box, "XXXXX-XXXXX-XXXXX-XXXXX")
	var info: Label
	var los := func():
		var code := e.text.strip_edges()
		var nur := ""
		for ch in code:
			if (ch >= "A" and ch <= "Z") or (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
				nur += ch
		if nur.length() < 10:
			info.text = T("err.code_unbekannt")
			return
		info.text = "…"
		var j = await main.api.senden("konto.php", {"aktion": "anmelden", "code": code})
		if not j is Dictionary or not j.get("ok"):
			info.text = Sprache.fehler(j)
			return
		main.konto_setzen(j)
		zeige("haupt" if main.K.name else "fahrername")
	e.text_submitted.connect(func(_t): los.call())
	var k := _zeile(_box, true)
	_knopf(k, T("anmelden.knopf"), los, true)
	info = _leise(_box, "", true)
	e.grab_focus.call_deferred()


func _fahrername() -> void:
	_kopf(T("fahrername.titel"), func(): zeige("haupt"))
	_leise(_box, T("fahrername.text"))
	var e := _eingabe(_box, "", 16)
	e.text = str(main.K.name) if main.K.name else ""
	var info := _leise(_box, "")
	var re := RegEx.create_from_string("^[\\p{L}\\p{N} _.\\-]{2,16}$")
	var nr_ := [0]
	var name_aus := func() -> String:
		return " ".join(e.text.strip_edges().split(" ", false))
	e.text_changed.connect(func(_t):
		var v: String = name_aus.call()
		nr_[0] += 1
		var meine: int = nr_[0]
		info.add_theme_color_override("font_color", MUTED)
		if v == "":
			info.text = ""
			return
		if re.search(v) == null:
			info.text = T("fahrername.format")
			info.add_theme_color_override("font_color", BAD)
			return
		info.text = T("fahrername.pruefe")
		await get_tree().create_timer(0.35).timeout
		if meine != nr_[0] or not is_instance_valid(info):
			return
		var j = await main.api.senden("konto.php", {"aktion": "name_frei", "name": v})
		if meine != nr_[0] or not is_instance_valid(info):
			return
		if not j is Dictionary or not j.get("ok"):
			info.text = Sprache.fehler(j)
			info.add_theme_color_override("font_color", BAD)
		elif main.K.name and str(main.K.name).to_lower() == str(j.name).to_lower():
			info.text = T("fahrername.deins")
			info.add_theme_color_override("font_color", GOOD)
		else:
			info.text = T("fahrername.frei" if j.frei else "fahrername.vergeben", {"name": j.name})
			info.add_theme_color_override("font_color", GOOD if j.frei else BAD))
	var speichern := func():
		var v: String = name_aus.call()
		if re.search(v) == null:
			info.text = T("fahrername.format")
			return
		if not main.K.angemeldet:
			zeige("haupt")
			return
		var j = await main.api.senden("konto.php", {"aktion": "name", "name": v})
		if not j is Dictionary or not j.get("ok"):
			info.text = Sprache.fehler(j)
			return
		main.konto_setzen(j)
		info.text = T("fahrername.gespeichert")
		info.add_theme_color_override("font_color", GOOD)
		await get_tree().create_timer(0.7).timeout
		if main.screen == "fahrername":
			zeige("raum" if main.online.aktiv else "haupt")
	e.text_submitted.connect(func(_t): speichern.call())
	var k := _zeile(_box, true)
	_knopf(k, T("fahrername.speichern"), speichern, true)
	e.grab_focus.call_deferred()


func _konto() -> void:
	_kopf(T("kontoseite.titel"), func(): zeige("haupt"))
	var inhalt := VBoxContainer.new()
	_box.add_child(inhalt)
	_konto_inhalt(inhalt)
	var k := _knoepfe(_box)
	_knopf(k, T("kontoseite.name_aendern"), func(): zeige("fahrername"))
	_knopf(k, T("kontoseite.neuer_code"), func():
		_bestaetigen(T("kontoseite.neuer_code_frage"), func():
			var j = await main.api.senden("konto.php", {"aktion": "neuer_code"})
			if not j is Dictionary or not j.get("ok") or not j.get("code"):
				main.zeige_meldung(Sprache.fehler(j), BAD)
				return
			code_zeigen(j.code, "konto")))
	_knopf(k, T("kontoseite.abmelden"), func():
		if main.online.aktiv:
			main.online.verlassen()
		var j = await main.api.senden("konto.php", {"aktion": "abmelden"})
		if j is Dictionary and j.get("ok"):
			main.konto_setzen(j)
		Speicher.setzen("sitzung", "")
		zeige("haupt"))
	var lo := _knopf(k, T("kontoseite.loeschen"), func():
		_bestaetigen(T("kontoseite.loeschen_frage"), func():
			if main.online.aktiv:
				main.online.verlassen()
			var j = await main.api.senden("konto.php", {"aktion": "loeschen"})
			if not j is Dictionary or not j.get("ok"):
				main.zeige_meldung(Sprache.fehler(j), BAD)
				return
			main.konto_setzen(j)
			zeige("haupt")))
	lo.add_theme_color_override("font_color", BAD)
	_leise(_box, T("kontoseite.hinweis"))
	var n := _nr
	await main.konto_laden()
	if n == _nr and is_instance_valid(inhalt):
		for c in inhalt.get_children():
			c.queue_free()
		_konto_inhalt(inhalt)


func _konto_inhalt(v: VBoxContainer) -> void:
	var K: Dictionary = main.K
	var g := _tabelle(v, 2)
	_zelle(g, T("kontoseite.name"), MUTED)
	_zelle(g, str(K.name) if K.name else T("kontoseite.kein_name"))
	_zelle(g, T("kontoseite.seit"), MUTED)
	var seit := "—"
	if K.seit:
		var d := str(K.seit).split(" ")[0].split("-")
		seit = "%s.%s.%s" % [d[2], d[1], d[0]] if Sprache.lang == "de" else "/".join(d)
	_zelle(g, seit)
	var p = K.pokale if K.pokale is Dictionary else {"zaehler": {"gold": 0, "silber": 0, "bronze": 0}, "erfolge": [], "alle_erfolge": [], "pokale": []}
	_zelle(g, T("kontoseite.pokale"), MUTED)
	_zelle(g, "🥇 %d   🥈 %d   🥉 %d" % [p.zaehler.gold, p.zaehler.silber, p.zaehler.bronze])
	_label(v, T("kontoseite.erfolge", {"n": p.erfolge.size(), "von": p.alle_erfolge.size()}), 18)
	for e in p.alle_erfolge:
		var ja: bool = e in p.erfolge
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.text = "[b]%s %s[/b]  [color=#8a9aab]%s[/color]" % ["🏆" if ja else "🔒", T("erfolg." + str(e)), T("erfolg." + str(e) + "_info")]
		if not ja:
			r.modulate.a = 0.6
		v.add_child(r)
	_label(v, T("kontoseite.pokal_liste"), 18)
	if p.pokale.is_empty():
		_leise(v, T("kontoseite.keine_pokale"))
	var medaille := ["", "🥇", "🥈", "🥉"]
	for x in p.pokale:
		var t: PackedStringArray = str(x.schluessel).split(":")
		var text: String
		if x.art == "season":
			text = T("pokal.season", {"nr": t[0].substr(1), "strecke": main.strecken_name(t[1]), "klasse": T("klasse." + t[2])})
		else:
			text = T("pokal.tag", {"datum": main.tages_datum(t[0].substr(4)), "klasse": T("klasse." + t[1])})
		_label(v, medaille[int(x.stufe)] + " " + text, 14)


# ---------------------------------------------------------------- tracks

class Vorschau:
	extends Control
	var tr: Strecke
	var land := "wald"

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var karte: Array = StreckenBild.land_von(land).karte
		draw_rect(Rect2(0, 0, w, h), Color(karte[0]))
		if tr == null:
			return
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		for i in tr.n:
			mn = mn.min(Vector2(tr.px[i], tr.py[i]))
			mx = mx.max(Vector2(tr.px[i], tr.py[i]))
		var sc := minf((w - 24) / (mx.x - mn.x), (h - 24) / (mx.y - mn.y))
		var o := Vector2((w - (mx.x - mn.x) * sc) / 2, (h - (mx.y - mn.y) * sc) / 2)
		var p := PackedVector2Array()
		for i in tr.n:
			p.append(o + (Vector2(tr.px[i], tr.py[i]) - mn) * sc)
		p.append(p[0])
		for st in [[maxf(4, 2 * tr.soft * sc), Color(karte[1])], [maxf(3, (2 * tr.half + 18) * sc), Color("c62828")], [maxf(2, 2 * tr.half * sc), Color("4a505a")]]:
			draw_polyline(p, st[1], st[0], true)
			for q in p:
				draw_circle(q, st[0] / 2, st[1])
		if not tr.belag.is_empty():
			for i in tr.n:
				if tr.belag[i]:
					draw_circle(p[i], maxf(1, tr.half * sc), Color("a07a4a"))
		if tr.nacht:
			draw_rect(Rect2(0, 0, w, h), Color(3 / 255.0, 6 / 255.0, 16 / 255.0, 0.6))
			Zeichner.text(self, "🌙", Vector2(w - 22, 18), 16, Color("fff3c4"))
		draw_circle(o + (Vector2(tr.start.x, tr.start.y) - mn) * sc, 4, Color.WHITE)


func _karte(parent: Node) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.custom_minimum_size.x = 210
	pc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	pc.add_child(v)
	return v


func _wertzeile(parent: Node, titel: String, wert: String, farbe := TEXT) -> Label:
	var h := HBoxContainer.new()
	parent.add_child(h)
	var a := _label(h, titel, 13, MUTED)
	a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b := _label(h, wert, 13, farbe)
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.custom_minimum_size.x = 60
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return b


func _strecken() -> void:
	_kopf(T("strecken.titel"), func(): zeige("haupt"))
	var raster := GridContainer.new()
	raster.columns = 4
	raster.add_theme_constant_override("h_separation", 12)
	raster.add_theme_constant_override("v_separation", 12)
	_box.add_child(raster)
	var defs: Array = main.alle_defs()
	var kl: String = main.klasse_von(main.fahr_tuning(Physik.auto_von(main.E.auto)))
	var felder := {}
	for d in defs:
		var v := _karte(raster)
		var vs := Vorschau.new()
		vs.custom_minimum_size = Vector2(200, 125)
		vs.tr = main.strecke_laden(d.datei)
		vs.land = vs.tr.land if vs.tr else "wald"
		vs.mouse_filter = Control.MOUSE_FILTER_STOP
		var gesperrt: bool = d.art == "strecke" and main.strecke_gesperrt(d)
		vs.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and not gesperrt:
				main.rennen_starten(d))
		v.add_child(vs)
		_label(v, d.name, 17)
		if d.get("schotter"):
			_label(v, T("strecken.schotter", {"p": d.schotter}), 12, Color("d9b27a"))
		var eigen = main.rekord_laden(d, kl)
		var f := {}
		f.eigen = _wertzeile(v, T("strecken.deine"), main.fmt(eigen.best) if eigen else "—")
		if main.api.aktiv():   # record and driver count come from the leaderboard server
			f.rekord = _wertzeile(v, T("strecken.rekord"), "—", ACCENT)
			f.anzahl = _wertzeile(v, T("strecken.fahrer"), "—")
		felder[d.id] = f
		var ak := _zeile(v)
		_knopf(ak, "▶", func():
			if not gesperrt:
				main.rennen_starten(d), false, true).disabled = gesperrt
		if main.api.aktiv():
			_knopf(ak, T("strecken.liste"), func(): liste_zeigen(d, "strecken"), false, true)
		if d.get("jagd"):
			_knopf(ak, T("jagd.knopf"), func():
				main.rennen_starten({"id": null, "name": d.name + " · " + T("jagd.name"), "datei": d.datei, "art": "jagd"}), false, true)
		if gesperrt:
			vs.modulate = Color(0.6, 0.6, 0.6)
			_label(v, "🔒 " + T("strecken.frei_ab", {"datum": main.tages_datum(str(d.frei_ab))}), 13, ACCENT)
			var kb := _knopf(v, T("strecken.kaufen", {"preis": main.geld_text(d.preis)}) if main.K.angemeldet else T("garage.konto_noetig"), func(): _strecke_kaufen(d), false, true)
			kb.disabled = not (main.K.angemeldet and main.K.garage.geld >= d.preis)
	var n := _nr
	var j = await main.api.holen("uebersicht.php?klasse=" + kl)
	if n != _nr or not j is Dictionary or not j.get("ok"):
		return
	for id in felder:
		var dd = j.strecken.get(id)
		if dd == null:
			continue
		var f: Dictionary = felder[id]
		f.rekord.text = ("%s %s" % [main.fmt(dd.rekord.zeit_ms / 1000.0), dd.rekord.name]) if dd.rekord else T("strecken.frei")
		f.anzahl.text = str(dd.anzahl)
		if dd.eigen:
			f.eigen.text = T("strecken.platz", {"zeit": main.fmt(dd.eigen.zeit_ms / 1000.0), "p": dd.eigen.platz})


func _strecke_kaufen(d: Dictionary) -> void:
	var j = await main.api.senden("garage.php", {"aktion": "strecke", "strecke": d.id})
	if not j is Dictionary or not j.get("ok"):
		main.zeige_meldung(Sprache.fehler(j), BAD)
		return
	main.K.garage = j.garage
	main.klang.cp(true)
	main.online.ticket_erneuern()
	main.erfolge_melden(j, 0)
	zeige("strecken")


# ---------------------------------------------------------------- garage

class AutoBild:
	extends Control
	var a: Dictionary
	var farbe: Color

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("3b4048"))
		var s := size.x / 100.0
		draw_set_transform(Vector2.ZERO, 0, Vector2(s, s))
		Zeichner.auto(self, 50 * s, 31 * s, -0.35, a, farbe, 1, true, false)


func _garage() -> void:
	var M = main
	var h := _kopf(T("garage.titel"), func(): zeige("raum" if M.online.aktiv else "haupt"))
	if M.K.angemeldet:
		_label(h, "💰 " + M.geld_text(M.K.garage.geld), 20, Color("facc15"))
	var hinweis := _leise(_box, "" if M.K.angemeldet or not M.api.aktiv() else T("garage.ohne_konto"), true)
	_felder.hinweis = hinweis
	var raster := GridContainer.new()
	raster.columns = 4
	raster.add_theme_constant_override("h_separation", 12)
	_box.add_child(raster)
	var mx := {"tempo": 400.0, "acc": 360.0, "grip": 13.0, "gras": 250.0, "schotter": 325.0}
	for a in Physik.AUTOS:
		var frei: bool = M.besitzt(a.id)
		var p := Physik.phys_fuer(a, M.fahr_tuning(a) if frei else null)
		var v := _karte(raster)
		if a.id == M.E.auto:
			var sb: StyleBoxFlat = theme.get_stylebox("panel", "PanelContainer").duplicate()
			sb.border_color = ACCENT
			sb.set_border_width_all(2)
			v.get_parent().add_theme_stylebox_override("panel", sb)
		var bildc := AutoBild.new()
		bildc.a = a
		bildc.farbe = M.lack_von(a)
		bildc.custom_minimum_size = Vector2(200, 125)
		bildc.mouse_filter = Control.MOUSE_FILTER_STOP
		bildc.gui_input.connect(func(ev):
			if ev is InputEventMouseButton and ev.pressed and frei:
				_auto_waehlen(a))
		v.add_child(bildc)
		_label(v, a.name + ("  🔧" if frei and M.fahr_tuning(a) else ""), 17)
		_leise(v, T("auto." + a.id))
		var g := GridContainer.new()
		g.columns = 2
		v.add_child(g)
		for b in [["garage.tempo", p.asphalt.max / mx.tempo], ["garage.acc", p.asphalt.acc / mx.acc], ["garage.grip", p.asphalt.grip / mx.grip],
				["garage.schotter", p.schotter.max / mx.schotter], ["garage.gelaende", p.grass.max / mx.gras]]:
			var l := _label(g, T(b[0]), 12, MUTED)
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			l.custom_minimum_size.x = 96
			var pb := ProgressBar.new()
			pb.show_percentage = false
			pb.custom_minimum_size = Vector2(100, 6)
			pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pb.max_value = 1
			pb.value = minf(1, b[1])
			var bg := StyleBoxFlat.new()
			bg.bg_color = Color("233042")
			bg.set_corner_radius_all(3)
			var fg := StyleBoxFlat.new()
			fg.bg_color = ACCENT
			fg.set_corner_radius_all(3)
			pb.add_theme_stylebox_override("background", bg)
			pb.add_theme_stylebox_override("fill", fg)
			g.add_child(pb)
		if frei:
			if a.id != M.E.auto:
				_knopf(v, "✔", func(): _auto_waehlen(a), false, true)
		else:
			var preis: String = M.geld_text(Physik.PREISE[a.id])
			var kb := _knopf(v, T("garage.kaufen", {"preis": preis}) if M.K.angemeldet else T("garage.konto_noetig"), func():
				_garage_aktion({"aktion": "kaufen", "auto": a.id}, a.id), false, true)
			kb.disabled = not (M.K.angemeldet and M.K.garage.geld >= Physik.PREISE[a.id])
			_leise(v, "🔒 " + preis)
	# tuning
	var a: Dictionary = Physik.auto_von(M.E.auto)
	if M.K.angemeldet:
		var tv := _karte(_box)
		_label(tv, T("garage.tuning_titel", {"auto": a.name}), 18)
		var tu: Array = M.tuning_von(a.id)
		for i in Physik.TEILE.size():
			var teil: String = Physik.TEILE[i]
			var stufe := int(tu[i])
			var z := HBoxContainer.new()
			tv.add_child(z)
			var links := VBoxContainer.new()
			links.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			z.add_child(links)
			_label(links, T("teil." + teil) + "   " + "●".repeat(stufe) + "○".repeat(Physik.STUFEN.size() - stufe), 15)
			_leise(links, T("teil." + teil + "_info"))
			if stufe >= Physik.STUFEN.size():
				_leise(z, T("garage.max"))
			else:
				var kb := _knopf(z, T("garage.stufe", {"n": stufe + 1, "preis": M.geld_text(Physik.STUFEN[stufe])}), func():
					_garage_aktion({"aktion": "tunen", "auto": a.id, "teil": teil}), false, true)
				kb.disabled = M.K.garage.geld < Physik.STUFEN[stufe]
		_haken(tv, T("garage.mit_tuning"), M.E.mitTuning, func(an: bool):
			M.E.mitTuning = an
			M.einst_speichern()
			zeige("garage"))
		_leise(tv, T("garage.klasse_info"))
	var lz := _zeile(_box)
	var ll := _label(lz, T("garage.lack"), 14)
	ll.autowrap_mode = TextServer.AUTOWRAP_OFF   # otherwise the label wraps letter by letter in the row
	var farben := [a.farbe]
	for c in M.LACKE:
		if c != a.farbe:
			farben.append(c)
	for f in farben:
		var b := Button.new()
		b.custom_minimum_size = Vector2(30, 30)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER   # keep the swatches round instead of stretched
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(f)
		sb.set_corner_radius_all(15)
		sb.set_border_width_all(3 if M.lack_von(a) == Color(f) else 1)
		sb.border_color = ACCENT if M.lack_von(a) == Color(f) else LINE
		for z in ["normal", "hover", "pressed", "focus"]:
			b.add_theme_stylebox_override(z, sb)
		b.pressed.connect(func():
			M.E.lack[a.id] = f
			M.einst_speichern()
			zeige("garage"))
		lz.add_child(b)


func _auto_waehlen(a: Dictionary) -> void:
	main.E.auto = a.id
	main.einst_speichern()
	main.klang.click()
	if main.state == "menu":
		main.auto_def = a
		main.phys = Physik.phys_fuer(a, main.fahr_tuning(a))
	zeige("garage")


func _garage_aktion(d: Dictionary, neues_auto := "") -> void:
	var j = await main.api.senden("garage.php", d)
	if not j is Dictionary or not j.get("ok"):
		if is_instance_valid(_felder.get("hinweis")):
			_felder.hinweis.text = Sprache.fehler(j)
		return
	main.K.garage = j.garage
	main.online.ticket_erneuern()
	main.erfolge_melden(j, 0)
	if neues_auto != "":
		main.E.auto = neues_auto
		main.einst_speichern()
	main.klang.cp(true)
	zeige("garage")
	_felder.hinweis.text = T("garage.gekauft" if d.aktion == "kaufen" else "garage.getunt", {"auto": Physik.auto_von(d.auto).name})


# ---------------------------------------------------------------- leaderboard

func liste_zeigen(d: Dictionary, zurueck: String, kl := "", season = null) -> void:
	var M = main
	if d != M.liste_def:
		M.liste_season = null
	M.liste_def = d
	M.liste_zurueck = zurueck
	if season != null:
		M.liste_season = season
	M.liste_klasse = kl if kl != "" else M.klasse_von(M.fahr_tuning(Physik.auto_von(M.E.auto)))
	zeige("liste")


func _liste() -> void:
	var M = main
	var d: Dictionary = M.liste_def
	_kopf("🏆 " + d.name, func(): zeige(M.liste_zurueck))
	var um := _zeile(_box, true)
	var sel := OptionButton.new()
	um.add_child(sel)
	for kl in ["serie", "getunt"]:
		var b := _knopf(um, T("klasse." + kl), func(): liste_zeigen(d, M.liste_zurueck, kl, M.liste_season), false, true)
		if kl == M.liste_klasse:
			b.add_theme_color_override("font_color", ACCENT)
	var tab := _tabelle(_box, 5)
	for k in ["#", T("th.name"), T("th.auto"), T("th.zeit"), ""]:
		_zelle(tab, k, MUTED, 13)
	var info := _leise(_box, T("liste.laedt"), true)
	var k := _zeile(_box, true)
	_knopf(k, T("liste.neu" if M.liste_zurueck == "pause" else "liste.fahren"), func(): M.rennen_starten(d), true)
	var n := _nr
	var pfad := "bestenliste.php?limit=50&strecke=%s&klasse=%s" % [str(d.id).uri_encode(), M.liste_klasse]
	if M.liste_season:
		pfad += "&season=%d" % int(M.liste_season)
	var j = await M.api.holen(pfad)
	if n != _nr:
		return
	if not j is Dictionary or not j.get("ok"):
		info.text = T("liste.offline")
		return
	var jetzt := int(j.season_jetzt)
	for s in range(jetzt, 0, -1):
		sel.add_item(T("season.aktuell" if s == jetzt else "season.nr", {"nr": s}), s)
		if s == int(j.season):
			sel.select(sel.item_count - 1)
	sel.disabled = d.art == "tag" or jetzt < 2
	sel.item_selected.connect(func(i): liste_zeigen(d, M.liste_zurueck, M.liste_klasse, sel.get_item_id(i)))
	if j.eintraege.is_empty():
		info.text = T("liste.leer")
		return
	info.text = T("liste.info", {"n": j.anzahl})
	var zeile := func(z: Dictionary):
		var a := Physik.auto_von(z.auto)
		var ich: bool = z.get("ich", false)
		var farbe := ACCENT if ich else TEXT
		_zelle(tab, str(z.platz), ACCENT if int(z.platz) == 1 else farbe)
		var pk := ""
		if z.get("pokale") is Array:
			for i in 3:
				if z.pokale[i] > 0:
					pk = " " + ["🥇", "🥈", "🥉"][i] + str(z.pokale[i])
					break
		_zelle(tab, str(z.name) + pk + (" " + T("liste.du") if ich else ""), farbe)
		var tu := str(z.get("tuning", ""))
		_zelle(tab, "● " + a.name + (" 🔧" + "·".join(tu.split("")) if tu != "" and tu != "0000" else ""), Color(a.farbe))
		_zelle(tab, M.fmt(z.zeit_ms / 1000.0), farbe)
		if ich:
			_zelle(tab, "")
		else:
			var b := _knopf(tab, T("liste.ghost"), func():
				M.gegner_wahl = {"strecke": d.id, "id": int(z.id)}
				M.rennen_starten(d), false, true)
			b.tooltip_text = T("liste.ghost_titel")
	for z in j.eintraege:
		zeile.call(z)
	if j.get("eigen") and int(j.eigen.platz) > j.eintraege.size():
		for i in 5:
			_zelle(tab, "…", MUTED)
		zeile.call(j.eigen)


# ---------------------------------------------------------------- pause, help

func _pause() -> void:
	var on: bool = main.ist_online()
	_label(_box, T("pause.titel"), 48, TEXT, true)
	var k := _knoepfe(_box)
	_knopf(k, T("pause.weiter"), main.weiter, true)
	if not on:
		_knopf(k, T("pause.neu"), func():
			verstecken()
			main.start_run())
		if main.def.id != null and main.api.aktiv():
			_knopf(k, T("pause.liste"), func(): liste_zeigen(main.def, "pause", main.klasse))
	_knopf(k, T("pause.verlassen" if on else "pause.menue"), main.zum_hauptmenue)


func _hilfe() -> void:
	_kopf(T("hilfe.titel"), func(): zeige("haupt"))
	var g := _tabelle(_box, 2)
	for z in [["W / ↑", "hilfe.gas"], ["S / ↓", "hilfe.bremse"], ["A D / ← →", "hilfe.lenken"], [T("hilfe.leertaste"), "hilfe.drift"],
			["Enter", "hilfe.respawn"], ["R", "hilfe.neustart"], ["G", "hilfe.ghosts"], ["T", "hilfe.ton"], ["M", "hilfe.motor"],
			["Esc / P", "hilfe.pause"], ["F / F11", "hilfe.vollbild"], ["N / L", "hilfe.frei"]] + ([["E", "hilfe.extra"]] if main.api.aktiv() else []):
		_zelle(g, z[0], ACCENT)
		_zelle(g, T(z[1]))
	_leise(_box, ("Gamepad: RT/A Gas · LT/B Bremse · Stick/Steuerkreuz lenken · X/RB Drift · Y Zurücksetzen · Start Pause" if Sprache.lang == "de"
		else "Gamepad: RT/A throttle · LT/B brake · stick/d-pad steer · X/RB drift · Y respawn · Start pause")
		+ (" · LB Extra" if main.api.aktiv() else ""))
	# No server field: this release is offline only. A server can still be set for development with --server=<url>.
