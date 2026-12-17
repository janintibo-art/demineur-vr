class_name Board
extends Node3D
## Le plateau geant : cases de pierre, mines, chiffres, drapeaux.

signal game_lost(pos: Vector3)
signal game_won
signal changed

const W := 12
const H := 12
const MINES := 22
const CELL := 1.6
const TILE_H := 0.4
const GAP := 0.04

enum State { READY, PLAYING, LOST, WON }

const NUMBER_COLORS := [
	Color(0, 0, 0),
	Color(0.35, 0.65, 1.0),
	Color(0.35, 1.0, 0.4),
	Color(1.0, 0.3, 0.25),
	Color(0.75, 0.45, 1.0),
	Color(1.0, 0.6, 0.2),
	Color(0.2, 1.0, 0.95),
	Color(1.0, 1.0, 1.0),
	Color(1.0, 0.9, 0.3),
]

var state: int = State.READY
var mine: Array[bool] = []
var revealed: Array[bool] = []
var flagged: Array[bool] = []
var hp: Array[int] = []
var adj: Array[int] = []
var tiles: Array[MeshInstance3D] = []
var flags: Dictionary = {}
var start_time_ms: int = 0
var end_time_ms: int = 0
var revealed_count: int = 0

var tile_mat: ShaderMaterial
var rock_mat: ShaderMaterial
var _tile_mesh: BoxMesh
var _dynamic: Node3D
var _rng := RandomNumberGenerator.new()
var _flag_cloth: ArrayMesh
var _flag_mat: ShaderMaterial


func _ready() -> void:
	_rng.randomize()
	tile_mat = ShaderMaterial.new()
	tile_mat.shader = load("res://shaders/tile.gdshader")
	tile_mat.set_shader_parameter("half_size", (CELL - GAP) * 0.5)
	rock_mat = ShaderMaterial.new()
	rock_mat.shader = load("res://shaders/rock.gdshader")
	_tile_mesh = BoxMesh.new()
	_tile_mesh.size = Vector3(CELL - GAP, TILE_H, CELL - GAP)
	_tile_mesh.material = tile_mat
	_flag_mat = ShaderMaterial.new()
	_flag_mat.shader = load("res://shaders/flag.gdshader")
	_flag_cloth = _make_cloth()
	_build_static()
	reset()


func size_x() -> float:
	return W * CELL


func size_z() -> float:
	return H * CELL


func idx(c: Vector2i) -> int:
	return c.y * W + c.x


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < W and c.y < H


func cell_center(c: Vector2i) -> Vector3:
	return global_transform * Vector3((c.x + 0.5) * CELL - size_x() * 0.5, 0.0, (c.y + 0.5) * CELL - size_z() * 0.5)


func cell_at(world: Vector3) -> Vector2i:
	var l := global_transform.affine_inverse() * world
	var x := int(floor((l.x + size_x() * 0.5) / CELL))
	var y := int(floor((l.z + size_z() * 0.5) / CELL))
	var c := Vector2i(x, y)
	if in_bounds(c):
		return c
	return Vector2i(-1, -1)


## Hauteur du dessus de la case (0 = case intacte, -TILE_H = case cassee).
func top_height(c: Vector2i) -> float:
	if not in_bounds(c):
		return 0.0
	return -TILE_H if revealed[idx(c)] else 0.0


func is_playing() -> bool:
	return state == State.READY or state == State.PLAYING


func mines_left() -> int:
	var f := 0
	for b in flagged:
		if b:
			f += 1
	return MINES - f


func elapsed() -> float:
	if state == State.READY:
		return 0.0
	var end := end_time_ms if (state == State.LOST or state == State.WON) else Time.get_ticks_msec()
	return (end - start_time_ms) / 1000.0


