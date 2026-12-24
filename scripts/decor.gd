class_name Decor
extends Node3D
## Le decor : plateau perche sur une ile flottante au-dessus d'une mer de
## nuages, au crepuscule, sous une planete geante a anneaux.

var _rng := RandomNumberGenerator.new()
var _rock_mat: ShaderMaterial
var _crystal_mats: Array[StandardMaterial3D] = []
var _flames: Array[OmniLight3D] = []
var _t := 0.0
var board_half := Vector2(9.6, 9.6)
var th: Dictionary = {}
var theme_index := 0
var environment: Environment
var sun_light: DirectionalLight3D
var weather: Weather
var creatures: Creatures


## theme_index : decor (voir Themes.LIST). half : demi-taille du plateau en metres.
func setup(p_theme: int, half: Vector2) -> void:
	th = Themes.theme(p_theme)
	theme_index = p_theme
	board_half = half


func _ready() -> void:
	if th.is_empty():
		th = Themes.theme(0)
	_rng.seed = 42
	_rock_mat = ShaderMaterial.new()
	_rock_mat.shader = load("res://shaders/rock.gdshader")
	_rock_mat.set_shader_parameter("rock_color", th["rock"])
	_rock_mat.set_shader_parameter("strata_color", th["strata"])
	_rock_mat.set_shader_parameter("moss_color", th["moss"])
	for c in th["crystals"]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c * 0.6
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.2
		m.metallic = 0.3
		m.roughness = 0.15
		_crystal_mats.append(m)
	_build_environment()
	_build_sky_objects()
	_build_main_island()
	_build_floating_islands()
	_build_braziers()
	_build_embers()
	weather = Weather.new()
	weather.setup(theme_index, environment, sun_light)
	add_child(weather)
	creatures = Creatures.new()
	creatures.setup(theme_index, board_half)
	add_child(creatures)


func _process(delta: float) -> void:
	_t += delta
	for i in _flames.size():
		var l := _flames[i]
		l.light_energy = 2.2 + 0.5 * sin(_t * 9.0 + i * 1.7) + 0.3 * sin(_t * 23.0 + i)


func _build_environment() -> void:
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = load("res://shaders/sky.gdshader")
	sky_mat.set_shader_parameter("top_color", th["sky_top"])
	sky_mat.set_shader_parameter("horizon_color", th["sky_horizon"])
	sky_mat.set_shader_parameter("bottom_color", th["sky_bottom"])
	sky_mat.set_shader_parameter("sun_color", th["sun_color"])
	sky_mat.set_shader_parameter("stars", th["stars"])
	sky_mat.set_shader_parameter("aurora", th["aurora"])
	sky_mat.set_shader_parameter("aurora_color", th["aurora_color"])
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_QUALITY

	var env := Environment.new()
	environment = env
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = th["ambient"]
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_energy = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = th["fog"]
	env.fog_density = 0.0012
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.4
	env.ssao_enabled = true
	env.ssao_intensity = 1.5
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = th["sun_color"]
	sun.light_energy = th["sun_energy"]
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.rotation_degrees = th["sun_rot"]
	add_child(sun)
	sun_light = sun

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.45, 0.5, 1.0)
	fill.light_energy = 0.25
	fill.rotation_degrees = Vector3(-50.0, 150.0, 0.0)
	add_child(fill)


func _build_sky_objects() -> void:
	# Mer de nuages
	var clouds := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	var cmat := ShaderMaterial.new()
	cmat.shader = load("res://shaders/clouds.gdshader")
	cmat.set_shader_parameter("light_color", th["sea_light"])
	cmat.set_shader_parameter("shadow_color", th["sea_shadow"])
	cmat.set_shader_parameter("horizon_color", th["sky_horizon"])
	cmat.set_shader_parameter("glow", th["sea_glow"])
	cmat.set_shader_parameter("speed", th["sea_speed"])
	pm.material = cmat
	clouds.mesh = pm
	clouds.position = Vector3(0, -70, 0)
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(clouds)

	if th["planet"]:
		_build_planet()
	if th["moon"]:
		_build_moon()


