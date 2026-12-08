extends SceneTree
## Compares the GDScript physics with the JS physics (testdaten/faelle.json from werkzeuge/golden_export.js).
## Usage: godot --headless --path godot --script res://skripte/physik_test.gd

var fehler := 0
var max_abw := 0.0
var max_einzel := 0.0
var max_runde := 0.0
var max_spaet := 0.0
var max_10s := 0.0
var einzelschritte := 0


func _init() -> void:
	var f := FileAccess.open("res://testdaten/faelle.json", FileAccess.READ)
	if f == null:
		print("testdaten/faelle.json fehlt (node werkzeuge/golden_export.js)")
		quit(2)
		return
	var daten: Dictionary = JSON.parse_string(f.get_as_text())
	var t0 := Time.get_ticks_msec()
	_geo(daten.geo)
	_kollisionen(daten.kollisionen)
	var bitgleich := 0
	for fall in daten.faelle:
		if _fahrt(fall, float(daten.dt)):
			bitgleich += 1
	print("Geometrie und Kollisionen: größte Abweichung %s" % String.num(max_abw, 20))
	print("Einzelschritte: %d, größte relative Abweichung %s" % [einzelschritte, String.num(max_einzel, 20)])
	print("Fahrten: %d (über die ganze Fahrt bitgleich: %d); Lage nach 10 s höchstens %s px auseinander; Runde 1-2 höchstens %.4f s anders (später %.4f s)" % [daten.faelle.size(), bitgleich, String.num(max_10s, 6), max_runde, max_spaet])
	print("Fehler: %d; Laufzeit %.1f s" % [fehler, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if fehler else 0)


static func h(v) -> float:
	if v is String:
		return v.hex_decode().decode_double(0)
	return float(v)


func _abw(a: float, b,  was: String, grenze := 1e-6) -> void:
	b = h(b)
	var d := absf(a - b)
	max_abw = maxf(max_abw, d)
	if d > grenze:
		fehler += 1
		if fehler < 30:
			print("  Abweichung %s: %s statt %s (%s)" % [was, String.num(a, 17), String.num(b, 17), String.num(d, 20)])


func _geo(geo: Array) -> void:
	var cache := {}
	for g in geo:
		var tr := Strecke.laden(g.datei)
		_abw(tr.total, g.total, g.datei + " total", 0)

		_abw(tr.step, g.step, g.datei + " step", 0)
		_abw(tr.start.ax, g.start.ax, g.datei + " start.ax", 0)
		for k in g.cps.size():
			_abw(tr.cps[k].bx, g.cps[k].bx, g.datei + " cp", 0)
		for p in g.proben:
			var fr := tr.frame_at(h(p[0]))
			_abw(fr.x, p[1], g.datei + " frame.x", 0)
			_abw(fr.ty, p[4], g.datei + " frame.ty", 0)
			tr.nearest(h(p[5]), h(p[6]))
			_abw(tr.n_dist, p[7], g.datei + " nearest.dist", 0)
			_abw(tr.n_x, p[8], g.datei + " nearest.x", 0)
			if tr.n_i != int(h(p[10])):
				fehler += 1
				print("  nearest.i %s: %d statt %d" % [g.datei, tr.n_i, p[10]])


func _wagen(d: Dictionary) -> Physik.Wagen:
	var w := Physik.Wagen.new()
	w.x = h(d.x); w.y = h(d.y); w.vx = h(d.vx); w.vy = h(d.vy); w.ang_vel = h(d.angVel)
	return w


func _kollisionen(liste: Array) -> void:
	for k in liste:
		var ein: Array = k[0]
		var ca := _wagen(ein[2])
		var cb := _wagen(ein[3])
		var j := Physik.kollision(ca, Physik.auto_von(ein[0]), cb, Physik.auto_von(ein[1]))
		_abw(j, k[1], "kollision.j", 0)
		_abw(ca.x, k[2].x, "kollision.ax", 0)
		_abw(cb.vy, k[3].vy, "kollision.bvy", 0)
		_abw(ca.ang_vel, k[2].angVel, "kollision.angVel", 0)


func _mulberry(state: Array) -> float:
	# state[0] = seed (32 bit), like T.mulberry32
	state[0] = (state[0] + 0x6D2B79F5) & 0xffffffff
	var t: int = state[0]
	t = _imul(t ^ (t >> 15), t | 1)
	t ^= (t + _imul(t ^ (t >> 7), t | 61)) & 0xffffffff
	return float((t ^ (t >> 14)) & 0xffffffff) / 4294967296.0


func _imul(a: int, b: int) -> int:
	return (a * b) & 0xffffffff


func _zustand_setzen(car: Physik.Wagen, z: Array) -> void:
	car.x = h(z[0]); car.y = h(z[1]); car.ang = h(z[2]); car.vx = h(z[3]); car.vy = h(z[4]); car.ang_vel = h(z[5]); car.v_f = h(z[6])
	car.grass = int(z[7]) == 1; car.belag = int(z[8]); car.braking = int(z[9]) == 1


func _start(tr: Strecke) -> Physik.Wagen:
	var st := tr.start
	var car := Physik.Wagen.new()
	car.x = st.x - st.tx * 45
	car.y = st.y - st.ty * 45
	car.ang = atan2(st.ty, st.tx)
	Physik.untergrund(car, tr)
	return car


## single steps: from the JS state, one step with the same input; result equal to 1e-9 (relative)
func _einzel(fall: Dictionary, tr: Strecke, phys: Physik.Werte, dt: float) -> void:
	var car := Physik.Wagen.new()
	for e in fall.einzel:
		_zustand_setzen(car, e[0])
		tr.tick = int(e[2])
		var a := Physik.schritt(car, int(e[1]), phys, tr, dt)
		var soll: Array = e[3]
		var werte := [car.x, car.y, car.ang, car.vx, car.vy, car.ang_vel, car.v_f]
		for k in werte.size():
			var b := h(soll[k])
			var d := absf(werte[k] - b) / maxf(1.0, absf(b))
			max_einzel = maxf(max_einzel, d)
			if d > 1e-9:
				fehler += 1
				print("  Einzelschritt %s %s s=%d Wert %d: %s statt %s" % [fall.datei, fall.auto, e[2], k, String.num(werte[k], 17), String.num(b, 17)])
		if car.grass != (int(soll[7]) == 1) or car.belag != int(soll[8]) or car.braking != (int(soll[9]) == 1):
			fehler += 1
			print("  Einzelschritt %s %s s=%d: Untergrund/Bremse anders" % [fall.datei, fall.auto, e[2]])
		_abw(a, e[4], "Aufprall", 1e-9)
		einzelschritte += 1


func _fahrt(fall: Dictionary, dt: float) -> bool:
	var tr := Strecke.laden(fall.datei)
	var auto := Physik.auto_von(fall.auto)
	var phys := Physik.phys_fuer(auto, fall.tuning)
	_einzel(fall, tr, phys, dt)
	var car := _start(tr)
	var rnd := [int(fall.seed)]
	var cp := 0
	var runde_start := 0.0
	var runden := []
	var inp := 0
	var probe := 0
	var gleich := true
	var art: String = fall.art
	var schritte := int(fall.schritte)
	for s in schritte:
		if art == "bot":
			tr.nearest(car.x, car.y)
			var zi := (tr.n_i + 14) % tr.n
			var da := atan2(tr.py[zi] - car.y, tr.px[zi] - car.x) - car.ang
			while da > PI:
				da -= 2 * PI
			while da < -PI:
				da += 2 * PI
			var sp := Strecke.hypot(car.vx, car.vy)
			inp = (Physik.UP if (absf(da) < 0.35 or sp < 150) else 0) | (Physik.DOWN if (absf(da) > 0.6 and sp > 200) else 0) 				| (Physik.LEFT if da < -0.05 else 0) | (Physik.RIGHT if da > 0.05 else 0) | (Physik.HAND if _mulberry(rnd) < 0.02 else 0)
		elif art == "auslauf":
			inp = Physik.auslauf(car, tr)
		elif s % 12 == 0:
			var b := int(floorf(_mulberry(rnd) * 32))
			var up := (b & 1) != 0 or _mulberry(rnd) < 0.5
			var hand := (b & 16) != 0 and _mulberry(rnd) < 0.3
			inp = (Physik.UP if up else 0) | (b & 2) | (b & 4) | (b & 8) | (Physik.HAND if hand else 0)
		tr.tick = s
		var px0 := car.x
		var py0 := car.y
		Physik.schritt(car, inp, phys, tr, dt)
		if cp < tr.cps.size():
			if Strecke.cross_gate(px0, py0, car.x, car.y, tr.cps[cp]) >= 0:
				cp += 1
		else:
			var fr := Strecke.cross_gate(px0, py0, car.x, car.y, tr.start)
			if fr >= 0:
				var z := (s + fr) * dt
				runden.append(z - runde_start)
				runde_start = z
				cp = 0
		if s % 60 == 59:
			var p: Array = fall.proben[probe]
			probe += 1
			var werte := [car.x, car.y, car.ang, car.vx, car.vy, car.ang_vel, car.v_f]
			for k in werte.size():
				if werte[k] != h(p[k + 1]):
					gleich = false
			if s < 120 * 10:
				max_10s = maxf(max_10s, Strecke.hypot(car.x - h(p[1]), car.y - h(p[2])))
	var soll: Array = fall.runden
	var text := ""
	if art != "zufall":
		if runden.size() != soll.size():
			fehler += 1
			print("  %s %s %s: %d Runden statt %d" % [fall.datei, fall.auto, art, runden.size(), soll.size()])
		for k in mini(runden.size(), soll.size()):
			var d := absf(runden[k] - h(soll[k]))
			text += " %.3f/%.3f" % [runden[k], h(soll[k])]
			if k >= 2:
				# from lap 3 on, paths may diverge chaotically (last-bit differences in sin/cos/exp)
				max_spaet = maxf(max_spaet, d)
				continue
			max_runde = maxf(max_runde, d)
			if d > 0.02:
				fehler += 1
				print("  %s %s %s: Runde %d %.4f s statt %.4f s" % [fall.datei, fall.auto, art, k + 1, runden[k], h(soll[k])])
	if art == "bot" and fall.tuning == null and fall.auto == "blitz":
		print("  %-15s Blitz-Bot Runden (Godot/JS):%s" % [fall.datei, text])
	return gleich
