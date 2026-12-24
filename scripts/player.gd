class_name Player
extends Node3D
## Le joueur : en VR (casque + manettes) ou en mode bureau (souris/clavier)
## quand aucun casque n'est branche.

signal restart_requested
signal menu_requested
signal tool_changed(tool_name: String)

enum ToolKind { PIOCHE, MARTEAU, RAYON }

const MOVE_SPEED := 2.6
const SNAP_ANGLE := deg_to_rad(30.0)
const EYE_HEIGHT := 1.7
const SEAT_OFFSET := 0.5
const TELEPORT_RANGE := 10.0

var board: Board
var maze: Maze
var cube: CubeRoom
var _beam: MeshInstance3D
var _ray_held := false
var menu: Menu3D
var game_over := false
var status_text := ""
var xr_mode := false
var tool: int = ToolKind.PIOCHE

# VR
var origin: XROrigin3D
var xr_camera: XRCamera3D
var left: XRController3D
var right: XRController3D
var _laser: MeshInstance3D
var _target_ring: MeshInstance3D
var _wrist: Label3D
var _snap_ready := true
var move_mode := "fluide"
var seated := false
var vignette_on := true
var _vignette: MeshInstance3D
var _vignette_mat: ShaderMaterial
var _comfort := 0.0
var _tele_aiming := false
var _tele_ok := false
var _tele_target := Vector3.ZERO
var _tele_ring: MeshInstance3D

# Bureau
var body: Node3D
var head: Camera3D
var _yaw := 0.0
var _pitch := -0.35
var _swinging := false
var _mouse_held := false

# Outils
var _tools: Dictionary = {}
var _tool_root: Node3D
var _tip_prev := Vector3.ZERO
var _hit_cooldown := 0.0
var _drill_time := 0.0
var _drill_sound: AudioStreamPlayer3D
var _highlighted := -1
var _hl_board: Board
var _tip_prev_y := {}
var _rng := RandomNumberGenerator.new()


func setup(p_board: Board, p_xr: bool) -> void:
	board = p_board
	xr_mode = p_xr
	if xr_mode:
		_build_xr()
	else:
		_build_desktop()
	_select_tool(ToolKind.PIOCHE)


func camera() -> Camera3D:
	return xr_camera if xr_mode else head


func head_position() -> Vector3:
	return camera().global_position


func forward_flat() -> Vector3:
	var f := -camera().global_transform.basis.z
	f.y = 0.0
	if f.length() < 0.01:
		return Vector3.FORWARD
	return f.normalized()


## Place le joueur au bord du plateau, face aux cases.
func place_start() -> void:
	var start := Vector3(0, 0, board.size_z() * 0.5 + 1.2)
	if maze:
		start = maze.start_pos
	elif cube:
		start = Vector3(0, 0, cube.inner_half() - 1.6)
	if xr_mode:
		origin.rotation = Vector3.ZERO
		origin.global_position = start
		var cam := xr_camera.global_position
		origin.global_position += Vector3(start.x - cam.x, 0, start.z - cam.z)
	else:
		body.global_position = start
		_yaw = 0.0
		_pitch = -0.45 if maze == null else -0.1
		_apply_look()

func _build_xr() -> void:
	origin = XROrigin3D.new()
	add_child(origin)
	xr_camera = XRCamera3D.new()
	xr_camera.near = 0.05
	xr_camera.far = 4000.0
	origin.add_child(xr_camera)
	left = XRController3D.new()
	left.tracker = "left_hand"
	left.pose = "aim"
	origin.add_child(left)
	right = XRController3D.new()
	right.tracker = "right_hand"
	right.pose = "grip"
	origin.add_child(right)
	right.button_pressed.connect(_on_right_button)
	left.button_pressed.connect(_on_left_button)

	_tool_root = Node3D.new()
	right.add_child(_tool_root)
	_build_tools()

	# Main gauche : petit drapeau + laser de visee
	var hand_flag := _small_flag()
	hand_flag.position = Vector3(0, -0.02, 0.05)
	left.add_child(hand_flag)
	_laser = MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.004
	cyl.bottom_radius = 0.004
	cyl.height = 1.0
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(1.0, 0.3, 0.2, 0.7)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cyl.material = lm
	_laser.mesh = cyl
	_laser.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_laser)
	_target_ring = _make_target_ring()
	add_child(_target_ring)

	_vignette = MeshInstance3D.new()
	var vs := SphereMesh.new()
	vs.radius = 0.25
	vs.height = 0.5
	vs.radial_segments = 32
	vs.rings = 16
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = load("res://shaders/vignette.gdshader")
	_vignette_mat.render_priority = 100
	vs.material = _vignette_mat
	_vignette.mesh = vs
	_vignette.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_vignette.visible = false
	xr_camera.add_child(_vignette)
	_tele_ring = _make_target_ring()
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.albedo_color = Color(0.3, 1.6, 2.0)
	(_tele_ring.mesh as TorusMesh).material = tmat
	_tele_ring.scale = Vector3(0.7, 0.3, 0.7)
	add_child(_tele_ring)

	_wrist = Label3D.new()
	_wrist.font_size = 48
	_wrist.pixel_size = 0.0007
	_wrist.outline_size = 10
	_wrist.modulate = Color(1.0, 0.9, 0.7)
	_wrist.shaded = false
	_wrist.position = Vector3(0, 0.05, 0.12)
	_wrist.rotation_degrees = Vector3(-50, 0, 0)
	left.add_child(_wrist)


