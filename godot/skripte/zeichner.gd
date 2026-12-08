class_name Zeichner
extends RefCounted
## Draws cars, obstacles, gates and ❓ boxes (like drawCar, objektMalen, kisteMalen in the browser version).

static var schrift: Font = null


static func font() -> Font:
	if schrift == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Segoe UI", "Noto Sans", "DejaVu Sans", "Arial", "sans-serif"])
		f.font_weight = 800
		schrift = f
	return schrift


static func rrect_pts(x: float, y: float, w: float, h: float, r: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	r = minf(r, minf(w, h) / 2)
	var ecken := [[x + w - r, y + r, -PI / 2], [x + w - r, y + h - r, 0.0], [x + r, y + h - r, PI / 2], [x + r, y + r, PI]]
	for e in ecken:
		for k in 5:
			var a: float = e[2] + PI / 2 * k / 4
			p.append(Vector2(e[0] + cos(a) * r, e[1] + sin(a) * r))
	return p


static func rrect(ci: CanvasItem, x: float, y: float, w: float, h: float, r: float, c: Color) -> void:
	ci.draw_colored_polygon(rrect_pts(x, y, w, h, r), c)


static func ellipse_pts(cx: float, cy: float, rx: float, ry: float, dreh := 0.0, teile := 20) -> PackedVector2Array:
	var p := PackedVector2Array()
	for k in teile:
		var a := TAU * k / teile
		p.append(Vector2(cx, cy) + Vector2(cos(a) * rx, sin(a) * ry).rotated(dreh))
	return p


static func text(ci: CanvasItem, s: String, pos: Vector2, groesse: int, farbe: Color, ausrichtung := HORIZONTAL_ALIGNMENT_CENTER, schatten := true) -> void:
	var f := font()
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, groesse).x
	var x := pos.x
	if ausrichtung == HORIZONTAL_ALIGNMENT_CENTER:
		x -= w / 2
	elif ausrichtung == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= w
	var y := pos.y + groesse * 0.36
	if schatten:
		ci.draw_string(f, Vector2(x + 2, y + 2), s, HORIZONTAL_ALIGNMENT_LEFT, -1, groesse, Color(0, 0, 0, 0.55 * farbe.a))
	ci.draw_string(f, Vector2(x, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, groesse, farbe)


## draw a car: driving direction = local +x axis. hoch = jump height (ramp) 0..1
static func auto(ci: CanvasItem, x: float, y: float, ang: float, a: Dictionary, body: Color, alpha: float, lights: bool, braking: bool, hoch := 0.0) -> void:
	var L: float = a.L
	var W: float = a.W
	var form: String = a.form
	var skal := 1.0
	if hoch > 0:
		ci.draw_set_transform(Vector2(x, y), ang)
		ci.draw_colored_polygon(ellipse_pts(hoch * 10, hoch * 16, L / 2, W / 2), Color(0, 0, 0, 0.3 * alpha))
		skal = 1 + 0.45 * hoch
	ci.draw_set_transform(Vector2(x, y), ang, Vector2(skal, skal))
	var A := func(c: Color) -> Color: return Color(c.r, c.g, c.b, c.a * alpha)
	if lights:
		var pts := PackedVector2Array([Vector2(L / 2 - 2, -W / 2 + 3), Vector2(L / 2 + 110, -38), Vector2(L / 2 + 110, 38), Vector2(L / 2 - 2, W / 2 - 3)])
		var hell := Color(1, 0.94, 0.7, 0.28 * alpha)
		var aus := Color(1, 0.94, 0.7, 0)
		ci.draw_polygon(pts, PackedColorArray([hell, aus, aus, hell]))
	rrect(ci, -L / 2 + 3, -W / 2 + 4, L, W, 6, A.call(Color(0, 0, 0, 0.35)))
	var rad := 12.0 if form == "brocken" else 10.0
	for wx in [-L * 0.3, L * 0.28]:
		for wy in [-W / 2 - 2, W / 2 - 3]:
			ci.draw_rect(Rect2(wx - rad / 2, wy, rad, 5), A.call(Color("111111")))
	if form == "pfeil":
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-L / 2, -W / 2 + 2), Vector2(L * 0.25, -W / 2), Vector2(L / 2, -W / 4),
			Vector2(L / 2, W / 4), Vector2(L * 0.25, W / 2), Vector2(-L / 2, W / 2 - 2)]), A.call(body))
		ci.draw_rect(Rect2(-L / 2 - 3, -W / 2 - 3, 5, W + 6), A.call(Color("111111")))
		ci.draw_rect(Rect2(-L / 2 - 2, -W / 2 - 2, 3, W + 4), A.call(body))
	else:
		rrect(ci, -L / 2, -W / 2, L, W, 4.0 if form == "brocken" else 6.0, A.call(body))
	if form == "rallye":
		ci.draw_rect(Rect2(-L * 0.15, -W / 2 + 3, 2, W - 6), A.call(Color(0, 0, 0, 0.45)))
		ci.draw_rect(Rect2(-L * 0.02, -W / 2 + 3, 2, W - 6), A.call(Color(0, 0, 0, 0.45)))
		ci.draw_circle(Vector2(-L * 0.3, 0), 4.5, A.call(Color.WHITE))
	elif form == "polizei":
		ci.draw_rect(Rect2(-L * 0.18, -W / 2, L * 0.34, W), A.call(Color("f8fafc")))
		ci.draw_rect(Rect2(-L * 0.18, -1.5, L * 0.34, 3), A.call(Color("1e3a8a")))
	elif form == "brocken":
		ci.draw_rect(Rect2(L / 2 - 1, -W / 2 + 2, 4, W - 4), A.call(Color("333333")))
		ci.draw_rect(Rect2(-L / 2 + 3, -W / 2 + 3, L * 0.35, W - 6), A.call(Color(0, 0, 0, 0.25)))
	else:
		ci.draw_rect(Rect2(-L / 2 + 2, -2, L - 4, 4), A.call(Color(1, 1, 1, 0.85)))
	rrect(ci, L * 0.02, -W / 2 + 3, L * 0.2, W - 6, 3, A.call(Color("1b2533")))
	rrect(ci, -L * 0.32 + (L * 0.1 if form == "rallye" else 0.0), -W / 2 + 4, L * 0.12, W - 8, 2, A.call(Color(0.106, 0.145, 0.2, 0.8)))
	ci.draw_rect(Rect2(L / 2 - 3, -W / 2 + 2, 3, 5), A.call(Color("fff6c2")))
	ci.draw_rect(Rect2(L / 2 - 3, W / 2 - 7, 3, 5), A.call(Color("fff6c2")))
	var rl := Color("ff3030") if braking else Color("7a1515")
	ci.draw_rect(Rect2(-L / 2, -W / 2 + 2, 3, 5), A.call(rl))
	ci.draw_rect(Rect2(-L / 2, W / 2 - 7, 3, 5), A.call(rl))
	ci.draw_set_transform(Vector2.ZERO)


