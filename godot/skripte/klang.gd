class_name Klang
extends Node
## Sound as in the browser version: soft engine (triangle + sine, low-pass, 5.5 Hz wobble, adaptation during
## long full throttle), effects (countdown, checkpoint, finish, impact, click) and the siren of the police chase.
## Engine and siren are computed by an AudioStreamGenerator; the effects are pre-computed WAVs.

const RATE := 44100.0
const KLANG := {"blitz": 1.0, "kiesel": 0.86, "pfeil": 1.14, "brocken": 0.74}

var motor_an := true
var effekte_an := true

var _gen: AudioStreamGeneratorPlayback
var _spieler: AudioStreamPlayer
var _fx: Array[AudioStreamPlayer] = []
var _fx_i := 0
var _cache := {}

# engine state (targets are approached smoothly, like setTargetAtTime)
var _f := 40.0
var _f_ziel := 40.0
var _filt := 300.0
var _filt_ziel := 300.0
var _laut := 0.0
var _laut_ziel := 0.0
var _ph1 := 0.0
var _ph2 := 0.0
var _lfo := 0.0
var _tp := 0.0
var _vollgas_seit := 0.0
var _bus_motor := 1.0
var _bus_fx := 1.0
# siren
var _sir_laut := 0.0
var _sir_ziel := 0.0
var _sir_ph := 0.0
var _sir_lfo := 0.0
var _sir_tp := 0.0
var _zeit := 0.0


func _ready() -> void:
	_spieler = AudioStreamPlayer.new()
	var g := AudioStreamGenerator.new()
	g.mix_rate = RATE
	g.buffer_length = 0.12
	_spieler.stream = g
	_spieler.volume_db = linear_to_db(0.6)
	add_child(_spieler)
	_spieler.play()
	_gen = _spieler.get_stream_playback()
	for i in 10:
		var p := AudioStreamPlayer.new()
		p.volume_db = linear_to_db(0.6)
		add_child(p)
		_fx.append(p)


func _process(dt: float) -> void:
	_zeit += dt
	_fuellen()


## like Sound.engine(speed, thr, active, autoId) – once per frame
func motor(speed: float, thr: float, aktiv: bool, auto_id: String) -> void:
	var k: float = KLANG.get(auto_id, 1.0)
	_f_ziel = (40 + speed * 0.22 + thr * 6) * k
	_filt_ziel = 220 + speed * 1.1 + thr * 120
	if thr > 0:
		if _vollgas_seit == 0:
			_vollgas_seit = _zeit
	else:
		_vollgas_seit = 0
	var daempfung := 1.0 - 0.45 * minf(1, maxf(0, _zeit - _vollgas_seit - 3) / 5) if _vollgas_seit else 1.0
	_laut_ziel = (0.022 + 0.016 * thr) * daempfung if aktiv else 0.0


## siren: near 0..1 (0 = off)
func sirene(nah: float) -> void:
	_sir_ziel = 0.006 + 0.022 * nah if nah > 0 else 0.0


