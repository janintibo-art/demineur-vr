class_name Board
extends Node3D
## Le plateau geant : cases de pierre, mines, chiffres, drapeaux.
## Les cases et les chiffres sont dessines en MultiMesh (rapide sur Quest).

signal game_lost(pos: Vector3)
signal game_won
signal changed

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

var W := 12
var H := 12
var MINES := 22
## Taille d'une case et epaisseur (1.6 m au sol, plus petit pour les murs du labyrinthe)
var cell := 1.6
var tile_h := 0.4
## Mur du labyrinthe : pas de chemin de ronde autour
var compact := false
var explosion_scale := 1.0

var state: int = State.READY
var mine: Array[bool] = []
var revealed: Array[bool] = []
var flagged: Array[bool] = []
var hp: Array[int] = []
var adj: Array[int] = []
var flags: Dictionary = {}
var start_time_ms: int = 0
var end_time_ms: int = 0
var revealed_count: int = 0
var paused := false
var _paused_at_ms: int = 0

var tile_mat: ShaderMaterial
var rock_mat: ShaderMaterial
var _tile_mesh: BoxMesh
var _tiles_mm: MultiMesh
var _tile_xf: Array[Transform3D] = []
var _tile_data: Array[Color] = []
var _num_mm: Array[MultiMesh] = []
var _dynamic: Node3D
var _static: Node3D
var _rng := RandomNumberGenerator.new()
var _flag_cloth: ArrayMesh
var _flag_mat: ShaderMaterial


func _ready() -> void:
	_rng.randomize()
	tile_mat = ShaderMaterial.new()
	tile_mat.shader = load("res://shaders/tile.gdshader")
	rock_mat = ShaderMaterial.new()
	rock_mat.shader = load("res://shaders/rock.gdshader")
	_flag_mat = ShaderMaterial.new()
	_flag_mat.shader = load("res://shaders/flag.gdshader")
	_flag_cloth = _make_cloth()
	reset()


## Change la taille du plateau (avant reset).
func configure(w: int, h: int, mines: int, p_cell: float = 1.6, p_tile_h: float = 0.4, p_compact: bool = false) -> void:
	W = w
	H = h
	MINES = mines
	cell = p_cell
	tile_h = p_tile_h
	compact = p_compact
	cube_n = 0


# ---------------------------------------------------------------- Cube
## Mode Cube : les 6 faces interieures d'une piece forment un seul demineur.
## Les cases sont rangees face par face : W = n, H = 6 n (face = y / n).
## Les voisines passent d'une face a l'autre par les aretes et les coins.
var cube_n := 0
var _cube_nb: Array = []          ## par case : Array[Vector2i] des voisines
var _face_xf: Array[Transform3D] = []   ## par face : repere local (x, normale vers l'interieur, z)


func configure_cube(n: int, mines: int, p_cell: float, p_tile_h: float) -> void:
	configure(n, n * 6, mines, p_cell, p_tile_h, true)
	cube_n = n
	_build_cube_tables()