func _make_target_ring() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.55
	tm.outer_radius = 0.65
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(2.0, 0.6, 0.3)
	tm.material = mat
	m.mesh = tm
	m.scale = Vector3(1, 0.2, 1)
	m.visible = false
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


func _on_right_button(btn: String) -> void:
	if btn == "by_button":
		_next_tool()
	elif btn == "ax_button" and game_over:
		restart_requested.emit()
	elif btn == "trigger_click" and _menu_open():
		menu.click()


func _menu_open() -> bool:
	return menu != null and menu.visible


func _on_left_button(btn: String) -> void:
	if btn == "trigger_click":
		if _menu_open():
			menu.click()
			left.trigger_haptic_pulse("haptic", 0.0, 0.3, 0.04, 0.0)
			return
		var h := _aim(left.global_position, -left.global_transform.basis.z)
		if not h.is_empty():
			(h["board"] as Board).toggle_flag(h["cell"])
			left.trigger_haptic_pulse("haptic", 0.0, 0.4, 0.06, 0.0)
	elif btn == "menu_button":
		menu_requested.emit()
	elif btn == "ax_button" and game_over:
		restart_requested.emit()
	elif btn == "by_button":
		_next_tool()


func _xr_process(delta: float) -> void:
	# Deplacement au joystick gauche
	var stick := left.get_vector2("primary")
	var moving := 0.0
	if move_mode == "teleport":
		_teleport_process(stick)
	elif stick.length() > 0.15:
		var f := forward_flat()
		var r := f.cross(Vector3.UP)
		var move := (r * stick.x + f * stick.y) * MOVE_SPEED * delta
		origin.global_position += move
		moving = stick.length()
	# Rotation par crans au joystick droit
	var rs := right.get_vector2("primary")
	if _snap_ready and absf(rs.x) > 0.65:
		_snap_ready = false
		var pivot := xr_camera.global_position
		var angle := -SNAP_ANGLE * signf(rs.x)
		var t := origin.global_transform
		t.origin -= pivot
		t = Transform3D(Basis(Vector3.UP, angle), Vector3.ZERO) * t
		t.origin += pivot
		origin.global_transform = t
		_comfort = 1.0
	elif absf(rs.x) < 0.3:
		_snap_ready = true
	_clamp_and_follow_floor(origin, xr_camera.global_position, delta)
	_update_vignette(moving, delta)

	# Laser de la main gauche
	var from := left.global_position
	var dir := -left.global_transform.basis.z
	if _menu_open():
		var hit_pos = menu.pointer(from, dir)
		var end_m: Vector3 = hit_pos if hit_pos != null else from + dir * 3.0
		_place_laser(from, end_m)
		_set_highlight({})
		_tool_process(delta, right)
	else:
		var h := _aim(from, dir)
		var end := from + dir * 3.0
		if not h.is_empty():
			end = h["point"]
		_place_laser(from, end)
		_set_highlight(h)
		_tool_process(delta, right)

	_wrist.text = "%s\n%s" % [status_text, _tool_name()]


