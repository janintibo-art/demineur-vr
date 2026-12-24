class_name SaveData
extends RefCounted
## Fichiers sauvegardes sur l'appareil (dossier user:// de Godot).

const SETTINGS := "user://reglages.json"
const GAME := "user://partie.json"
const SCORES := "user://scores.json"
const MAX_SCORES := 10


static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var data = JSON.parse_string(f.get_as_text())
	if data is Dictionary:
		return data
	return {}


static func _write(path: String, data: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))


static func load_settings() -> Dictionary:
	var d := _read(SETTINGS)
	return {
		"difficulte": int(d.get("difficulte", 1)),
		"decor": int(d.get("decor", 0)),
		"musique": bool(d.get("musique", true)),
		"deplacement": str(d.get("deplacement", "fluide")),
		"assis": bool(d.get("assis", false)),
		"vignette": bool(d.get("vignette", true)),
		"mode": str(d.get("mode", "classique")),
	}


static func save_settings(d: Dictionary) -> void:
	_write(SETTINGS, d)


static func has_game() -> bool:
	return FileAccess.file_exists(GAME)


static func load_game() -> Dictionary:
	return _read(GAME)


static func save_game(d: Dictionary) -> void:
	_write(GAME, d)


static func delete_game() -> void:
	if FileAccess.file_exists(GAME):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GAME))


const MAZE := "user://labyrinthe.json"


static func has_maze() -> bool:
	return FileAccess.file_exists(MAZE)


static func load_maze() -> Dictionary:
	return _read(MAZE)


static func save_maze(d: Dictionary) -> void:
	_write(MAZE, d)


static func delete_maze() -> void:
	if FileAccess.file_exists(MAZE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(MAZE))


const CUBE := "user://cube.json"


static func has_cube() -> bool:
	return FileAccess.file_exists(CUBE)


static func load_cube() -> Dictionary:
	return _read(CUBE)


static func save_cube(d: Dictionary) -> void:
	_write(CUBE, d)


static func delete_cube() -> void:
	if FileAccess.file_exists(CUBE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CUBE))


static func load_scores() -> Dictionary:
	return _read(SCORES)


## Ajoute un resultat. Renvoie le rang (1 = record) si c'est une victoire classee, sinon 0.
static func add_result(key: String, won: bool, seconds: float) -> int:
	var all := load_scores()
	var entry: Dictionary = all.get(key, {"parties": 0, "victoires": 0, "temps": []})
	entry["parties"] = int(entry.get("parties", 0)) + 1
	var rank := 0
	if won:
		entry["victoires"] = int(entry.get("victoires", 0)) + 1
		var times: Array = entry.get("temps", [])
		var date := Time.get_date_string_from_system()
		times.append({"s": snappedf(seconds, 0.1), "date": date})
		times.sort_custom(func(a, b) -> bool: return float(a["s"]) < float(b["s"]))
		for i in times.size():
			if times[i]["date"] == date and absf(float(times[i]["s"]) - snappedf(seconds, 0.1)) < 0.01:
				rank = i + 1
				break
		if times.size() > MAX_SCORES:
			times.resize(MAX_SCORES)
		if rank > MAX_SCORES:
			rank = 0
		entry["temps"] = times
	all[key] = entry
	_write(SCORES, all)
	return rank


## key : "1" pour le classique Moyen, "laby_1" pour le labyrinthe Moyen.
static func scores_text(key: String, title: String) -> String:
	var all := load_scores()
	var entry: Dictionary = all.get(key, {})
	var lines: Array[String] = ["MEILLEURS TEMPS", title, ""]
	var times: Array = entry.get("temps", [])
	if times.is_empty():
		lines.append("Aucune victoire")
		lines.append("pour l'instant.")
	else:
		for i in mini(times.size(), 7):
			var s := float(times[i]["s"])
			var date: String = str(times[i]["date"])
			var short := date.substr(8, 2) + "/" + date.substr(5, 2) if date.length() >= 10 else date
			lines.append("%d.  %s   %s" % [i + 1, format_time(s), short])
	lines.append("")
	lines.append("Victoires : %d / %d" % [int(entry.get("victoires", 0)), int(entry.get("parties", 0))])
	return "\n".join(lines)


static func format_time(s: float) -> String:
	var t := int(s)
	return "%02d:%02d" % [t / 60, t % 60]