static func _zufall(seed_: int) -> Texturen.Zufall:
	return Texturen.Zufall.new(seed_)


## obstacle of the fun tracks or placed online item
static func objekt(ci: CanvasItem, o: Dictionary, halb := 60.0) -> void:
	var r: float = o.r
	ci.draw_set_transform(Vector2(o.x, o.y), o.ang)
	match o.a:
		"oel":
			var rnd := _zufall(int(Strecke.js_round(o.x * 7 + o.y)))
			for k in 7:
				ci.draw_circle(Vector2((rnd.r() - 0.5) * r, (rnd.r() - 0.5) * r), r * (0.35 + rnd.r() * 0.3), Color(12 / 255.0, 12 / 255.0, 18 / 255.0, 0.85))
			ci.draw_colored_polygon(ellipse_pts(-r * 0.15, -r * 0.2, r * 0.5, r * 0.18, 0.4), Color(140 / 255.0, 110 / 255.0, 230 / 255.0, 0.25))
		"matsch":
			var rnd := _zufall(int(Strecke.js_round(o.x * 13 + o.y * 7)))
			var kleckse := []
			for k in 7:
				var w := k / 7.0 * TAU + rnd.r() * 0.6
				var d := r * (0.35 + rnd.r() * 0.3)
				kleckse.append([cos(w) * d, sin(w) * d * 0.8, r * (0.38 + rnd.r() * 0.22)])
			for st in [[4.0, Color("9a7348")], [0.0, Color("5c3d22")], [-6.0, Color("4a301a")]]:
				ci.draw_circle(Vector2.ZERO, r * 0.55 + st[0], st[1])
				for kl in kleckse:
					ci.draw_circle(Vector2(kl[0], kl[1]), maxf(1.0, kl[2] + st[0]), st[1])
			for k in 6:
				var w := rnd.r() * TAU
				var d := r * (1.05 + rnd.r() * 0.35)
				ci.draw_circle(Vector2(cos(w) * d, sin(w) * d * 0.85), 1.5 + rnd.r() * 2.5, Color("6b4a2b"))
			ci.draw_colored_polygon(ellipse_pts(-r * 0.25, -r * 0.22, r * 0.28, r * 0.07, -0.4), Color(1, 1, 1, 0.18))
			ci.draw_colored_polygon(ellipse_pts(r * 0.2, r * 0.05, r * 0.14, r * 0.04, -0.4), Color(1, 1, 1, 0.18))
		"boost":
			ci.draw_rect(Rect2(-r, -r, r * 2, r * 2), Color(15 / 255.0, 23 / 255.0, 42 / 255.0, 0.75))
			for k in [-1, 0, 1]:
				ci.draw_polyline(PackedVector2Array([Vector2(k * 16 - 8, -16), Vector2(k * 16 + 8, 0), Vector2(k * 16 - 8, 16)]), Color("facc15"), 6, true)
		"banane":
			ci.draw_set_transform(Vector2(o.x, o.y), o.ang, Vector2(1.4, 1.4))
			var schale := PackedVector2Array()
			for k in 13:
				var t := k / 12.0
				schale.append(Vector2(-14 + 28 * t, -2 + 2 * (1 - t) * t * 16))
			for k in range(11, 0, -1):
				var t := k / 12.0
				schale.append(Vector2(-14 + 28 * t, -2 + 2 * (1 - t) * t * 8))
			var schatten := PackedVector2Array()
			for p in schale:
				schatten.append(p + Vector2(2, 3))
			ci.draw_colored_polygon(schatten, Color(0, 0, 0, 0.3))
			ci.draw_colored_polygon(schale, Color("f5c518"))
			var rand := schale.duplicate()
			rand.append(schale[0])
			ci.draw_polyline(rand, Color("a16207"), 1.2, true)
			var licht := PackedVector2Array()
			for k in 9:
				var t := k / 8.0
				licht.append(Vector2(-9 + 18 * t, 1 + 2 * (1 - t) * t * 8))
			ci.draw_polyline(licht, Color(1, 1, 1, 0.55), 1.5, true)
			ci.draw_circle(Vector2(-14, -2), 2, Color("5b3a0a"))
			ci.draw_circle(Vector2(14, -2), 2, Color("5b3a0a"))
		"huetchen":
			ci.draw_circle(Vector2(3, 4), r, Color(0, 0, 0, 0.3))
			var fuss := r + 1
			rrect(ci, -fuss, -fuss, fuss * 2, fuss * 2, 6, Color("c2410c"))
			ci.draw_circle(Vector2.ZERO, r - 2, Color("f97316"))
			ci.draw_arc(Vector2.ZERO, r * 0.55, 0, TAU, 24, Color.WHITE, 4, true)
			ci.draw_circle(Vector2(-2, -2), 3, Color("fdba74"))
		"pilz":
			ci.draw_circle(Vector2(4, 5), r, Color(0, 0, 0, 0.3))
			ci.draw_circle(Vector2.ZERO, r, Color("e11d48"))
			ci.draw_arc(Vector2.ZERO, r, 0, TAU, 32, Color("9f1239"), 3, true)
			for p in [[-8, -6, 5], [7, -8, 4], [3, 8, 5], [-9, 7, 3]]:
				ci.draw_circle(Vector2(p[0], p[1]), p[2], Color.WHITE)
		"schanze":
			var b: float = o.get("b", halb + 14)
			ci.draw_polygon(PackedVector2Array([Vector2(-34, -b), Vector2(6, -b), Vector2(6, b), Vector2(-34, b)]),
				PackedColorArray([Color("9a3412"), Color("fb923c"), Color("fb923c"), Color("9a3412")]))
			var y := -b
			while y < b:
				ci.draw_rect(Rect2(2, y, 6, minf(12, b - y)), Color(1, 1, 1, 0.85))
				y += 24
			y = -b + 10
			while y < b:
				ci.draw_rect(Rect2(o.l - 20, y, 22, 4), Color(1, 1, 1, 0.35))
				y += 30
	ci.draw_set_transform(Vector2.ZERO)