## Teleportation : pousser le joystick gauche vers l'avant pour viser, relacher pour y aller.
func _teleport_process(stick: Vector2) -> void:
	if stick.y > 0.6:
		_tele_aiming = true
		var from := left.global_position
		var dir := -left.global_transform.basis.z
		_tele_ok = false
		if dir.y < -0.05:
			var p := _plane_hit(from, dir, 0.0)
			var flat := Vector2(p.x - from.x, p.z - from.z)
			if flat.length() <= TELEPORT_RANGE and maze != null:
				p.y = 0.0
				var cam := xr_camera.global_position
				if not maze.is_blocked(p, 0.3) and not maze.line_blocked(Vector3(cam.x, 0, cam.z), p):
					_tele_target = p
					_tele_ok = true
			elif flat.length() <= TELEPORT_RANGE and cube != null:
				var lim := cube.inner_half() - 0.5
				p.x = clampf(p.x, -lim, lim)
				p.z = clampf(p.z, -lim, lim)
				p.y = 0.0
				_tele_target = p
				_tele_ok = true
			elif flat.length() <= TELEPORT_RANGE:
				var lim_x := board.size_x() * 0.5 + 2.2
				var lim_z := board.size_z() * 0.5 + 2.2
				p.x = clampf(p.x, -lim_x, lim_x)
				p.z = clampf(p.z, -lim_z, lim_z)
				var c := board.cell_at(p)
				p.y = board.top_height(c) if c.x >= 0 else 0.0
				_tele_target = p
				_tele_ok = true
		_tele_ring.visible = _tele_ok
		if _tele_ok:
			_tele_ring.global_position = _tele_target + Vector3(0, 0.05, 0)
	elif _tele_aiming and stick.length() < 0.3:
		_tele_aiming = false
		_tele_ring.visible = false
		if _tele_ok:
			var cam := xr_camera.global_position
			origin.global_position += Vector3(_tele_target.x - cam.x, 0, _tele_target.z - cam.z)
			_comfort = 1.0
			left.trigger_haptic_pulse("haptic", 0.0, 0.3, 0.05, 0.0)


func _update_vignette(moving: float, delta: float) -> void:
	if _vignette == null:
		return
	var target := clampf(moving, 0.0, 1.0)
	_comfort = maxf(target, _comfort - delta * 3.0)
	var strength := _comfort if vignette_on else 0.0
	_vignette.visible = strength > 0.01
	_vignette_mat.set_shader_parameter("strength", strength)


## Options de confort venant du menu.
func apply_options(d: Dictionary) -> void:
	move_mode = str(d.get("deplacement", "fluide"))
	seated = bool(d.get("assis", false))
	vignette_on = bool(d.get("vignette", true))
	if _tele_ring:
		_tele_ring.visible = false
	_tele_aiming = false


func _place_laser(from: Vector3, to: Vector3) -> void:
	var length_m := from.distance_to(to)
	if length_m < 0.01:
		_laser.visible = false
		return
	_laser.visible = true
	var mid := (from + to) * 0.5
	var dir := (to - from).normalized()
	var b := Basis()
	if absf(dir.dot(Vector3.UP)) < 0.999:
		var axis := Vector3.UP.cross(dir).normalized()
		b = Basis(axis, Vector3.UP.angle_to(dir))
	_laser.global_transform = Transform3D(b * Basis.from_scale(Vector3(1, length_m, 1)), mid)


# ---------------------------------------------------------------- Bureau

func _build_desktop() -> void:
	body = Node3D.new()
	add_child(body)
	head = Camera3D.new()
	head.position = Vector3(0, EYE_HEIGHT, 0)
	head.fov = 75.0
	head.near = 0.05
	head.far = 4000.0
	body.add_child(head)
	head.current = true
	_tool_root = Node3D.new()
	_tool_root.position = Vector3(0.38, -0.42, -0.55)
	_tool_root.rotation_degrees = Vector3(10, 10, 0)
	head.add_child(_tool_root)
	_build_tools()
	_target_ring = _make_target_ring()
	add_child(_target_ring)
	_apply_look()


func _apply_look() -> void:
	if body == null:
		return
	body.rotation = Vector3(0, _yaw, 0)
	head.rotation = Vector3(_pitch, 0, 0)


## Pose de camera imposee (utilisee pour les captures d'ecran).
func set_view(pos: Vector3, look_target: Vector3) -> void:
	body.global_position = Vector3(pos.x, 0, pos.z)
	head.position = Vector3(0, pos.y, 0)
	var d := (look_target - pos).normalized()
	_yaw = atan2(-d.x, -d.z)
	_pitch = asin(clampf(d.y, -1.0, 1.0))
	_apply_look()