func _build_planet() -> void:
	var planet_root := Node3D.new()
	planet_root.position = Vector3(-420, 260, -900)
	add_child(planet_root)
	var planet := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 170.0
	sph.height = 340.0
	sph.radial_segments = 96
	sph.rings = 48
	var pmat := ShaderMaterial.new()
	pmat.shader = load("res://shaders/planet.gdshader")
	pmat.set_shader_parameter("c1", th["planet_c1"])
	pmat.set_shader_parameter("c2", th["planet_c2"])
	sph.material = pmat
	planet.mesh = sph
	planet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	planet.rotation_degrees = Vector3(12, 0, -18)
	planet_root.add_child(planet)
	var ring := MeshInstance3D.new()
	var rp := PlaneMesh.new()
	rp.size = Vector2(760, 760)
	var rmat := ShaderMaterial.new()
	rmat.shader = load("res://shaders/ring.gdshader")
	rp.material = rmat
	ring.mesh = rp
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.rotation_degrees = Vector3(18, 10, -24)
	planet_root.add_child(ring)


func _build_moon() -> void:
	var moon := MeshInstance3D.new()
	var ms := SphereMesh.new()
	ms.radius = 22.0
	ms.height = 44.0
	var mmat := StandardMaterial3D.new()
	mmat.albedo_color = Color(0.85, 0.8, 0.9)
	mmat.emission_enabled = true
	mmat.emission = Color(0.5, 0.45, 0.6)
	mmat.emission_energy_multiplier = 0.4
	ms.material = mmat
	moon.mesh = ms
	moon.position = Vector3(500, 330, -700)
	add_child(moon)


## Rocher deforme par du bruit : dessus plat, dessous en pointe.
func make_rock_mesh(radius: float, seed_value: int, flat_top: bool) -> ArrayMesh:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 40
	sm.rings = 20
	var arr := sm.get_mesh_arrays()
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = 0.9
	noise.fractal_octaves = 4
	for i in verts.size():
		var v := verts[i]
		var d := 1.0 + noise.get_noise_3dv(v * 1.7) * 0.45
		v *= d
		if flat_top:
			if v.y > 0.0:
				v.y *= 0.18
			else:
				v.y *= 1.5 + (-v.y) * 0.8
		verts[i] = v * radius
	var clean := []
	clean.resize(Mesh.ARRAY_MAX)
	clean[Mesh.ARRAY_VERTEX] = verts
	clean[Mesh.ARRAY_INDEX] = arr[Mesh.ARRAY_INDEX]
	clean[Mesh.ARRAY_TEX_UV] = arr[Mesh.ARRAY_TEX_UV]
	var st := SurfaceTool.new()
	st.create_from_arrays(clean)
	st.generate_normals()
	return st.commit()


func _rock(pos: Vector3, radius: float, flat_top: bool, rot_y: float = 0.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = make_rock_mesh(radius, _rng.randi(), flat_top)
	m.material_override = _rock_mat
	m.position = pos
	m.rotation.y = rot_y
	add_child(m)
	return m


func _crystal_cluster(parent: Node3D, pos: Vector3, size: float, with_light: bool = false) -> void:
	var mat := _crystal_mats[_rng.randi_range(0, _crystal_mats.size() - 1)]
	var count := _rng.randi_range(3, 6)
	for k in count:
		var c := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.0
		var r := size * _rng.randf_range(0.15, 0.3)
		cyl.bottom_radius = r
		cyl.height = size * _rng.randf_range(0.8, 1.8)
		cyl.radial_segments = 6
		cyl.rings = 1
		cyl.material = mat
		c.mesh = cyl
		c.position = pos + Vector3(_rng.randf_range(-0.4, 0.4), cyl.height * 0.4, _rng.randf_range(-0.4, 0.4)) * Vector3(size, 1, size)
		c.rotation = Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf() * TAU, _rng.randf_range(-0.5, 0.5))
		parent.add_child(c)
	if not with_light:
		return
	var l := OmniLight3D.new()
	l.light_color = mat.emission
	l.light_energy = 1.2
	l.omni_range = size * 4.0
	l.position = pos + Vector3(0, size, 0)
	parent.add_child(l)


