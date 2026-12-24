extends Node3D
## Point d'entree : lance la VR si un casque est la, sinon le mode bureau.
## Option de lancement "-- --capture=DOSSIER" : prend des captures d'ecran
## automatiques puis quitte (sert a montrer le jeu a chaque mise a jour).

var board: Board
var decor: Decor
var maze: Maze
var cube: CubeRoom
var player: Player
var menu: Menu3D
var panel: Label3D
var help: Label3D
var hud_label: Label
var _panel_root: Node3D
var xr_mode := false
var settings: Dictionary = {}
var _theme := -1
var _decor_size := Vector2.ZERO
var _message := ""
var _fireworks_left := 0
var _rng := RandomNumberGenerator.new()
var _capture_dir := ""
var _menu_after_end: SceneTreeTimer


func _ready() -> void:
	_rng.randomize()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--capture="):
			_capture_dir = a.substr(10)

	var xr := XRServer.find_interface("OpenXR")
	if _capture_dir == "" and xr != null and xr.is_initialized():
		xr_mode = true
		get_viewport().use_xr = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

	settings = SaveData.load_settings()
	Music.set_enabled(bool(settings["musique"]) and _capture_dir == "")

	board = Board.new()
	add_child(board)
	player = Player.new()
	add_child(player)
	player.setup(board, xr_mode)
	player.apply_options(settings)
	player.restart_requested.connect(_new_game)
	player.menu_requested.connect(_toggle_menu)
	player.tool_changed.connect(func(_n: String) -> void: _refresh())
	board.changed.connect(_on_board_changed)
	board.game_lost.connect(_on_lost)
	board.game_won.connect(_on_won)

	menu = Menu3D.new()
	add_child(menu)
	menu.visible = false
	menu.pressed.connect(_on_menu)
	player.menu = menu

	_build_panels()
	if not xr_mode:
		_build_desktop_hud()

	_apply_difficulty(int(settings["difficulte"]))
	_set_theme(int(settings["decor"]))
	board.reset()
	player.place_start()
	_layout_panels()
	_refresh()

	if _capture_dir != "":
		_run_capture()
	else:
		_open_menu()


func _process(delta: float) -> void:
	_flash_left = maxf(0.0, _flash_left - delta)
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_save_game()


# ---------------------------------------------------------------- Partie

func _apply_difficulty(i: int) -> void:
	var d := Themes.difficulty(i)
	board.configure(int(d["w"]), int(d["h"]), int(d["mines"]))


func _is_maze() -> bool:
	return settings.get("mode", "classique") == "labyrinthe"


func _is_cube() -> bool:
	return settings.get("mode", "classique") == "cube"


func _set_theme(i: int) -> void:
	var size := Vector2(board.size_x(), board.size_z()) * 0.5
	if maze:
		size = maze.half_size() + Vector2(1.0, 1.0)
	elif cube:
		size = Vector2.ONE * (cube.inner_half() + 1.0)
	if i == _theme and size == _decor_size and decor != null:
		return
	_theme = i
	_decor_size = size
	if decor:
		decor.queue_free()
	decor = Decor.new()
	decor.setup(i, size)
	add_child(decor)
	move_child(decor, 0)
	board.set_vein_color(Themes.theme(i)["veins"])
	if cube:
		# Dans la piece fermee : pas de pluie a travers le plafond
		decor.weather.disable()
		cube.board.set_vein_color(Themes.theme(i)["veins"])
	Music.play_theme(i)


func _new_game() -> void:
	_message = ""
	_fireworks_left = 0
	if maze:
		maze.queue_free()
		maze = null
		player.maze = null
	if cube:
		cube.queue_free()
		cube = null
		player.set_cube(null)
	if _is_maze():
		_new_maze()
		return
	if _is_cube():
		_new_cube()
		return
	board.visible = true
	_panel_root.visible = true
	help.visible = true
	SaveData.delete_game()
	settings["difficulte"] = mini(int(settings["difficulte"]), Themes.DIFFICULTIES.size() - 1)
	_apply_difficulty(int(settings["difficulte"]))
	_set_theme(int(settings["decor"]))
	board.reset()
	player.reset_highlight()
	player.place_start()
	_layout_panels()
	_close_menu()
	_refresh()


func _new_maze(resume: Dictionary = {}) -> void:
	board.visible = false
	board.set_paused(true)
	_panel_root.visible = false
	help.visible = false
	if resume.is_empty():
		SaveData.delete_maze()
	maze = Maze.new()
	maze.setup(int(settings["difficulte"]), int(settings["decor"]))
	maze.seed_value = int(resume.get("graine", 0))
	add_child(maze)
	if not resume.is_empty():
		maze.import_state(resume)
	player.maze = maze
	maze.gate_opened.connect(func(o: int, t: int) -> void:
		_flash("Porte ouverte ! %d / %d" % [o, t], 3.0)
		Fx.confetti(self, player.head_position() + player.forward_flat() * 2.5 + Vector3(0, 1.5, 0), 120, 1.5)
		_save_game())
	maze.gate_exploded.connect(func() -> void:
		_flash("BOUM ! +%d secondes\nLe mur se reconstruit..." % int(maze.penalty_per_mine), 3.5))
	maze.bonus_taken.connect(_on_bonus_taken)
	maze.bonus_used.connect(_on_bonus_used)
	maze.finished.connect(_on_maze_finished)
	_theme = -1
	_set_theme(int(settings["decor"]))
	player.reset_highlight()
	player.place_start()
	_close_menu()
	if resume.is_empty():
		_flash("Trouve la SORTIE !\nCasse les murs-demineurs pour passer.", 5.0)
	else:
		_flash("Labyrinthe repris !\nMurs ouverts : %d / %d" % [maze.opened, maze.total_gates], 4.0)