func neighbors(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var n := Vector2i(c.x + dx, c.y + dy)
			if in_bounds(n):
				out.append(n)
	return out


func reset() -> void:
	if _dynamic:
		_dynamic.queue_free()
	_dynamic = Node3D.new()
	_dynamic.name = "Dynamique"
	add_child(_dynamic)
	state = State.READY
	revealed_count = 0
	mine.clear()
	revealed.clear()
	flagged.clear()
	hp.clear()
	adj.clear()
	tiles.clear()
	flags.clear()
	for i in W * H:
		mine.append(false)
		revealed.append(false)
		flagged.append(false)
		hp.append(2)
		adj.append(0)
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			var t := MeshInstance3D.new()
			t.mesh = _tile_mesh
			_dynamic.add_child(t)
			t.global_position = cell_center(c) + Vector3(0, -TILE_H * 0.5, 0)
			t.set_instance_shader_parameter("seed", _rng.randf() * 10.0)
			t.set_instance_shader_parameter("crack", 0.0)
			t.set_instance_shader_parameter("highlight", 0.0)
			tiles.append(t)
			# Petite animation : les cases sortent du sol en vague
			var target := t.position
			t.position = target + Vector3(0, -TILE_H, 0)
			var tw := t.create_tween()
			tw.tween_interval(0.02 * (x + y))
			tw.tween_property(t, "position", target, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	changed.emit()


func _place_mines(safe: Vector2i) -> void:
	var forbidden := {idx(safe): true}
	for n in neighbors(safe):
		forbidden[idx(n)] = true
	var placed := 0
	while placed < MINES:
		var i := _rng.randi_range(0, W * H - 1)
		if mine[i] or forbidden.has(i):
			continue
		mine[i] = true
		placed += 1
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			var count := 0
			for n in neighbors(c):
				if mine[idx(n)]:
					count += 1
			adj[idx(c)] = count


## Coup d'outil sur une case. Renvoie true si la case est cassee.
func hit(c: Vector2i, damage: int) -> bool:
	if not in_bounds(c) or not is_playing():
		return false
	var i := idx(c)
	if revealed[i] or flagged[i]:
		return false
	if state == State.READY:
		_place_mines(c)
		state = State.PLAYING
		start_time_ms = Time.get_ticks_msec()
	hp[i] -= damage
	if hp[i] > 0:
		tiles[i].set_instance_shader_parameter("crack", 1.0 - float(hp[i]) / 2.0)
		Sfx.play("pioche", cell_center(c), -4.0, _rng.randf_range(0.9, 1.1))
		return false
	_break(c)
	return true


func _break(c: Vector2i) -> void:
	var i := idx(c)
	if mine[i]:
		_explode(c)
		return
	_reveal_flood(c)
	changed.emit()
	if revealed_count == W * H - MINES:
		_win()


func _reveal_flood(start: Vector2i) -> void:
	var queue: Array[Vector2i] = [start]
	var dist := {idx(start): 0}
	while not queue.is_empty():
		var c: Vector2i = queue.pop_front()
		var i := idx(c)
		if revealed[i]:
			continue
		if flagged[i]:
			_remove_flag(c)
		revealed[i] = true
		revealed_count += 1
		var d: int = dist[i]
		_reveal_visual(c, d * 0.06)
		if adj[i] == 0:
			for n in neighbors(c):
				var j := idx(n)
				if not revealed[j] and not mine[j] and not dist.has(j):
					dist[j] = d + 1
					queue.append(n)


func _reveal_visual(c: Vector2i, delay: float) -> void:
	var i := idx(c)
	var t := tiles[i]
	var pos := cell_center(c)
	var number := adj[i]
	var tw := t.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		Fx.dust(self, pos + Vector3(0, -0.1, 0), rock_mat)
		if delay < 0.5:
			Sfx.play("casse", pos, -2.0 - delay * 10.0, _rng.randf_range(0.85, 1.15))
		_spawn_chunks(pos)
		t.visible = false
		if number > 0:
			_spawn_number(c, number))


func _spawn_chunks(pos: Vector3) -> void:
	for k in 6:
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(_rng.randf_range(0.3, 0.55), _rng.randf_range(0.15, 0.3), _rng.randf_range(0.3, 0.55))
		b.material = tile_mat
		m.mesh = b
		_dynamic.add_child(m)
		var off := Vector3(_rng.randf_range(-0.45, 0.45), -0.15, _rng.randf_range(-0.45, 0.45))
		m.global_position = pos + off
		m.rotation = Vector3(_rng.randf() * 3.0, _rng.randf() * 3.0, _rng.randf() * 3.0)
		var out := off.normalized() * _rng.randf_range(0.4, 1.0)
		var up := _rng.randf_range(0.4, 1.0)
		var tw := m.create_tween().set_parallel(true)
		tw.tween_property(m, "position:y", m.position.y + up, 0.25).set_ease(Tween.EASE_OUT)
		tw.tween_property(m, "position:x", m.position.x + out.x, 0.7)
		tw.tween_property(m, "position:z", m.position.z + out.z, 0.7)
		tw.tween_property(m, "rotation", m.rotation + Vector3(4, 3, 2), 0.7)
		tw.chain().tween_property(m, "position:y", m.position.y - 0.7, 0.45).set_ease(Tween.EASE_IN)
		tw.chain().tween_property(m, "scale", Vector3.ONE * 0.01, 0.3)
		tw.chain().tween_callback(m.queue_free)


func _spawn_number(c: Vector2i, number: int) -> void:
	var l := Label3D.new()
	l.text = str(number)
	l.font_size = 220
	l.pixel_size = 0.005
	l.outline_size = 36
	l.modulate = NUMBER_COLORS[number] * 1.6
	l.modulate.a = 1.0
	l.outline_modulate = Color(0.05, 0.03, 0.02, 1.0)
	l.shaded = false
	l.double_sided = true
	l.no_depth_test = false
	_dynamic.add_child(l)
	l.global_position = cell_center(c) + Vector3(0, -TILE_H + 0.02, 0)
	l.rotation = Vector3(-PI * 0.5, 0, 0)
	l.scale = Vector3.ONE * 0.2
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func toggle_flag(c: Vector2i) -> void:
	if not in_bounds(c) or not is_playing():
		return
	var i := idx(c)
	if revealed[i]:
		return
	if flagged[i]:
		_remove_flag(c)
	else:
		flagged[i] = true
		var f := _make_flag_node()
		_dynamic.add_child(f)
		f.global_position = cell_center(c) + Vector3(0, 1.2, 0)
		f.rotation.y = _rng.randf_range(-0.4, 0.4)
		var tw := f.create_tween()
		tw.tween_property(f, "global_position", cell_center(c), 0.25).set_ease(Tween.EASE_IN)
		flags[i] = f
	Sfx.play("drapeau", cell_center(c), -3.0)
	changed.emit()


func _remove_flag(c: Vector2i) -> void:
	var i := idx(c)
	flagged[i] = false
	if flags.has(i):
		var f: Node3D = flags[i]
		flags.erase(i)
		var tw := f.create_tween()
		tw.tween_property(f, "scale", Vector3.ONE * 0.01, 0.2)
		tw.tween_callback(f.queue_free)


func _make_cloth() -> ArrayMesh:
	var pm := PlaneMesh.new()
	pm.size = Vector2(0.7, 0.45)
	pm.subdivide_width = 10
	pm.subdivide_depth = 4
	pm.orientation = PlaneMesh.FACE_Z
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, pm.get_mesh_arrays())
	return am


