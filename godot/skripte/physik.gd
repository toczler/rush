class_name Physik
extends RefCounted
## Driving physics and cars (port of referenz/physik.js). Pure arithmetic without randomness: same inputs -> same path.
## The numbers are taken unchanged from the game ("Blitz" = original physics, do not change without asking).

# input as a bit mask
const UP := 1
const DOWN := 2
const LEFT := 4
const RIGHT := 8
const HAND := 16

const PHYS_BASIS := {
	"asphalt": {"max": 380.0, "acc": 360.0, "brake": 720.0, "rev": 260.0, "maxRev": 140.0, "roll": 70.0, "grip": 10.0, "follow": 0.9},
	"grass": {"max": 190.0, "acc": 220.0, "brake": 500.0, "rev": 200.0, "maxRev": 110.0, "roll": 160.0, "grip": 5.0, "follow": 0.6},
	"schotter": {"max": 300.0, "acc": 300.0, "brake": 560.0, "rev": 220.0, "maxRev": 120.0, "roll": 110.0, "grip": 7.0, "follow": 0.8},
	"steer": 3.0,
}
const AUTOS := [
	{"id": "blitz", "name": "Blitz", "farbe": "#ff3b3b", "form": "sport", "L": 36.0, "W": 20.0, "mods": null},
	{"id": "kiesel", "name": "Kiesel", "farbe": "#3b82f6", "form": "rallye", "L": 34.0, "W": 21.0,
		"mods": {"asphalt": {"max": 365.0, "acc": 345.0}, "grass": {"max": 250.0, "acc": 270.0, "grip": 7.5, "roll": 110.0, "follow": 0.75},
			"schotter": {"max": 325.0, "acc": 305.0, "grip": 7.5, "roll": 100.0, "follow": 0.82}}},
	{"id": "pfeil", "name": "Pfeil", "farbe": "#facc15", "form": "pfeil", "L": 40.0, "W": 18.0,
		"mods": {"asphalt": {"max": 400.0, "grip": 8.0}, "schotter": {"max": 262.0, "acc": 255.0, "grip": 3.5}, "steer": 2.6}},
	{"id": "brocken", "name": "Brocken", "farbe": "#22c55e", "form": "brocken", "L": 38.0, "W": 23.0,
		"mods": {"asphalt": {"max": 370.0, "acc": 330.0, "grip": 13.0}, "grass": {"grip": 6.0}, "schotter": {"acc": 240.0, "grip": 6.5}, "steer": 3.5}},
]
const MASSE := {"blitz": 1.0, "kiesel": 1.05, "pfeil": 0.85, "brocken": 1.45, "polizei": 1.3}
const PREISE := {"blitz": 0, "kiesel": 1500, "brocken": 2500, "pfeil": 4000}
const TEILE := ["motor", "reifen", "lenkung", "gelaende"]
const STUFEN := [120, 300, 600]
const TUNING := {"motorMax": 0.02, "motorAcc": 0.04, "reifenGrip": 0.06, "reifenGripLose": 0.03, "lenkung": 0.03,
	"gelaendeMax": 0.04, "gelaendeAcc": 0.06, "gelaendeGrip": 0.06, "gelaendeGras": 0.05}
const BOOST := 1.35
const AUSLAUF_TEMPO := 170.0
const AUSLAUF_VORAUS := 150.0


## values of a surface
class Belag:
	var max := 0.0
	var acc := 0.0
	var brake := 0.0
	var rev := 0.0
	var max_rev := 0.0
	var roll := 0.0
	var grip := 0.0
	var follow := 0.0

	static func aus(d: Dictionary) -> Belag:
		var b := Belag.new()
		b.max = d.max; b.acc = d.acc; b.brake = d.brake; b.rev = d.rev
		b.max_rev = d.maxRev; b.roll = d.roll; b.grip = d.grip; b.follow = d.follow
		return b


## physics values of a car (with tuning)
class Werte:
	var asphalt: Belag
	var grass: Belag
	var schotter: Belag
	var steer := 3.0


