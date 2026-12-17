extends Node3D
## Point d'entree : lance la VR si un casque est la, sinon le mode bureau.
## Option de lancement "-- --capture=DOSSIER" : prend des captures d'ecran
## automatiques puis quitte (sert a montrer le jeu a chaque mise a jour).

var board: Board
var decor: Decor
var player: Player
var panel: Label3D
var help: Label3D
var hud_label: Label
var xr_mode := false
var _message := ""
var _fireworks_left := 0
var _rng := RandomNumberGenerator.new()
var _capture_dir := ""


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

	decor = Decor.new()
	add_child(decor)
	board = Board.new()
	add_child(board)
	player = Player.new()
	add_child(player)
	player.setup(board, xr_mode)
	player.place_start()
	player.restart_requested.connect(_restart)
	player.tool_changed.connect(func(_n: String) -> void: _refresh())
	board.changed.connect(_refresh)
	board.game_lost.connect(_on_lost)
	board.game_won.connect(_on_won)

	_build_panels()
	if not xr_mode:
		_build_desktop_hud()
	_refresh()

	if _capture_dir != "":
		_run_capture()


func _process(_delta: float) -> void:
	_refresh()


func _restart() -> void:
	_message = ""
	_fireworks_left = 0
	board.reset()
	_refresh()


func _on_lost(_pos: Vector3) -> void:
	_message = "BOUM !\nUne mine a saute.\n" + ("A ou X pour rejouer" if xr_mode else "R pour rejouer")
	if xr_mode:
		player.left.trigger_haptic_pulse("haptic", 0.0, 1.0, 0.8, 0.0)
		player.right.trigger_haptic_pulse("haptic", 0.0, 1.0, 0.8, 0.0)


func _on_won() -> void:
	var t := int(board.elapsed())
	_message = "BRAVO !\nPlateau nettoye en %02d:%02d\n%s" % [t / 60, t % 60, "A ou X pour rejouer" if xr_mode else "R pour rejouer"]
	_fireworks_left = 14
	_launch_firework()


func _launch_firework() -> void:
	if _fireworks_left <= 0:
		return
	_fireworks_left -= 1
	var colors := [Color(1, 0.3, 0.3), Color(0.3, 1, 0.5), Color(0.4, 0.6, 1), Color(1, 0.85, 0.3), Color(1, 0.4, 1)]
	var pos := Vector3(_rng.randf_range(-16, 16), _rng.randf_range(10, 18), _rng.randf_range(-18, -6))
	Fx.firework(self, pos, colors[_rng.randi_range(0, colors.size() - 1)])
	Sfx.play("feu_artifice", pos, 4.0, _rng.randf_range(0.8, 1.2))
	get_tree().create_timer(_rng.randf_range(0.3, 0.7)).timeout.connect(_launch_firework)


func _build_panels() -> void:
	# Grand panneau au fond du plateau
	var frame := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(15.0, 5.0, 0.25)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.22, 0.14, 0.1)
	wood.roughness = 0.8
	box.material = wood
	frame.mesh = box
	frame.position = Vector3(0, 5.2, -board.size_z() * 0.5 - 2.6)
	add_child(frame)
	for side in [-1.0, 1.0]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.35, 5.4, 0.35)
		pm.material = wood
		post.mesh = pm
		post.position = Vector3(side * 7.0, 2.7, -board.size_z() * 0.5 - 2.8)
		add_child(post)
	panel = Label3D.new()
	panel.font_size = 96
	panel.pixel_size = 0.0085
	panel.outline_size = 18
	panel.modulate = Color(1.0, 0.92, 0.75)
	panel.outline_modulate = Color(0.08, 0.04, 0.02)
	panel.shaded = false
	panel.line_spacing = -8
	panel.position = Vector3(0, 5.2, -board.size_z() * 0.5 - 2.45)
	add_child(panel)

	# Panneau d'aide pres du point de depart
	help = Label3D.new()
	help.font_size = 40
	help.pixel_size = 0.005
	help.outline_size = 10
	help.modulate = Color(0.95, 0.95, 1.0)
	help.shaded = false
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	help.position = Vector3(-board.size_x() * 0.5 - 1.2, 1.6, board.size_z() * 0.5 + 0.6)
	help.rotation_degrees = Vector3(0, 55, 0)
	if xr_mode:
		help.text = "COMMANDES\nMain droite : pioche (frappe le sol)\n  B : pioche / marteau-piqueur\n  Gachette : marteau-piqueur\n  Joystick : tourner\nMain gauche : vise une case\n  Gachette : drapeau\n  Joystick : avancer\nMenu : nouvelle partie"
	else:
		help.text = "COMMANDES (mode bureau)\nClic gauche : casser\nClic droit : drapeau\nZQSD / WASD : marcher\nTab : changer d'outil\nR : nouvelle partie"
	add_child(help)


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
	if panel == null:
		return
	var t := int(board.elapsed())
	var head := "DEMINEUR GEANT"
	var stats := "Mines : %d     Temps : %02d:%02d" % [board.mines_left(), t / 60, t % 60]
	if _message != "":
		panel.text = _message
	elif board.state == Board.State.READY:
		panel.text = "%s\n%s\nCasse une case pour commencer !" % [head, stats]
	else:
		panel.text = "%s\n%s" % [head, stats]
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


func _run_capture() -> void:
	DirAccess.make_dir_recursive_absolute(_capture_dir)
	await _wait(2.5)
	await _shot("01_depart")

	player.set_view(Vector3(17, 10, 19), Vector3(0, -1, 0))
	await _wait(0.5)
	await _shot("02_vue_ensemble")

	# Une partie en cours : premiere case au centre, quelques drapeaux
	board.hit(Vector2i(6, 6), 2)
	await _wait(2.5)
	var placed := 0
	for i in board.mine.size():
		if board.mine[i] and placed < 4:
			var c := Vector2i(i % Board.W, i / Board.W)
			var near_revealed := false
			for n in board.neighbors(c):
				if board.revealed[board.idx(n)]:
					near_revealed = true
			if near_revealed:
				board.toggle_flag(c)
				placed += 1
	board.hit(Vector2i(2, 9), 1)
	await _wait(1.5)
	player.set_view(Vector3(2.5, 6.5, 9.5), Vector3(0, -0.4, -1.5))
	await _wait(0.5)
	await _shot("03_partie_en_cours")

	player.set_view(Vector3(-1.5, 1.7, 3.5), Vector3(-1.0, -0.4, 0.5))
	await _wait(0.3)
	await _shot("04_pioche")
	player._select_tool(Player.ToolKind.MARTEAU)
	await _wait(0.3)
	await _shot("05_marteau_piqueur")
	player._select_tool(Player.ToolKind.PIOCHE)

	# L'explosion
	var target := Vector2i(-1, -1)
	for i in board.mine.size():
		if board.mine[i] and not board.flagged[i]:
			target = Vector2i(i % Board.W, i / Board.W)
			break
	var tp := board.cell_center(target)
	player.set_view(tp + Vector3(7, 4.5, 11), tp + Vector3(0, 2.0, 0))
	await _wait(0.3)
	board.hit(target, 2)
	await _wait(0.12)
	await _shot("06_explosion_debut")
	await _wait(0.35)
	await _shot("07_explosion")
	await _wait(1.4)
	await _shot("08_explosion_chaine")
	await _wait(3.0)
	player.set_view(Vector3(17, 10, 19), Vector3(0, -1, 0))
	await _wait(0.3)
	await _shot("09_apres_explosion")
	get_tree().quit()