func _unhandled_input(event: InputEvent) -> void:
	if xr_mode:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		_yaw -= mm.relative.x * 0.0025
		_pitch = clampf(_pitch - mm.relative.y * 0.0025, -1.45, 1.3)
		_apply_look()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
			return
		if mb.button_index == MOUSE_BUTTON_LEFT and _menu_open():
			if mb.pressed:
				menu.click()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_mouse_held = mb.pressed
			if mb.pressed and tool == ToolKind.PIOCHE:
				desktop_swing()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			desktop_flag()
	elif event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		match k.keycode:
			KEY_ESCAPE, KEY_M:
				menu_requested.emit()
			KEY_TAB, KEY_E:
				_next_tool()
			KEY_1:
				_select_tool(ToolKind.PIOCHE)
			KEY_2:
				_select_tool(ToolKind.MARTEAU)
			KEY_3:
				if cube:
					_select_tool(ToolKind.RAYON)
			KEY_R:
				restart_requested.emit()


func desktop_aim() -> Dictionary:
	return _aim(head.global_position, -head.global_transform.basis.z)


## Chiffre revele vise au centre de l'ecran (pour casser ses voisins).
func desktop_aim_number() -> Dictionary:
	return _aim(head.global_position, -head.global_transform.basis.z, "chiffre")


func desktop_flag() -> void:
	var h := desktop_aim()
	if not h.is_empty():
		(h["board"] as Board).toggle_flag(h["cell"])


func desktop_swing() -> void:
	if _swinging:
		return
	_swinging = true
	var tw := _tool_root.create_tween()
	tw.tween_property(_tool_root, "rotation_degrees", Vector3(-40, 10, 0), 0.12).set_ease(Tween.EASE_OUT)
	tw.tween_property(_tool_root, "rotation_degrees", Vector3(70, 10, 0), 0.1).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void:
		var h := desktop_aim()
		if not h.is_empty():
			Fx.sparks(self, h["point"])
			(h["board"] as Board).hit(h["cell"], 2)
		else:
			var nh := desktop_aim_number()
			if not nh.is_empty():
				Fx.sparks(self, nh["point"])
				(nh["board"] as Board).chord(nh["cell"]))
	tw.tween_property(_tool_root, "rotation_degrees", Vector3(10, 10, 0), 0.25)
	tw.tween_callback(func() -> void: _swinging = false)


func _desktop_process(delta: float) -> void:
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_Z) or Input.is_key_pressed(KEY_UP):
		dir.z -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.z += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_Q) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if dir != Vector3.ZERO:
		body.global_position += (body.global_transform.basis * dir.normalized()) * MOVE_SPEED * 1.5 * delta
	_clamp_and_follow_floor(body, body.global_position, delta)
	_tool_root.visible = not _menu_open()
	if _menu_open():
		menu.pointer(head.global_position, -head.global_transform.basis.z)
		_set_highlight({})
		_drill_off()
		return
	var h := desktop_aim()
	_set_highlight(h)
	# Marteau-piqueur : maintenir le clic gauche
	if tool == ToolKind.MARTEAU:
		if _mouse_held and h.is_empty() and _hit_cooldown <= 0.0:
			var nb := desktop_aim_number()
			if not nb.is_empty():
				_hit_cooldown = 0.6
				(nb["board"] as Board).chord(nb["cell"])
		_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
		if _mouse_held and not h.is_empty():
			_tool_root.position = Vector3(0.38, -0.42, -0.55) + Vector3(_rng.randf_range(-0.01, 0.01), _rng.randf_range(-0.015, 0.015), 0)
			_drill_on(h["point"])
			_drill_time += delta
			if _drill_time > 0.3:
				_drill_time = 0.0
				Fx.sparks(self, h["point"], 8)
				(h["board"] as Board).hit(h["cell"], 1)
		else:
			_drill_off()


# ---------------------------------------------------------------- Commun

func _process(delta: float) -> void:
	if board == null:
		return
	if xr_mode:
		_xr_process(delta)
	else:
		_desktop_process(delta)


