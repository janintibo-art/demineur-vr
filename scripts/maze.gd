class_name Maze
extends Node3D
## Mode Labyrinthe : des couloirs de pierre, et sur le chemin de la sortie
## des murs-demineurs a resoudre a la pioche pour ouvrir le passage.

signal gate_opened(opened: int, total: int)
signal gate_exploded
signal finished
signal bonus_taken(kind: String)
signal bonus_used(kind: String)

const PITCH := 7.0          ## distance entre deux centres de salles
const WALL_T := 0.6         ## epaisseur des murs
const GATE_COLS := 8
const GATE_CELL := 0.8
const GATE_TILE := 0.3

const SIZES := [
	{"nom": "Facile", "n": 5, "portes": 3, "mines": 4},
	{"nom": "Moyen", "n": 7, "portes": 5, "mines": 5},
	{"nom": "Difficile", "n": 9, "portes": 7, "mines": 6, "leurres": 2},
	{"nom": "Expert", "n": 11, "portes": 9, "mines": 7, "leurres": 4},
	## Geant : beaucoup plus grand, murs de 4 rangees plus minés,
	## faux murs dans les culs-de-sac et penalite plus lourde.
	{"nom": "Geant", "n": 17, "portes": 14, "mines": 8, "rangs": 4, "leurres": 8, "penalite": 45.0},
]

var wall_h := 3.4            ## hauteur des murs
var gate_rows := 3
var penalty_per_mine := 30.0
var _decoys := 0

## Bonus caches derriere les faux murs
const BONUS_KINDS := ["detecteur", "bouclier", "dynamite"]
const BONUS_NAMES := {"detecteur": "Detecteur", "bouclier": "Bouclier", "dynamite": "Dynamite"}
const BONUS_COLORS := {"detecteur": Color(0.3, 1.6, 2.0), "bouclier": Color(2.0, 1.6, 0.4), "dynamite": Color(2.0, 0.35, 0.25)}
var inventory := {"detecteur": 0, "bouclier": 0, "dynamite": 0}
var bonuses: Array[Dictionary] = []   ## {kind, pos, node, taken}
var _started := {}                    ## Board -> true une fois le mur commence

## Graine du labyrinthe (la meme graine redonne le meme labyrinthe)
var seed_value := 0

var n := 7
var gates: Array[Board] = []
var opened := 0
var total_gates := 0
var exit_pos := Vector3.ZERO
var start_pos := Vector3.ZERO
var done := false
var penalty_s := 0.0
var start_ms := 0
var end_ms := 0

var _rects: Array[Rect2] = []          ## murs fixes (vue de dessus x/z)
var _gate_rects: Dictionary = {}       ## Board -> Rect2 tant que la porte est fermee
var _rng := RandomNumberGenerator.new()
var _wall_mat: ShaderMaterial
var _vein := Color(0.25, 0.85, 1.0)
var _mines := 5


func setup(difficulty: int, theme_index: int) -> void:
	var s: Dictionary = SIZES[clampi(difficulty, 0, SIZES.size() - 1)]
	n = int(s["n"])
	total_gates = int(s["portes"])
	_mines = int(s["mines"])
	gate_rows = int(s.get("rangs", 3))
	_decoys = int(s.get("leurres", 0))
	penalty_per_mine = float(s.get("penalite", 30.0))
	wall_h = 3.4 if gate_rows <= 3 else 4.2
	_vein = Themes.theme(theme_index)["veins"]
	_wall_mat = ShaderMaterial.new()
	_wall_mat.shader = load("res://shaders/rock.gdshader")
	var th := Themes.theme(theme_index)
	_wall_mat.set_shader_parameter("rock_color", th["rock"])
	_wall_mat.set_shader_parameter("strata_color", th["strata"])
	_wall_mat.set_shader_parameter("moss_color", th["moss"])
	_wall_mat.set_shader_parameter("scale", 0.9)


func half_size() -> Vector2:
	return Vector2(n * PITCH, n * PITCH) * 0.5


func room_center(x: int, y: int) -> Vector3:
	return Vector3((x + 0.5) * PITCH - n * PITCH * 0.5, 0.0, (y + 0.5) * PITCH - n * PITCH * 0.5)


func elapsed() -> float:
	var end := end_ms if done else Time.get_ticks_msec()
	return (end - start_ms) / 1000.0 + penalty_s


