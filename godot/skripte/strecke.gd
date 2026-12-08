class_name Strecke
extends RefCounted
## Track geometry (port of referenz/strecken.js, only the part the game and physics need).
## Tracks with leaderboards come as JSON (daten/strecken/*.json, the same files as browser and server).
## Computed without a scene tree, so it is testable and calculates exactly like the JS.

const HALF := 60.0      # half asphalt width
const SOFT := 230.0     # distance centre line -> barrier
const STEP := 10.0
const RASTER := 96.0
const SUCHE := 300.0
const OBJ_R := {"oel": 34, "matsch": 52, "boost": 30, "banane": 14, "pilz": 22}

var px := PackedFloat64Array()
var py := PackedFloat64Array()
var n := 0
var step := 0.0
var total := 0.0
var half := HALF
var soft := SOFT
var breite := 1.0
var belag := PackedByteArray()     # empty = asphalt everywhere; otherwise 0 asphalt, 1 gravel per point
var objekte: Array = []            # Dictionaries {a, x, y, ang, r, l?, b?, ab?, bis?}; cos/sin precomputed
var tick := 0                      # for placed objects (online items)
var land := "wald"
var nacht := false
var start: Dictionary = {}
var cps: Array = []
var info: Dictionary = {}          # rest of the JSON (id, name, empfohlen ...)

# grid for nearest()
var _ox := 0
var _oy := 0
var _bw := 0
var _bh := 0
var _zellen: Array = []            # Array[PackedInt32Array]
var _stempel := PackedInt32Array()
var _runde := 0


static func hypot(a: float, b: float) -> float:
	a = absf(a)
	b = absf(b)
	var m := maxf(a, b)
	if m == 0.0:
		return 0.0
	if is_inf(m):
		return INF
	var na := a / m
	var nb := b / m
	return sqrt(na * na + nb * nb) * m


static func js_round(v: float) -> float:
	return floorf(v + 0.5)


## Godot's JSON parser does not always read decimals bit-exactly. The track JSON only holds numbers rounded to 1/10
## (angles 1/1000): this produces exactly the number JavaScript reads.
static func zehntel(v) -> float:
	return js_round(float(v) * 10) / 10.0


static func tausendstel(v) -> float:
	return js_round(float(v) * 1000) / 1000.0


static func aus_json(j: Dictionary) -> Strecke:
	var tr := Strecke.new()
	tr.info = j
	var flat: Array = j.pts
	tr.n = flat.size() / 2
	tr.px.resize(tr.n)
	tr.py.resize(tr.n)
	for i in tr.n:
		tr.px[i] = zehntel(flat[2 * i])
		tr.py[i] = zehntel(flat[2 * i + 1])
	var tot := 0.0
	for i in tr.n:
		var k := (i + 1) % tr.n
		tot += hypot(tr.px[k] - tr.px[i], tr.py[k] - tr.py[i])
	tr.total = tot
	tr.step = tot / tr.n
	if j.has("belag") and j.belag is Array and not j.belag.is_empty():
		tr.belag.resize(tr.n)
		tr.belag.fill(0)
		for l in j.belag:
			for i in range(int(l[0]), int(l[1])):
				tr.belag[i] = int(l[2])
	tr.land = str(j.get("land", "wald"))
	tr.breite_setzen(float(j.get("breite", 1.0)) if j.get("breite") != null else 1.0)
	tr.nacht = bool(j.get("nacht", false))
	if j.has("objekte") and j.objekte is Array:
		for o in j.objekte:
			tr.objekt_hinzu(o.duplicate())
	tr.raster_bauen()
	tr.add_gates()
	return tr


static func laden(datei: String) -> Strecke:
	var f := FileAccess.open("res://daten/strecken/%s.json" % datei, FileAccess.READ)
	if f == null:
		return null
	var j = JSON.parse_string(f.get_as_text())
	if not j is Dictionary:
		return null
	return aus_json(j)


func objekt_hinzu(o: Dictionary) -> void:
	o.ang = tausendstel(o.ang)
	o.c = cos(o.ang)
	o.s = sin(o.ang)
	o.x = zehntel(o.x)
	o.y = zehntel(o.y)
	o.r = float(o.r)
	if o.has("l"):
		o.l = float(o.l)
	objekte.append(o)


func breite_setzen(b: float) -> void:
	if b != 0.0 and b != 1.0:
		half = js_round(HALF * b)
		soft = half + (SOFT - HALF)
		breite = b


func belag_an(i: int) -> int:
	return belag[i] if not belag.is_empty() else 0


## point, tangent and normal at arc length d: {x, y, tx, ty, nx, ny}
func frame_at(d: float) -> Dictionary:
	d = fmod(fmod(d, total) + total, total)
	var f := d / step
	var i := int(floorf(f)) % n
	var t := f - floorf(f)
	var ax := px[i]
	var ay := py[i]
	var bx := px[(i + 1) % n]
	var by := py[(i + 1) % n]
	var tx := bx - ax
	var ty := by - ay
	var l := hypot(tx, ty)
	if l == 0.0:
		l = 1.0
	tx /= l
	ty /= l
	return {"x": ax + (bx - ax) * t, "y": ay + (by - ay) * t, "tx": tx, "ty": ty, "nx": -ty, "ny": tx}