## ❓ box (online items): colourful spinning cube; zeit in seconds
static func kiste(ci: CanvasItem, k: Dictionary, zeit: float) -> void:
	var w: float = zeit / 0.6 + k.x * 0.01
	var s := 15.0
	ci.draw_set_transform(Vector2(k.x, k.y))
	ci.draw_rect(Rect2(-s + 4, -s + 5, 2 * s, 2 * s), Color(0, 0, 0, 0.3))
	ci.draw_set_transform(Vector2(k.x, k.y), sin(w) * 0.35)
	var c1 := Color.from_hsv(fmod(w * 60, 360) / 360, 0.85, 0.95)
	var c2 := Color.from_hsv(fmod(w * 60 + 120, 360) / 360, 0.85, 0.9)
	ci.draw_polygon(PackedVector2Array([Vector2(-s, -s), Vector2(s, -s), Vector2(s, s), Vector2(-s, s)]), PackedColorArray([c1, c1.lerp(c2, 0.5), c2, c1.lerp(c2, 0.5)]))
	ci.draw_rect(Rect2(-s, -s, 2 * s, 2 * s), Color(1, 1, 1, 0.9), false, 2.5)
	text(ci, "?", Vector2(0, 1), 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, false)
	ci.draw_set_transform(Vector2.ZERO)


