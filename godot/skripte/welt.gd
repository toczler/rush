extends Node2D
## Draws the moving world (like render() in the browser version): gates, dust, obstacles, online items,
## ghosts, opponents, police and the own car. The track itself is static in StreckenBild.

var main
var nacht          # nacht.gd (only visible on night tracks)
var lichter := []  # cars for the night layer: {x, y, ang, L, W, alpha, braking}
var zeit := 0.0


func _ready() -> void:
	var ebene := CanvasLayer.new()
	ebene.layer = 0
	ebene.follow_viewport_enabled = true
	add_child(ebene)
	nacht = preload("res://skripte/nacht.gd").new()
	nacht.welt = self
	nacht.z_index = 10
	ebene.add_child(nacht)


func partikel_faktor() -> float:
	return 1.0


func strecke_gewechselt(tr: Strecke) -> void:
	nacht.setzen(tr)


func _process(dt: float) -> void:
	zeit += dt


func _auto(x: float, y: float, ang: float, a: Dictionary, body: Color, alpha: float, lights: bool, braking: bool) -> void:
	if main.track.nacht:
		lichter.append({"x": x, "y": y, "ang": ang, "L": a.L, "W": a.W, "alpha": alpha, "braking": braking})
	var hoch := Physik.flughoehe(main.track, x, y) if not main.track.objekte.is_empty() else 0.0
	Zeichner.auto(self, x, y, ang, a, body, alpha, lights, braking, hoch)


func _draw() -> void:
	var M = main
	var tr: Strecke = M.track
	lichter.clear()
	if tr == null:
		nacht.queue_redraw()
		return
	var im_rennen: bool = M.state != "menu"
	Zeichner.start_tor(self, tr.start, tr)
	var puls := 0.5 + 0.5 * sin(zeit * 1000 / 180)
	for i in tr.cps.size():
		var g: Dictionary = tr.cps[i]
		if not im_rennen:
			Zeichner.cp_tor(self, g, tr, Color("3b82f6"), false)
		elif i < M.cp_next:
			Zeichner.cp_tor(self, g, tr, Color("4ade80"), false)
		elif i == M.cp_next:
			Zeichner.cp_tor(self, g, tr, Color("ffd23f") if puls > 0.5 else Color("ffb800"), true)
		else:
			Zeichner.cp_tor(self, g, tr, Color("3b82f6"), false)
	var staub: Color = StreckenBild.land_von(tr.land).staub
	for p in M.partikel:
		var a: float = 1 - p.life / p.max
		draw_circle(Vector2(p.x, p.y), p.r * (1 + p.life * 2), Color(staub, 0.45 * a))
	# fixed obstacles of the fun tracks are static in StreckenBild; placed online objects are drawn by online.gd
	if M.ist_online() and M.online.extras:
		M.online.extras_zeichnen(self)
	if im_rennen:
		var rp = M.ghost_pose(M.gegner.ghost if M.gegner else null, M.ghost_zeit())
		if rp:
			_auto(rp.x, rp.y, rp.ang, Physik.auto_von(M.gegner.auto), Color("ffd23f"), 0.5, false, false)
			Zeichner.text(self, M.gegner.name, Vector2(rp.x, rp.y - 30), 13, Color(1, 0.82, 0.25, 0.8))
		var gp = M.ghost_pose(M.rekord.ghost if M.rekord else null, M.ghost_zeit())
		if gp:
			_auto(gp.x, gp.y, gp.ang, Physik.auto_von(M.rekord.get("auto", "blitz")), Color("7fb2ff"), 0.45, false, false)
		if M.ist_online():
			M.online.andere_zeichnen(self)
	if M.online.im_warteraum():
		M.online.startplaetze_zeichnen(self)
	if M.jagd:
		var blink := int(zeit * 1000 / 180) % 2
		for po in M.jagd.polizei:
			var p: Dictionary = M.mischen(po.vorher, po.car, M.anz.t)
			_auto(p.x, p.y, p.ang, M.POLIZEI, Color("111827"), 1, true, po.car.braking)
			draw_set_transform(Vector2(p.x, p.y), p.ang)
			for sa in [[-1, blink], [1, 1 - blink]]:
				var farbe := Color8(59, 130, 246) if sa[0] < 0 else Color8(239, 68, 68)
				draw_circle(Vector2(-2, sa[0] * 5), 22, Color(farbe, 0.35 if sa[1] else 0.08))
				draw_rect(Rect2(-5, sa[0] * 5 - 3, 6, 6), Color(farbe, 1.0 if sa[1] else 0.35))
			draw_set_transform(Vector2.ZERO)
	var gl: Dictionary = M.online.glatt if M.ist_online() else {"dx": 0.0, "dy": 0.0, "da": 0.0}
	_auto(M.anz.x + gl.dx, M.anz.y + gl.dy, M.anz.ang + gl.da, M.auto_def, M.lack_von(M.auto_def), 1, true, M.car.braking)
	nacht.queue_redraw()