func make_gate(d: float) -> Dictionary:
	var f := frame_at(d)
	f.ax = f.x + f.nx * soft
	f.ay = f.y + f.ny * soft
	f.bx = f.x - f.nx * soft
	f.by = f.y - f.ny * soft
	return f


static func cp_count(tot: float) -> int:
	return maxi(4, mini(8, int(js_round(tot / 1300.0))))


func add_gates() -> void:
	var c := cp_count(total)
	start = make_gate(0.0)
	cps = []
	for i in range(1, c + 1):
		cps.append(make_gate(total * i / (c + 1)))


## starting grid for online races (like T.startPlatz)
func start_platz(i: int) -> Dictionary:
	var zurueck := 45.0 + floorf(i / 2.0) * 70.0
	var seite := -1.0 if i % 2 else 1.0
	var quer := seite * maxf(26.0, js_round(half * 0.4))
	var f := frame_at(-zurueck)
	return {"x": f.x + f.nx * quer, "y": f.y + f.ny * quer, "ang": atan2(f.ty, f.tx), "seite": seite, "nx": f.nx, "ny": f.ny}


## ❓ boxes for online races with items
func extra_kisten() -> Array:
	var k := []
	for anteil in [0.17, 0.47, 0.77]:
		for quer in [-0.55, 0.0, 0.55]:
			var f := frame_at(anteil * total)
			k.append({"x": js_round((f.x + f.nx * quer * half) * 10) / 10, "y": js_round((f.y + f.ny * quer * half) * 10) / 10})
	return k


func raster_bauen() -> void:
	var minx := INF
	var miny := INF
	var maxx := -INF
	var maxy := -INF
	for i in n:
		minx = minf(minx, px[i])
		miny = minf(miny, py[i])
		maxx = maxf(maxx, px[i])
		maxy = maxf(maxy, py[i])
	_ox = int(floorf(minx / RASTER))
	_oy = int(floorf(miny / RASTER))
	_bw = int(floorf(maxx / RASTER)) - _ox + 1
	_bh = int(floorf(maxy / RASTER)) - _oy + 1
	var listen := []
	listen.resize(_bw * _bh)
	for k in listen.size():
		listen[k] = PackedInt32Array()
	for i in n:
		var j := (i + 1) % n
		var x0 := int(floorf(minf(px[i], px[j]) / RASTER)) - _ox
		var x1 := int(floorf(maxf(px[i], px[j]) / RASTER)) - _ox
		var y0 := int(floorf(minf(py[i], py[j]) / RASTER)) - _oy
		var y1 := int(floorf(maxf(py[i], py[j]) / RASTER)) - _oy
		for cx in range(x0, x1 + 1):
			for cy in range(y0, y1 + 1):
				listen[cy * _bw + cx].append(i)
	_zellen = listen
	_stempel.resize(n)
	_stempel.fill(0)
	_runde = 0


# result of nearest() in fields instead of a Dictionary (hot loop)
var n_dist := 0.0
var n_x := 0.0
var n_y := 0.0
var n_i := 0


## nearest point on the centre line; result in n_dist, n_x, n_y, n_i (same calculation as T.nearest)
func nearest(x: float, y: float) -> void:
	var bd := INF
	var bi := 0
	var bt := 0.0
	_runde += 1
	if _runde >= 0x7fffffff:
		_stempel.fill(0)
		_runde = 1
	var cx0 := maxi(0, int(floorf((x - SUCHE) / RASTER)) - _ox)
	var cx1 := mini(_bw - 1, int(floorf((x + SUCHE) / RASTER)) - _ox)
	var cy0 := maxi(0, int(floorf((y - SUCHE) / RASTER)) - _oy)
	var cy1 := mini(_bh - 1, int(floorf((y + SUCHE) / RASTER)) - _oy)
	for cy in range(cy0, cy1 + 1):
		for cx in range(cx0, cx1 + 1):
			var l: PackedInt32Array = _zellen[cy * _bw + cx]
			for i in l:
				if _stempel[i] == _runde:
					continue
				_stempel[i] = _runde
				var ax := px[i]
				var ay := py[i]
				var j := i + 1
				if j == n:
					j = 0
				var abx := px[j] - ax
				var aby := py[j] - ay
				var t := ((x - ax) * abx + (y - ay) * aby) / (abx * abx + aby * aby)
				t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
				var dx := ax + abx * t - x
				var dy := ay + aby * t - y
				var d := dx * dx + dy * dy
				if d < bd or (d == bd and i < bi):
					bd = d
					bi = i
					bt = t
	if bd > SUCHE * SUCHE:
		bd = INF
		bi = 0
		bt = 0.0
		for i in n:
			var ax := px[i]
			var ay := py[i]
			var j := (i + 1) % n
			var abx := px[j] - ax
			var aby := py[j] - ay
			var t := ((x - ax) * abx + (y - ay) * aby) / (abx * abx + aby * aby)
			t = 0.0 if t < 0.0 else (1.0 if t > 1.0 else t)
			var dx := ax + abx * t - x
			var dy := ay + aby * t - y
			var d := dx * dx + dy * dy
			if d < bd:
				bd = d
				bi = i
				bt = t
	var k := (bi + 1) % n
	n_dist = sqrt(bd)
	n_x = px[bi] + (px[k] - px[bi]) * bt
	n_y = py[bi] + (py[k] - py[bi]) * bt
	n_i = bi