func _build_cube_tables() -> void:
	var n := cube_n
	var half := n * 0.5
	# centre de chaque face (en cases) et ses axes : x, normale, z (z = vers le bas sur les murs)
	var faces := [
		[Vector3(0, 0, 0), Vector3.RIGHT, Vector3.UP, Vector3.BACK],            # sol
		[Vector3(0, n, 0), Vector3.RIGHT, Vector3.DOWN, Vector3.FORWARD],       # plafond
		[Vector3(0, half, -half), Vector3.RIGHT, Vector3.BACK, Vector3.DOWN],   # mur nord
		[Vector3(0, half, half), Vector3.LEFT, Vector3.FORWARD, Vector3.DOWN],  # mur sud
		[Vector3(-half, half, 0), Vector3.FORWARD, Vector3.RIGHT, Vector3.DOWN],# mur ouest
		[Vector3(half, half, 0), Vector3.BACK, Vector3.LEFT, Vector3.DOWN],     # mur est
	]
	_face_xf.clear()
	for f in faces:
		_face_xf.append(Transform3D(Basis(f[1], f[2], f[3]), f[0]))
	# position 3D (en cases) du centre de chaque case, puis voisines = distance de Tchebychev <= 1
	var pos: Array[Vector3] = []
	var grid := {}
	for i in W * H:
		var c := coord(i)
		var f := c.y / n
		var u := c.x
		var v := c.y % n
		var xf := _face_xf[f]
		var p := xf.origin + xf.basis.x * (u + 0.5 - half) + xf.basis.z * (v + 0.5 - half)
		pos.append(p)
		var key := Vector3i(floori(p.x), floori(p.y), floori(p.z))
		if not grid.has(key):
			grid[key] = []
		grid[key].append(i)
	_cube_nb.clear()
	for i in W * H:
		var p := pos[i]
		var out: Array[Vector2i] = []
		var k0 := Vector3i(floori(p.x), floori(p.y), floori(p.z))
		for dx in range(-2, 3):
			for dy in range(-2, 3):
				for dz in range(-2, 3):
					var key := k0 + Vector3i(dx, dy, dz)
					if not grid.has(key):
						continue
					for j in grid[key]:
						if j == i:
							continue
						var d: Vector3 = (pos[j] - p).abs()
						if maxf(d.x, maxf(d.y, d.z)) <= 1.01:
							out.append(coord(j))
		_cube_nb.append(out)


func face_of(c: Vector2i) -> int:
	return c.y / cube_n if cube_n > 0 else 0


## Repere local d'une case : origine sur le dessus de la case, axe Y vers le joueur.
func cell_xf(c: Vector2i) -> Transform3D:
	if cube_n == 0:
		return Transform3D(Basis(), Vector3((c.x + 0.5) * cell - size_x() * 0.5, 0.0, (c.y + 0.5) * cell - size_z() * 0.5))
	var half := cube_n * 0.5
	var xf := _face_xf[c.y / cube_n]
	var p := xf.origin + xf.basis.x * (c.x + 0.5 - half) + xf.basis.z * (c.y % cube_n + 0.5 - half)
	return Transform3D(xf.basis, p * cell)


## Orientation d'une case dans le monde (pour l'anneau de visee).
func cell_basis(c: Vector2i) -> Basis:
	return global_transform.basis * cell_xf(c).basis


func neighbors_table() -> Array:
	var out: Array = []
	for i in W * H:
		var lst := PackedInt32Array()
		for nb in neighbors(coord(i)):
			lst.append(idx(nb))
		out.append(lst)
	return out


func _cube_ray(from: Vector3, dir: Vector3, kind: String, max_dist: float) -> Dictionary:
	var inv := global_transform.affine_inverse()
	var lf := inv * from
	var ld := inv.basis * dir
	var half := cube_n * 0.5
	var best := {}
	var best_t := INF
	for f in 6:
		var xf := _face_xf[f]
		var nrm := xf.basis.y
		var den := ld.dot(nrm)
		if den > -0.02:
			continue
		var plane_p := xf.origin * cell + nrm * (0.0 if kind == "intacte" else -tile_h)
		var t := (plane_p - lf).dot(nrm) / den
		if t < 0.0 or t >= best_t:
			continue
		var q := lf + ld * t
		var rel := q - xf.origin * cell
		var u := int(floor(rel.dot(xf.basis.x) / cell + half))
		var v := int(floor(rel.dot(xf.basis.z) / cell + half))
		if u < 0 or v < 0 or u >= cube_n or v >= cube_n:
			continue
		var c := Vector2i(u, f * cube_n + v)
		var i := idx(c)
		if kind == "intacte" and revealed[i]:
			continue
		if kind == "chiffre" and (not revealed[i] or adj[i] == 0):
			continue
		var point := global_transform * q
		if from.distance_to(point) > max_dist:
			continue
		best_t = t
		best = {"board": self, "cell": c, "dist": from.distance_to(point), "point": point}
	return best


func _cube_local_info(world: Vector3) -> Dictionary:
	var l := global_transform.affine_inverse() * world
	var half := cube_n * 0.5
	var best := {"cell": Vector2i(-1, -1), "y": 99.0}
	for f in 6:
		var xf := _face_xf[f]
		var rel := l - xf.origin * cell
		var y := rel.dot(xf.basis.y)
		if y < -1.0 or y > 0.6 or absf(y) >= absf(float(best["y"])):
			continue
		var u := int(floor(rel.dot(xf.basis.x) / cell + half))
		var v := int(floor(rel.dot(xf.basis.z) / cell + half))
		if u < 0 or v < 0 or u >= cube_n or v >= cube_n:
			continue
		best = {"cell": Vector2i(u, f * cube_n + v), "y": y}
	return best


