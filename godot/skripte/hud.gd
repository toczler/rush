extends Control
## In-race display: pills top left, minimap,
## lap time, speed, countdown, banners, messages, arrest bar, item slot.

var main
var _pillen: HBoxContainer
var _p := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_pillen = HBoxContainer.new()
	_pillen.position = Vector2(12, 12)
	_pillen.add_theme_constant_override("separation", 6)
	add_child(_pillen)
	for k in ["strecke", "runde", "cp", "best"]:
		var pc := PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(10 / 255.0, 14 / 255.0, 19 / 255.0, 0.75)
		sb.border_color = Color("243244")
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(14)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 4
		sb.content_margin_bottom = 4
		pc.add_theme_stylebox_override("panel", sb)
		var l := RichTextLabel.new()
		l.bbcode_enabled = true
		l.fit_content = true
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.scroll_active = false
		l.add_theme_font_size_override("normal_font_size", 13)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pc.add_child(l)
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pillen.add_child(pc)
		_p[k] = l


func _pille(k: String, titel: String, wert: String) -> void:
	_p[k].text = "[color=#8a9aab]%s[/color] %s" % [titel, wert]


func pillen() -> void:
	if not visible or main.def == null or main.track == null:
		return
	var M = main
	var name: String = M.def.name + (Sprache.t("frei.behalten") if M.def.art == "frei" and M.locked else "")
	_pille("strecke", Sprache.t("hud.strecke"), name)
	_pille("cp", "CP", "%d/%d" % [M.cp_next, M.track.cps.size()])
	if M.ist_online():
		var n: int = M.online.runden()
		_pille("runde", Sprache.t("hud.runde"), "%d/%d" % [mini(M.lap, n), n])
		var p = M.online.platz()
		_pille("best", Sprache.t("hud.platz"), ("%d/%d" % [p.platz, p.von]) if p else "—")
	else:
		_pille("runde", Sprache.t("hud.runde"), str(M.lap))
		_pille("best", Sprache.t("hud.best"), M.fmt(M.rekord.best) if M.rekord else "—")