## Does the movement p0->p1 cross the gate (in driving direction)? Fraction t or -1
static func cross_gate(p0x: float, p0y: float, p1x: float, p1y: float, g: Dictionary) -> float:
	var rx := p1x - p0x
	var ry := p1y - p0y
	if rx * g.tx + ry * g.ty <= 0:
		return -1.0
	var sx: float = g.bx - g.ax
	var sy: float = g.by - g.ay
	var den := rx * sy - ry * sx
	if absf(den) < 1e-9:
		return -1.0
	var qx: float = g.ax - p0x
	var qy: float = g.ay - p0y
	var t := (qx * sy - qy * sx) / den
	var u := (qx * ry - qy * rx) / den
	return t if (t >= 0 and t <= 1 and u >= 0 and u <= 1) else -1.0


## daily track: date (UTC, YYYY-MM-DD) -> index in the pool (60)
static func tag_index(datum: String, pool: int = 60) -> int:
	var t := Time.get_unix_time_from_datetime_string(datum + "T00:00:00")
	return int(floorf(t / 86400.0)) % pool


static func heute_utc() -> String:
	return Time.get_date_string_from_system(true)


# ---------------------------------------------------------------- random tracks ("Freies Fahren", free driving)
# port of buildTrack/resample/randomCtrl/validTrack/genTrack (driven locally only, no leaderboard).

static func _catmull(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3)


static func _resample(dense: Array) -> Array:
	var acc := [0.0]
	for i in range(1, dense.size() + 1):
		acc.append(acc[i - 1] + (dense[i % dense.size()] - dense[i - 1]).length())
	var gesamt: float = acc[dense.size()]
	var cnt := int(js_round(gesamt / STEP))
	var st := gesamt / cnt
	var pts := []
	var j := 0
	for k in cnt:
		var d := k * st
		while acc[j + 1] < d:
			j += 1
		var t = (d - acc[j]) / maxf(1e-9, acc[j + 1] - acc[j])
		var a: Vector2 = dense[j]
		var b: Vector2 = dense[(j + 1) % dense.size()]
		pts.append(a + (b - a) * t)
	return pts


static func _build(ctrl: Array, glatt := 120) -> Array:
	var c := []
	for p in ctrl:
		c.append(p * 1.3)
	var n := c.size()
	var dense := []
	for i in n:
		for s in 40:
			dense.append(_catmull(c[(i - 1 + n) % n], c[i], c[(i + 1) % n], c[(i + 2) % n], s / 40.0))
	var pts := _resample(dense)
	for it in glatt:
		var m := pts.size()
		var neu := []
		for i in m:
			neu.append(pts[i] * 0.5 + (pts[(i - 1 + m) % m] + pts[(i + 1) % m]) * 0.25)
		pts = neu
	return _resample(pts)


static func _gueltig(p: Array, minRadius := 110.0) -> bool:
	var n := p.size()
	var tot := 0.0
	for i in n:
		tot += (p[(i + 1) % n] - p[i]).length()
	var st := tot / n
	var min_gap2 := (2 * HALF + 160) * (2 * HALF + 160)
	var min_arc := int(ceilf(900 / st))
	for i in range(0, n, 2):
		for j in range(i + min_arc, n, 2):
			if n - (j - i) < min_arc:
				continue
			if p[i].distance_squared_to(p[j]) < min_gap2:
				return false
	for i in n:
		var a: Vector2 = p[(i - 3 + n) % n]
		var b: Vector2 = p[i]
		var c: Vector2 = p[(i + 3) % n]
		var da := absf((c - b).angle() - (b - a).angle())
		if da > PI:
			da = TAU - da
		if da > 1e-6 and (3 * st) / da < minRadius:
			return false
	return true


static func zufall(seed_: int) -> Strecke:
	var rnd := Texturen.Zufall.new(seed_)
	var pts := []
	for versuch in 60:
		var n := 9 + int(floorf(rnd.r() * 5))
		var R := 900 + rnd.r() * 200
		var ctrl := []
		var prev := 0.75
		for i in n:
			var a := (float(i) / n) * TAU + (rnd.r() - 0.5) * (TAU / n) * 0.6
			var r := prev * 0.35 + (0.45 + rnd.r() * 0.55) * 0.65
			prev = r
			ctrl.append(Vector2(cos(a) * R * r * 1.3, sin(a) * R * r * 0.9))
		pts = _build(ctrl)
		if _gueltig(pts):
			break
	var flat := []
	for p in pts:
		flat.append(js_round(p.x * 10) / 10)
		flat.append(js_round(p.y * 10) / 10)
	return aus_json({"pts": flat, "land": ["wald", "wueste", "schnee", "kueste", "stadt"][seed_ % 5]})