func set_vein_color(c: Color) -> void:
	tile_mat.set_shader_parameter("vein_color", c)


func size_x() -> float:
	return W * cell


func size_z() -> float:
	return H * cell


func idx(c: Vector2i) -> int:
	return c.y * W + c.x


func coord(i: int) -> Vector2i:
	return Vector2i(i % W, i / W)


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < W and c.y < H


func cell_center(c: Vector2i) -> Vector3:
	return global_transform * cell_xf(c).origin


## Point du monde au-dessus de la case, a la hauteur h (dans le repere du plateau).
func cell_point(c: Vector2i, h: float) -> Vector3:
	var xf := cell_xf(c)
	return global_transform * (xf.origin + xf.basis.y * h)


## Rayon vers le plateau. kind "intacte" : case pas encore cassee ;
## kind "chiffre" : chiffre deja revele. Renvoie {} ou {cell, dist, point}.
func ray_aim(from: Vector3, dir: Vector3, kind: String, max_dist: float = 14.0) -> Dictionary:
	if cube_n > 0:
		return _cube_ray(from, dir, kind, max_dist)
	var inv := global_transform.affine_inverse()
	var lf := inv * from
	var ld := inv.basis * dir
	if ld.y > -0.02:
		return {}
	var ly := 0.0 if kind == "intacte" else -tile_h
	var t := (ly - lf.y) / ld.y
	if t < 0.0:
		return {}
	var lp := lf + ld * t
	var point := global_transform * lp
	var dist := from.distance_to(point)
	if dist > max_dist:
		return {}
	var c := Vector2i(int(floor((lp.x + size_x() * 0.5) / cell)), int(floor((lp.z + size_z() * 0.5) / cell)))
	if not in_bounds(c):
		return {}
	var i := idx(c)
	if kind == "intacte" and revealed[i]:
		return {}
	if kind == "chiffre" and (not revealed[i] or adj[i] == 0):
		return {}
	return {"board": self, "cell": c, "dist": dist, "point": point}


## Position d'un point (pointe d'outil) par rapport au plateau : {cell, y local}.
func local_info(world: Vector3) -> Dictionary:
	if cube_n > 0:
		return _cube_local_info(world)
	var l := global_transform.affine_inverse() * world
	var c := Vector2i(int(floor((l.x + size_x() * 0.5) / cell)), int(floor((l.z + size_z() * 0.5) / cell)))
	return {"cell": c if in_bounds(c) else Vector2i(-1, -1), "y": l.y}


func cell_at(world: Vector3) -> Vector2i:
	if cube_n > 0:
		return Vector2i(-1, -1)
	var l := global_transform.affine_inverse() * world
	var x := int(floor((l.x + size_x() * 0.5) / cell))
	var y := int(floor((l.z + size_z() * 0.5) / cell))
	var c := Vector2i(x, y)
	if in_bounds(c):
		return c
	return Vector2i(-1, -1)


## Hauteur du dessus de la case (0 = case intacte, -tile_h = case cassee).
func top_height(c: Vector2i) -> float:
	if not in_bounds(c):
		return 0.0
	return -tile_h if revealed[idx(c)] else 0.0


func is_playing() -> bool:
	return (state == State.READY or state == State.PLAYING) and not paused


func is_over() -> bool:
	return state == State.LOST or state == State.WON


func mines_left() -> int:
	var f := 0
	for b in flagged:
		if b:
			f += 1
	return MINES - f


func elapsed() -> float:
	if state == State.READY:
		return 0.0
	var end := Time.get_ticks_msec()
	if is_over():
		end = end_time_ms
	elif paused:
		end = _paused_at_ms
	return (end - start_time_ms) / 1000.0