func _new_cube(resume: Dictionary = {}) -> void:
	board.visible = false
	board.set_paused(true)
	_panel_root.visible = false
	help.visible = false
	if resume.is_empty():
		SaveData.delete_cube()
	settings["difficulte"] = mini(int(settings["difficulte"]), CubeRoom.SIZES.size() - 1)
	cube = CubeRoom.new()
	cube.setup(int(settings["difficulte"]), int(settings["decor"]))
	add_child(cube)
	if not resume.is_empty():
		cube.import_state(resume.get("plateau", {}))
	player.set_cube(cube)
	cube.board.changed.connect(_on_cube_changed)
	cube.board.game_lost.connect(_on_cube_lost)
	cube.board.game_won.connect(_on_cube_won)
	_theme = -1
	_set_theme(int(settings["decor"]))
	player.reset_highlight()
	player.place_start()
	_close_menu()
	if resume.is_empty():
		var tip := "Gachette du rayon : casser de loin." if xr_mode else "Vise et clique, meme au plafond."
		_flash("Le sol, les murs et le plafond\nsont un seul demineur !\n" + tip, 6.0)
	else:
		_flash("Cube repris !", 3.0)


func _resume_cube() -> void:
	var d := SaveData.load_cube()
	if d.is_empty():
		return
	settings["mode"] = "cube"
	settings["difficulte"] = int(d.get("difficulte", 1))
	settings["decor"] = int(d.get("decor", 0))
	SaveData.save_settings(settings)
	_message = ""
	_fireworks_left = 0
	if cube:
		cube.queue_free()
		cube = null
	_new_cube(d)


func _on_cube_changed() -> void:
	if cube and cube.board.state == Board.State.PLAYING:
		_save_game()


func _on_cube_lost(_pos: Vector3) -> void:
	SaveData.delete_cube()
	SaveData.add_result("cube_%d" % int(settings["difficulte"]), false, cube.board.elapsed())
	_flash("BOUM !\nLe cube a saute.\nA ou X : rejouer", 8.0)
	_menu_later(6.0)


func _on_cube_won() -> void:
	SaveData.delete_cube()
	var t := cube.board.elapsed()
	var rank := SaveData.add_result("cube_%d" % int(settings["difficulte"]), true, t)
	_flash("CUBE NETTOYE !\nTemps : %s%s" % [SaveData.format_time(t), "\nNOUVEAU RECORD !" if rank == 1 else ""], 8.0)
	_victory_show("CUBE RESOLU !", rank == 1)
	_menu_later(9.0)


func _resume_maze() -> void:
	var d := SaveData.load_maze()
	if d.is_empty():
		return
	settings["mode"] = "labyrinthe"
	settings["difficulte"] = int(d.get("difficulte", 1))
	settings["decor"] = int(d.get("decor", 0))
	SaveData.save_settings(settings)
	_message = ""
	_fireworks_left = 0
	if maze:
		maze.queue_free()
		maze = null
		player.maze = null
	_new_maze(d)


func _on_bonus_taken(kind: String) -> void:
	var txt := {
		"detecteur": "Bonus : DETECTEUR !\nSur le prochain mur, 3 mines\nseront marquees d'un drapeau.",
		"bouclier": "Bonus : BOUCLIER !\nLa prochaine mine qui saute\nne coute pas de temps.",
		"dynamite": "Bonus : DYNAMITE !\nLe prochain mur que tu frappes\ns'ouvre tout seul.",
	}
	_flash(txt.get(kind, "Bonus !"), 5.0)
	_save_game()


func _on_bonus_used(kind: String) -> void:
	var txt := {
		"detecteur": "Detecteur : 3 mines reperees !",
		"bouclier": "Le bouclier t'a protege !\nPas de penalite.",
		"dynamite": "BOUM ! La dynamite\nouvre le mur !",
	}
	_flash(txt.get(kind, ""), 4.0)


var _flash_text := ""
var _flash_left := 0.0


## Message temporaire (labyrinthe), affiche sur le poignet et a l'ecran.
func _flash(text: String, sec: float) -> void:
	_flash_text = text
	_flash_left = sec


func _on_maze_finished() -> void:
	SaveData.delete_maze()
	var t := maze.elapsed()
	var rank := SaveData.add_result("laby_%d" % int(settings["difficulte"]), true, t)
	var rec := ""
	if rank == 1:
		rec = "\nNOUVEAU RECORD !"
	_flash("SORTIE ATTEINTE !\nTemps : %s%s" % [SaveData.format_time(t), rec], 8.0)
	Sfx.play("victoire", player.head_position(), 4.0)
	_victory_show("SORTIE !", rank == 1)
	_menu_later(8.0)


func _resume_saved() -> void:
	var d := SaveData.load_game()
	if d.is_empty():
		return
	settings["difficulte"] = int(d.get("difficulte", 1))
	settings["decor"] = int(d.get("decor", 0))
	SaveData.save_settings(settings)
	_apply_difficulty(int(settings["difficulte"]))
	_set_theme(int(settings["decor"]))
	_message = ""
	if not board.import_state(d.get("plateau", {})):
		board.reset()
	player.reset_highlight()
	player.place_start()
	_layout_panels()
	_close_menu()


func _save_game() -> void:
	if cube != null:
		if cube.board.state == Board.State.PLAYING and _capture_dir == "":
			SaveData.save_cube({"difficulte": settings["difficulte"], "decor": settings["decor"], "plateau": cube.export_state()})
		return
	if maze != null:
		if not maze.done and _capture_dir == "":
			var d := maze.export_state(player.head_position())
			d["difficulte"] = settings["difficulte"]
			d["decor"] = settings["decor"]
			SaveData.save_maze(d)
		return
	if board == null or board.state != Board.State.PLAYING:
		return
	SaveData.save_game({
		"difficulte": settings["difficulte"],
		"decor": _theme,
		"plateau": board.export_state(),
	})


