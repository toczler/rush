class_name StreckenBild
extends Node2D
## Draws a track once as static meshes (like renderTrackCanvas in the browser version):
## barrier, run-off, curbs, asphalt, gravel, houses (city) and the obstacles of the fun tracks.
## Wide lines with round corners = quads per segment + discs at every point.

## landscapes: auslauf = [colour, spread], staub = particle colour, karte = preview, neben = name of the run-off
const LAND := {
	"wald": {"auslauf": ["#3d7a42", 40], "staub": Color8(120, 105, 70), "karte": ["#16301f", "#3d7a42"], "neben": "race.gras"},
	"wueste": {"auslauf": ["#d2b07a", 34], "staub": Color8(205, 170, 115), "karte": ["#8a6638", "#d2b07a"], "neben": "race.sand"},
	"schnee": {"auslauf": ["#eef3f7", 16], "staub": Color8(245, 248, 252), "karte": ["#b9c8d4", "#eef3f7"], "neben": "race.schnee"},
	"kueste": {"auslauf": ["#dcc48c", 30], "staub": Color8(205, 185, 135), "karte": ["#1d5c86", "#dcc48c"], "neben": "race.sand"},
	"bonbon": {"auslauf": ["#f9c5dd", 22], "staub": Color8(250, 190, 220), "karte": ["#f7a8cf", "#fde2ef"], "neben": "race.zucker", "bande": ["#ff4fa3", "#ffffff"]},
	"vulkan": {"auslauf": ["#4a3f3a", 30], "staub": Color8(90, 80, 75), "karte": ["#2b2420", "#4a3f3a"], "neben": "race.asche", "bande": ["#f97316", "#1c1917"]},
	"bunt": {"auslauf": ["#6fd15c", 30], "staub": Color8(160, 210, 120), "karte": ["#3f9a3a", "#6fd15c"], "neben": "race.gras", "bande": ["#ffd23f", "#3b82f6"]},
	"stadt": {"auslauf": ["#a3a6aa", 14], "staub": Color8(160, 160, 160), "karte": ["#5b6068", "#a3a6aa"], "neben": "race.gehweg", "bande": ["#c9ced4", "#7d848c"], "haeuser": true},
}
const LAENDER := ["wald", "wueste", "schnee", "kueste", "bonbon", "vulkan", "bunt", "stadt"]

var tr: Strecke
var _ebenen: Array = []      # [ArrayMesh, Texture2D|null]


static func land_von(art: String) -> Dictionary:
	return LAND.get(art, LAND.wald)


static func auslauf_tex(art: String) -> Texture2D:
	if art == "wald":
		return Texturen.gras()
	if art == "stadt":
		return Texturen.pflaster()
	var a: Array = land_von(art).auslauf
	return Texturen.rausch(a[0], a[1], 128, 3)


func setzen(strecke: Strecke) -> void:
	tr = strecke
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_ebenen.clear()
	_bauen()
	queue_redraw()


var _obj: Node2D


func _draw() -> void:
	for e in _ebenen:
		draw_mesh(e[0], e[1])
	if _obj == null:
		_obj = Node2D.new()
		add_child(_obj)
		_obj.draw.connect(func():
			for o in tr.objekte:
				if not o.has("ab"):
					Zeichner.objekt(_obj, o, tr.half))
	_obj.queue_redraw()


# ---------------------------------------------------------------- mesh building

class Bau:
	var v := PackedVector2Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var farbe := Color.WHITE
	var tex_groesse := 0.0       # >0: UV = world / size (pattern), 0: no texture

	func dreieck(a: Vector2, b: Vector2, d: Vector2) -> void:
		v.append(a); v.append(b); v.append(d)
		for p in [a, b, d]:
			uv.append(p / tex_groesse if tex_groesse > 0 else Vector2.ZERO)
			c.append(farbe)

	func viereck(a: Vector2, b: Vector2, cc: Vector2, d: Vector2) -> void:
		dreieck(a, b, cc)
		dreieck(a, cc, d)

	func scheibe(m: Vector2, r: float, teile := 18) -> void:
		var alt := m + Vector2(r, 0)
		for k in range(1, teile + 1):
			var w := TAU * k / teile
			var neu := m + Vector2(cos(w), sin(w)) * r
			dreieck(m, alt, neu)
			alt = neu

	func polygon(pts: PackedVector2Array) -> void:
		var idx := Geometry2D.triangulate_polygon(pts)
		for k in range(0, idx.size(), 3):
			dreieck(pts[idx[k]], pts[idx[k + 1]], pts[idx[k + 2]])

	func mesh() -> ArrayMesh:
		var m := ArrayMesh.new()
		if v.is_empty():
			return m
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = v
		a[Mesh.ARRAY_TEX_UV] = uv
		a[Mesh.ARRAY_COLOR] = c
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		return m


