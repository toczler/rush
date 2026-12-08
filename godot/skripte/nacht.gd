extends Node2D
## Night tracks (nacht:true): a dark layer above the world from which lights are "cut out"
## (headlight cones of all cars, glow around the car, street lamps), plus glow (lamps, tail lights,
## cat's eyes). Done as a shader (premultiplied alpha:
## colour = glow, alpha = darkness). Lives in a CanvasLayer that follows the camera (world coordinates).

const MAX_LOCH := 40
const MAX_KEGEL := 16

const SHADER := """
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;
uniform int n_loch = 0;
uniform vec4 loch[40];        // x, y, radius, strength
uniform int n_kegel = 0;
uniform vec4 kegel[16];       // x, y, angle, strength
uniform vec2 kegel_lw[16];    // length, width of the car
uniform int n_glut = 0;
uniform vec4 glut[48];        // x, y, radius, strength
uniform vec3 glut_farbe[48];
varying vec2 welt;

void vertex(){ welt = VERTEX; }

void fragment(){
	float a = 0.9;
	for(int i = 0; i < n_loch; i++){
		float d = distance(welt, loch[i].xy);
		if(d < loch[i].z) a *= 1.0 - loch[i].w * (1.0 - d / loch[i].z);
	}
	for(int i = 0; i < n_kegel; i++){
		vec2 r = welt - kegel[i].xy;
		float c = cos(kegel[i].z), s = sin(kegel[i].z);
		vec2 l = vec2(r.x * c + r.y * s, -r.x * s + r.y * c);
		float L = kegel_lw[i].x, W = kegel_lw[i].y;
		float x0 = L / 2.0 - 2.0, x1 = L / 2.0 + 330.0;
		if(l.x > x0 && l.x < x1){
			float f = (l.x - x0) / (x1 - x0);
			float halb = mix(W / 2.0 - 2.0, 120.0, f);
			if(abs(l.y) < halb){
				float u = (l.x - L / 2.0) / 330.0;
				float st = u < 0.6 ? mix(0.95, 0.55, u / 0.6) : mix(0.55, 0.0, (u - 0.6) / 0.4);
				a *= 1.0 - clamp(st, 0.0, 1.0) * kegel[i].w;
			}
		}
	}
	vec3 g = vec3(0.0);
	for(int i = 0; i < n_glut; i++){
		float d = distance(welt, glut[i].xy);
		if(d < glut[i].z) g += glut_farbe[i] * glut[i].w * (1.0 - d / glut[i].z);
	}
	COLOR = vec4(g, a);
}
"""

var welt
var tr: Strecke
var laternen := []
var augen := PackedVector2Array()
var _mat: ShaderMaterial
var _glanz: Node2D


func _ready() -> void:
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	material = _mat
	_glanz = Node2D.new()
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	m.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	_glanz.material = m
	_glanz.z_index = 11
	_glanz.draw.connect(_glanz_zeichnen)
	get_parent().add_child.call_deferred(_glanz)


func setzen(strecke: Strecke) -> void:
	tr = strecke
	laternen.clear()
	augen.clear()
	visible = tr.nacht
	if _glanz:
		_glanz.visible = tr.nacht
	if not tr.nacht:
		return
	var halb := tr.half
	var bande := tr.soft
	var d := 0.0
	var k := 0
	while d < tr.total:
		var f := tr.frame_at(d)
		var seite := 1.0 if k % 2 else -1.0
		var a := halb + 34
		laternen.append(Vector2(f.x + f.nx * a * seite, f.y + f.ny * a * seite))
		d += 420
		k += 1
	d = 0.0
	while d < tr.total:
		var f := tr.frame_at(d)
		for seite in [-1.0, 1.0]:
			augen.append(Vector2(f.x + f.nx * (bande - 6) * seite, f.y + f.ny * (bande - 6) * seite))
		d += 80


func _sicht() -> Rect2:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var z: Vector2 = welt.main.kamera.zoom
	var m: Vector2 = welt.main.kamera.position
	var h := vp / z / 2
	return Rect2(m - h, h * 2)


func _draw() -> void:
	if tr == null or not tr.nacht:
		return
	var sicht := _sicht()
	var weit := sicht.grow(220)
	var loch := []
	var glut := []
	var glut_f := []
	for l in laternen:
		if weit.has_point(l) and loch.size() < MAX_LOCH - MAX_KEGEL:
			loch.append(Vector4(l.x, l.y, 190, 0.8))
			if glut.size() < 40:
				glut.append(Vector4(l.x, l.y, 150, 0.16))
				glut_f.append(Vector3(1.0, 200 / 255.0, 120 / 255.0))
	var kegel := []
	var kegel_lw := []
	for c in welt.lichter:
		var k := minf(1.0, c.alpha + 0.3)
		if loch.size() < MAX_LOCH:
			loch.append(Vector4(c.x, c.y, 55, 0.55 * k))
		if kegel.size() < MAX_KEGEL:
			kegel.append(Vector4(c.x, c.y, c.ang, k))
			kegel_lw.append(Vector2(c.L, c.W))
		if glut.size() < 48:
			var hx: float = c.x - cos(c.ang) * c.L / 2
			var hy: float = c.y - sin(c.ang) * c.L / 2
			glut.append(Vector4(hx, hy, 34.0 if c.braking else 20.0, (0.5 if c.braking else 0.25) * c.alpha))
			glut_f.append(Vector3(1.0, 40 / 255.0, 40 / 255.0))
	_mat.set_shader_parameter("n_loch", loch.size())
	_mat.set_shader_parameter("loch", _auffuellen(loch, MAX_LOCH, Vector4.ZERO))
	_mat.set_shader_parameter("n_kegel", kegel.size())
	_mat.set_shader_parameter("kegel", _auffuellen(kegel, MAX_KEGEL, Vector4.ZERO))
	_mat.set_shader_parameter("kegel_lw", _auffuellen(kegel_lw, MAX_KEGEL, Vector2.ZERO))
	_mat.set_shader_parameter("n_glut", glut.size())
	_mat.set_shader_parameter("glut", _auffuellen(glut, 48, Vector4.ZERO))
	_mat.set_shader_parameter("glut_farbe", _auffuellen(glut_f, 48, Vector3.ZERO))
	draw_rect(sicht.grow(4), Color.WHITE)
	_glanz.queue_redraw()


static func _auffuellen(a: Array, n: int, leer) -> Array:
	var b := a.duplicate()
	while b.size() < n:
		b.append(leer)
	return b


func _glanz_zeichnen() -> void:
	if tr == null or not tr.nacht:
		return
	var sicht := _sicht().grow(30)
	for l in laternen:
		if sicht.has_point(l):
			_glanz.draw_circle(l, 4, Color("fff3c4"))
	var ich = welt.lichter[-1] if not welt.lichter.is_empty() else null
	for a in augen:
		if sicht.has_point(a):
			var nah := maxf(0.0, 1 - Vector2(a.x - ich.x, a.y - ich.y).length() / 320) if ich else 0.0
			_glanz.draw_circle(a, 2.6, Color(1, 190 / 255.0, 60 / 255.0, 0.25 + 0.75 * nah))