## state of a car
class Wagen:
	var x := 0.0
	var y := 0.0
	var ang := 0.0
	var vx := 0.0
	var vy := 0.0
	var ang_vel := 0.0
	var v_f := 0.0
	var grass := false
	var belag := 0
	var braking := false

	func kopie() -> Wagen:
		var w := Wagen.new()
		w.x = x; w.y = y; w.ang = ang; w.vx = vx; w.vy = vy; w.ang_vel = ang_vel; w.v_f = v_f
		w.grass = grass; w.belag = belag; w.braking = braking
		return w

	func setze(o: Wagen) -> void:
		x = o.x; y = o.y; ang = o.ang; vx = o.vx; vy = o.vy; ang_vel = o.ang_vel; v_f = o.v_f
		grass = o.grass; belag = o.belag; braking = o.braking


static func auto_von(id: String) -> Dictionary:
	for a in AUTOS:
		if a.id == id:
			return a
	return AUTOS[0]


static func tuning_ok(tu) -> bool:
	if not tu is Array or tu.size() != 4:
		return false
	for s in tu:
		if not (s is int or (s is float and s == floorf(s))) or s < 0 or s > STUFEN.size():
			return false
	return true


static func ist_getunt(tu) -> bool:
	if not tuning_ok(tu):
		return false
	for s in tu:
		if s > 0:
			return true
	return false


static func phys_fuer(auto: Dictionary, tuning = null) -> Werte:
	var m: Dictionary = auto.mods if auto.mods != null else {}
	var p := Werte.new()
	var a: Dictionary = PHYS_BASIS.asphalt.duplicate()
	a.merge(m.get("asphalt", {}), true)
	var g: Dictionary = PHYS_BASIS.grass.duplicate()
	g.merge(m.get("grass", {}), true)
	var s: Dictionary = PHYS_BASIS.schotter.duplicate()
	s.merge(m.get("schotter", {}), true)
	p.asphalt = Belag.aus(a)
	p.grass = Belag.aus(g)
	p.schotter = Belag.aus(s)
	p.steer = m.get("steer", PHYS_BASIS.steer)
	if not ist_getunt(tuning):
		return p
	var mo := float(tuning[0])
	var re := float(tuning[1])
	var le := float(tuning[2])
	var ge := float(tuning[3])
	for b in [p.asphalt, p.grass, p.schotter]:
		b.max *= 1 + TUNING.motorMax * mo
		b.acc *= 1 + TUNING.motorAcc * mo
	p.asphalt.grip *= 1 + TUNING.reifenGrip * re
	p.schotter.grip *= 1 + TUNING.reifenGripLose * re
	p.steer *= 1 + TUNING.lenkung * le
	p.schotter.max *= 1 + TUNING.gelaendeMax * ge
	p.schotter.acc *= 1 + TUNING.gelaendeAcc * ge
	p.schotter.grip *= 1 + TUNING.gelaendeGrip * ge
	p.grass.max *= 1 + TUNING.gelaendeGras * ge
	p.grass.acc *= 1 + TUNING.gelaendeGras * ge
	return p


# effect of objects (fun tracks), result in fields
static var _w_oel := false
static var _w_matsch := false
static var _w_boost := false
static var _w_flug := 0.0
static var _w_banane := 0.0
static var _w_pilz = null


static func _objekt_wirkung(car: Wagen, tr: Strecke) -> void:
	_w_oel = false; _w_matsch = false; _w_boost = false; _w_flug = 0.0; _w_banane = 0.0; _w_pilz = null
	for o in tr.objekte:
		if o.has("ab") and (tr.tick < o.ab or tr.tick >= o.bis):
			continue
		var dx: float = car.x - o.x
		var dy: float = car.y - o.y
		var a: String = o.a
		if a == "schanze":
			var lng: float = dx * o.c + dy * o.s
			var quer: float = -dx * o.s + dy * o.c
			var schwung: float = car.vx * o.c + car.vy * o.s
			if lng > 0 and lng < o.l and absf(quer) < o.r and schwung > 150:
				_w_flug = sin(PI * lng / o.l)
			continue
		if dx * dx + dy * dy > o.r * o.r:
			continue
		if a == "oel":
			_w_oel = true
		elif a == "matsch":
			_w_matsch = true
		elif a == "boost":
			_w_boost = true
		elif a == "banane":
			_w_banane = 1.0 if dx * sin(car.ang) - dy * cos(car.ang) >= 0 else -1.0
		elif a == "pilz" or a == "huetchen":
			_w_pilz = o