func _on_board_changed() -> void:
	if board.state == Board.State.PLAYING:
		_save_game()
	_refresh()


func _on_lost(_pos: Vector3) -> void:
	SaveData.delete_game()
	SaveData.add_result(str(int(settings["difficulte"])), false, board.elapsed())
	_message = "BOUM !\nUne mine a saute.\n" + ("A ou X pour rejouer" if xr_mode else "R pour rejouer")
	if xr_mode:
		player.left.trigger_haptic_pulse("haptic", 0.0, 1.0, 0.8, 0.0)
		player.right.trigger_haptic_pulse("haptic", 0.0, 1.0, 0.8, 0.0)
	_menu_later(5.0)


func _on_won() -> void:
	SaveData.delete_game()
	var t := board.elapsed()
	var rank := SaveData.add_result(str(int(settings["difficulte"])), true, t)
	var rec := ""
	if rank == 1:
		rec = "\nNOUVEAU RECORD !"
	elif rank > 0:
		rec = "\n%de meilleur temps" % rank
	_message = "BRAVO !\nPlateau nettoye en %s%s" % [SaveData.format_time(t), rec]
	_victory_show("VICTOIRE !", rank == 1)
	_menu_later(7.0)


func _menu_later(sec: float) -> void:
	if _capture_dir != "":
		return
	_menu_after_end = get_tree().create_timer(sec)
	_menu_after_end.timeout.connect(func() -> void:
		if (board.is_over() or (maze != null and maze.done) or (cube != null and cube.board.is_over())) and not menu.visible:
			_open_menu())