func _punkt(i: int) -> Vector2:
	var k := posmod(i, tr.n)
	return Vector2(tr.px[k], tr.py[k])


## wide line along the centre line (points from a to b, closed if complete), round corners
func _strich(b: Bau, breite: float, von := 0, bis := -1, rund := true) -> void:
	var ganz := bis < 0
	if ganz:
		bis = tr.n
	var h := breite / 2
	for i in range(von, bis):
		var p := _punkt(i)
		var q := _punkt(i + 1)
		var t := (q - p).normalized()
		var nn := Vector2(-t.y, t.x) * h
		b.viereck(p + nn, q + nn, q - nn, p - nn)
		if rund and (ganz or i > von):
			# wedge at the bend to the previous segment (instead of a full disc: hardly any overdraw)
			var t0 := (p - _punkt(i - 1)).normalized()
			var n0 := Vector2(-t0.y, t0.x) * h
			for s: float in [1.0, -1.0]:
				var a: Vector2 = n0 * s
				var e: Vector2 = nn * s
				var w: float = a.angle_to(e)
				var teile := maxi(1, int(ceilf(absf(w) / 0.25)))
				var alt: Vector2 = a
				for k in range(1, teile + 1):
					var neu: Vector2 = a.rotated(w * k / teile)
					b.dreieck(p, p + alt, p + neu)
					alt = neu


## dashed line (dash length = period/2), UV.x = arc length
func _strich_gestrichelt(farbe: Color, breite: float, periode: int) -> void:
	var b := Bau.new()
	b.farbe = Color.WHITE
	var h := breite / 2
	var s := 0.0
	for i in tr.n:
		var p := _punkt(i)
		var q := _punkt(i + 1)
		var l := p.distance_to(q)
		var t := (q - p) / l
		var nn := Vector2(-t.y, t.x) * h
		var u0 := s / periode
		var u1 := (s + l) / periode
		var pts := [p + nn, q + nn, q - nn, p - nn]
		var uvs := [Vector2(u0, 0.5), Vector2(u1, 0.5), Vector2(u1, 0.5), Vector2(u0, 0.5)]
		for k in [0, 1, 2, 0, 2, 3]:
			b.v.append(pts[k])
			b.uv.append(uvs[k])
			b.c.append(Color.WHITE)
		s += l
	_ebenen.append([b.mesh(), Texturen.streifen(farbe, periode)])


func _ebene(farbe, breite: float, tex: Texture2D = null) -> void:
	var b := Bau.new()
	b.farbe = farbe if farbe is Color else Color.WHITE
	if tex:
		b.tex_groesse = tex.get_width()
	_strich(b, breite)
	_ebenen.append([b.mesh(), tex])


func _bauen() -> void:
	var land := land_von(tr.land)
	var HALF := tr.half
	var SOFT := tr.soft
	var bande: Array = land.get("bande", ["#b3261e", "#e5e7eb"])
	if land.get("haeuser", false):
		_haeuser()
	_ebene(Color(bande[0]), 2 * SOFT + 18)
	_strich_gestrichelt(Color(bande[1]), 2 * SOFT + 18, 80)
	# barrier shadow (rgba(0,0,0,.35)): drawn as a darkened barrier so nothing adds up
	_ebene(Color(bande[0]).darkened(0.35), 2 * SOFT)
	_strich_gestrichelt(Color(bande[1]).darkened(0.35), 2 * SOFT, 80)
	_ebene(Color.WHITE, 2 * SOFT - 8, auslauf_tex(tr.land))
	_ebene(Color("c62828"), 2 * HALF + 18)
	_strich_gestrichelt(Color("f1f1f1"), 2 * HALF + 18, 44)
	_ebene(Color.WHITE, 2 * HALF, Texturen.asphalt())
	_ebene(Color.WHITE, 2 * HALF - 10, Texturen.asphalt(0.05))
	if not tr.belag.is_empty():
		_schotter()