## jump height 0..1 at a position (display)
static func flughoehe(tr: Strecke, x: float, y: float) -> float:
	var h := 0.0
	for o in tr.objekte:
		if o.a != "schanze":
			continue
		var dx: float = x - o.x
		var dy: float = y - o.y
		var lng: float = dx * o.c + dy * o.s
		var quer: float = -dx * o.s + dy * o.c
		if lng > 0 and lng < o.l and absf(quer) < o.r:
			h = maxf(h, sin(PI * lng / o.l))
	return h


static func turbo(car: Wagen, phys: Werte) -> void:
	var fx := cos(car.ang)
	var fy := sin(car.ang)
	var vf := car.vx * fx + car.vy * fy
	var ziel := phys.asphalt.max * BOOST
	if vf < ziel:
		car.vx += (ziel - vf) * fx
		car.vy += (ziel - vf) * fy


## One physics step. inp: bit mask. Returns: impact speed at the barrier (0 = no impact).
static func schritt(car: Wagen, inp: int, phys: Werte, tr: Strecke, dt: float) -> float:
	var mit_obj := not tr.objekte.is_empty()
	if mit_obj:
		_objekt_wirkung(car, tr)
	var P: Belag = phys.grass if car.grass else (phys.schotter if car.belag == 1 else phys.asphalt)
	if mit_obj:
		if _w_matsch:
			P = phys.grass
		if _w_flug != 0.0:
			inp = 0
	var up := (inp & UP) != 0
	var down := (inp & DOWN) != 0
	var hand := (inp & HAND) != 0
	var old_ang := car.ang
	var fx := cos(old_ang)
	var fy := sin(old_ang)
	var rx := -fy
	var ry := fx
	var vf := car.vx * fx + car.vy * fy
	var vs := car.vx * rx + car.vy * ry

	if up:
		if vf < -5:
			vf += P.brake * dt
		else:
			vf += P.acc * dt * maxf(0.0, 1 - vf / P.max)
	if down:
		if vf > 5:
			vf -= P.brake * dt
		else:
			vf -= P.rev * dt * maxf(0.0, 1 + vf / P.max_rev)
	if not up and not down:
		var roll := P.roll * dt
		vf = 0.0 if absf(vf) <= roll else vf - signf(vf) * roll
	if vf > P.max:
		vf -= (vf - P.max) * 3 * dt
	if hand:
		vf -= vf * 0.8 * dt
	if mit_obj:
		if _w_boost:
			vf = maxf(vf, P.max * BOOST)
		if _w_banane != 0.0 and absf(vf) > 80:
			vf -= vf * 3 * dt

	var sp := absf(vf)
	var steer_in := (1 if (inp & RIGHT) else 0) - (1 if (inp & LEFT) else 0)
	var k := minf(1.0, sp / 60) * (1 - 0.3 * minf(1.0, sp / 400))
	var target := steer_in * phys.steer * k * (-1.0 if vf < 0 else 1.0) * (1.25 if hand else 1.0)
	car.ang_vel += (target - car.ang_vel) * minf(1.0, 16 * dt)
	if mit_obj and _w_banane != 0.0 and sp > 80:
		car.ang_vel = 11 * _w_banane
	car.ang += car.ang_vel * dt

	var follow := 0.15 if hand else P.follow
	var grip := 1.6 if hand else P.grip
	if mit_obj and _w_oel:
		follow = 0.1
		grip = 0.4
	if mit_obj and _w_flug != 0.0:
		follow = 0.0
		grip = 0.0
	var a2 := old_ang + (car.ang - old_ang) * follow
	var gx := cos(a2)
	var gy := sin(a2)
	vs *= exp(-grip * dt)
	car.vx = gx * vf - gy * vs
	car.vy = gy * vf + gx * vs

	car.x += car.vx * dt
	car.y += car.vy * dt
	car.v_f = vf
	car.braking = (down and vf > 5) or hand

	var aufprall := 0.0
	if mit_obj and _w_pilz != null:
		var o: Dictionary = _w_pilz
		var dx: float = car.x - o.x
		var dy: float = car.y - o.y
		var d := Strecke.hypot(dx, dy)
		if d == 0.0:
			d = 1.0
		var nx := dx / d
		var ny := dy / d
		car.x = o.x + nx * (o.r + 0.5)
		car.y = o.y + ny * (o.r + 0.5)
		var vn := car.vx * nx + car.vy * ny
		if vn < 0:
			car.vx -= 1.9 * vn * nx
			car.vy -= 1.9 * vn * ny
			aufprall = -vn
	var bande := tr.soft
	var halb := tr.half
	tr.nearest(car.x, car.y)
	if tr.n_dist > bande:
		var nx := (car.x - tr.n_x) / tr.n_dist
		var ny := (car.y - tr.n_y) / tr.n_dist
		car.x = tr.n_x + nx * (bande - 0.5)
		car.y = tr.n_y + ny * (bande - 0.5)
		var vn := car.vx * nx + car.vy * ny
		if vn > 0:
			car.vx -= 1.4 * vn * nx
			car.vy -= 1.4 * vn * ny
			car.vx *= 0.8
			car.vy *= 0.8
			aufprall = vn
		tr.nearest(car.x, car.y)
	car.grass = tr.n_dist > halb + 6
	car.belag = tr.belag_an(tr.n_i)
	return aufprall


