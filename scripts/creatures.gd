class_name Creatures
extends Node3D
## Des creatures qui vivent autour de l'ile, differentes selon le decor :
## Crepuscule = vols d'oiseaux, Volcan = chauves-souris de feu,
## Banquise = baleines du ciel et mouettes, Nuit = meduses lumineuses.

var theme_index := 0
var half := Vector2(10, 10)
var _list: Array[Dictionary] = []   ## {node, wings, kind, radius, angle, speed, height, phase}
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func setup(p_theme: int, p_half: Vector2) -> void:
	theme_index = p_theme
	half = p_half


func _ready() -> void:
	_rng.seed = 7 + theme_index
	var r0 := maxf(half.x, half.y)
	match theme_index:
		0:
			for i in 14:
				_add_bird(Color(0.12, 0.08, 0.1), r0 + _rng.randf_range(14, 34), _rng.randf_range(9, 22), 1.0, false)
		1:
			for i in 10:
				_add_bird(Color(2.4, 0.7, 0.15), r0 + _rng.randf_range(10, 28), _rng.randf_range(6, 18), 0.8, true)
		2:
			for i in 2:
				_add_whale(r0 + 40.0 + i * 18.0, 7.0 + i * 6.0)
			for i in 8:
				_add_bird(Color(0.95, 0.95, 1.0), r0 + _rng.randf_range(12, 30), _rng.randf_range(8, 18), 0.9, false)
		_:
			for i in 12:
				_add_jelly(r0 + _rng.randf_range(6, 26), _rng.randf_range(2, 12))


func _process(delta: float) -> void:
	_t += delta
	for c in _list:
		var node: Node3D = c["node"]
		var kind: String = c["kind"]
		var ph: float = c["phase"]
		c["angle"] += c["speed"] / c["radius"] * delta
		var a: float = c["angle"]
		var h: float = c["height"]
		if kind == "meduse":
			# Les meduses derivent lentement en montant et descendant
			node.position = Vector3(cos(a) * c["radius"], h + sin(_t * 0.5 + ph) * 1.5, sin(a) * c["radius"])
			var pulse := 1.0 + 0.12 * sin(_t * 2.2 + ph)
			node.scale = Vector3(pulse, 2.0 - pulse, pulse)
			continue
		var wobble := sin(_t * 0.35 + ph) * (1.5 if kind != "baleine" else 3.0)
		var pos := Vector3(cos(a) * c["radius"], h + wobble, sin(a) * c["radius"])
		var ahead := Vector3(cos(a + 0.05) * c["radius"], h + sin(_t * 0.35 + ph + 0.05) * 1.5, sin(a + 0.05) * c["radius"])
		node.position = pos
		if pos.distance_to(ahead) > 0.001:
			node.look_at(ahead, Vector3.UP)
		var wings: Array = c["wings"]
		if kind == "baleine":
			# La queue ondule doucement
			(wings[0] as Node3D).rotation.x = sin(_t * 0.9 + ph) * 0.35
		else:
			var flap := sin(_t * (9.0 if kind == "oiseau" else 13.0) + ph)
			# Planer de temps en temps
			if sin(_t * 0.4 + ph) > 0.5:
				flap *= 0.15
			(wings[0] as Node3D).rotation.z = flap * 0.7
			(wings[1] as Node3D).rotation.z = -flap * 0.7


func _mat(col: Color, glow: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col.clamp()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if glow:
		m.emission_enabled = true
		m.emission = col.clamp()
		m.emission_energy_multiplier = maxf(col.r, maxf(col.g, col.b)) * 1.5
	m.roughness = 0.8
	return m


func _add_bird(col: Color, radius: float, height: float, size: float, glow: bool) -> void:
	var root := Node3D.new()
	add_child(root)
	root.scale = Vector3.ONE * size
	var mat := _mat(col, glow)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.12
	cap.height = 0.7
	cap.radial_segments = 6
	cap.rings = 2
	body.mesh = cap
	body.rotation_degrees = Vector3(90, 0, 0)
	body.material_override = mat
	root.add_child(body)
	var wings: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var pivot := Node3D.new()
		root.add_child(pivot)
		var w := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.9, 0.02, 0.35)
		w.mesh = bm
		w.material_override = mat
		w.position = Vector3(0.45 * side, 0, 0.05)
		pivot.add_child(w)
		wings.append(pivot)
	var dir := 1.0 if _rng.randf() < 0.7 else -1.0
	_list.append({"node": root, "wings": wings, "kind": "oiseau" if not glow else "chauve-souris",
		"radius": radius, "angle": _rng.randf() * TAU, "speed": _rng.randf_range(4.0, 7.0) * dir,
		"height": height, "phase": _rng.randf() * TAU})