func _ready() -> void:
	if seed_value == 0:
		_rng.randomize()
		seed_value = _rng.randi_range(1, 2000000000)
	_rng.seed = seed_value
	start_ms = Time.get_ticks_msec()
	# Labyrinthe parfait par exploration en profondeur
	var visited := {}
	var open_e := {}   ## cles "x,y|x2,y2" des passages ouverts
	var stack: Array[Vector2i] = [Vector2i(0, 0)]
	visited[Vector2i(0, 0)] = true
	while not stack.is_empty():
		var cur: Vector2i = stack.back()
		var nb: Array[Vector2i] = []
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: Vector2i = cur + d
			if nx.x >= 0 and nx.y >= 0 and nx.x < n and nx.y < n and not visited.has(nx):
				nb.append(nx)
		if nb.is_empty():
			stack.pop_back()
			continue
		var nxt: Vector2i = nb[_rng.randi_range(0, nb.size() - 1)]
		visited[nxt] = true
		open_e[_key(cur, nxt)] = true
		stack.append(nxt)

	# Sortie : la salle la plus lointaine du depart
	var start := Vector2i(0, n - 1)
	var dist := {start: 0}
	var prev := {}
	var q: Array[Vector2i] = [start]
	var far := start
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if dist[c] > dist[far]:
			far = c
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: Vector2i = c + d
			if nx.x >= 0 and nx.y >= 0 and nx.x < n and nx.y < n and not dist.has(nx) and open_e.has(_key(c, nx)):
				dist[nx] = dist[c] + 1
				prev[nx] = c
				q.append(nx)
	var path: Array[Vector2i] = [far]
	while path.back() != start:
		path.append(prev[path.back()])
	path.reverse()
	start_pos = room_center(start.x, start.y)
	exit_pos = room_center(far.x, far.y)

	# Portes-demineurs reparties sur le chemin
	var gate_edges := {}
	var count := mini(total_gates, path.size() - 2)
	total_gates = count
	for k in count:
		var at := 1 + int(float(k + 1) * float(path.size() - 2) / float(count + 1))
		at = clampi(at, 1, path.size() - 1)
		gate_edges[_key(path[at - 1], path[at])] = [path[at - 1], path[at]]

	# Faux murs : bouchent des culs-de-sac, inutile de les casser
	var spare: Array[String] = []
	for key in open_e:
		if not gate_edges.has(key):
			spare.append(key)
	var path_set := {}
	for c in path:
		path_set[c] = true
	var decoy_count := 0
	while decoy_count < _decoys and not spare.is_empty():
		var key: String = spare.pop_at(_rng.randi_range(0, spare.size() - 1))
		var parts := key.split("|")
		var pa := parts[0].split(",")
		var pb := parts[1].split(",")
		var ca := Vector2i(int(pa[0]), int(pa[1]))
		var cb := Vector2i(int(pb[0]), int(pb[1]))
		# Ni sur le chemin, ni juste a cote du depart
		if path_set.has(ca) and path_set.has(cb):
			continue
		if ca == start or cb == start:
			continue
		# La porte regarde la salle la plus proche du depart
		var near := ca
		var far_side := cb
		if dist[cb] < dist[ca]:
			near = cb
			far_side = ca
		gate_edges[key] = [near, far_side]
		decoy_count += 1
		# Bonus dans la salle la plus profonde du cul-de-sac
		var deepest := far_side
		var seen := {near: true, far_side: true}
		var bq: Array[Vector2i] = [far_side]
		while not bq.is_empty():
			var bc: Vector2i = bq.pop_front()
			if dist[bc] > dist[deepest]:
				deepest = bc
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: Vector2i = bc + d
				if not seen.has(nx) and open_e.has(_key(bc, nx)):
					seen[nx] = true
					bq.append(nx)
		# Une seule recompense par salle
		var room := deepest
		for b in bonuses:
			if b["room"] == room:
				room = far_side
		var free := true
		for b in bonuses:
			if b["room"] == room:
				free = false
		if free:
			bonuses.append({"kind": BONUS_KINDS[bonuses.size() % BONUS_KINDS.size()], "room": room, "pos": room_center(room.x, room.y), "taken": false})
	total_gates = count + decoy_count

	_build_floor()
	_build_walls(open_e, gate_edges)
	for key in gate_edges:
		var pair: Array = gate_edges[key]
		_build_gate(pair[0], pair[1])
	_build_exit()
	for b in bonuses:
		_build_bonus(b)