static func untergrund(car: Wagen, tr: Strecke) -> void:
	tr.nearest(car.x, car.y)
	car.grass = tr.n_dist > tr.half + 6
	car.belag = tr.belag_an(tr.n_i)


## After the finish (online): the car keeps driving slowly by itself. Returns: bit mask.
static func auslauf(car: Wagen, tr: Strecke) -> int:
	tr.nearest(car.x, car.y)
	var z := tr.frame_at((tr.n_i + 0.5) * tr.step + AUSLAUF_VORAUS)
	var da: float = atan2(z.y - car.y, z.x - car.x) - car.ang
	while da > PI:
		da -= 2 * PI
	while da < -PI:
		da += 2 * PI
	var vf := car.vx * cos(car.ang) + car.vy * sin(car.ang)
	if absf(da) > 2 and vf < 60:
		return DOWN | (LEFT if da > 0 else 0) | (RIGHT if da < 0 else 0)
	return (UP if vf < AUSLAUF_TEMPO else 0) | (DOWN if (vf > 220 and absf(da) > 0.5) else 0) \
		| (LEFT if da < -0.05 else 0) | (RIGHT if da > 0.05 else 0)


## Two cars collide (circle approximation). Returns: strength of the impact.
static func kollision(ca: Wagen, auto_a: Dictionary, cb: Wagen, auto_b: Dictionary) -> float:
	var ra: float = (auto_a.L + auto_a.W) / 4
	var rb: float = (auto_b.L + auto_b.W) / 4
	var dx := cb.x - ca.x
	var dy := cb.y - ca.y
	var d := Strecke.hypot(dx, dy)
	var R := ra + rb
	if d >= R or d < 1e-6:
		return 0.0
	var nx := dx / d
	var ny := dy / d
	var ma: float = MASSE.get(auto_a.id, 1.0)
	var mb: float = MASSE.get(auto_b.id, 1.0)
	var ueber := R - d
	ca.x -= nx * ueber * mb / (ma + mb)
	ca.y -= ny * ueber * mb / (ma + mb)
	cb.x += nx * ueber * ma / (ma + mb)
	cb.y += ny * ueber * ma / (ma + mb)
	var vn := (cb.vx - ca.vx) * nx + (cb.vy - ca.vy) * ny
	if vn >= 0:
		return 0.0
	var j := -(1 + 0.35) * vn / (1 / ma + 1 / mb)
	ca.vx -= j / ma * nx
	ca.vy -= j / ma * ny
	cb.vx += j / mb * nx
	cb.vy += j / mb * ny
	var quer := (cb.vx - ca.vx) * -ny + (cb.vy - ca.vy) * nx
	ca.ang_vel += clampf(quer * 0.004 / ma, -2, 2)
	cb.ang_vel -= clampf(quer * 0.004 / mb, -2, 2)
	return j
