extends Node2D
## Landscape outside the track image: a rectangle around the camera with the ground pattern (world coordinates).

var main


func _ready() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if main.track == null:
		return
	var tex := Texturen.boden(main.track.land)
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var z: Vector2 = main.kamera.zoom
	var mitte: Vector2 = main.kamera.position
	var halb := vp / z / 2 + Vector2(64, 64)
	var r := Rect2(mitte - halb, halb * 2)
	var g := float(tex.get_width())
	var pts := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var uv := PackedVector2Array()
	for p in pts:
		uv.append(p / g)
	draw_colored_polygon(pts, Color.WHITE, uv, tex)