func _key(a: Vector2i, b: Vector2i) -> String:
	if a.x > b.x or (a.x == b.x and a.y > b.y):
		var t := a
		a = b
		b = t
	return "%d,%d|%d,%d" % [a.x, a.y, b.x, b.y]


func _build_floor() -> void:
	var f := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var size := n * PITCH + WALL_T
	bm.size = Vector3(size, 0.4, size)
	var gm := ShaderMaterial.new()
	gm.shader = load("res://shaders/ground.gdshader")
	bm.material = gm
	f.mesh = bm
	f.position = Vector3(0, -0.2, 0)
	add_child(f)


func _build_walls(open_e: Dictionary, gate_edges: Dictionary) -> void:
	var boxes: Array[AABB] = []
	var half := n * PITCH * 0.5
	# Murs entre salles (et bords)
	for y in n:
		for x in n:
			var c := room_center(x, y)
			# mur est
			if x == n - 1 or not open_e.has(_key(Vector2i(x, y), Vector2i(x + 1, y))):
				boxes.append(AABB(Vector3(c.x + PITCH * 0.5 - WALL_T * 0.5, 0, c.z - PITCH * 0.5), Vector3(WALL_T, wall_h, PITCH)))
			# mur sud
			if y == n - 1 or not open_e.has(_key(Vector2i(x, y), Vector2i(x, y + 1))):
				boxes.append(AABB(Vector3(c.x - PITCH * 0.5, 0, c.z + PITCH * 0.5 - WALL_T * 0.5), Vector3(PITCH, wall_h, WALL_T)))
			if x == 0:
				boxes.append(AABB(Vector3(-half - WALL_T * 0.5, 0, c.z - PITCH * 0.5), Vector3(WALL_T, wall_h, PITCH)))
			if y == 0:
				boxes.append(AABB(Vector3(c.x - PITCH * 0.5, 0, -half - WALL_T * 0.5), Vector3(PITCH, wall_h, WALL_T)))
	# Poteaux aux coins pour boucher les jointures
	for y in n + 1:
		for x in n + 1:
			var px := -half + x * PITCH
			var pz := -half + y * PITCH
			boxes.append(AABB(Vector3(px - WALL_T * 0.5, 0, pz - WALL_T * 0.5), Vector3(WALL_T, wall_h + 0.2, WALL_T)))
	# Linteaux au-dessus des portes-demineurs, et cotes de la porte
	var gate_w := GATE_COLS * GATE_CELL
	for key in gate_edges:
		var pair: Array = gate_edges[key]
		var a: Vector2i = pair[0]
		var b: Vector2i = pair[1]
		var mid := (room_center(a.x, a.y) + room_center(b.x, b.y)) * 0.5
		var gh := gate_rows * GATE_CELL + 0.1
		if a.y == b.y:
			boxes.append(AABB(Vector3(mid.x - WALL_T * 0.5, gh, mid.z - PITCH * 0.5), Vector3(WALL_T, wall_h - gh, PITCH)))
			var side := (PITCH - gate_w) * 0.5
			boxes.append(AABB(Vector3(mid.x - WALL_T * 0.5, 0, mid.z - PITCH * 0.5), Vector3(WALL_T, gh, side)))
			boxes.append(AABB(Vector3(mid.x - WALL_T * 0.5, 0, mid.z + PITCH * 0.5 - side), Vector3(WALL_T, gh, side)))
		else:
			boxes.append(AABB(Vector3(mid.x - PITCH * 0.5, gh, mid.z - WALL_T * 0.5), Vector3(PITCH, wall_h - gh, WALL_T)))
			var side2 := (PITCH - gate_w) * 0.5
			boxes.append(AABB(Vector3(mid.x - PITCH * 0.5, 0, mid.z - WALL_T * 0.5), Vector3(side2, gh, WALL_T)))
			boxes.append(AABB(Vector3(mid.x + PITCH * 0.5 - side2, 0, mid.z - WALL_T * 0.5), Vector3(side2, gh, WALL_T)))

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = boxes.size()
	for i in boxes.size():
		var bx := boxes[i]
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(bx.size), bx.position + bx.size * 0.5))
		if bx.position.y < 0.5:
			_rects.append(Rect2(bx.position.x, bx.position.z, bx.size.x, bx.size.z))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _wall_mat
	add_child(mmi)

	# Torches le long des murs, une salle sur deux
	for y in n:
		for x in n:
			if (x * 3 + y) % (4 if n <= 11 else 9) == 0:
				var l := OmniLight3D.new()
				l.light_color = Color(1.0, 0.6, 0.3)
				l.light_energy = 1.2
				l.omni_range = 6.0
				l.position = room_center(x, y) + Vector3(0, 2.8, 0)
				add_child(l)