func _build_main_island() -> void:
	# Le plateau repose sur une enorme ile de roche, a la taille du plateau
	var r := maxf(board_half.x, board_half.y) * 1.45 + 6.0
	var island := _rock(Vector3.ZERO, r, true)
	island.scale = Vector3(1.0, 0.6, 1.0)
	var top := island.mesh.get_aabb().end.y * island.scale.y
	island.position.y = -0.75 - top
	# Cristaux autour du chemin de ronde
	var ex := board_half.x + 4.6
	var ez := board_half.y + 4.6
	var spots := [Vector3(-ex, -0.6, -ez * 0.4), Vector3(ex, -0.6, ez * 0.3), Vector3(-ex * 0.4, -0.6, ez), Vector3(ex * 0.6, -0.6, -ez), Vector3(-ex, -0.6, ez * 0.7), Vector3(ex, -0.6, -ez * 0.7)]
	for i in spots.size():
		_crystal_cluster(self, spots[i], 1.4, i < 4)


func _build_floating_islands() -> void:
	for k in 14:
		var ang := k * TAU / 14.0 + _rng.randf_range(-0.2, 0.2)
		var dist := _rng.randf_range(45.0, 140.0) + maxf(board_half.x, board_half.y)
		var h := _rng.randf_range(-25.0, 25.0)
		var r := _rng.randf_range(3.0, 10.0)
		var pos := Vector3(cos(ang) * dist, h, sin(ang) * dist)
		var rock := _rock(pos, r, true, _rng.randf() * TAU)
		if _rng.randf() < 0.75:
			_crystal_cluster(rock, Vector3(_rng.randf_range(-0.3, 0.3) * r, r * 0.12, _rng.randf_range(-0.3, 0.3) * r), r * 0.35)
		var tw := rock.create_tween().set_loops()
		var amp := _rng.randf_range(0.5, 1.5)
		var dur := _rng.randf_range(4.0, 7.0)
		tw.tween_property(rock, "position:y", pos.y + amp, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(rock, "position:y", pos.y - amp, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Petits rochers en orbite pres du plateau
	for k in 10:
		var ang := _rng.randf() * TAU
		var dist := _rng.randf_range(24.0, 34.0) + maxf(board_half.x, board_half.y) * 0.6
		var pos := Vector3(cos(ang) * dist, _rng.randf_range(-6.0, 6.0), sin(ang) * dist)
		var rock := _rock(pos, _rng.randf_range(0.6, 1.8), false, _rng.randf() * TAU)
		var tw := rock.create_tween().set_loops()
		tw.tween_property(rock, "rotation:y", rock.rotation.y + TAU, _rng.randf_range(20.0, 40.0))


func _build_braziers() -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.35, 0.3, 0.3)
	stone.roughness = 0.9
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.6, 0.4, 0.2)
	bronze.metallic = 0.9
	bronze.roughness = 0.35
	var cx := board_half.x + 1.6
	var cz := board_half.y + 1.6
	var corners := [Vector3(-cx, 0, -cz), Vector3(cx, 0, -cz), Vector3(-cx, 0, cz), Vector3(cx, 0, cz)]
	for c in corners:
		var base: Vector3 = c
		var pillar := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.35
		pm.bottom_radius = 0.5
		pm.height = 2.2
		pm.radial_segments = 8
		pm.material = stone
		pillar.mesh = pm
		pillar.position = base + Vector3(0, 1.1, 0)
		add_child(pillar)
		var bowl := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.7
		bm.bottom_radius = 0.3
		bm.height = 0.4
		bm.material = bronze
		bowl.mesh = bm
		bowl.position = base + Vector3(0, 2.4, 0)
		add_child(bowl)
		var light := OmniLight3D.new()
		light.light_color = Color(1.0, 0.55, 0.2)
		light.light_energy = 2.2
		light.omni_range = 11.0
		light.position = base + Vector3(0, 3.2, 0)
		add_child(light)
		_flames.append(light)
		var pm2 := ParticleProcessMaterial.new()
		pm2.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
		pm2.emission_sphere_radius = 0.35
		pm2.direction = Vector3(0, 1, 0)
		pm2.spread = 10.0
		pm2.initial_velocity_min = 1.0
		pm2.initial_velocity_max = 2.2
		pm2.gravity = Vector3(0, 1.0, 0)
		pm2.scale_min = 0.5
		pm2.scale_max = 0.9
		pm2.scale_curve = Fx.curve([Vector2(0, 1.0), Vector2(1, 0.1)])
		pm2.color_ramp = Fx.ramp([Color(2.0, 1.3, 0.5, 1), Color(1.8, 0.5, 0.06, 0.8), Color(0.4, 0.1, 0.05, 0)], [0.0, 0.4, 1.0])
		Fx.particles(self, base + Vector3(0, 2.6, 0), 40, 1.0, pm2, Fx.quad(1.0, Fx.billboard_material(true, true)), false)