func set_paused(p: bool) -> void:
	if p == paused:
		return
	paused = p
	if p:
		_paused_at_ms = Time.get_ticks_msec()
	elif state == State.PLAYING:
		start_time_ms += Time.get_ticks_msec() - _paused_at_ms


func neighbors(c: Vector2i) -> Array[Vector2i]:
	if cube_n > 0:
		return _cube_nb[idx(c)]
	var out: Array[Vector2i] = []
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var n := Vector2i(c.x + dx, c.y + dy)
			if in_bounds(n):
				out.append(n)
	return out


func reset(animate: bool = true) -> void:
	if _dynamic:
		_dynamic.queue_free()
	if _static:
		_static.queue_free()
	_static = Node3D.new()
	add_child(_static)
	_build_static()
	_dynamic = Node3D.new()
	_dynamic.name = "Dynamique"
	add_child(_dynamic)
	state = State.READY
	paused = false
	revealed_count = 0
	mine.clear()
	revealed.clear()
	flagged.clear()
	hp.clear()
	adj.clear()
	flags.clear()
	_tile_xf.clear()
	_tile_data.clear()
	for i in W * H:
		mine.append(false)
		revealed.append(false)
		flagged.append(false)
		hp.append(2)
		adj.append(0)

	# Cases : un seul MultiMesh
	tile_mat.set_shader_parameter("half_size", (cell - GAP) * 0.5)
	tile_mat.set_shader_parameter("bevel", 0.13 * cell / 1.6)
	_tile_mesh = BoxMesh.new()
	_tile_mesh.size = Vector3(cell - GAP, tile_h, cell - GAP)
	_tiles_mm = MultiMesh.new()
	_tiles_mm.transform_format = MultiMesh.TRANSFORM_3D
	_tiles_mm.use_custom_data = true
	_tiles_mm.mesh = _tile_mesh
	_tiles_mm.instance_count = W * H
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _tiles_mm
	mmi.material_override = tile_mat
	_dynamic.add_child(mmi)
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			var cx := cell_xf(c)
			var xf := Transform3D(cx.basis, cx.origin + cx.basis.y * (-tile_h * 0.5))
			_tile_xf.append(xf)
			var d := Color(_rng.randf(), 0.0, 0.0, 0.0)
			_tile_data.append(d)
			_tiles_mm.set_instance_transform(idx(c), xf)
			_tiles_mm.set_instance_custom_data(idx(c), d)

	# Chiffres en 3D : un MultiMesh par chiffre
	_num_mm.clear()
	_num_mm.append(null)
	for n in range(1, 9):
		var tm := TextMesh.new()
		tm.text = str(n)
		tm.font_size = 64
		tm.pixel_size = 0.02 * cell / 1.6
		tm.depth = 0.06
		tm.curve_step = 2.0
		var m := StandardMaterial3D.new()
		var col: Color = NUMBER_COLORS[n]
		m.albedo_color = col
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 1.4
		m.roughness = 0.4
		tm.material = m
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = tm
		mm.instance_count = W * H
		mm.visible_instance_count = 0
		var inst := MultiMeshInstance3D.new()
		inst.multimesh = mm
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dynamic.add_child(inst)
		_num_mm.append(mm)

	if animate:
		var tw := create_tween()
		tw.tween_method(_rise_tiles, 0.0, 1.0, 0.9)
	changed.emit()


func _rise_tiles(t: float) -> void:
	if _tiles_mm == null:
		return
	var span := float(W + H)
	for i in W * H:
		if revealed[i]:
			continue
		var c := coord(i)
		var local_t := clampf((t * (span * 0.45 + 8.0) - (c.x + c.y) * 0.45) / 8.0, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - local_t, 3.0)
		var xf := _tile_xf[i]
		xf.origin -= xf.basis.y * ((1.0 - e) * tile_h)
		_tiles_mm.set_instance_transform(i, xf)


func _hide_tile(i: int) -> void:
	_tiles_mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.001), _tile_xf[i].origin + Vector3(0, -5, 0)))


func set_tile_crack(i: int, v: float) -> void:
	_tile_data[i].g = v
	_tiles_mm.set_instance_custom_data(i, _tile_data[i])