func _add_whale(radius: float, height: float) -> void:
	var root := Node3D.new()
	add_child(root)
	var skin := _mat(Color(0.35, 0.45, 0.6), false)
	var belly := _mat(Color(0.85, 0.9, 0.95), false)
	var body := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	body.mesh = sm
	body.scale = Vector3(2.2, 1.8, 7.0)
	body.material_override = skin
	root.add_child(body)
	var under := MeshInstance3D.new()
	under.mesh = sm
	under.scale = Vector3(1.9, 1.2, 6.0)
	under.position = Vector3(0, -0.6, 0.3)
	under.material_override = belly
	root.add_child(under)
	for side in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(3.2, 0.15, 1.2)
		fin.mesh = fb
		fin.material_override = skin
		fin.position = Vector3(2.4 * side, -0.6, -1.5)
		fin.rotation_degrees = Vector3(0, 0, -20.0 * side)
		root.add_child(fin)
	# Queue (pivot a l'arriere ; -Z est l'avant avec look_at)
	var tail_pivot := Node3D.new()
	tail_pivot.position = Vector3(0, 0, 6.5)
	root.add_child(tail_pivot)
	var tail := MeshInstance3D.new()
	var tb := BoxMesh.new()
	tb.size = Vector3(5.0, 0.2, 1.8)
	tail.mesh = tb
	tail.material_override = skin
	tail.position = Vector3(0, 0, 1.2)
	tail_pivot.add_child(tail)
	# Quelques taches lumineuses sur le dos
	var spot := _mat(Color(0.5, 1.4, 1.8), true)
	for k in 5:
		var s := MeshInstance3D.new()
		var ss := SphereMesh.new()
		ss.radius = 0.18
		ss.height = 0.36
		s.mesh = ss
		s.material_override = spot
		s.position = Vector3(0.0, 1.7, -4.0 + k * 2.0)
		root.add_child(s)
	_list.append({"node": root, "wings": [tail_pivot], "kind": "baleine",
		"radius": radius, "angle": _rng.randf() * TAU, "speed": 3.0,
		"height": height, "phase": _rng.randf() * TAU})


func _add_jelly(radius: float, height: float) -> void:
	var cols := [Color(0.4, 1.6, 2.0), Color(1.8, 0.5, 1.6), Color(0.6, 2.0, 0.9)]
	var col: Color = cols[_rng.randi_range(0, cols.size() - 1)]
	var root := Node3D.new()
	add_child(root)
	var mat := _mat(col, true)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.55).clamp()
	var dome := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.6
	sm.height = 0.6
	sm.is_hemisphere = true
	sm.radial_segments = 12
	sm.rings = 4
	dome.mesh = sm
	dome.material_override = mat
	root.add_child(dome)
	for k in 5:
		var t := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.025
		cm.bottom_radius = 0.005
		cm.height = 1.4
		cm.radial_segments = 4
		cm.rings = 1
		t.mesh = cm
		t.material_override = mat
		var a := TAU * k / 5.0
		t.position = Vector3(cos(a) * 0.3, -0.7, sin(a) * 0.3)
		root.add_child(t)
	_list.append({"node": root, "wings": [], "kind": "meduse",
		"radius": radius, "angle": _rng.randf() * TAU, "speed": _rng.randf_range(0.3, 0.8),
		"height": height, "phase": _rng.randf() * TAU})