## Grand spectacle de victoire : titre geant, confettis, feux d'artifice et bouquet final.
func _victory_show(title: String, record: bool) -> void:
	var head := player.head_position()
	var fwd := player.forward_flat()
	var label := Label3D.new()
	label.text = title + ("\nRECORD !" if record else "")
	label.font_size = 160
	label.pixel_size = 0.01
	label.outline_size = 28
	label.outline_modulate = Color(0.35, 0.12, 0.0)
	label.modulate = Color(1.0, 0.78, 0.15)
	label.shaded = false
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	add_child(label)
	label.global_position = head + fwd * (minf(6.0, cube.inner_half()) if cube else 6.0) + Vector3(0, 1.2, 0)
	if cube:
		label.pixel_size = 0.004
	label.scale = Vector3.ONE * 0.01
	var tw := label.create_tween()
	tw.tween_property(label, "scale", Vector3.ONE * 1.25, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(label, "scale", Vector3.ONE, 0.25)
	tw.tween_property(label, "global_position:y", label.global_position.y + 1.0, 5.0).set_trans(Tween.TRANS_SINE)
	tw.parallel().tween_property(label, "modulate", Color(1.0, 0.45, 0.85), 2.5)
	tw.tween_property(label, "modulate:a", 0.0, 1.0)
	tw.tween_callback(label.queue_free)
	# Confettis autour du joueur, en trois vagues
	for k in 3:
		var t := get_tree().create_timer(0.1 + k * 0.9)
		t.timeout.connect(func() -> void:
			Fx.confetti(self, player.head_position() + Vector3(0, 3.0, 0) + player.forward_flat() * 2.0, 260, 3.5))
	_fireworks_left = 30 if record else 22
	_launch_firework()
	# Bouquet final : plusieurs fusees en meme temps
	get_tree().create_timer(9.0).timeout.connect(func() -> void:
		for k in 7:
			var colors := [Color(1, 0.3, 0.3), Color(0.3, 1, 0.5), Color(0.4, 0.6, 1), Color(1, 0.85, 0.3), Color(1, 0.4, 1)]
			var p := player.head_position() + player.forward_flat() * 14.0 + Vector3(_rng.randf_range(-14, 14), _rng.randf_range(10, 18), _rng.randf_range(-6, 6))
			Fx.firework(self, p, colors[k % colors.size()])
			Sfx.play("feu_artifice", p, 6.0, _rng.randf_range(0.7, 1.0)))


func _launch_firework() -> void:
	if _fireworks_left <= 0:
		return
	_fireworks_left -= 1
	var colors := [Color(1, 0.3, 0.3), Color(0.3, 1, 0.5), Color(0.4, 0.6, 1), Color(1, 0.85, 0.3), Color(1, 0.4, 1)]
	var hx := board.size_x() * 0.5
	var pos := Vector3(_rng.randf_range(-hx, hx), _rng.randf_range(10, 18), _rng.randf_range(-board.size_z() * 0.5 - 6.0, -4.0))
	if maze:
		pos = player.head_position() + Vector3(_rng.randf_range(-12, 12), _rng.randf_range(9, 16), _rng.randf_range(-12, 12))
	elif cube:
		var ch := cube.inner_half() - 1.0
		pos = Vector3(_rng.randf_range(-ch, ch), _rng.randf_range(2.5, cube.inner_half() * 2.0 - 1.5), _rng.randf_range(-ch, ch))
	Fx.firework(self, pos, colors[_rng.randi_range(0, colors.size() - 1)])
	Sfx.play("feu_artifice", pos, 4.0, _rng.randf_range(0.8, 1.2))
	get_tree().create_timer(_rng.randf_range(0.3, 0.7)).timeout.connect(_launch_firework)


# ---------------------------------------------------------------- Menu

func _toggle_menu() -> void:
	if menu.visible:
		_close_menu()
	else:
		_open_menu()


func _open_menu() -> void:
	if cube:
		cube.board.set_paused(true)
	elif maze == null:
		board.set_paused(true)
	_save_game()
	_build_menu()
	if not xr_mode:
		player.look_level()
	menu.show_in_front(player.head_position(), player.forward_flat())


func _close_menu() -> void:
	menu.visible = false
	if cube:
		cube.board.set_paused(false)
	elif maze == null:
		board.set_paused(false)


func _build_menu() -> void:
	menu.clear()
	menu.add_label("DEMINEUR GEANT", Vector2(0, 0.87), 72)
	var lab := _is_maze()
	var cub := _is_cube()
	menu.add_button("mode_classique", "Classique", Vector2(-0.64, 0.71), Vector2(0.6, 0.13), "selected" if not lab and not cub else "normal", 34)
	menu.add_button("mode_labyrinthe", "Labyrinthe", Vector2(0.0, 0.71), Vector2(0.6, 0.13), "selected" if lab else "normal", 34)
	menu.add_button("mode_cube", "Cube", Vector2(0.64, 0.71), Vector2(0.6, 0.13), "selected" if cub else "normal", 34)
	menu.add_label("Difficulte", Vector2(0, 0.57), 40, Color(0.8, 0.8, 0.9))
	var xs := [-0.72, -0.24, 0.24, 0.72]
	if lab:
		# 5 niveaux en labyrinthe (avec le Geant)
		var xs5 := [-0.76, -0.38, 0.0, 0.38, 0.76]
		for i in Maze.SIZES.size():
			var ms: Dictionary = Maze.SIZES[i]
			var txt5 := "%s %dx%d\n%d murs" % [ms["nom"], ms["n"], ms["n"], int(ms["portes"]) + int(ms.get("leurres", 0))]
			menu.add_button("diff_%d" % i, txt5, Vector2(xs5[i], 0.43), Vector2(0.37, 0.17), "selected" if i == int(settings["difficulte"]) else "normal", 26)
	elif cub:
		for i in CubeRoom.SIZES.size():
			var cs: Dictionary = CubeRoom.SIZES[i]
			var txtc := "%s\n%d mines" % [cs["nom"], cs["mines"]]
			menu.add_button("diff_%d" % i, txtc, Vector2(xs[i], 0.43), Vector2(0.46, 0.17), "selected" if i == int(settings["difficulte"]) else "normal", 30)
	else:
		for i in Themes.DIFFICULTIES.size():
			var d: Dictionary = Themes.DIFFICULTIES[i]
			var txt := "%s %dx%d\n%d mines" % [d["nom"], d["w"], d["h"], d["mines"]]
			menu.add_button("diff_%d" % i, txt, Vector2(xs[i], 0.43), Vector2(0.46, 0.17), "selected" if i == int(settings["difficulte"]) else "normal", 30)
	menu.add_label("Decor", Vector2(0, 0.27), 40, Color(0.8, 0.8, 0.9))
	for i in Themes.LIST.size():
		var t: Dictionary = Themes.LIST[i]
		menu.add_button("decor_%d" % i, t["court"], Vector2(xs[i], 0.15), Vector2(0.46, 0.13), "selected" if i == _theme else "normal", 34)
	menu.add_button("new", "Nouvelle partie", Vector2(-0.48, -0.06), Vector2(0.9, 0.17))
	var in_game := board.state == Board.State.PLAYING and maze == null and cube == null
	if cube != null and cube.board.state == Board.State.PLAYING:
		menu.add_button("close", "Continuer le cube", Vector2(0.48, -0.06), Vector2(0.9, 0.17), "normal", 34)
	elif maze != null and not maze.done:
		menu.add_button("close", "Continuer le labyrinthe", Vector2(0.48, -0.06), Vector2(0.9, 0.17), "normal", 34)
	elif in_game:
		menu.add_button("close", "Continuer la partie", Vector2(0.48, -0.06), Vector2(0.9, 0.17), "normal", 34)
	elif SaveData.has_cube() and cub and cube == null:
		menu.add_button("resume_cube", "Reprendre le cube", Vector2(0.48, -0.06), Vector2(0.9, 0.17), "normal", 34)
	elif SaveData.has_game() and not lab and not cub:
		menu.add_button("resume", "Reprendre la sauvegarde", Vector2(0.48, -0.06), Vector2(0.9, 0.17), "normal", 34)
	elif SaveData.has_maze() and lab:
		menu.add_button("resume_maze", "Reprendre le labyrinthe", Vector2(0.48, -0.06), Vector2(0.9, 0.17), "normal", 34)
	else:
		menu.add_button("close", "Fermer le menu", Vector2(0.48, -0.06), Vector2(0.9, 0.17), "normal", 34)
	menu.add_label("Options", Vector2(0, -0.22), 40, Color(0.8, 0.8, 0.9))
	var ox := [-0.64, 0.0, 0.64]
	menu.add_button("opt_move", "Deplacement :\n%s" % ("teleportation" if settings["deplacement"] == "teleport" else "fluide"), Vector2(ox[0], -0.35), Vector2(0.6, 0.17), "normal", 30)
	menu.add_button("opt_seat", "Position :\n%s" % ("assis" if settings["assis"] else "debout"), Vector2(ox[1], -0.35), Vector2(0.6, 0.17), "normal", 30)
	menu.add_button("opt_vig", "Anti-nausee :\n%s" % ("oui" if settings["vignette"] else "non"), Vector2(ox[2], -0.35), Vector2(0.6, 0.17), "normal", 30)
	menu.add_button("music", "Musique : %s" % ("oui" if settings["musique"] else "non"), Vector2(-0.48, -0.56), Vector2(0.9, 0.14))
	menu.add_button("quit", "Quitter le jeu", Vector2(0.48, -0.56), Vector2(0.9, 0.14))
	var hint := "Gachette gauche : choisir   |   Menu : ouvrir / fermer" if xr_mode else "Clic gauche : choisir   |   Echap : ouvrir / fermer"
	menu.add_label(hint, Vector2(0, -0.82), 30, Color(0.7, 0.7, 0.8))
	var dname: String = Themes.difficulty(int(settings["difficulte"]))["nom"]
	if lab:
		dname = Maze.SIZES[clampi(int(settings["difficulte"]), 0, Maze.SIZES.size() - 1)]["nom"]
		menu.scores_label.text = SaveData.scores_text("laby_%d" % int(settings["difficulte"]), "Labyrinthe %s" % dname)
	elif cub:
		menu.scores_label.text = SaveData.scores_text("cube_%d" % int(settings["difficulte"]), "Cube %s" % dname)
	else:
		menu.scores_label.text = SaveData.scores_text(str(int(settings["difficulte"])), "Niveau %s" % dname)


func _on_menu(id: String) -> void:
	if id.begins_with("diff_"):
		settings["difficulte"] = int(id.substr(5))
		SaveData.save_settings(settings)
		_build_menu()
	elif id.begins_with("decor_"):
		settings["decor"] = int(id.substr(6))
		SaveData.save_settings(settings)
		_set_theme(int(settings["decor"]))
		_save_game()
		_build_menu()
	elif id.begins_with("mode_"):
		settings["mode"] = id.substr(5)
		if settings["mode"] == "classique":
			settings["difficulte"] = mini(int(settings["difficulte"]), Themes.DIFFICULTIES.size() - 1)
		SaveData.save_settings(settings)
		_build_menu()
	elif id == "new":
		_new_game()
	elif id == "resume":
		_resume_saved()
	elif id == "resume_maze":
		_resume_maze()
	elif id == "resume_cube":
		_resume_cube()
	elif id == "close":
		_close_menu()
	elif id.begins_with("opt_"):
		if id == "opt_move":
			settings["deplacement"] = "fluide" if settings["deplacement"] == "teleport" else "teleport"
		elif id == "opt_seat":
			settings["assis"] = not bool(settings["assis"])
		elif id == "opt_vig":
			settings["vignette"] = not bool(settings["vignette"])
		SaveData.save_settings(settings)
		player.apply_options(settings)
		_build_menu()
	elif id == "music":
		settings["musique"] = not bool(settings["musique"])
		SaveData.save_settings(settings)
		Music.set_enabled(settings["musique"])
		_build_menu()
	elif id == "quit":
		_save_game()
		get_tree().quit()


# ---------------------------------------------------------------- Panneaux

func _build_panels() -> void:
	_panel_root = Node3D.new()
	add_child(_panel_root)
	var frame := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(15.0, 5.0, 0.25)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.22, 0.14, 0.1)
	wood.roughness = 0.8
	box.material = wood
	frame.mesh = box
	frame.position = Vector3(0, 5.2, 0)
	_panel_root.add_child(frame)
	for side in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.35, 5.4, 0.35)
		pm.material = wood
		post.mesh = pm
		post.position = Vector3(side * 7.0, 2.7, -0.2)
		_panel_root.add_child(post)
	panel = Label3D.new()
	panel.font_size = 96
	panel.pixel_size = 0.0085
	panel.outline_size = 18
	panel.modulate = Color(1.0, 0.92, 0.75)
	panel.outline_modulate = Color(0.08, 0.04, 0.02)
	panel.shaded = false
	panel.line_spacing = -8
	panel.position = Vector3(0, 5.2, 0.15)
	_panel_root.add_child(panel)

	help = Label3D.new()
	help.font_size = 40
	help.pixel_size = 0.005
	help.outline_size = 10
	help.modulate = Color(0.95, 0.95, 1.0)
	help.shaded = false
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	help.rotation_degrees = Vector3(0, 55, 0)
	if xr_mode:
		help.text = "COMMANDES\nMain droite : pioche (frappe le sol,\n  frappe un chiffre = casse ses voisins)\n  B : pioche / marteau-piqueur\n  Gachette : marteau-piqueur\n  Joystick : tourner\nMain gauche : vise une case\n  Gachette : drapeau\n  Joystick : avancer (ou teleport)\nMenu : menu du jeu"
	else:
		help.text = "COMMANDES (mode bureau)\nClic gauche : casser\n  (sur un chiffre : casse ses voisins)\nClic droit : drapeau\nZQSD / WASD : marcher\nTab : changer d'outil\nR : nouvelle partie\nEchap : menu"
	add_child(help)