func set_tile_highlight(i: int, v: float) -> void:
	if i < 0 or i >= _tile_data.size():
		return
	_tile_data[i].b = v
	_tiles_mm.set_instance_custom_data(i, _tile_data[i])


## Place les mines apres le premier coup. On tire des grilles jusqu'a en
## trouver une qu'on peut finir sans jamais deviner (voir Logic).
var last_attempts := 0
var last_logical := false


func _place_mines(safe: Vector2i) -> void:
	var forbidden := {idx(safe): true}
	for n in neighbors(safe):
		forbidden[idx(n)] = true
	var free_cells := W * H - forbidden.size()
	var target := mini(MINES, free_cells)
	var t0 := Time.get_ticks_msec()
	var budget := 2500 if OS.has_feature("mobile") else 1500
	last_attempts = 0
	last_logical = false
	var table: Array = neighbors_table() if cube_n > 0 else []
	while true:
		last_attempts += 1
		for i in W * H:
			mine[i] = false
		var placed := 0
		while placed < target:
			var i := _rng.randi_range(0, W * H - 1)
			if mine[i] or forbidden.has(i):
				continue
			mine[i] = true
			placed += 1
		if Logic.solvable(W, H, mine, idx(safe), table):
			last_logical = true
			break
		if Time.get_ticks_msec() - t0 > budget:
			break
	_compute_adj()


func _compute_adj() -> void:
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
		set_tile_crack(i, 1.0 - float(hp[i]) / 2.0)
		Sfx.play("pioche", cell_center(c), -4.0, _rng.randf_range(0.9, 1.1))
		changed.emit()
		return false
	_break(c)
	return true


## Casse d'un coup toutes les cases sans mine (bonus dynamite).
func solve() -> void:
	if not is_playing():
		return
	for i in W * H:
		if not is_playing():
			break
		if not mine[i] and not revealed[i]:
			hp[i] = 0
			_break(coord(i))


## Coup sur un chiffre deja revele : si autant de drapeaux que le chiffre
## l'entourent, toutes les autres cases voisines cassent d'un coup.
## Renvoie true si quelque chose a casse.
func chord(c: Vector2i) -> bool:
	if not in_bounds(c) or not is_playing():
		return false
	var i := idx(c)
	if not revealed[i] or adj[i] == 0:
		return false
	var flags_around := 0
	var hidden: Array[Vector2i] = []
	for n in neighbors(c):
		var j := idx(n)
		if flagged[j]:
			flags_around += 1
		elif not revealed[j]:
			hidden.append(n)
	if hidden.is_empty():
		return false
	if flags_around != adj[i]:
		# Pas le bon nombre de drapeaux : les voisines tremblent, rien ne casse
		Sfx.play("pioche", cell_center(c), -8.0, 0.7)
		for n in hidden:
			_shake_tile(idx(n))
		return false
	for n in hidden:
		if not is_playing():
			break
		var j := idx(n)
		if not revealed[j]:
			hp[j] = 0
			_break(n)
	return true


func _shake_tile(i: int) -> void:
	var base := _tile_xf[i]
	var tw := _dynamic.create_tween()
	tw.tween_method(func(t: float) -> void:
		if revealed[i]:
			return
		var off := Vector3(sin(t * 40.0) * 0.04 * (1.0 - t), 0, 0)
		_tiles_mm.set_instance_transform(i, Transform3D(base.basis, base.origin + off)),
		0.0, 1.0, 0.35)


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
	var order := 0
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
		_reveal_visual(c, d * 0.06, order < 24)
		order += 1
		if adj[i] == 0:
			for n in neighbors(c):
				var j := idx(n)
				if not revealed[j] and not mine[j] and not dist.has(j):
					dist[j] = d + 1
					queue.append(n)


func _reveal_visual(c: Vector2i, delay: float, rich: bool) -> void:
	var i := idx(c)
	var pos := cell_center(c)
	var number := adj[i]
	var tw := _dynamic.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_callback(func() -> void:
		if rich:
			Fx.dust(_dynamic, cell_point(c, -0.1), rock_mat)
			_spawn_chunks(pos)
		if delay < 0.5:
			Sfx.play("casse", pos, -2.0 - delay * 10.0, _rng.randf_range(0.85, 1.15))
		_hide_tile(i)
		if number > 0:
			_spawn_number(c, number, true))