## Porte-demineur entre les salles a (cote depart) et b.
func _build_gate(a: Vector2i, b: Vector2i) -> void:
	var ca := room_center(a.x, a.y)
	var cb := room_center(b.x, b.y)
	var mid := (ca + cb) * 0.5
	var toward := (ca - cb).normalized()  ## la porte regarde vers le depart
	var g := Board.new()
	g.configure(GATE_COLS, gate_rows, _mines, GATE_CELL, GATE_TILE, true)
	g.explosion_scale = 0.7
	# repere : Y local = vers le joueur, Z local = vers le bas, X local = le long du mur
	var y_axis := toward
	var z_axis := Vector3.DOWN
	var x_axis := y_axis.cross(z_axis)
	var basis := Basis(x_axis, y_axis, z_axis)
	var center_h := gate_rows * GATE_CELL * 0.5 + 0.08
	g.transform = Transform3D(basis, mid + toward * (WALL_T * 0.5 + 0.02) + Vector3(0, center_h, 0))
	add_child(g)
	g.set_vein_color(_vein)
	gates.append(g)
	var half_w := PITCH * 0.5
	if absf(toward.x) > 0.5:
		_gate_rects[g] = Rect2(mid.x - 0.6, mid.z - half_w, 1.2, PITCH)
	else:
		_gate_rects[g] = Rect2(mid.x - half_w, mid.z - 0.6, PITCH, 1.2)
	g.game_won.connect(_on_gate_won.bind(g))
	g.game_lost.connect(_on_gate_lost.bind(g))
	g.changed.connect(_on_gate_changed.bind(g))


func _on_gate_won(g: Board) -> void:
	opened += 1
	_gate_rects.erase(g)
	Sfx.play("victoire", g.global_position, 0.0, 1.3)
	var tw := g.create_tween()
	tw.tween_interval(0.8)
	tw.tween_property(g, "position:y", g.position.y - 3.0, 1.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func() -> void: g.visible = false)
	gate_opened.emit(opened, total_gates)


func _on_gate_lost(_pos: Vector3, g: Board) -> void:
	if int(inventory["bouclier"]) > 0:
		inventory["bouclier"] = int(inventory["bouclier"]) - 1
		bonus_used.emit("bouclier")
	else:
		penalty_s += penalty_per_mine
		gate_exploded.emit()
	var t := get_tree().create_timer(3.5)
	t.timeout.connect(func() -> void:
		if is_instance_valid(g) and not done:
			_started.erase(g)
			g.reset())


## Un mur vient d'etre commence : on y utilise un bonus s'il y en a un.
func _on_gate_changed(g: Board) -> void:
	if g.state == Board.State.PLAYING and not _started.has(g):
		_started[g] = true
		_use_bonus_on.call_deferred(g)


func _use_bonus_on(g: Board) -> void:
	if not is_instance_valid(g) or not g.is_playing():
		return
	if int(inventory["dynamite"]) > 0:
		inventory["dynamite"] = int(inventory["dynamite"]) - 1
		Sfx.play("petite_explosion", g.global_position, 2.0)
		Fx.sparks(self, g.global_position, 40)
		bonus_used.emit("dynamite")
		g.solve()
	elif int(inventory["detecteur"]) > 0:
		inventory["detecteur"] = int(inventory["detecteur"]) - 1
		var marked := 0
		for i in g.mine.size():
			if marked >= 3:
				break
			if g.mine[i] and not g.flagged[i] and not g.revealed[i]:
				g.toggle_flag(g.coord(i))
				marked += 1
		bonus_used.emit("detecteur")


