class_name Sprache
extends RefCounted
## Texts in German/English (daten/sprache.json, generated from the browser version).

static var lang := "de"
static var _texte := {}


static func laden() -> void:
	if not _texte.is_empty():
		return
	var f := FileAccess.open("res://daten/sprache.json", FileAccess.READ)
	_texte = JSON.parse_string(f.get_as_text())


static func t(k: String, werte = null) -> String:
	laden()
	var s = _texte[lang].get(k, _texte.de.get(k, k))
	s = str(s)
	if werte is Dictionary:
		for w in werte:
			var v = werte[w]
			if v is float and v == floorf(v) and absf(v) < 1e15:
				v = int(v)
			s = s.replace("{%s}" % w, str(v))
	return s


static func hat(k: String) -> bool:
	laden()
	return _texte[lang].has(k)


static func grund(g) -> String:
	return t("grund." + str(g).trim_prefix("runde_"))


## error message from a server response ({fehler, text}) or null (= unreachable)
static func fehler(j) -> String:
	if not j is Dictionary or j.get("offline", false):
		return t("err.offline")
	var f := str(j.get("fehler", ""))
	if f.begins_with("runde_"):
		return t("err.runde", {"grund": grund(f)})
	if f.begins_with("mp_"):
		return t("err.mp", {"grund": grund(f.substr(3))})
	if hat("err." + f):
		return t("err." + f)
	if lang == "de" and j.get("text", "") != "":
		return str(j.text)
	return t("err.allgemein")