func _layout_panels() -> void:
	_panel_root.position = Vector3(0, 0, -board.size_z() * 0.5 - 2.6)
	help.position = Vector3(-board.size_x() * 0.5 - 1.2, 1.6, board.size_z() * 0.5 + 0.6)


func _build_desktop_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var cross := Label.new()
	cross.text = "+"
	cross.add_theme_font_size_override("font_size", 32)
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.position -= Vector2(8, 22)
	layer.add_child(cross)
	hud_label = Label.new()
	hud_label.position = Vector2(20, 16)
	hud_label.add_theme_font_size_override("font_size", 22)
	hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud_label)


func _refresh() -> void:
	if panel == null or board == null:
		return
	var t := board.elapsed()
	var d := Themes.difficulty(int(settings.get("difficulte", 1)))
	var head := "DEMINEUR GEANT - %s" % d["nom"]
	var stats := "Mines : %d     Temps : %s" % [board.mines_left(), SaveData.format_time(t)]
	if _message != "":
		panel.text = _message
	elif board.state == Board.State.READY:
		panel.text = "%s\n%s\nCasse une case pour commencer !" % [head, stats]
	else:
		panel.text = "%s\n%s" % [head, stats]
	player.game_over = board.is_over()
	player.status_text = stats.replace("     ", "\n")
	if cube:
		var cb := cube.board
		player.game_over = cb.is_over()
		stats = "Cube %s     Mines : %d     Temps : %s" % [CubeRoom.size_info(int(settings["difficulte"]))["nom"], cb.mines_left(), SaveData.format_time(cb.elapsed())]
		player.status_text = "Mines : %d\n%s" % [cb.mines_left(), SaveData.format_time(cb.elapsed())]
		if _flash_left > 0.0:
			player.status_text = _flash_text
			stats += "\n" + _flash_text
	if maze:
		player.game_over = maze.done
		stats = "Murs ouverts : %d / %d     Temps : %s" % [maze.opened, maze.total_gates, SaveData.format_time(maze.elapsed())]
		player.status_text = "Murs : %d / %d\n%s" % [maze.opened, maze.total_gates, SaveData.format_time(maze.elapsed())]
		var inv := maze.inventory_text()
		if inv != "":
			stats += "\nBonus : " + inv
			player.status_text += "\n" + inv
		if _flash_left > 0.0:
			player.status_text = _flash_text
			stats += "\n" + _flash_text
	if hud_label:
		hud_label.text = "%s   |   Outil : %s" % [stats, player._tool_name()]