func _txt(s: String, pos: Vector2, g: int, c: Color, a := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	Zeichner.text(self, s, pos, g, c, a)


func _minimap(W: float) -> void:
	var M = main
	var tr: Strecke = M.track
	var box := minf(220, W * 0.26)
	var box_h := box * 0.72
	var m := 12.0
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for i in tr.n:
		mn = mn.min(Vector2(tr.px[i], tr.py[i]))
		mx = mx.max(Vector2(tr.px[i], tr.py[i]))
	var sc := minf((box - 20) / (mx.x - mn.x), (box_h - 20) / (mx.y - mn.y))
	var ox := W - m - box + (box - (mx.x - mn.x) * sc) / 2
	var oy := m + (box_h - (mx.y - mn.y) * sc) / 2
	var P := func(x: float, y: float) -> Vector2: return Vector2(ox + (x - mn.x) * sc, oy + (y - mn.y) * sc)
	Zeichner.rrect(self, W - m - box, m, box, box_h, 10, Color(8 / 255.0, 12 / 255.0, 18 / 255.0, 0.6))
	var linie := PackedVector2Array()
	for i in range(0, tr.n, 4):
		linie.append(P.call(tr.px[i], tr.py[i]))
	linie.append(linie[0])
	draw_polyline(linie, Color(200 / 255.0, 210 / 255.0, 220 / 255.0, 0.55), 3, true)
	if not tr.belag.is_empty():
		var i := 0
		while i < tr.n:
			if tr.belag[i]:
				var s := PackedVector2Array()
				while i < tr.n and tr.belag[i]:
					s.append(P.call(tr.px[i], tr.py[i]))
					i += 1
				if s.size() > 1:
					draw_polyline(s, Color(190 / 255.0, 140 / 255.0, 80 / 255.0, 0.9), 3)
			i += 1
	draw_circle(P.call(tr.start.x, tr.start.y), 3.5, Color.WHITE)
	var nxt: Dictionary = tr.cps[M.cp_next] if M.cp_next < tr.cps.size() else tr.start
	draw_circle(P.call(nxt.x, nxt.y), 4, Color("ffd23f"))
	var gp = M.ghost_pose(M.rekord.ghost if M.rekord else null, M.ghost_zeit())
	if gp:
		draw_circle(P.call(gp.x, gp.y), 3.5, Color("7fb2ff"))
	var rp = M.ghost_pose(M.gegner.ghost if M.gegner else null, M.ghost_zeit())
	if rp:
		draw_circle(P.call(rp.x, rp.y), 3.5, Color("ffd23f"))
	if M.ist_online():
		for o in M.online.andere():
			draw_circle(P.call(o.x, o.y), 3.5, o.farbe)
	if M.jagd:
		for po in M.jagd.polizei:
			draw_circle(P.call(po.car.x, po.car.y), 4, Color("3b82f6") if int(Time.get_ticks_msec() / 180) % 2 else Color("ef4444"))
	draw_circle(P.call(M.car.x, M.car.y), 4.5, Color("ff3b3b"))


func _draw() -> void:
	var M = main
	if M.track == null or M.state == "menu":
		return
	var W := size.x
	var H := size.y
	_minimap(W)
	var oben := 64.0 if W < 640 else 12.0
	Zeichner.rrect(self, W / 2 - 90, oben, 180, 42, 21, Color(8 / 255.0, 12 / 255.0, 18 / 255.0, 0.6))
	_txt(M.fmt(maxf(0, M.lap_time)), Vector2(W / 2, oben + 22), 26, Color.WHITE)
	if M.jagd and not M.jagd.ende:
		var J: Dictionary = M.jagd
		var bw := 240.0
		var bx := W / 2 - bw / 2
		var by := oben + 50
		Zeichner.rrect(self, bx - 10, by, bw + 20, 40, 10, Color(8 / 255.0, 12 / 255.0, 18 / 255.0, 0.6))
		Zeichner.rrect(self, bx, by + 26, bw, 7, 4, Color(1, 1, 1, 0.12))
		if J.netz > 0:
			Zeichner.rrect(self, bx, by + 26, maxf(8, bw * J.netz), 7, 4, Color("ef4444") if J.netz > 0.6 else Color("f59e0b"))
		var st := Sprache.t("jagd.gleich") if M.lap_time < M.JAGD_START and M.lap == 1 else (Sprache.t("jagd.dicht") if J.naechste < 380 else Sprache.t("jagd.flucht"))
		_txt(st + "  ·  " + Sprache.t("jagd.runde_kurz", {"nr": mini(M.lap, M.JAGD_RUNDEN), "n": M.JAGD_RUNDEN}), Vector2(W / 2, by + 13), 12, Color.WHITE)
	if M.ist_online() and M.online.extras:
		M.online.item_feld(self, W, oben)
	var kmh := int(round(Vector2(M.car.vx, M.car.vy).length() * M.KMH))
	var unten := H - 44
	_txt(str(kmh), Vector2(W - 80, unten), 40, Color.WHITE, HORIZONTAL_ALIGNMENT_RIGHT)
	_txt("km/h", Vector2(W - 72, unten + 4), 15, Color("8a9aab"), HORIZONTAL_ALIGNMENT_LEFT)
	if M.car.grass:
		_txt(Sprache.t(StreckenBild.land_von(M.track.land).neben), Vector2(W - 24, unten - 34), 13, Color("9bd48f"), HORIZONTAL_ALIGNMENT_RIGHT)
	if M.state == "countdown" and M.countdown > 0:
		var n := int(ceilf(M.countdown))
		var f: float = M.countdown - floorf(M.countdown)
		_txt(str(n), Vector2(W / 2, H / 2 - 40), int(90 + 40 * f), Color("ffd23f"))
	if M.banner:
		var b: Dictionary = M.banner
		var a := clampf(minf((b.dur - b.t) * 3, b.t * 8), 0, 1)
		_txt(b.text, Vector2(W / 2, oben + 80), 30, Color(b.farbe, a))
		if b.sub != "":
			_txt(b.sub, Vector2(W / 2, oben + 112), 20, Color(b.farbe, a))
	if M.meldung:
		var b: Dictionary = M.meldung
		var a := clampf(minf((b.dur - b.t) * 2, b.t * 6), 0, 1)
		var w := minf(W - 24, Zeichner.font().get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x + 28)
		var y := H - 58
		Zeichner.rrect(self, W / 2 - w / 2, y - 17, w, 34, 17, Color(8 / 255.0, 12 / 255.0, 18 / 255.0, 0.75 * a))
		_txt(b.text, Vector2(W / 2, y), 15, Color(b.farbe, a))