func _build_embers() -> void:
	# Particules dans l'air : braises, neige ou lucioles selon le decor
	var kind: String = th["air"]
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	var span := maxf(board_half.x, board_half.y) + 20.0
	pm.emission_box_extents = Vector3(span, 8, span)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.turbulence_enabled = true
	var amount := 90
	var lifetime := 10.0
	var additive := true
	if kind == "neige":
		pm.emission_box_extents = Vector3(span, 2, span)
		pm.initial_velocity_min = 0.0
		pm.initial_velocity_max = 0.2
		pm.gravity = Vector3(0.3, -1.0, 0.1)
		pm.turbulence_noise_strength = 0.4
		pm.scale_min = 0.04
		pm.scale_max = 0.08
		pm.color_ramp = Fx.ramp([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0)], [0.0, 0.2, 1.0])
		amount = 600
		lifetime = 14.0
		additive = false
	elif kind == "lucioles":
		pm.initial_velocity_min = 0.05
		pm.initial_velocity_max = 0.3
		pm.gravity = Vector3(0, 0.02, 0)
		pm.turbulence_noise_strength = 1.2
		pm.scale_min = 0.03
		pm.scale_max = 0.06
		pm.color_ramp = Fx.ramp([Color(0.6, 2.0, 1.2, 0), Color(0.7, 2.2, 1.3, 1), Color(0.5, 1.5, 2.0, 0)], [0.0, 0.5, 1.0])
		amount = 140
	else:
		pm.initial_velocity_min = 0.1
		pm.initial_velocity_max = 0.4
		pm.gravity = Vector3(0.15, 0.08, 0)
		pm.turbulence_noise_strength = 0.6
		pm.scale_min = 0.02
		pm.scale_max = 0.045
		pm.color_ramp = Fx.ramp([Color(1.8, 0.7, 0.15, 0), Color(2.0, 0.8, 0.2, 1), Color(1.6, 0.5, 0.1, 0)], [0.0, 0.5, 1.0])
		if th["court"] == "Volcan":
			amount = 260
			pm.gravity = Vector3(0.2, 0.6, 0)
	var y := 12.0 if kind == "neige" else 5.0
	var p := Fx.particles(self, Vector3(0, y, 0), amount, lifetime, pm, Fx.quad(1.0, Fx.billboard_material(true, additive)), false)
	p.preprocess = lifetime
	p.visibility_aabb = AABB(Vector3(-span - 10, -30, -span - 10), Vector3(span * 2 + 20, 60, span * 2 + 20))