# ---------------------------------------------------------------- Captures

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _capture_dir.path_join(name + ".png")
	img.save_png(path)
	print("Capture : ", path)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _play_a_bit() -> void:
	var c := Vector2i(board.W / 2, board.H / 2)
	board.hit(c, 2)
	await _wait(2.0)
	var placed := 0
	for i in board.mine.size():
		if board.mine[i] and placed < 5:
			var near_revealed := false
			for n in board.neighbors(board.coord(i)):
				if board.revealed[board.idx(n)]:
					near_revealed = true
			if near_revealed:
				board.toggle_flag(board.coord(i))
				placed += 1
	await _wait(0.6)


func _overview_view() -> void:
	var hx := board.size_x() * 0.5
	var hz := board.size_z() * 0.5
	player.set_view(Vector3(hx + 7.0, 8.0 + hx * 0.25, hz + 9.0), Vector3(0, -1, 0))


func _run_capture() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	await _wait(2.0)
	_open_menu()
	await _wait(0.8)
	await _shot("01_menu")
	_close_menu()
	if OS.has_environment("CUBEONLY"):
		await _cube_part()
		get_tree().quit()
		return

	var names := ["02_crepuscule", "03_volcan", "04_banquise", "05_nuit"]
	for i in names.size():
		settings["decor"] = i
		settings["difficulte"] = 1
		_new_game()
		await _wait(1.5)
		await _play_a_bit()
		_overview_view()
		await _wait(0.6)
		await _shot(names[i])

	# Plateau Expert
	settings["decor"] = 3
	settings["difficulte"] = 3
	_new_game()
	await _wait(1.5)
	await _play_a_bit()
	print("Test logique Expert : grille logique=", board.last_logical, " essais=", board.last_attempts)
	_overview_view()
	await _wait(0.6)
	await _shot("06_expert")

	# Explosion dans le volcan
	settings["decor"] = 1
	settings["difficulte"] = 1
	_new_game()
	await _wait(1.5)
	await _play_a_bit()
	var target := Vector2i(-1, -1)
	for i in board.mine.size():
		if board.mine[i] and not board.flagged[i]:
			target = board.coord(i)
			break
	var tp := board.cell_center(target)
	player.set_view(tp + Vector3(7, 4.5, 11), tp + Vector3(0, 2.0, 0))
	await _wait(0.3)
	board.hit(target, 2)
	await _wait(0.45)
	await _shot("07_explosion")
	await _wait(1.2)
	await _shot("08_explosion_chaine")

	await _wait(2.5)
	await _maze_part()