static func start_tor(ci: CanvasItem, g: Dictionary, tr: Strecke) -> void:
	var HALF := tr.half
	var SOFT := tr.soft
	ci.draw_set_transform(Vector2(g.x, g.y), atan2(g.ty, g.tx))
	ci.draw_rect(Rect2(-2, -SOFT, 4, 2 * SOFT), Color(1, 1, 1, 0.35))
	var cell := 10.0
	var y := -HALF
	var r := 0
	while y < HALF:
		for c in 2:
			ci.draw_rect(Rect2(-cell + c * cell, y, cell, cell), Color("f5f5f5") if (r + c) % 2 else Color("111111"))
		y += cell
		r += 1
	ci.draw_set_transform(Vector2.ZERO)


static func cp_tor(ci: CanvasItem, g: Dictionary, tr: Strecke, farbe: Color, stark: bool) -> void:
	var HALF := tr.half
	var SOFT := tr.soft
	ci.draw_set_transform(Vector2(g.x, g.y), atan2(g.ty, g.tx))
	ci.draw_rect(Rect2(-2, -SOFT, 4, 2 * SOFT), Color(farbe, 0.45 if stark else 0.2))
	var c := Color(farbe, 0.95 if stark else 0.45)
	ci.draw_rect(Rect2(-4, -HALF - 9, 8, 2 * HALF + 18), c)
	ci.draw_circle(Vector2(0, -SOFT), 8, c)
	ci.draw_circle(Vector2(0, SOFT), 8, c)
	ci.draw_set_transform(Vector2.ZERO)