func _make_flag_node() -> Node3D:
	var root := Node3D.new()
	var pole := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.025
	cyl.bottom_radius = 0.035
	cyl.height = 1.6
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = Color(0.85, 0.82, 0.75)
	pmat.metallic = 0.8
	pmat.roughness = 0.3
	cyl.material = pmat
	pole.mesh = cyl
	pole.position = Vector3(0, 0.8, 0)
	root.add_child(pole)
	var cloth := MeshInstance3D.new()
	cloth.mesh = _flag_cloth
	cloth.material_override = _flag_mat
	cloth.position = Vector3(0.37, 1.35, 0)
	root.add_child(cloth)
	var base := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.06
	cone.bottom_radius = 0.22
	cone.height = 0.12
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.12, 0.1, 0.1)
	cone.material = bmat
	base.mesh = cone
	base.position = Vector3(0, 0.06, 0)
	root.add_child(base)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.25, 0.15)
	glow.light_energy = 0.6
	glow.omni_range = 1.6
	glow.position = Vector3(0.3, 1.3, 0.2)
	root.add_child(glow)
	return root


func make_mine_node(armed: bool) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.38
	sph.height = 0.76
	var mm := StandardMaterial3D.new()
	mm.albedo_color = Color(0.08, 0.08, 0.09)
	mm.metallic = 0.9
	mm.roughness = 0.35
	sph.material = mm
	body.mesh = sph
	root.add_child(body)
	var spike_mesh := CylinderMesh.new()
	spike_mesh.top_radius = 0.0
	spike_mesh.bottom_radius = 0.08
	spike_mesh.height = 0.3
	spike_mesh.material = mm
	var dirs := [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK,
		Vector3(1, 1, 1).normalized(), Vector3(-1, 1, 1).normalized(), Vector3(1, 1, -1).normalized(), Vector3(-1, 1, -1).normalized()]
	for d in dirs:
		var s := MeshInstance3D.new()
		s.mesh = spike_mesh
		var dir: Vector3 = d
		var b := Basis()
		if absf(dir.dot(Vector3.UP)) > 0.99:
			b = Basis() if dir.y > 0.0 else Basis(Vector3.RIGHT, PI)
		else:
			var axis := Vector3.UP.cross(dir).normalized()
			b = Basis(axis, Vector3.UP.angle_to(dir))
		s.transform = Transform3D(b, dir * 0.45)
		root.add_child(s)
	var lamp := MeshInstance3D.new()
	var ls := SphereMesh.new()
	ls.radius = 0.08
	ls.height = 0.16
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(4.0, 0.3, 0.2) if armed else Color(0.3, 1.5, 0.4)
	ls.material = lm
	lamp.mesh = ls
	lamp.position = Vector3(0, 0.36, 0.2)
	root.add_child(lamp)
	return root


