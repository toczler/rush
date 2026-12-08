class_name Spuren
extends Node2D
## Skid marks: stay on the ground as in the browser (painted into the track image there). In chunks of 1500 strokes,
## so only the newest chunk is redrawn.

const FARBE := Color(12 / 255.0, 12 / 255.0, 14 / 255.0, 0.3)
const STUECK := 1500
const MAX_STUECKE := 40

var _stuecke: Array[Node2D] = []


class Stueck:
	extends Node2D
	var punkte := PackedVector2Array()

	func _draw() -> void:
		if punkte.size() >= 2:
			draw_multiline(punkte, Spuren.FARBE, 3.0)


func leeren() -> void:
	for s in _stuecke:
		s.queue_free()
	_stuecke.clear()


func strich(a: Vector2, b: Vector2) -> void:
	if _stuecke.is_empty() or _stuecke[-1].punkte.size() >= STUECK * 2:
		var s := Stueck.new()
		add_child(s)
		_stuecke.append(s)
		if _stuecke.size() > MAX_STUECKE:
			_stuecke.pop_front().queue_free()
	var st: Stueck = _stuecke[-1]
	st.punkte.append(a)
	st.punkte.append(b)
	st.queue_redraw()