## gravel sections: no curbs, with a gravel edge (straight ends)
func _schotter() -> void:
	var laeufe := []
	var i := 0
	while i < tr.n:
		var j := i
		while j < tr.n and tr.belag[j] == tr.belag[i]:
			j += 1
		if tr.belag[i]:
			laeufe.append([i, j])
		i = j
	for schicht in [[2 * tr.half + 22, auslauf_tex(tr.land), Color.WHITE], [2 * tr.half + 14, null, Color("6b5236")], [2 * tr.half, Texturen.schotter(), Color.WHITE]]:
		var b := Bau.new()
		b.farbe = schicht[2]
		if schicht[1]:
			b.tex_groesse = schicht[1].get_width()
		for l in laeufe:
			_strich(b, schicht[0], l[0] - 1, l[1], true)
		_ebenen.append([b.mesh(), schicht[1]])


## city: houses at a distance from the track, aligned with it, plus palm trees (like haeuserZeichnen)
func _haeuser() -> void:
	var SOFT := tr.soft
	var rnd := Texturen.Zufall.new(tr.n * 7 + 3)
	var gesetzt := []
	var DACH := ["#d07a5c", "#e3dccd", "#c4cad1", "#e8b27a", "#a9bfd3", "#d9967a", "#f0e6c8", "#b9a48e"]
	var b := Bau.new()
	var frei := func(x: float, y: float, rad: float) -> bool:
		tr.nearest(x, y)
		if tr.n_dist <= SOFT + 26 + rad:
			return false
		for h in gesetzt:
			if Vector2(h.x - x, h.y - y).length() <= (h.rad + rad) * 0.78:
				return false
		return true
	var rechteck := func(m: Vector2, ang: float, x0: float, y0: float, w: float, h: float, farbe: Color) -> void:
		b.farbe = farbe
		var ecken := PackedVector2Array()
		for e in [Vector2(x0, y0), Vector2(x0 + w, y0), Vector2(x0 + w, y0 + h), Vector2(x0, y0 + h)]:
			ecken.append(m + e.rotated(ang))
		b.viereck(ecken[0], ecken[1], ecken[2], ecken[3])
	for i in range(0, tr.n, 4):
		var p := _punkt(i)
		var q := _punkt(i + 1)
		var t := q - p
		var l := t.length()
		if l == 0:
			l = 1
		var nx := -t.y / l
		var ny := t.x / l
		var ang := atan2(t.y, t.x)
		for seite in [-1, 1]:
			for reihe in [0, 1, 2, 3, 4]:
				var w := 70 + rnd.r() * 60
				var h := 55 + rnd.r() * 45
				var rad := Vector2(w, h).length() / 2
				var d = SOFT + 30 + rad + reihe * 105 + rnd.r() * 12
				var x = p.x + nx * d * seite
				var y = p.y + ny * d * seite
				if not frei.call(x, y, rad):
					continue
				gesetzt.append({"x": x, "y": y, "rad": rad})
				var dreh := ang + (rnd.r() - 0.5) * 0.08
				var m := Vector2(x, y)
				rechteck.call(m, dreh, -w / 2 - 8, -h / 2 - 8, w + 16, h + 16, Color("7d828a"))
				rechteck.call(m, dreh, -w / 2 + 7, -h / 2 + 9, w, h, Color(0.18, 0.19, 0.21))
				var dach := Color(DACH[int(rnd.r() * DACH.size())])
				rechteck.call(m, dreh, -w / 2, -h / 2, w, h, dach)
				rechteck.call(m, dreh, -w / 2, -h / 2, w, 6, dach.lerp(Color.WHITE, 0.18))
				rechteck.call(m, dreh, -w / 2, -1, w, 2, dach.darkened(0.12))
		if i % 28 == 0:
			for seite in [-1, 1]:
				var d := SOFT + 34
				var x = p.x + nx * d * seite
				var y = p.y + ny * d * seite
				if not frei.call(x, y, 14):
					continue
				gesetzt.append({"x": x, "y": y, "rad": 14})
				b.farbe = Color(0.25, 0.27, 0.29)
				b.scheibe(Vector2(x + 4, y + 5), 15)
				for k in 6:
					var wk := k / 6.0 * TAU + rnd.r() * 0.3
					b.farbe = Color("3f8f4a") if k % 2 else Color("2f7a3c")
					var pts := PackedVector2Array()
					for s in 12:
						var a := TAU * s / 12
						pts.append(Vector2(x + cos(wk) * 8, y + sin(wk) * 8) + Vector2(cos(a) * 10, sin(a) * 4).rotated(wk))
					b.polygon(pts)
				b.farbe = Color("8a6a44")
				b.scheibe(Vector2(x, y), 3, 10)
	_ebenen.append([b.mesh(), null])