func _spawn_chunks(pos: Vector3) -> void:
	for k in 5:
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(_rng.randf_range(0.3, 0.55), _rng.randf_range(0.15, 0.3), _rng.randf_range(0.3, 0.55)) * (cell / 1.6)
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


func _spawn_number(c: Vector2i, number: int, animate: bool) -> void:
	var mm := _num_mm[number]
	var slot := mm.visible_instance_count
	mm.visible_instance_count = slot + 1
	var cx := cell_xf(c)
	var base := Transform3D(cx.basis * Basis(Vector3.RIGHT, -PI * 0.5), cx.origin + cx.basis.y * (-tile_h + 0.01))
	if not animate:
		mm.set_instance_transform(slot, base)
		return
	mm.set_instance_transform(slot, Transform3D(base.basis.scaled(Vector3.ONE * 0.2), base.origin))
	var tw := _dynamic.create_tween()
	tw.tween_method(func(s: float) -> void:
		mm.set_instance_transform(slot, Transform3D(base.basis.scaled(Vector3.ONE * s), base.origin)),
		0.2, 1.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func toggle_flag(c: Vector2i) -> void:
	if not in_bounds(c) or not is_playing():
		return
	var i := idx(c)
	if revealed[i]:
		return
	if flagged[i]:
		_remove_flag(c)
	else:
		_add_flag(c, true)
	Sfx.play("drapeau", cell_center(c), -3.0)
	changed.emit()


func _add_flag(c: Vector2i, animate: bool) -> void:
	var i := idx(c)
	flagged[i] = true
	var f := _make_flag_node()
	_dynamic.add_child(f)
	var cx := cell_xf(c)
	f.basis = (cx.basis * Basis(Vector3.UP, _rng.randf_range(-0.4, 0.4))).scaled(Vector3.ONE * cell / 1.6)
	var base := cx.origin
	if animate:
		f.position = base + cx.basis.y * (1.2 * cell / 1.6)
		var tw := f.create_tween()
		tw.tween_property(f, "position", base, 0.25).set_ease(Tween.EASE_IN)
	else:
		f.position = base
	flags[i] = f


func _remove_flag(c: Vector2i) -> void:
	var i := idx(c)
	flagged[i] = false
	if flags.has(i):
		var f: Node3D = flags[i]
		flags.erase(i)
		var tw := f.create_tween()
		tw.tween_property(f, "scale", Vector3.ONE * 0.01 * cell / 1.6, 0.2)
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
	cyl.radial_segments = 8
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
	cone.radial_segments = 8
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.12, 0.1, 0.1)
	cone.material = bmat
	base.mesh = cone
	base.position = Vector3(0, 0.06, 0)
	root.add_child(base)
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
	_hide_tile(i)
	var pos := cell_point(c, -tile_h)
	Fx.explosion(_dynamic, pos, explosion_scale, rock_mat)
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
	var dyn := _dynamic
	for k in others.size():
		var oc: Vector2i = others[k]
		var oi := idx(oc)
		var big := k < 25
		var t := Timer.new()
		t.one_shot = true
		t.wait_time = delay
		dyn.add_child(t)
		t.timeout.connect(func() -> void:
			t.queue_free()
			if flagged[oi]:
				# Mine bien trouvee : on la montre desamorcee
				var safe := make_mine_node(false)
				dyn.add_child(safe)
				safe.global_position = cell_point(oc, 0.45 * cell / 1.6)
				safe.scale = Vector3.ONE * cell / 1.6
				return
			_hide_tile(oi)
			var p := cell_point(oc, -tile_h)
			var m := make_mine_node(true)
			dyn.add_child(m)
			m.global_position = cell_point(oc, -tile_h + 0.35 * cell / 1.6)
			m.scale = Vector3.ONE * cell / 1.6
			if big:
				Fx.explosion(dyn, p, 0.45 * explosion_scale, rock_mat)
				Sfx.play("petite_explosion", p, 0.0, _rng.randf_range(0.8, 1.2)))
		t.start()
		delay += 0.22 if k < 25 else 0.05