func _clamp_and_follow_floor(node: Node3D, head_pos: Vector3, delta: float) -> void:
	var p := node.global_position
	var target_y := 0.0
	if maze:
		var pushed := maze.push_out(head_pos, 0.3)
		p.x += pushed.x - head_pos.x
		p.z += pushed.z - head_pos.z
		maze.check_exit(pushed)
	elif cube:
		var lim := cube.inner_half() - 0.4
		var off2 := head_pos - p
		p.x = clampf(head_pos.x, -lim, lim) - off2.x
		p.z = clampf(head_pos.z, -lim, lim) - off2.z
	else:
		var lim_x := board.size_x() * 0.5 + 2.2
		var lim_z := board.size_z() * 0.5 + 2.2
		var off := head_pos - p
		var hx := clampf(head_pos.x, -lim_x, lim_x)
		var hz := clampf(head_pos.z, -lim_z, lim_z)
		p.x = hx - off.x
		p.z = hz - off.z
		var c := board.cell_at(Vector3(hx, 0, hz))
		target_y = board.top_height(c) if c.x >= 0 else 0.0
	if xr_mode and seated:
		target_y += SEAT_OFFSET
	p.y = lerpf(p.y, target_y, minf(1.0, delta * 8.0))
	node.global_position = p


func _plane_hit(from: Vector3, dir: Vector3, y: float) -> Vector3:
	if absf(dir.y) < 0.0001:
		return from + dir * 100.0
	var t := (y - from.y) / dir.y
	return from + dir * t


## Case visee par un rayon (case intacte uniquement), ou (-1,-1).
func _targets() -> Array[Board]:
	if maze:
		return maze.active_gates()
	if cube:
		var cb: Array[Board] = [cube.board]
		return cb
	var out: Array[Board] = [board]
	return out


## Case visee par un rayon sur le plateau le plus proche. kind "intacte" ou "chiffre".
## Renvoie {} ou {board, cell, dist, point}.
func _aim(from: Vector3, dir: Vector3, kind: String = "intacte") -> Dictionary:
	var best := {}
	for b in _targets():
		if not b.is_playing():
			continue
		var h := b.ray_aim(from, dir, kind)
		if not h.is_empty() and (best.is_empty() or float(h["dist"]) < float(best["dist"])):
			best = h
	return best


func _set_highlight(h: Dictionary) -> void:
	var b: Board = h["board"] if not h.is_empty() else null
	var i := b.idx(h["cell"]) if b != null else -1
	if b != _hl_board or i != _highlighted:
		if _hl_board != null and is_instance_valid(_hl_board):
			_hl_board.set_tile_highlight(_highlighted, 0.0)
		if b != null:
			b.set_tile_highlight(i, 1.0)
		_highlighted = i
		_hl_board = b
	if b != null and b.is_playing():
		_target_ring.visible = true
		var s := b.cell / 1.6
		_target_ring.global_transform = Transform3D(b.cell_basis(h["cell"]) * Basis.from_scale(Vector3(s, 0.2, s)), b.cell_point(h["cell"], 0.03))
	else:
		_target_ring.visible = false


func _tool_name() -> String:
	return ["Pioche", "Marteau-piqueur", "Rayon"][tool]


## Outil suivant (le rayon n'existe que dans le mode Cube).
func _next_tool() -> void:
	var count := 3 if cube else 2
	_select_tool((tool + 1) % count)


## Entree ou sortie du mode Cube.
func set_cube(c: CubeRoom) -> void:
	cube = c
	if cube == null and tool == ToolKind.RAYON:
		_select_tool(ToolKind.PIOCHE)
	if _beam:
		_beam.visible = false


## Rayon (mode Cube) : vise une case de loin, gachette = la casser.
func _ray_process(ctrl: XRController3D) -> void:
	var gun: Node3D = _tools[ToolKind.RAYON]
	var from := _tip().global_position
	var dir := -gun.global_transform.basis.z
	var h := _aim(from, dir)
	var nb := {} if not h.is_empty() else _aim(from, dir, "chiffre")
	var end := from + dir * 12.0
	if not h.is_empty():
		end = h["point"]
	elif not nb.is_empty():
		end = nb["point"]
	_place_beam(from, end)
	var trig := ctrl.get_float("trigger")
	if trig > 0.6 and not _ray_held:
		_ray_held = true
		if not h.is_empty():
			Fx.sparks(self, h["point"], 24)
			ctrl.trigger_haptic_pulse("haptic", 0.0, 0.8, 0.08, 0.0)
			(h["board"] as Board).hit(h["cell"], 2)
		elif not nb.is_empty():
			Fx.sparks(self, nb["point"], 12)
			ctrl.trigger_haptic_pulse("haptic", 0.0, 0.6, 0.06, 0.0)
			(nb["board"] as Board).chord(nb["cell"])
	elif trig < 0.3:
		_ray_held = false


