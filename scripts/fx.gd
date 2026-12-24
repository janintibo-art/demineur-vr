class_name Fx
extends RefCounted
## Effets speciaux : explosions, poussiere, etincelles, feux d'artifice.

static var _puff: Texture2D


static func puff_texture() -> Texture2D:
	if _puff == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		var t := GradientTexture2D.new()
		t.gradient = g
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.width = 128
		t.height = 128
		_puff = t
	return _puff


static func billboard_material(unshaded: bool, additive: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = puff_texture()
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


static func ramp(colors: Array, offsets: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offsets)
	g.colors = PackedColorArray(colors)
	var t := GradientTexture1D.new()
	t.gradient = g
	t.use_hdr = true
	return t


static func curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 4.0
	for p in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.curve = c
	return t


static func particles(parent: Node, pos: Vector3, amount: int, lifetime: float, pm: ParticleProcessMaterial, mesh: Mesh, one_shot: bool = true) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(1, amount)
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = 0.92 if one_shot else 0.0
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.visibility_aabb = AABB(Vector3(-60, -20, -60), Vector3(120, 80, 120))
	p.local_coords = false
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	if one_shot:
		var timer := parent.get_tree().create_timer(lifetime + 1.0)
		timer.timeout.connect(p.queue_free)
	return p


static func quad(size: float, mat: Material) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	return q


## Grosse explosion de mine. s = echelle (1 = la mine touchee).
static func explosion(parent: Node, pos: Vector3, s: float, rock_mat: Material) -> void:

	# Flash de lumiere
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 30.0 * s
	light.omni_range = 45.0 * s
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = pos + Vector3(0, 2.0 * s, 0)
	var lt := light.create_tween()
	lt.tween_property(light, "light_energy", 6.0 * s, 0.25)
	lt.tween_property(light, "light_energy", 0.0, 1.6)
	lt.tween_callback(light.queue_free)

	# Boule de feu
	var fire := ParticleProcessMaterial.new()
	fire.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.8 * s
	fire.direction = Vector3(0, 1, 0)
	fire.spread = 180.0
	fire.initial_velocity_min = 4.0 * s
	fire.initial_velocity_max = 13.0 * s
	fire.damping_min = 5.0
	fire.damping_max = 9.0
	fire.gravity = Vector3(0, 3.0, 0)
	fire.scale_min = 2.0 * s
	fire.scale_max = 4.5 * s
	fire.scale_curve = curve([Vector2(0, 0.3), Vector2(0.2, 1.0), Vector2(1, 1.6)])
	fire.color_ramp = ramp(
		[Color(2.0, 1.5, 0.8, 0.9), Color(1.9, 0.75, 0.12, 0.85), Color(1.0, 0.22, 0.03, 0.75), Color(0.1, 0.08, 0.07, 0.65), Color(0.06, 0.06, 0.06, 0)],
		[0.0, 0.1, 0.3, 0.55, 1.0])
	fire.angle_min = 0.0
	fire.angle_max = 360.0
	particles(parent, pos + Vector3(0, 0.5, 0), int(70 * s) + 10, 2.2, fire, quad(1.0, billboard_material(true)))

	# Colonne de flammes (champignon)
	var col := ParticleProcessMaterial.new()
	col.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	col.emission_sphere_radius = 0.6 * s
	col.direction = Vector3(0, 1, 0)
	col.spread = 12.0
	col.initial_velocity_min = 10.0 * s
	col.initial_velocity_max = 20.0 * s
	col.damping_min = 3.0
	col.damping_max = 5.0
	col.scale_min = 2.5 * s
	col.scale_max = 4.0 * s
	col.scale_curve = curve([Vector2(0, 0.5), Vector2(1, 2.0)])
	col.color_ramp = ramp(
		[Color(1.9, 1.1, 0.35, 0.9), Color(1.6, 0.45, 0.06, 0.8), Color(0.15, 0.1, 0.08, 0.6), Color(0.06, 0.06, 0.06, 0)],
		[0.0, 0.25, 0.6, 1.0])
	particles(parent, pos, int(40 * s) + 6, 2.6, col, quad(1.0, billboard_material(true)))

	# Fumee
	var smoke := ParticleProcessMaterial.new()
	smoke.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 2.0 * s
	smoke.direction = Vector3(0, 1, 0)
	smoke.spread = 40.0
	smoke.initial_velocity_min = 3.0 * s
	smoke.initial_velocity_max = 9.0 * s
	smoke.damping_min = 1.0
	smoke.damping_max = 2.0
	smoke.gravity = Vector3(0.6, 1.5, 0)
	smoke.scale_min = 4.0 * s
	smoke.scale_max = 8.0 * s
	smoke.scale_curve = curve([Vector2(0, 0.4), Vector2(1, 1.8)])
	smoke.color_ramp = ramp(
		[Color(0.25, 0.2, 0.18, 0), Color(0.22, 0.19, 0.18, 0.85), Color(0.35, 0.32, 0.32, 0.5), Color(0.4, 0.38, 0.4, 0)],
		[0.0, 0.1, 0.55, 1.0])
	smoke.angle_max = 360.0
	var sm_timer := Timer.new()
	sm_timer.one_shot = true
	sm_timer.wait_time = 0.15
	parent.add_child(sm_timer)
	sm_timer.timeout.connect(func() -> void:
		particles(parent, pos + Vector3(0, 1.0, 0), int(40 * s) + 6, 6.0, smoke, quad(1.0, billboard_material(false)))
		sm_timer.queue_free())
	sm_timer.start()

	# Etincelles
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 0.5 * s
	sp.direction = Vector3(0, 1, 0)
	sp.spread = 80.0
	sp.initial_velocity_min = 10.0 * s
	sp.initial_velocity_max = 28.0 * s
	sp.gravity = Vector3(0, -9.8, 0)
	sp.scale_min = 0.07
	sp.scale_max = 0.14
	sp.color_ramp = ramp([Color(2.0, 1.3, 0.5, 1), Color(1.8, 0.5, 0.05, 1), Color(1, 0.2, 0, 0)], [0.0, 0.6, 1.0])
	particles(parent, pos + Vector3(0, 0.3, 0), int(140 * s) + 20, 2.6, sp, quad(1.0, billboard_material(true, true)))

	# Debris de pierre
	var db := ParticleProcessMaterial.new()
	db.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	db.emission_sphere_radius = 0.6
	db.direction = Vector3(0, 1, 0)
	db.spread = 60.0
	db.initial_velocity_min = 8.0 * s
	db.initial_velocity_max = 18.0 * s
	db.gravity = Vector3(0, -12.0, 0)
	db.angular_velocity_min = -400.0
	db.angular_velocity_max = 400.0
	db.scale_min = 0.6
	db.scale_max = 1.6
	db.particle_flag_rotate_y = true
	var box := BoxMesh.new()
	box.size = Vector3(0.25, 0.18, 0.3)
	box.material = rock_mat
	particles(parent, pos + Vector3(0, 0.3, 0), int(36 * s) + 6, 3.0, db, box)

	# Onde de choc
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.85
	tm.outer_radius = 1.0
	tm.rings = 48
	var rm := StandardMaterial3D.new()
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.albedo_color = Color(1.0, 0.85, 0.6, 0.8)
	tm.material = rm
	ring.mesh = tm
	parent.add_child(ring)
	ring.global_position = pos + Vector3(0, 0.3, 0)
	ring.scale = Vector3(1, 0.3, 1)
	var rt := ring.create_tween().set_parallel(true)
	rt.tween_property(ring, "scale", Vector3(28.0 * s, 1.5, 28.0 * s), 0.9).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	rt.tween_property(rm, "albedo_color:a", 0.0, 0.9)
	rt.chain().tween_callback(ring.queue_free)

	# Dome de feu eblouissant
	var dome := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dm.albedo_color = Color(2.0, 1.1, 0.3, 0.85)
	sph.material = dm
	dome.mesh = sph
	parent.add_child(dome)
	dome.global_position = pos
	dome.scale = Vector3.ONE * 0.3
	var dt := dome.create_tween().set_parallel(true)
	dt.tween_property(dome, "scale", Vector3.ONE * 5.0 * s, 0.35).set_ease(Tween.EASE_OUT)
	dt.tween_property(dm, "albedo_color:a", 0.0, 0.45)
	dt.chain().tween_callback(dome.queue_free)

	# Cratere noirci
	var scorch := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.6 * s
	cyl.bottom_radius = 1.6 * s
	cyl.height = 0.02
	var scm := StandardMaterial3D.new()
	scm.albedo_color = Color(0.05, 0.04, 0.04)
	scm.roughness = 1.0
	cyl.material = scm
	scorch.mesh = cyl
	parent.add_child(scorch)
	scorch.global_position = pos + Vector3(0, 0.01, 0)


## Poussiere quand une case se brise.
static func dust(parent: Node, pos: Vector3, rock_mat: Material) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.6, 0.1, 0.6)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 70.0
	pm.initial_velocity_min = 0.8
	pm.initial_velocity_max = 2.5
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.gravity = Vector3(0, 0.3, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.2
	pm.scale_curve = curve([Vector2(0, 0.5), Vector2(1, 1.5)])
	pm.color_ramp = ramp([Color(0.7, 0.62, 0.55, 0.0), Color(0.7, 0.62, 0.55, 0.6), Color(0.7, 0.62, 0.55, 0.0)], [0.0, 0.15, 1.0])
	particles(parent, pos, 14, 1.6, pm, quad(1.0, billboard_material(false)))

	var db := ParticleProcessMaterial.new()
	db.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	db.emission_box_extents = Vector3(0.55, 0.15, 0.55)
	db.direction = Vector3(0, 1, 0)
	db.spread = 50.0
	db.initial_velocity_min = 2.0
	db.initial_velocity_max = 4.5
	db.gravity = Vector3(0, -9.8, 0)
	db.angular_velocity_min = -300.0
	db.angular_velocity_max = 300.0
	db.scale_min = 0.5
	db.scale_max = 1.3
	db.scale_curve = curve([Vector2(0, 1), Vector2(0.8, 1), Vector2(1, 0)])
	db.particle_flag_rotate_y = true
	var box := BoxMesh.new()
	box.size = Vector3(0.22, 0.14, 0.2)
	box.material = rock_mat
	particles(parent, pos, 12, 1.2, db, box)


## Etincelles de l'outil sur la pierre.
static func sparks(parent: Node, pos: Vector3, amount: int = 18) -> void:
	var sp := ParticleProcessMaterial.new()
	sp.direction = Vector3(0, 1, 0)
	sp.spread = 75.0
	sp.initial_velocity_min = 2.0
	sp.initial_velocity_max = 5.0
	sp.gravity = Vector3(0, -9.8, 0)
	sp.scale_min = 0.03
	sp.scale_max = 0.06
	sp.color_ramp = ramp([Color(2.0, 1.5, 0.7, 1), Color(1.8, 0.6, 0.05, 0)], [0.0, 1.0])
	particles(parent, pos, amount, 0.6, sp, quad(1.0, billboard_material(true, true)))


## Feu d'artifice pour la victoire.
static func firework(parent: Node, pos: Vector3, color: Color) -> void:
	var sp := ParticleProcessMaterial.new()
	sp.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	sp.emission_sphere_radius = 0.3
	sp.direction = Vector3(0, 1, 0)
	sp.spread = 180.0
	sp.initial_velocity_min = 7.0
	sp.initial_velocity_max = 10.0
	sp.damping_min = 1.5
	sp.damping_max = 2.5
	sp.gravity = Vector3(0, -2.5, 0)
	sp.scale_min = 0.25
	sp.scale_max = 0.45
	var hdr := Color(color.r * 1.8, color.g * 1.8, color.b * 1.8, 1.0)
	sp.color_ramp = ramp([Color(2, 2, 2, 1), hdr, Color(color.r, color.g, color.b, 0)], [0.0, 0.15, 1.0])
	particles(parent, pos, 160, 2.2, sp, quad(1.0, billboard_material(true, true)))
	var light := OmniLight3D.new()
	light.light_color = color
	light.light_energy = 8.0
	light.omni_range = 40.0
	parent.add_child(light)
	light.global_position = pos
	var lt := light.create_tween()
	lt.tween_property(light, "light_energy", 0.0, 1.5)
	lt.tween_callback(light.queue_free)


## Pluie de confettis multicolores (victoire, mur ouvert).
static func confetti(parent: Node, pos: Vector3, amount: int = 220, radius: float = 3.0) -> void:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radius
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 60.0
	pm.initial_velocity_min = 3.0
	pm.initial_velocity_max = 7.0
	pm.gravity = Vector3(0, -3.0, 0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.angular_velocity_min = -540.0
	pm.angular_velocity_max = 540.0
	pm.angle_min = 0.0
	pm.angle_max = 360.0
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 1.5
	pm.scale_min = 0.06
	pm.scale_max = 0.11
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8, 1.0])
	g.colors = PackedColorArray([Color(1.6, 0.3, 0.3), Color(1.6, 1.2, 0.2), Color(0.3, 1.5, 0.4), Color(0.3, 0.8, 1.8), Color(1.4, 0.4, 1.6), Color(1.6, 1.6, 1.6)])
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_initial_ramp = gt
	pm.color_ramp = ramp([Color(1, 1, 1, 1), Color(1, 1, 1, 1), Color(1, 1, 1, 0)], [0.0, 0.8, 1.0])
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 0.6)
	q.material = m
	particles(parent, pos, amount, 4.0, pm, q)