func _win() -> void:
	state = State.WON
	end_time_ms = Time.get_ticks_msec()
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			if mine[idx(c)] and not flagged[idx(c)]:
				_add_flag(c, false)
	Sfx.play("victoire", global_position + Vector3(0, 3, 0), 2.0)
	game_won.emit()
	changed.emit()


# ---------------------------------------------------------------- Sauvegarde

func export_state() -> Dictionary:
	var mines_idx: Array[int] = []
	var rev: Array[int] = []
	var fl: Array[int] = []
	var cracked: Array[int] = []
	for i in W * H:
		if mine[i]:
			mines_idx.append(i)
		if revealed[i]:
			rev.append(i)
		if flagged[i]:
			fl.append(i)
		if hp[i] < 2:
			cracked.append(i)
	return {
		"w": W, "h": H, "mines_total": MINES,
		"state": state,
		"elapsed": elapsed(),
		"mines": mines_idx, "revealed": rev, "flagged": fl, "cracked": cracked,
	}


func import_state(d: Dictionary) -> bool:
	if int(d.get("w", 0)) != W or int(d.get("h", 0)) != H:
		return false
	reset(false)
	for v in d.get("mines", []):
		mine[int(v)] = true
	_compute_adj()
	for v in d.get("revealed", []):
		var i := int(v)
		revealed[i] = true
		revealed_count += 1
		_hide_tile(i)
		if adj[i] > 0:
			_spawn_number(coord(i), adj[i], false)
	for v in d.get("flagged", []):
		_add_flag(coord(int(v)), false)
	for v in d.get("cracked", []):
		var i := int(v)
		hp[i] = 1
		set_tile_crack(i, 0.5)
	var st := int(d.get("state", State.READY))
	state = State.PLAYING if st == State.PLAYING else State.READY
	start_time_ms = Time.get_ticks_msec() - int(float(d.get("elapsed", 0.0)) * 1000.0)
	changed.emit()
	return true


## Construit le socle : sol sous les cases, chemin de ronde, cadre en bronze.
func _build_static() -> void:
	if cube_n > 0:
		return
	var ground := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(size_x(), 0.3, size_z())
	var gmat := ShaderMaterial.new()
	gmat.shader = load("res://shaders/ground.gdshader")
	gm.material = gmat
	ground.mesh = gm
	ground.position = Vector3(0, -tile_h - 0.15, 0)
	_static.add_child(ground)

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
	var walk := [
		[Vector3(0, -0.2, -(sz + border) * 0.5), Vector3(sx + border * 2.0, 0.4, border)],
		[Vector3(0, -0.2, (sz + border) * 0.5), Vector3(sx + border * 2.0, 0.4, border)],
		[Vector3(-(sx + border) * 0.5, -0.2, 0), Vector3(border, 0.4, sz)],
		[Vector3((sx + border) * 0.5, -0.2, 0), Vector3(border, 0.4, sz)],
	]
	if compact:
		walk = []
	for w in walk:
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = w[1]
		b.material = stone
		m.mesh = b
		m.position = w[0]
		_static.add_child(m)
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
		_static.add_child(m)
	# Rivets (MultiMesh)
	var rivet := SphereMesh.new()
	rivet.radius = 0.06
	rivet.height = 0.08
	rivet.radial_segments = 8
	rivet.rings = 4
	rivet.material = bronze
	var rmm := MultiMesh.new()
	rmm.transform_format = MultiMesh.TRANSFORM_3D
	rmm.mesh = rivet
	rmm.instance_count = (W + 1) * 2 + (H + 1) * 2
	var n := 0
	for k in range(0, W + 1):
		for side in [-1.0, 1.0]:
			rmm.set_instance_transform(n, Transform3D(Basis(), Vector3(-sx * 0.5 + k * cell, 0.13, side * (sz * 0.5 + 0.1))))
			n += 1
	for k in range(0, H + 1):
		for side in [-1.0, 1.0]:
			rmm.set_instance_transform(n, Transform3D(Basis(), Vector3(side * (sx * 0.5 + 0.1), 0.13, -sz * 0.5 + k * cell)))
			n += 1
	var rmi := MultiMeshInstance3D.new()
	rmi.multimesh = rmm
	_static.add_child(rmi)