func _place_beam(from: Vector3, to: Vector3) -> void:
	if _beam == null:
		_beam = MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.008
		cyl.bottom_radius = 0.008
		cyl.height = 1.0
		cyl.radial_segments = 6
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.4, 1.0, 1.0, 0.75)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cyl.material = m
		_beam.mesh = cyl
		_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_beam)
	var length_m := from.distance_to(to)
	if length_m < 0.01:
		_beam.visible = false
		return
	_beam.visible = true
	var dir := (to - from).normalized()
	var b := Basis()
	if absf(dir.dot(Vector3.UP)) < 0.999:
		b = Basis(Vector3.UP.cross(dir).normalized(), Vector3.UP.angle_to(dir))
	_beam.global_transform = Transform3D(b * Basis.from_scale(Vector3(1, length_m, 1)), (from + to) * 0.5)


func _select_tool(kind: int) -> void:
	tool = kind
	for k in _tools:
		var n: Node3D = _tools[k]
		n.visible = (k == kind)
	_drill_off()
	tool_changed.emit(_tool_name())
	if xr_mode and right:
		right.trigger_haptic_pulse("haptic", 0.0, 0.3, 0.05, 0.0)


func _tip() -> Node3D:
	var n: Node3D = _tools[tool]
	return n.get_node("Pointe")


## Detection des coups en VR, a partir de la pointe de l'outil.
func _tool_process(delta: float, ctrl: XRController3D) -> void:
	if tool == ToolKind.RAYON:
		_ray_process(ctrl)
		return
	if _beam:
		_beam.visible = false
	_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	var tip := _tip().global_position
	var vel := (tip - _tip_prev) / maxf(delta, 0.001)
	_tip_prev = tip
	# Plateau touche par la pointe (sol ou mur), en coordonnees du plateau
	var b: Board = null
	var c := Vector2i(-1, -1)
	var ly := 99.0
	var prev_y := 99.0
	for cand in _targets():
		var info := cand.local_info(tip)
		var cc: Vector2i = info["cell"]
		var y: float = info["y"]
		var key := cand.get_instance_id()
		var py: float = _tip_prev_y.get(key, 99.0)
		_tip_prev_y[key] = y
		if cc.x >= 0 and y > -1.0 and y < 0.6 and b == null:
			b = cand
			c = cc
			ly = y
			prev_y = py
	var top := 0.0
	var touching := false
	var on_number := false
	if b != null:
		var i := b.idx(c)
		top = -b.tile_h if b.revealed[i] else 0.0
		touching = ly < top + 0.06 and not b.revealed[i]
		on_number = b.revealed[i] and b.adj[i] > 0 and ly < top + 0.06

	if tool == ToolKind.PIOCHE:
		var entering := prev_y >= top + 0.06
		if b == null:
			return
		if on_number and entering and _hit_cooldown <= 0.0 and vel.length() > 1.2:
			_hit_cooldown = 0.3
			Fx.sparks(self, tip, 12)
			ctrl.trigger_haptic_pulse("haptic", 0.0, 0.7, 0.08, 0.0)
			b.chord(c)
		elif touching and entering and _hit_cooldown <= 0.0:
			var speed := vel.length()
			if speed > 1.2:
				_hit_cooldown = 0.25
				var dmg := 2 if speed > 3.2 else 1
				Fx.sparks(self, tip, 14 + dmg * 8)
				ctrl.trigger_haptic_pulse("haptic", 0.0, 0.6 + 0.4 * (dmg - 1), 0.08, 0.0)
				b.hit(c, dmg)
	else:
		var trig := ctrl.get_float("trigger")
		var tool_node: Node3D = _tools[tool]
		if trig > 0.4:
			tool_node.position = Vector3(_rng.randf_range(-0.004, 0.004), _rng.randf_range(-0.004, 0.004), _rng.randf_range(-0.012, 0.012))
			ctrl.trigger_haptic_pulse("haptic", 0.0, 0.25 if not touching else 0.8, 0.05, 0.0)
			_drill_on(tip)
			if b == null:
				return
			var near := ly < top + 0.15 and not b.revealed[b.idx(c)]
			if on_number and _hit_cooldown <= 0.0:
				_hit_cooldown = 0.6
				Fx.sparks(self, tip, 10)
				b.chord(c)
			elif near:
				_drill_time += delta
				if _drill_time > 0.35:
					_drill_time = 0.0
					Fx.sparks(self, tip, 10)
					b.hit(c, 1)
		else:
			tool_node.position = Vector3.ZERO
			_drill_time = 0.0
			_drill_off()