func _build_bonus(b: Dictionary) -> void:
	var kind: String = b["kind"]
	var col: Color = BONUS_COLORS[kind]
	var root := Node3D.new()
	root.position = b["pos"] + Vector3(0, 1.2, 0)
	add_child(root)
	b["node"] = root
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col.clamp() * 0.6
	mat.emission_enabled = true
	mat.emission = col.clamp()
	mat.emission_energy_multiplier = 2.5
	mat.metallic = 0.4
	mat.roughness = 0.3
	var mi := MeshInstance3D.new()
	if kind == "detecteur":
		var sm := SphereMesh.new()
		sm.radius = 0.28
		sm.height = 0.56
		mi.mesh = sm
	elif kind == "bouclier":
		var cm := CylinderMesh.new()
		cm.top_radius = 0.34
		cm.bottom_radius = 0.34
		cm.height = 0.09
		mi.mesh = cm
		mi.rotation_degrees = Vector3(90, 0, 0)
	else:
		var dm := CylinderMesh.new()
		dm.top_radius = 0.09
		dm.bottom_radius = 0.09
		dm.height = 0.6
		mi.mesh = dm
		for k in 2:
			var extra := MeshInstance3D.new()
			extra.mesh = dm
			extra.material_override = mat
			extra.position = Vector3(0.2 * (k * 2 - 1), 0, 0)
			mi.add_child(extra)
	mi.material_override = mat
	root.add_child(mi)
	var spin := root.create_tween().set_loops()
	spin.tween_property(root, "rotation_degrees:y", 360.0, 3.0).from(0.0)
	var bob := mi.create_tween().set_loops()
	bob.tween_property(mi, "position:y", 0.15, 1.0).set_trans(Tween.TRANS_SINE)
	bob.tween_property(mi, "position:y", -0.15, 1.0).set_trans(Tween.TRANS_SINE)
	var label := Label3D.new()
	label.text = BONUS_NAMES[kind]
	label.font_size = 64
	label.pixel_size = 0.005
	label.outline_size = 12
	label.modulate = col.clamp().lerp(Color.WHITE, 0.4)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.shaded = false
	label.position = Vector3(0, 0.7, 0)
	root.add_child(label)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.5
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 30.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.5
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.04
	pm.scale_max = 0.08
	var c0 := col
	c0.a = 0.0
	var c1 := col
	c1.a = 1.0
	pm.color_ramp = Fx.ramp([c0, c1, c0], [0.0, 0.3, 1.0])
	Fx.particles(root, root.global_position, 24, 2.0, pm, Fx.quad(1.0, Fx.billboard_material(true, true)), false)


func _take_bonus(b: Dictionary, silent: bool = false) -> void:
	b["taken"] = true
	var node: Node3D = b.get("node")
	if is_instance_valid(node):
		node.queue_free()
	if silent:
		return
	var kind: String = b["kind"]
	inventory[kind] = int(inventory[kind]) + 1
	Sfx.play("drapeau", b["pos"], 3.0, 1.5)
	Fx.sparks(self, b["pos"] + Vector3(0, 1.2, 0), 30)
	bonus_taken.emit(kind)


## Texte court de l'inventaire, vide s'il n'y a rien.
func inventory_text() -> String:
	var parts: Array[String] = []
	for k in BONUS_KINDS:
		if int(inventory[k]) > 0:
			parts.append("%s x%d" % [BONUS_NAMES[k], int(inventory[k])])
	return "  ".join(parts)


# ---------------------------------------------------------------- Sauvegarde

func export_state(player_pos: Vector3) -> Dictionary:
	var open_idx: Array[int] = []
	var states := {}
	for i in gates.size():
		var g := gates[i]
		if not _gate_rects.has(g):
			open_idx.append(i)
		elif g.state == Board.State.PLAYING:
			states[str(i)] = g.export_state()
	var taken: Array[int] = []
	for i in bonuses.size():
		if bonuses[i]["taken"]:
			taken.append(i)
	return {
		"graine": seed_value,
		"temps": elapsed(),
		"ouverts": open_idx,
		"murs": states,
		"bonus_pris": taken,
		"inventaire": inventory.duplicate(),
		"x": player_pos.x, "z": player_pos.z,
	}


## A appeler apres add_child (le labyrinthe est deja regenere avec la graine).
func import_state(d: Dictionary) -> void:
	penalty_s = 0.0
	start_ms = Time.get_ticks_msec() - int(float(d.get("temps", 0.0)) * 1000.0)
	for v in d.get("ouverts", []):
		var i := int(v)
		if i >= 0 and i < gates.size() and _gate_rects.has(gates[i]):
			_gate_rects.erase(gates[i])
			gates[i].visible = false
			opened += 1
	var states: Dictionary = d.get("murs", {})
	for key in states:
		var i := int(key)
		if i >= 0 and i < gates.size():
			_started[gates[i]] = true
			gates[i].import_state(states[key])
	for v in d.get("bonus_pris", []):
		var i := int(v)
		if i >= 0 and i < bonuses.size():
			_take_bonus(bonuses[i], true)
	var inv: Dictionary = d.get("inventaire", {})
	for k in BONUS_KINDS:
		inventory[k] = int(inv.get(k, 0))
	var p := Vector3(float(d.get("x", start_pos.x)), 0.0, float(d.get("z", start_pos.z)))
	if not is_blocked(p, 0.3):
		start_pos = p


