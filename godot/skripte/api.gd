class_name Api
extends Node
## Speaks the HTTP API of the browser version's server (api/…); no server is included in this repository.
## The session lives in the cookie "rush_sitzung"; Godot has no cookie store, so we keep it ourselves
## (Speicher, key "sitzung"). Requests that change data need the header "X-Rush: 1", as in the browser.
## Returns the response as a Dictionary, or null if the server cannot be reached.

const STANDARD := ""   # no server by default: the game runs offline
const COOKIE := "rush_sitzung"

var ok = null          # null = unknown, true/false after the first attempt


static func basis() -> String:
	var b := str(Speicher.wert("server", STANDARD)).strip_edges()
	if b != "" and not b.ends_with("/"):
		b += "/"
	return b


func aktiv() -> bool:
	return basis() != ""


func holen(pfad: String):
	return await _anfrage(pfad, null)


func senden(pfad: String, daten: Dictionary):
	return await _anfrage(pfad, daten)


func _anfrage(pfad: String, daten):
	if not aktiv():
		ok = false
		return null
	var h := HTTPRequest.new()
	h.timeout = 12.0
	h.accept_gzip = true
	add_child(h)
	var kopf := PackedStringArray(["User-Agent: Rush-Godot/1"])
	var sitzung := str(Speicher.wert("sitzung", ""))
	if sitzung != "":
		kopf.append("Cookie: %s=%s" % [COOKIE, sitzung])
	var err: int
	if daten == null:
		kopf.append("Cache-Control: no-store")
		err = h.request(basis() + "api/" + pfad, kopf)
	else:
		kopf.append("Content-Type: application/json")
		kopf.append("X-Rush: 1")
		err = h.request(basis() + "api/" + pfad, kopf, HTTPClient.METHOD_POST, JSON.stringify(daten))
	if err != OK:
		h.queue_free()
		ok = false
		return null
	var r: Array = await h.request_completed
	h.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS:
		ok = false
		return null
	_cookie_merken(r[2])
	var j = JSON.parse_string((r[3] as PackedByteArray).get_string_from_utf8())
	if not j is Dictionary:
		ok = false
		return null
	ok = true
	return j


func _cookie_merken(kopf: PackedStringArray) -> void:
	for z in kopf:
		if not z.to_lower().begins_with("set-cookie:"):
			continue
		var wert := z.substr(z.find(":") + 1).strip_edges()
		var teil := wert.split(";")[0]
		var gleich := teil.find("=")
		if gleich < 0 or teil.substr(0, gleich).strip_edges() != COOKIE:
			continue
		var v := teil.substr(gleich + 1).strip_edges()
		var abgelaufen := v == "" or v == "deleted" or wert.to_lower().contains("max-age=0")
		Speicher.setzen("sitzung", "" if abgelaufen else v)