func _drill_on(pos: Vector3) -> void:
	if _drill_sound == null or not is_instance_valid(_drill_sound):
		_drill_sound = Sfx.play("marteau", pos, -6.0)
	elif _drill_sound:
		_drill_sound.global_position = pos


func _drill_off() -> void:
	if _drill_sound and is_instance_valid(_drill_sound):
		_drill_sound.queue_free()
	_drill_sound = null


# ---------------------------------------------------------------- Modeles

func _build_tools() -> void:
	_tools[ToolKind.PIOCHE] = _make_pickaxe()
	_tools[ToolKind.MARTEAU] = _make_jackhammer()
	_tools[ToolKind.RAYON] = _make_raygun()
	for k in _tools:
		_tool_root.add_child(_tools[k])


func _mat(color: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	return m


func _part(parent: Node3D, mesh: Mesh, pos: Vector3, rot_deg: Vector3) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.position = pos
	m.rotation_degrees = rot_deg
	parent.add_child(m)
	return m


## Pioche : manche le long de -Z (dans le poing), fer pointe vers le bas.
func _make_pickaxe() -> Node3D:
	var root := Node3D.new()
	var wood := _mat(Color(0.45, 0.27, 0.13), 0.0, 0.7)
	var steel := _mat(Color(0.75, 0.75, 0.78), 0.95, 0.25)
	var grip := _mat(Color(0.12, 0.1, 0.1), 0.0, 0.9)
	var handle := CylinderMesh.new()
	handle.top_radius = 0.022
	handle.bottom_radius = 0.026
	handle.height = 0.95
	handle.material = wood
	_part(root, handle, Vector3(0, 0, -0.38), Vector3(90, 0, 0))
	var wrap := CylinderMesh.new()
	wrap.top_radius = 0.03
	wrap.bottom_radius = 0.03
	wrap.height = 0.16
	wrap.material = grip
	_part(root, wrap, Vector3(0, 0, 0.0), Vector3(90, 0, 0))
	var socket := BoxMesh.new()
	socket.size = Vector3(0.07, 0.09, 0.08)
	socket.material = steel
	_part(root, socket, Vector3(0, 0, -0.82), Vector3.ZERO)
	var blade := CylinderMesh.new()
	blade.top_radius = 0.0
	blade.bottom_radius = 0.035
	blade.height = 0.32
	blade.radial_segments = 6
	blade.material = steel
	_part(root, blade, Vector3(0, -0.19, -0.84), Vector3(180 - 15, 0, 0))
	var back := CylinderMesh.new()
	back.top_radius = 0.012
	back.bottom_radius = 0.035
	back.height = 0.24
	back.radial_segments = 6
	back.material = steel
	_part(root, back, Vector3(0, 0.15, -0.84), Vector3(-15, 0, 0))
	var tip := Node3D.new()
	tip.name = "Pointe"
	tip.position = Vector3(0, -0.35, -0.88)
	root.add_child(tip)
	return root


## Marteau-piqueur : corps le long de -Z, burin a l'avant.
func _make_jackhammer() -> Node3D:
	var root := Node3D.new()
	var yellow := _mat(Color(0.95, 0.65, 0.08), 0.3, 0.45)
	var dark := _mat(Color(0.1, 0.1, 0.11), 0.6, 0.5)
	var steel := _mat(Color(0.8, 0.8, 0.85), 0.95, 0.2)
	var bodym := CylinderMesh.new()
	bodym.top_radius = 0.075
	bodym.bottom_radius = 0.085
	bodym.height = 0.42
	bodym.material = yellow
	_part(root, bodym, Vector3(0, 0, -0.3), Vector3(90, 0, 0))
	var cap := CylinderMesh.new()
	cap.top_radius = 0.09
	cap.bottom_radius = 0.09
	cap.height = 0.08
	cap.material = dark
	_part(root, cap, Vector3(0, 0, -0.06), Vector3(90, 0, 0))
	var bar := CylinderMesh.new()
	bar.top_radius = 0.02
	bar.bottom_radius = 0.02
	bar.height = 0.42
	bar.material = dark
	_part(root, bar, Vector3(0, 0.02, 0.0), Vector3(0, 0, 90))
	var chuck := CylinderMesh.new()
	chuck.top_radius = 0.035
	chuck.bottom_radius = 0.06
	chuck.height = 0.1
	chuck.material = dark
	_part(root, chuck, Vector3(0, 0, -0.56), Vector3(-90, 0, 0))
	var bit := CylinderMesh.new()
	bit.top_radius = 0.018
	bit.bottom_radius = 0.018
	bit.height = 0.26
	bit.material = steel
	_part(root, bit, Vector3(0, 0, -0.73), Vector3(90, 0, 0))
	var point := CylinderMesh.new()
	point.top_radius = 0.0
	point.bottom_radius = 0.018
	point.height = 0.06
	point.material = steel
	_part(root, point, Vector3(0, 0, -0.89), Vector3(-90, 0, 0))
	var stripe := CylinderMesh.new()
	stripe.top_radius = 0.087
	stripe.bottom_radius = 0.087
	stripe.height = 0.04
	stripe.material = dark
	_part(root, stripe, Vector3(0, 0, -0.38), Vector3(90, 0, 0))
	var tip := Node3D.new()
	tip.name = "Pointe"
	tip.position = Vector3(0, 0, -0.92)
	root.add_child(tip)
	return root


func _make_raygun() -> Node3D:
	var root := Node3D.new()
	var body := _mat(Color(0.2, 0.22, 0.28), 0.8, 0.3)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.3, 1.0, 1.0)
	glow.emission_enabled = true
	glow.emission = Color(0.3, 1.0, 1.0)
	glow.emission_energy_multiplier = 3.0
	var grip := BoxMesh.new()
	grip.size = Vector3(0.04, 0.11, 0.05)
	grip.material = body
	_part(root, grip, Vector3(0, -0.04, 0.02), Vector3(15, 0, 0))
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.025
	barrel.bottom_radius = 0.032
	barrel.height = 0.24
	barrel.material = body
	_part(root, barrel, Vector3(0, 0.02, -0.1), Vector3(-90, 0, 0))
	for k in 3:
		var ring := CylinderMesh.new()
		ring.top_radius = 0.036
		ring.bottom_radius = 0.036
		ring.height = 0.012
		ring.material = glow
		_part(root, ring, Vector3(0, 0.02, -0.04 - k * 0.06), Vector3(-90, 0, 0))
	var nozzle := SphereMesh.new()
	nozzle.radius = 0.02
	nozzle.height = 0.04
	nozzle.material = glow
	_part(root, nozzle, Vector3(0, 0.02, -0.225), Vector3.ZERO)
	var tip := Node3D.new()
	tip.name = "Pointe"
	tip.position = Vector3(0, 0.02, -0.25)
	root.add_child(tip)
	root.visible = false
	return root


func _small_flag() -> Node3D:
	var root := Node3D.new()
	var pole := CylinderMesh.new()
	pole.top_radius = 0.006
	pole.bottom_radius = 0.006
	pole.height = 0.3
	pole.material = _mat(Color(0.85, 0.82, 0.75), 0.8, 0.3)
	_part(root, pole, Vector3(0, 0.1, 0), Vector3.ZERO)
	var cloth := BoxMesh.new()
	cloth.size = Vector3(0.12, 0.08, 0.004)
	var red := _mat(Color(0.9, 0.08, 0.05), 0.0, 0.6)
	red.emission_enabled = true
	red.emission = Color(0.6, 0.05, 0.02)
	cloth.material = red
	_part(root, cloth, Vector3(0.065, 0.21, 0), Vector3.ZERO)
	return root


func reset_highlight() -> void:
	_highlighted = -1
	_hl_board = null


## Bureau : remet le regard a l'horizontale (pour lire le menu).
func look_level() -> void:
	if body == null:
		return
	_pitch = 0.0
	_apply_look()