func _maze_part() -> void:
	# Mode labyrinthe
	settings["mode"] = "labyrinthe"
	settings["decor"] = 0
	settings["difficulte"] = 1
	_new_game()
	await _wait(1.5)
	_open_menu()
	await _wait(0.8)
	await _shot("09_menu_labyrinthe")
	_close_menu()
	var g: Board = maze.active_gates()[0]
	var front := g.global_position + g.global_transform.basis.y.normalized() * 4.5
	player.set_view(Vector3(front.x, 1.7, front.z), g.global_position)
	await _wait(0.5)
	var aim := player.desktop_aim()
	print("Test visee porte : ", not aim.is_empty() and aim["board"] == g)
	await _shot("10_labyrinthe_mur")
	g.hit(Vector2i(g.W / 2, 1), 2)
	await _wait(1.5)
	for i in g.mine.size():
		if g.mine[i] and not g.flagged[i]:
			for nb in g.neighbors(g.coord(i)):
				if g.revealed[g.idx(nb)]:
					g.toggle_flag(g.coord(i))
					break
	var near := g.global_position + g.global_transform.basis.y.normalized() * 3.0
	player.set_view(Vector3(near.x, 1.6, near.z), g.global_position)
	await _wait(0.5)
	await _shot("11_mur_en_cours")
	for i in g.mine.size():
		if not g.mine[i] and not g.revealed[i]:
			g.hit(g.coord(i), 2)
	await _wait(3.0)
	print("Test porte ouverte : ", maze.opened, " / ", maze.total_gates, " bloque=", maze.line_blocked(front, g.global_position - g.global_transform.basis.y.normalized() * 3.0))
	await _shot("12_porte_ouverte")
	var g2: Board = maze.active_gates()[0]
	g2.hit(Vector2i(1, 1), 2)
	var f2 := g2.global_position + g2.global_transform.basis.y.normalized() * 5.0
	player.set_view(Vector3(f2.x, 1.8, f2.z), g2.global_position)
	await _wait(0.8)
	for i in g2.mine.size():
		if g2.mine[i]:
			g2.hit(g2.coord(i), 2)
			break
	await _wait(0.5)
	await _shot("13_mur_explose")
	await _wait(4.0)
	print("Test explosion : penalite=", maze.penalty_s, " mur reconstruit=", g2.state == Board.State.READY, " encore actif=", maze.active_gates().has(g2))
	var hs := maze.half_size()
	player.set_view(Vector3(hs.x + 6.0, 22.0, hs.y + 8.0), Vector3(0, -2, 0))
	await _wait(0.6)
	await _shot("14_labyrinthe_vue")
	player.set_view(maze.exit_pos + Vector3(0, 1.7, 0), maze.exit_pos + Vector3(0, 1.7, -2))
	await _wait(0.3)
	print("Test sortie : ", maze.done)
	await _wait(1.0)
	player.set_view(maze.exit_pos + Vector3(2.0, 6.5, 2.6), maze.exit_pos + Vector3(0, 1.0, 0))
	await _wait(0.5)
	await _shot("15_sortie_atteinte")

	# Labyrinthe geant
	await _wait(1.0)
	settings["difficulte"] = 4
	settings["decor"] = 3
	_new_game()
	await _wait(2.0)
	print("Test geant : murs=", maze.total_gates, " actifs=", maze.active_gates().size(), " rangees=", maze.gate_rows)
	var gg: Board = maze.active_gates()[0]
	var fg := gg.global_position + gg.global_transform.basis.y.normalized() * 4.8
	player.set_view(Vector3(fg.x, 1.8, fg.z), gg.global_position)
	await _wait(0.5)
	gg.hit(Vector2i(3, 2), 2)
	print("Test logique mur geant : grille logique=", gg.last_logical, " essais=", gg.last_attempts)
	await _wait(1.5)
	await _shot("16_geant_mur")
	var hg := maze.half_size()
	player.set_view(Vector3(hg.x * 0.9, hg.x * 0.75, hg.y * 1.25), Vector3(0, -4, 0))
	await _wait(0.8)
	await _shot("17_geant_vue")

	# Bonus caches
	print("Test bonus : ", maze.bonuses.size(), " bonus, sortes=", maze.bonuses.map(func(b): return b["kind"]))
	var b0: Dictionary = maze.bonuses[2]
	player.set_view(b0["pos"] + Vector3(0, 1.6, 2.4), b0["pos"] + Vector3(0, 1.1, 0))
	await _wait(0.8)
	await _shot("18_bonus_dynamite")
	for b in maze.bonuses:
		player.set_view(b["pos"] + Vector3(0, 1.6, 0), b["pos"] + Vector3(0, 1.6, -2))
		await _wait(0.3)
	print("Test inventaire : ", maze.inventory)
	await _shot("19_bonus_inventaire")
	var fresh := maze.active_gates().filter(func(x: Board) -> bool: return x.state == Board.State.READY)
	var ga: Board = fresh[0]
	ga.hit(Vector2i(0, 0), 2)
	await _wait(3.0)
	print("Test dynamite : ouverts=", maze.opened, " etat=", ga.state, " inventaire=", maze.inventory)
	(fresh[1] as Board).hit(Vector2i(0, 0), 2)
	await _wait(3.0)
	var gc: Board = fresh[2]
	var fc := gc.global_position + gc.global_transform.basis.y.normalized() * 4.0
	player.set_view(Vector3(fc.x, 1.7, fc.z), gc.global_position)
	gc.hit(Vector2i(4, 1), 2)
	await _wait(1.0)
	print("Test detecteur : drapeaux=", gc.flagged.count(true), " inventaire=", maze.inventory)
	await _shot("20_detecteur")
	var pen := maze.penalty_s
	for i in gc.mine.size():
		if gc.mine[i] and not gc.flagged[i]:
			gc.hit(gc.coord(i), 2)
			break
	await _wait(0.6)
	print("Test bouclier : penalite avant=", pen, " apres=", maze.penalty_s, " inventaire=", maze.inventory)
	await _wait(4.0)

	# Sauvegarde et reprise
	var sd := maze.export_state(player.head_position())
	sd["difficulte"] = settings["difficulte"]
	sd["decor"] = settings["decor"]
	SaveData.save_maze(sd)
	var before := [maze.seed_value, maze.opened, maze.inventory.duplicate(), int(maze.elapsed()), maze.exit_pos]
	settings["mode"] = "classique"
	_new_game()
	await _wait(1.0)
	_resume_maze()
	await _wait(1.5)
	var after := [maze.seed_value, maze.opened, maze.inventory.duplicate(), int(maze.elapsed()), maze.exit_pos]
	print("Test reprise : avant=", before, " apres=", after, " bonus restants=", maze.bonuses.filter(func(b): return not b["taken"]).size())
	await _shot("21_labyrinthe_repris")
	SaveData.delete_maze()
	settings["mode"] = "classique"

	await _ambiance_part()


