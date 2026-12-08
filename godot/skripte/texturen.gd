class_name Texturen
extends RefCounted
## Patterns for ground, run-off, asphalt and gravel (like noisePattern/landPattern in the browser version,
## same random seeds). Drawn into an Image, tileable (circles at the edge wrap around).

static var _cache := {}


## random numbers like T.mulberry32 (for looks; seeds as in the browser)
class Zufall:
	var s := 0

	func _init(seed_: int) -> void:
		s = seed_ & 0xffffffff

	func r() -> float:
		s = (s + 0x6D2B79F5) & 0xffffffff
		var t := s
		t = ((t ^ (t >> 15)) * (t | 1)) & 0xffffffff
		t ^= (t + (((t ^ (t >> 7)) * (t | 61)) & 0xffffffff)) & 0xffffffff
		return float((t ^ (t >> 14)) & 0xffffffff) / 4294967296.0


## small drawing surface on an Image
class Mal:
	var img: Image
	var n := 0

	func _init(groesse: int, grund: Color) -> void:
		n = groesse
		img = Image.create(groesse, groesse, false, Image.FORMAT_RGBA8)
		img.fill(grund)

	func _misch(x: int, y: int, c: Color, a: float) -> void:
		if a <= 0.0:
			return
		var alt := img.get_pixel(x, y)
		var k := c.a * a
		img.set_pixel(x, y, Color(alt.r + (c.r - alt.r) * k, alt.g + (c.g - alt.g) * k, alt.b + (c.b - alt.b) * k, 1.0))

	func rechteck(x: float, y: float, w: float, h: float, c: Color) -> void:
		for yy in range(maxi(0, int(floorf(y))), mini(n, int(ceilf(y + h)))):
			for xx in range(maxi(0, int(floorf(x))), mini(n, int(ceilf(x + w)))):
				_misch(xx, yy, c, 1.0)

	## circle wrapped across the edge (seamless tile), soft edge
	func kreis(cx: float, cy: float, r: float, c: Color, umbruch := true) -> void:
		var x0 := int(floorf(cx - r - 1))
		var x1 := int(ceilf(cx + r + 1))
		var y0 := int(floorf(cy - r - 1))
		var y1 := int(ceilf(cy + r + 1))
		for yy in range(y0, y1 + 1):
			for xx in range(x0, x1 + 1):
				var d := sqrt((xx + 0.5 - cx) * (xx + 0.5 - cx) + (yy + 0.5 - cy) * (yy + 0.5 - cy))
				var a := clampf(r - d + 0.5, 0.0, 1.0)
				if a <= 0.0:
					continue
				if umbruch:
					_misch(posmod(xx, n), posmod(yy, n), c, a)
				elif xx >= 0 and yy >= 0 and xx < n and yy < n:
					_misch(xx, yy, c, a)

	## thick line (circles along the track, no wrapping)
	func linie(ax: float, ay: float, bx: float, by: float, breite: float, c: Color, umbruch := false) -> void:
		var l := maxf(1.0, Vector2(bx - ax, by - ay).length())
		var schritte := int(ceilf(l / maxf(0.5, breite * 0.35)))
		# draw onto one layer so the circles do not add up
		var maske := {}
		var r := breite / 2
		for k in schritte + 1:
			var px := ax + (bx - ax) * k / schritte
			var py := ay + (by - ay) * k / schritte
			for yy in range(int(floorf(py - r - 1)), int(ceilf(py + r + 1)) + 1):
				for xx in range(int(floorf(px - r - 1)), int(ceilf(px + r + 1)) + 1):
					var d := sqrt((xx + 0.5 - px) * (xx + 0.5 - px) + (yy + 0.5 - py) * (yy + 0.5 - py))
					var a := clampf(r - d + 0.5, 0.0, 1.0)
					if a <= 0.0:
						continue
					var key := Vector2i(posmod(xx, n), posmod(yy, n)) if umbruch else Vector2i(xx, yy)
					maske[key] = maxf(maske.get(key, 0.0), a)
		for key in maske:
			if key.x >= 0 and key.y >= 0 and key.x < n and key.y < n:
				_misch(key.x, key.y, c, maske[key])

	func textur() -> ImageTexture:
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)


static func rgba(r: float, g: float, b: float, a: float) -> Color:
	return Color(r / 255.0, g / 255.0, b / 255.0, a)


