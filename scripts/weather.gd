class_name Weather
extends Node3D
## Meteo qui change toute seule : periodes calmes, puis la tempete monte,
## dure un moment et retombe. Chaque decor a sa meteo :
## Crepuscule = pluie, Volcan = pluie de cendres, Banquise = blizzard,
## Nuit = orage avec eclairs et tonnerre.

const KINDS := ["pluie", "cendres", "blizzard", "orage"]

var kind := "pluie"
var env: Environment
var sun: DirectionalLight3D
var intensity := 0.0          ## 0 = calme, 1 = tempete

var _target := 0.08
var _phase_left := 20.0
var _stormy := false
var _base_fog := 0.0012
var _base_sun := 1.0
var _base_bg := 1.0
var _offset := Vector3(0, 9.0, 0)  ## position de l'emetteur par rapport au joueur
var _main: GPUParticles3D
var _extra: GPUParticles3D
var _sound: AudioStreamPlayer
var _flash := 0.0
var _next_bolt := 6.0
var _rng := RandomNumberGenerator.new()


func setup(theme_index: int, p_env: Environment, p_sun: DirectionalLight3D) -> void:
	kind = KINDS[clampi(theme_index, 0, KINDS.size() - 1)]
	env = p_env
	sun = p_sun


func _ready() -> void:
	_rng.randomize()
	if env:
		_base_fog = env.fog_density
		_base_bg = env.background_energy_multiplier
	if sun:
		_base_sun = sun.light_energy
	_phase_left = _rng.randf_range(15.0, 30.0)
	var mobile := OS.has_feature("mobile")
	var count := 700 if mobile else 1400
	match kind:
		"pluie", "orage":
			_main = _make_rain(count, Color(0.75, 0.8, 0.95, 0.45) if kind == "orage" else Color(1.0, 0.85, 0.75, 0.4))
		"cendres":
			_main = _make_flakes(count / 2, Color(0.42, 0.38, 0.36, 0.85), Vector3(0.6, -1.2, 0.3), 0.08, 0.18, false)
			_offset = Vector3(-1.0, 4.0, -0.5)
			_extra = _make_flakes(count / 4, Color(2.4, 0.9, 0.2, 1.0), Vector3(0.0, 0.8, 0.0), 0.03, 0.07, true)
		"blizzard":
			_main = _make_flakes(count * 3 / 2, Color(1.0, 1.0, 1.05, 0.95), Vector3(2.5, -1.6, 0.8), 0.1, 0.22, false)
			_offset = Vector3(-2.5, 3.0, -0.8)
	_sound = AudioStreamPlayer.new()
	_sound.stream = Sfx.sounds.get("vent" if kind in ["blizzard", "cendres"] else "pluie")
	_sound.volume_db = -60.0
	add_child(_sound)
	if _sound.stream:
		_sound.play()
	_apply()


func _process(delta: float) -> void:
	# Periodes : calme -> tempete -> calme
	_phase_left -= delta
	if _phase_left <= 0.0:
		_stormy = not _stormy
		if _stormy:
			_target = 1.0
			_phase_left = _rng.randf_range(30.0, 55.0)
		else:
			_target = _rng.randf_range(0.0, 0.15)
			_phase_left = _rng.randf_range(40.0, 80.0)
	intensity = move_toward(intensity, _target, delta / 14.0)

	# La pluie suit le joueur
	var cam := get_viewport().get_camera_3d()
	if cam:
		var p := cam.global_position
		if _main:
			_main.global_position = p + _offset
		if _extra:
			_extra.global_position = p + Vector3(0, -2.0, 0)

	# Eclairs pendant l'orage
	if kind == "orage" and intensity > 0.6:
		_next_bolt -= delta
		if _next_bolt <= 0.0:
			_next_bolt = _rng.randf_range(3.0, 9.0)
			lightning()
	_flash = maxf(0.0, _flash - delta * 5.0)
	_apply()


## Un eclair : le ciel s'illumine deux fois, puis le tonnerre gronde.
func lightning() -> void:
	_flash = 1.0
	get_tree().create_timer(0.18).timeout.connect(func() -> void: _flash = 0.8)
	var cam0 := get_viewport().get_camera_3d()
	if cam0:
		var a := _rng.randf() * TAU
		var fwd := -cam0.global_transform.basis.z
		fwd.y = 0.0
		if fwd.length() > 0.01 and _rng.randf() < 0.7:
			a = atan2(fwd.z, fwd.x) + _rng.randf_range(-0.6, 0.6)
		var base := cam0.global_position + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(45.0, 70.0)
		_bolt(base)
	var delay := _rng.randf_range(0.4, 1.6)
	get_tree().create_timer(delay).timeout.connect(func() -> void:
		var cam := get_viewport().get_camera_3d()
		var pos := cam.global_position + Vector3(_rng.randf_range(-30, 30), 20, _rng.randf_range(-30, 30)) if cam else Vector3.ZERO
		Sfx.play("tonnerre", pos, 6.0, _rng.randf_range(0.8, 1.1)))