func _fuellen() -> void:
	if _gen == null:
		return
	var n := _gen.get_frames_available()
	if n <= 0:
		return
	var dt := 1.0 / RATE
	# time constants like setTargetAtTime: 0.06 s pitch, 0.1 s filter, 0.12 s volume, buses 0.05/0.02 s
	var kf := 1.0 - exp(-dt / 0.06)
	var kfi := 1.0 - exp(-dt / 0.1)
	var kl := 1.0 - exp(-dt / 0.12)
	var kb := 1.0 - exp(-dt / 0.05)
	var ks := 1.0 - exp(-dt / 0.25)
	var bus_m_ziel := 1.0 if motor_an else 0.0
	var bus_f_ziel := 1.0 if effekte_an else 0.0
	var puffer := PackedVector2Array()
	puffer.resize(n)
	for i in n:
		_f += (_f_ziel - _f) * kf
		_filt += (_filt_ziel - _filt) * kfi
		_laut += (_laut_ziel - _laut) * kl
		_bus_motor += (bus_m_ziel - _bus_motor) * kb
		_bus_fx += (bus_f_ziel - _bus_fx) * kb
		_lfo += 5.5 * dt
		var schwank := sin(_lfo * TAU) * 1.2
		var f1 := _f + schwank
		_ph1 = fmod(_ph1 + f1 * dt, 1.0)
		_ph2 = fmod(_ph2 + (f1 * 0.5) * dt, 1.0)
		var dreieck := 4.0 * absf(_ph1 - 0.5) - 1.0
		var roh := dreieck + 0.6 * sin(_ph2 * TAU)
		# low-pass (first order, enough for the soft sound)
		var a := 1.0 - exp(-TAU * _filt * dt)
		_tp += (roh - _tp) * a
		var s := _tp * _laut * _bus_motor
		_sir_laut += (_sir_ziel - _sir_laut) * ks
		if _sir_laut > 0.0001:
			_sir_lfo += 0.42 * dt
			var fs := 800 + 200 * sin(_sir_lfo * TAU)
			_sir_ph = fmod(_sir_ph + fs * dt, 1.0)
			var sd := 4.0 * absf(_sir_ph - 0.5) - 1.0
			_sir_tp += (sd - _sir_tp) * (1.0 - exp(-TAU * 1400 * dt))
			s += _sir_tp * _sir_laut * _bus_fx
		puffer[i] = Vector2(s, s)
	_gen.push_buffer(puffer)


# ---------------------------------------------------------------- effects

## tone like tone(freq, dur, type, vol, delay): exponential attack (10 ms) and release
static func _ton(daten: PackedFloat32Array, f: float, dauer: float, typ: String, laut: float, start: float) -> void:
	var i0 := int(start * RATE)
	var n := int((dauer + 0.05) * RATE)
	if i0 + n > daten.size():
		daten.resize(i0 + n)
	var ph := 0.0
	for i in n:
		var t := i / RATE
		var g := 0.0
		if t < 0.01:
			g = 0.0001 * pow(laut / 0.0001, t / 0.01)
		elif t < dauer:
			g = laut * pow(0.0001 / laut, (t - 0.01) / (dauer - 0.01))
		ph = fmod(ph + f / RATE, 1.0)
		var w := 0.0
		match typ:
			"square":
				w = 1.0 if ph < 0.5 else -1.0
			"triangle":
				w = 4.0 * absf(ph - 0.5) - 1.0
			_:
				w = sin(ph * TAU)
		daten[i0 + i] += w * g


func _wav(name: String, toene: Array) -> AudioStreamWAV:
	if _cache.has(name):
		return _cache[name]
	var d := PackedFloat32Array()
	for t in toene:
		_ton(d, t[0], t[1], t[2], t[3], t[4] if t.size() > 4 else 0.0)
	var b := PackedByteArray()
	b.resize(d.size() * 2)
	for i in d.size():
		b.encode_s16(i * 2, int(clampf(d[i], -1, 1) * 32767))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = int(RATE)
	w.data = b
	_cache[name] = w
	return w


func _spielen(w: AudioStreamWAV) -> void:
	if not effekte_an:
		return
	var p := _fx[_fx_i]
	_fx_i = (_fx_i + 1) % _fx.size()
	p.stream = w
	p.play()


func count() -> void:
	_spielen(_wav("count", [[440, .18, "square", .12]]))


func go() -> void:
	_spielen(_wav("go", [[880, .4, "square", .14]]))


func cp(gut: bool) -> void:
	if gut:
		_spielen(_wav("cp1", [[1175, .1, "sine", .22], [1568, .14, "sine", .18, .08]]))
	else:
		_spielen(_wav("cp0", [[880, .1, "sine", .22], [1175, .14, "sine", .18, .08]]))


func finish(best: bool) -> void:
	var f := [523, 659, 784, 1047] if best else [523, 659, 784]
	var t := []
	for i in f.size():
		t.append([f[i], .22, "triangle", .2, i * .09])
	_spielen(_wav("finish%d" % f.size(), t))


func thud(v: float) -> void:
	var laut := minf(.35, v / 600)
	var stufe := int(laut * 40)
	_spielen(_wav("thud%d" % stufe, [[70, .18, "triangle", maxf(0.001, stufe / 40.0)]]))


func click() -> void:
	_spielen(_wav("click", [[660, .05, "square", .06]]))