static func rausch(grund: String, streuung: float, groesse := 128, seed_ := 1, hell := 0.0) -> ImageTexture:
	var key := "r:%s:%s:%d:%d:%s" % [grund, streuung, groesse, seed_, hell]
	if _cache.has(key):
		return _cache[key]
	var m := Mal.new(groesse, Color(grund))
	var rnd := Zufall.new(seed_)
	for i in int(groesse * groesse * 0.35):
		var v := floorf((rnd.r() - 0.5) * streuung)
		var c := Color(1, 1, 1, v / 255.0) if v > 0 else Color(0, 0, 0, -v / 255.0)
		var x := floorf(rnd.r() * groesse)
		var y := floorf(rnd.r() * groesse)
		m.rechteck(x, y, 2, 2, c)
	if hell > 0.0:
		for y in groesse:
			for x in groesse:
				m._misch(x, y, Color.WHITE, hell)
	var t := m.textur()
	_cache[key] = t
	return t


static func wald() -> ImageTexture:
	if _cache.has("wald"):
		return _cache.wald
	var m := Mal.new(256, Color("0f2418"))
	var rnd := Zufall.new(7)
	for i in 60:
		var x := rnd.r() * 256
		var y := rnd.r() * 256
		var r := 10 + rnd.r() * 18
		var c := rgba(int(20 + rnd.r() * 20), int(55 + rnd.r() * 30), int(30 + rnd.r() * 15), 0.9)
		m.kreis(x, y, r, c)
	_cache.wald = m.textur()
	return _cache.wald


static func pflaster() -> ImageTexture:
	if _cache.has("pflaster"):
		return _cache.pflaster
	var m := Mal.new(96, Color.BLACK)
	var rnd := Zufall.new(21)
	for y in range(0, 96, 32):
		for x in range(0, 96, 32):
			var v := 165 + int(rnd.r() * 14)
			m.rechteck(x, y, 32, 32, rgba(v, v + 2, v + 5, 1))
	for i in range(0, 96, 32):
		m.rechteck(i, 0, 2, 96, rgba(70, 75, 82, 0.22))
		m.rechteck(0, i, 96, 2, rgba(70, 75, 82, 0.22))
	_cache.pflaster = m.textur()
	return _cache.pflaster