## Dessine un eclair en zigzag qui disparait vite, avec un flash de lumiere.
func _bolt(base: Vector3) -> void:
	var root := Node3D.new()
	add_child(root)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.85, 0.9, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(0.8, 0.85, 1.0)
	mat.emission_energy_multiplier = 6.0
	var p := base + Vector3(0, 45, 0)
	var segs := 12
	for k in segs:
		var q := p + Vector3(_rng.randf_range(-4, 4), -45.0 / segs - _rng.randf_range(0, 1.5), _rng.randf_range(-4, 4))
		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var length := p.distance_to(q)
		bm.size = Vector3(0.5, length, 0.5)
		seg.mesh = bm
		seg.material_override = mat
		root.add_child(seg)
		var mid := (p + q) * 0.5
		var up := (p - q).normalized()
		var side := up.cross(Vector3.FORWARD)
		if side.length() < 0.01:
			side = Vector3.RIGHT
		side = side.normalized()
		seg.global_transform = Transform3D(Basis(side, up, side.cross(up)), mid)
		p = q
	var light := OmniLight3D.new()
	light.light_color = Color(0.75, 0.8, 1.0)
	light.light_energy = 16.0
	light.omni_range = 120.0
	light.omni_attenuation = 0.5
	root.add_child(light)
	light.global_position = base + Vector3(0, 25, 0)
	var tw := root.create_tween()
	tw.tween_interval(0.12)
	tw.tween_callback(func() -> void: root.visible = false)
	tw.tween_interval(0.07)
	tw.tween_callback(func() -> void: root.visible = true)
	tw.tween_interval(0.1)
	tw.tween_callback(root.queue_free)


func _apply() -> void:
	var k := intensity
	if _main:
		_main.amount_ratio = clampf(k, 0.02, 1.0)
	if _extra:
		_extra.amount_ratio = clampf(0.3 + k * 0.7, 0.05, 1.0)
	if env:
		var fog_mult := 6.0 if kind == "blizzard" else 3.0
		env.fog_density = _base_fog * (1.0 + k * fog_mult)
		if kind == "blizzard":
			env.fog_sky_affect = k * 0.5
		env.background_energy_multiplier = _base_bg * (1.0 - k * 0.35) + _flash * 2.5
	if sun:
		sun.light_energy = _base_sun * (1.0 - k * 0.45) + _flash * 4.0
	if _sound:
		_sound.volume_db = linear_to_db(maxf(0.0001, k * 0.8))


func _make_rain(count: int, color: Color) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(16, 1, 16)
	pm.direction = Vector3(0.1, -1, 0.05)
	pm.spread = 2.0
	pm.initial_velocity_min = 16.0
	pm.initial_velocity_max = 20.0
	pm.gravity = Vector3(0, -9.8, 0)
	pm.particle_flag_align_y = true
	pm.color = color
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.008
	mesh.bottom_radius = 0.008
	mesh.height = 0.55
	mesh.radial_segments = 3
	mesh.rings = 1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mesh.material = mat
	return _emitter(count, 1.1, pm, mesh)


func _make_flakes(count: int, color: Color, wind: Vector3, smin: float, smax: float, glow: bool) -> GPUParticles3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(8, 4, 8) if not glow else Vector3(12, 5, 12)
	pm.direction = wind.normalized()
	pm.spread = 15.0
	pm.initial_velocity_min = wind.length() * 0.7
	pm.initial_velocity_max = wind.length() * 1.2
	pm.gravity = Vector3(0, -0.4, 0) if not glow else Vector3(0, 0.3, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 2.0
	pm.turbulence_noise_scale = 4.0
	pm.scale_min = smin
	pm.scale_max = smax
	var c0 := color
	c0.a = 0.0
	pm.color_ramp = Fx.ramp([c0, color, color, c0], [0.0, 0.1, 0.85, 1.0])
	return _emitter(count, 2.5 if not glow else 3.0, pm, Fx.quad(1.0, Fx.billboard_material(true, glow)))


func _emitter(count: int, lifetime: float, pm: ParticleProcessMaterial, mesh: Mesh) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = maxi(1, count)
	p.lifetime = lifetime
	p.preprocess = lifetime
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-25, -30, -25), Vector3(50, 45, 50))
	p.amount_ratio = 0.05
	add_child(p)
	return p


## Arrete la meteo (mode Cube : on est dans une piece fermee).
func disable() -> void:
	intensity = 0.0
	_target = 0.0
	_flash = 0.0
	_apply()
	set_process(false)
	visible = false
	if _sound:
		_sound.stop()