func _explode(c: Vector2i) -> void:
	state = State.LOST
	end_time_ms = Time.get_ticks_msec()
	var i := idx(c)
	revealed[i] = true
	tiles[i].visible = false
	var pos := cell_center(c) + Vector3(0, -TILE_H, 0)
	Fx.explosion(_dynamic, pos, 1.0, rock_mat)
	Sfx.play("explosion", pos, 6.0)
	game_lost.emit(pos)
	changed.emit()
	# Les autres mines sautent en chaine, de la plus proche a la plus lointaine
	var others: Array = []
	for y in H:
		for x in W:
			var o := Vector2i(x, y)
			if mine[idx(o)] and o != c:
				others.append(o)
	others.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - c).length() < Vector2(b - c).length())
	var delay := 0.6
	for o in others:
		var oc: Vector2i = o
		var oi := idx(oc)
		var t := get_tree().create_timer(delay)
		t.timeout.connect(func() -> void:
			if state != State.LOST:
				return
			if flagged[oi]:
				# Mine bien trouvee : on la montre desamorcee
				var safe := make_mine_node(false)
				_dynamic.add_child(safe)
				safe.global_position = cell_center(oc) + Vector3(0, 0.45, 0)
				return
			tiles[oi].visible = false
			var p := cell_center(oc) + Vector3(0, -TILE_H, 0)
			var m := make_mine_node(true)
			_dynamic.add_child(m)
			m.global_position = p + Vector3(0, 0.35, 0)
			Fx.explosion(_dynamic, p, 0.45, rock_mat)
			Sfx.play("petite_explosion", p, 0.0, _rng.randf_range(0.8, 1.2)))
		delay += 0.22


func _win() -> void:
	state = State.WON
	end_time_ms = Time.get_ticks_msec()
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			if mine[idx(c)] and not flagged[idx(c)]:
				toggle_flag_force(c)
	Sfx.play("victoire", global_position + Vector3(0, 3, 0), 2.0)
	game_won.emit()
	changed.emit()


func toggle_flag_force(c: Vector2i) -> void:
	var i := idx(c)
	flagged[i] = true
	var f := _make_flag_node()
	_dynamic.add_child(f)
	f.global_position = cell_center(c)
	flags[i] = f


## Construit le socle : sol sous les cases, cadre en bronze.
func _build_static() -> void:
	var ground := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(size_x(), 0.3, size_z())
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://shaders/ground.gdshader")
	gm.material = gmat
	ground.mesh = gm
	ground.position = Vector3(0, -TILE_H - 0.15, 0)
	add_child(ground)

	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.62, 0.42, 0.22)
	bronze.metallic = 0.9
	bronze.roughness = 0.32
	var stone := ShaderMaterial.new()
	stone.shader = load("res://shaders/rock.gdshader")
	stone.set_shader_parameter("moss_color", Color(0.45, 0.42, 0.40))

	var border := 2.4
	var sx := size_x()
	var sz := size_z()
	# Chemin de ronde en pierre autour du plateau
	var walk := [
		[Vector3(0, -0.2, -(sz + border) * 0.5), Vector3(sx + border * 2.0, 0.4, border)],
		[Vector3(0, -0.2, (sz + border) * 0.5), Vector3(sx + border * 2.0, 0.4, border)],
		[Vector3(-(sx + border) * 0.5, -0.2, 0), Vector3(border, 0.4, sz)],
		[Vector3((sx + border) * 0.5, -0.2, 0), Vector3(border, 0.4, sz)],
	]
	for w in walk:
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = w[1]
		b.material = stone
		m.mesh = b
		m.position = w[0]
		add_child(m)
	# Cadre en bronze facon demineur
	var rails := [
		[Vector3(0, 0.06, -sz * 0.5 - 0.1), Vector3(sx + 0.4, 0.12, 0.2)],
		[Vector3(0, 0.06, sz * 0.5 + 0.1), Vector3(sx + 0.4, 0.12, 0.2)],
		[Vector3(-sx * 0.5 - 0.1, 0.06, 0), Vector3(0.2, 0.12, sz)],
		[Vector3(sx * 0.5 + 0.1, 0.06, 0), Vector3(0.2, 0.12, sz)],
	]
	for r in rails:
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = r[1]
		b.material = bronze
		m.mesh = b
		m.position = r[0]
		add_child(m)
	# Rivets
	var rivet := SphereMesh.new()
	rivet.radius = 0.06
	rivet.height = 0.08
	rivet.material = bronze
	for k in range(0, W + 1):
		for side in [-1.0, 1.0]:
			var m := MeshInstance3D.new()
			m.mesh = rivet
			m.position = Vector3(-sx * 0.5 + k * CELL, 0.13, side * (sz * 0.5 + 0.1))
			add_child(m)
			var m2 := MeshInstance3D.new()
			m2.mesh = rivet
			m2.position = Vector3(side * (sx * 0.5 + 0.1), 0.13, -sz * 0.5 + k * CELL)
			add_child(m2)