## landscape behind the barrier (like landPattern)
static func boden(art: String) -> ImageTexture:
	if art == "wald":
		return wald()
	if _cache.has("boden:" + art):
		return _cache["boden:" + art]
	var m := Mal.new(256, Color.BLACK)
	var rnd := Zufall.new(11)
	var S := 256.0
	match art:
		"bonbon":
			m.img.fill(Color("f7b6d6"))
			for i in 16:
				m.kreis(rnd.r() * S, rnd.r() * S, 16 + rnd.r() * 26, Color(1, 1, 1, 0.22))
			var F := ["#ff4fa3", "#7dd3fc", "#fde047", "#a78bfa", "#86efac", "#fb923c"]
			for i in 26:
				var x := rnd.r() * S
				var y := rnd.r() * S
				var f := Color(F[int(rnd.r() * F.size())])
				m.kreis(x + 2, y + 3, 6, rgba(120, 40, 80, 0.2))
				m.kreis(x, y, 6, f)
				m.kreis(x - 2, y - 2, 2, Color(1, 1, 1, 0.7))
			for i in 5:
				var x := rnd.r() * S
				var y := rnd.r() * S
				var f := Color(F[int(rnd.r() * F.size())])
				m.linie(x, y, x + 4, y + 22, 3, Color.WHITE)
				m.kreis(x + 2, y + 3, 12, rgba(120, 40, 80, 0.2))
				m.kreis(x, y, 12, f)
				m.kreis(x, y, 7, Color.WHITE)
				m.kreis(x, y, 4, f)
		"vulkan":
			m.img.fill(Color("2b2420"))
			for i in 22:
				m.kreis(rnd.r() * S, rnd.r() * S, 14 + rnd.r() * 26, rgba(int(60 + rnd.r() * 30), int(48 + rnd.r() * 20), int(40 + rnd.r() * 15), 0.6))
			for i in 9:
				var x := rnd.r() * S
				var y := rnd.r() * S
				var pfad := [Vector2(x, y)]
				for k in 4:
					x += (rnd.r() - 0.5) * 50
					y += (rnd.r() - 0.5) * 50
					pfad.append(Vector2(x, y))
				for st in [[7.0, Color(249 / 255.0, 115 / 255.0, 22 / 255.0, 0.25)], [3.0, Color("f97316")], [1.2, Color("fde047")]]:
					for k in range(1, pfad.size()):
						m.linie(pfad[k - 1].x, pfad[k - 1].y, pfad[k].x, pfad[k].y, st[0], st[1])
		"bunt":
			m.img.fill(Color("4fae45"))
			for i in 18:
				m.kreis(rnd.r() * S, rnd.r() * S, 14 + rnd.r() * 22, rgba(120, 210, 90, 0.35))
			var B := ["#ff6fb5", "#ffd23f", "#ffffff", "#a78bfa", "#60a5fa", "#fb923c"]
			for i in 70:
				var x := rnd.r() * S
				var y := rnd.r() * S
				var f := Color(B[int(rnd.r() * B.size())])
				for k in 5:
					m.kreis(x + cos(k * 1.26) * 3, y + sin(k * 1.26) * 3, 2.2, f)
				m.kreis(x, y, 1.6, Color("f59e0b"))
			for i in 4:
				var x := rnd.r() * S
				var y := rnd.r() * S
				m.kreis(x + 3, y + 4, 13, Color(0, 0, 0, 0.25))
				m.kreis(x, y, 13, Color("e11d48"))
				m.kreis(x - 5, y - 3, 3, Color.WHITE)
				m.kreis(x + 4, y - 5, 2.5, Color.WHITE)
				m.kreis(x + 2, y + 5, 2.5, Color.WHITE)
		"wueste":
			m.img.fill(Color("c49a5e"))
			for i in 26:
				m.kreis(rnd.r() * S, rnd.r() * S, 18 + rnd.r() * 30, rgba(int(215 + rnd.r() * 25), int(175 + rnd.r() * 25), int(115 + rnd.r() * 20), 0.35))
			for i in 14:
				var x := rnd.r() * S
				var y := rnd.r() * S
				var r := 4 + rnd.r() * 9
				m.kreis(x + 2, y + 3, r, rgba(60, 40, 20, 0.3))
				m.kreis(x, y, r, rgba(int(120 + rnd.r() * 30), int(95 + rnd.r() * 20), int(70 + rnd.r() * 15), 1))
			for i in 5:
				var x := rnd.r() * S
				var y := rnd.r() * S
				m.kreis(x, y, 5, Color("4f7a3a"))
				m.kreis(x - 6, y - 3, 3, Color("4f7a3a"))
				m.kreis(x + 6, y - 4, 3, Color("4f7a3a"))
		"schnee":
			m.img.fill(Color("dde6ee"))
			for i in 20:
				m.kreis(rnd.r() * S, rnd.r() * S, 15 + rnd.r() * 25, rgba(170, 190, 210, 0.18))
			for i in 46:
				var x := rnd.r() * S
				var y := rnd.r() * S
				var r := 8 + rnd.r() * 12
				m.kreis(x + 3, y + 4, r, rgba(90, 110, 130, 0.25))
				m.kreis(x, y, r, rgba(int(25 + rnd.r() * 20), int(70 + rnd.r() * 25), int(50 + rnd.r() * 20), 1))
				m.kreis(x - r * 0.25, y - r * 0.25, r * 0.55, rgba(250, 252, 255, 0.85))
		"kueste":
			m.img.fill(Color("1d5c86"))
			for i in 18:
				m.kreis(rnd.r() * S, rnd.r() * S, 20 + rnd.r() * 35, rgba(40, 120, 170, 0.35))
			for i in 30:
				var x := rnd.r() * S
				var y := rnd.r() * S
				var l := 10 + rnd.r() * 18
				# wave arc (PI*1.15 .. PI*1.85)
				var alt := Vector2(x + cos(PI * 1.15) * l, y + sin(PI * 1.15) * l)
				for k in range(1, 9):
					var w := PI * 1.15 + PI * 0.7 * k / 8.0
					var neu := Vector2(x + cos(w) * l, y + sin(w) * l)
					m.linie(alt.x, alt.y, neu.x, neu.y, 2, Color(1, 1, 1, 0.22), true)
					alt = neu
		"stadt":
			m.img.fill(Color("5b6068"))
			for i in int(S * S * 0.25):
				var v := (rnd.r() - 0.5) * 24
				var c := Color(1, 1, 1, v / 255.0) if v > 0 else Color(0, 0, 0, -v / 255.0)
				m.rechteck(int(rnd.r() * S), int(rnd.r() * S), 2, 2, c)
			for x in range(8, 256, 32):
				m.rechteck(x, 126, 14, 3, Color(1, 1, 1, 0.18))
	var t := m.textur()
	_cache["boden:" + art] = t
	return t


static func gras() -> ImageTexture:
	return rausch("#3d7a42", 40, 128, 3)


static func asphalt(hell := 0.0) -> ImageTexture:
	return rausch("#3b4048", 30, 128, 5, hell)


static func schotter() -> ImageTexture:
	return rausch("#8a6a44", 70, 128, 9)


## stripes for dashed lines (barrier, curbs): half a period colour, the rest transparent
static func streifen(farbe: Color, periode: int) -> ImageTexture:
	var key := "s:%s:%d" % [farbe.to_html(), periode]
	if _cache.has(key):
		return _cache[key]
	var img := Image.create(periode, 1, false, Image.FORMAT_RGBA8)
	for x in periode:
		img.set_pixel(x, 0, farbe if x < periode / 2 else Color(0, 0, 0, 0))
	var t := ImageTexture.create_from_image(img)
	_cache[key] = t
	return t