func _build_exit() -> void:
	var root := Node3D.new()
	root.position = exit_pos
	add_child(root)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.1
	tm.outer_radius = 1.3
	tm.rings = 48
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.4, 2.0, 1.4)
	tm.material = m
	ring.mesh = tm
	ring.rotation_degrees = Vector3(90, 0, 0)
	ring.position = Vector3(0, 1.6, 0)
	root.add_child(ring)
	var spin := ring.create_tween().set_loops()
	spin.tween_property(ring, "rotation_degrees:y", 360.0, 4.0).from(0.0)
	var disc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.5
	cyl.bottom_radius = 1.5
	cyl.height = 0.05
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Color(0.3, 1.5, 1.0)
	cyl.material = dm
	disc.mesh = cyl
	disc.position = Vector3(0, 0.03, 0)
	root.add_child(disc)
	var l := OmniLight3D.new()
	l.light_color = Color(0.4, 1.0, 0.8)
	l.light_energy = 3.0
	l.omni_range = 9.0
	l.position = Vector3(0, 2.0, 0)
	root.add_child(l)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pm.emission_ring_axis = Vector3(0, 1, 0)
	pm.emission_ring_radius = 1.3
	pm.emission_ring_inner_radius = 1.0
	pm.emission_ring_height = 0.1
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 5.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 1.6
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.05
	pm.scale_max = 0.1
	pm.color_ramp = Fx.ramp([Color(0.5, 2.0, 1.5, 0), Color(0.5, 2.0, 1.5, 1), Color(0.5, 2.0, 1.5, 0)], [0.0, 0.3, 1.0])
	Fx.particles(root, exit_pos, 60, 2.5, pm, Fx.quad(1.0, Fx.billboard_material(true, true)), false)
	var label := Label3D.new()
	label.text = "SORTIE"
	label.font_size = 96
	label.pixel_size = 0.006
	label.outline_size = 16
	label.modulate = Color(0.6, 1.0, 0.9)
	label.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	label.shaded = false
	label.position = Vector3(0, 3.1, 0)
	root.add_child(label)


## Plateaux encore fermes (pour viser et frapper).
func active_gates() -> Array[Board]:
	var out: Array[Board] = []
	for g in gates:
		if _gate_rects.has(g):
			out.append(g)
	return out


func is_blocked(p: Vector3, radius: float) -> bool:
	for r in _all_rects():
		if r.grow(radius).has_point(Vector2(p.x, p.z)):
			return true
	return false


func _all_rects() -> Array[Rect2]:
	var all: Array[Rect2] = _rects.duplicate()
	for g in _gate_rects:
		all.append(_gate_rects[g])
	return all


## Repousse un point hors des murs (collision simple en vue de dessus).
func push_out(p: Vector3, radius: float) -> Vector3:
	var q := Vector2(p.x, p.z)
	for k in 2:
		for r in _all_rects():
			var g := r.grow(radius)
			if g.has_point(q):
				var dl := q.x - g.position.x
				var dr := g.end.x - q.x
				var dt := q.y - g.position.y
				var db := g.end.y - q.y
				var m := minf(minf(dl, dr), minf(dt, db))
				if m == dl:
					q.x = g.position.x
				elif m == dr:
					q.x = g.end.x
				elif m == dt:
					q.y = g.position.y
				else:
					q.y = g.end.y
	return Vector3(q.x, p.y, q.y)


## Le chemin entre deux points traverse-t-il un mur ?
func line_blocked(a: Vector3, b: Vector3) -> bool:
	var d := a.distance_to(b)
	var steps := int(d / 0.25) + 1
	for i in range(1, steps + 1):
		var p := a.lerp(b, float(i) / steps)
		if is_blocked(p, 0.2):
			return true
	return false


func check_exit(head: Vector3) -> void:
	if done:
		return
	for b in bonuses:
		if not b["taken"] and Vector2(head.x - b["pos"].x, head.z - b["pos"].z).length() < 1.3:
			_take_bonus(b)
	if Vector2(head.x - exit_pos.x, head.z - exit_pos.z).length() < 1.6:
		done = true
		end_ms = Time.get_ticks_msec()
		finished.emit()