func _ambiance_part() -> void:
	# Meteo et creatures dans chaque decor
	settings["mode"] = "classique"
	var names := ["22_pluie_oiseaux", "23_cendres_chauves_souris", "24_blizzard_baleines", "25_orage_meduses"]
	for i in names.size():
		settings["decor"] = i
		settings["difficulte"] = 0
		_new_game()
		await _wait(1.0)
		var w := decor.weather
		w.intensity = 1.0
		w._target = 1.0
		w._stormy = true
		w._phase_left = 999.0
		w._apply()
		await _wait(4.0)
		var cr: Dictionary = decor.creatures._list[0]
		var cp: Vector3 = (cr["node"] as Node3D).global_position
		var edge := Vector3(cp.x, 0, cp.z).normalized() * (board.size_x() * 0.5 + 1.0)
		player.set_view(edge + Vector3(0, 1.7, 0), cp)
		await _wait(0.5)
		cp = (cr["node"] as Node3D).global_position
		player.set_view(edge + Vector3(0, 1.7, 0), cp)
		if w.kind == "orage":
			w.lightning()
			await RenderingServer.frame_post_draw
		else:
			await _wait(0.3)
		print("Test meteo ", w.kind, " : intensite=", w.intensity, " creatures=", decor.creatures._list.size())
		await _shot(names[i])

	# Victoire spectaculaire
	settings["decor"] = 0
	_new_game()
	await _wait(1.0)
	board.hit(Vector2i(4, 4), 2)
	await _wait(1.0)
	player.set_view(Vector3(0, 1.7, board.size_z() * 0.5 + 1.2), Vector3(0, 3.0, -6.0))
	for i in board.mine.size():
		if not board.mine[i] and not board.revealed[i] and board.is_playing():
			board.hit(board.coord(i), 2)
	await _wait(1.2)
	print("Test victoire : etat=", board.state)
	await _shot("26_victoire")
	await _wait(8.3)
	await _shot("27_bouquet_final")
	await _cube_part()
	settings["mode"] = "classique"
	get_tree().quit()


func _cube_part() -> void:
	# Mode Cube
	settings["mode"] = "cube"
	settings["difficulte"] = 1
	settings["decor"] = 3
	_new_game()
	await _wait(1.5)
	var cb := cube.board
	# Verification des voisines a travers les aretes et les coins
	var corner := Vector2i(0, 0)
	var edge := Vector2i(2, 0)
	var mid := Vector2i(2, 2)
	print("Test cube voisines : coin=", cb.neighbors(corner).size(), " arete=", cb.neighbors(edge).size(), " milieu=", cb.neighbors(mid).size())
	var sym := true
	for i in cb.W * cb.H:
		for nb in cb.neighbors(cb.coord(i)):
			if not cb.neighbors(nb).has(cb.coord(i)):
				sym = false
	print("Test cube symetrie : ", sym)
	_open_menu()
	await _wait(0.8)
	await _shot("28_menu_cube")
	_close_menu()
	# Premier coup au sol, au milieu
	var n := cube.n
	cb.hit(Vector2i(n / 2, n / 2), 2)
	await _wait(2.0)
	print("Test cube logique : ", cb.last_logical, " essais=", cb.last_attempts, " revelees=", cb.revealed_count)
	# Le rayon : viser le plafond depuis le joueur
	var head := player.head_position()
	var aim_ceiling := cb.ray_aim(head, Vector3(0.1, 1, 0.05).normalized(), "intacte")
	var aim_wall := cb.ray_aim(head, Vector3(0, 0.3, -1).normalized(), "intacte")
	print("Test cube visee : plafond face=", cb.face_of(aim_ceiling["cell"]) if not aim_ceiling.is_empty() else -1, " mur face=", cb.face_of(aim_wall["cell"]) if not aim_wall.is_empty() else -1)
	# Resoudre une bonne partie en placant les drapeaux autour des chiffres
	for i in cb.mine.size():
		if cb.mine[i]:
			for nb in cb.neighbors(cb.coord(i)):
				if cb.revealed[cb.idx(nb)]:
					cb.toggle_flag(cb.coord(i))
					break
	await _wait(0.5)
	var L := n * CubeRoom.CELL
	player.set_view(Vector3(0, 1.7, L * 0.5 - 0.8), Vector3(0, L * 0.35, -L * 0.5))
	await _wait(0.6)
	await _shot("29_cube_vue")
	# Casser des cases du plafond et des murs
	for f in [1, 2, 4]:
		for k in 3:
			var c := Vector2i(1 + k, f * n + 2)
			if not cb.mine[cb.idx(c)] and not cb.revealed[cb.idx(c)]:
				cb.hit(c, 2)
	await _wait(1.5)
	player.set_view(Vector3(L * 0.25, 1.6, L * 0.25), Vector3(-L * 0.3, L * 0.9, -L * 0.3))
	await _wait(0.6)
	await _shot("30_cube_plafond")
	# Sauvegarde et reprise
	var revealed_before := cb.revealed_count
	_save_game()
	_capture_save_cube(cb)
	settings["mode"] = "classique"
	_new_game()
	await _wait(0.5)
	_resume_cube()
	await _wait(1.0)
	print("Test cube reprise : avant=", revealed_before, " apres=", cube.board.revealed_count, " etat=", cube.board.state)
	SaveData.delete_cube()
	# Victoire : tout casser
	var cb2 := cube.board
	for i in cb2.mine.size():
		if not cb2.mine[i] and not cb2.revealed[i] and cb2.is_playing():
			cb2.hit(cb2.coord(i), 2)
	await _wait(1.3)
	print("Test cube victoire : etat=", cb2.state)
	await _shot("31_cube_victoire")
	settings["mode"] = "classique"


func _capture_save_cube(cb: Board) -> void:
	SaveData.save_cube({"difficulte": settings["difficulte"], "decor": settings["decor"], "plateau": cb.export_state()})
