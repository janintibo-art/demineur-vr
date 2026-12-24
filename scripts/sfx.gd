extends Node
## Sons generes par le code (aucun fichier audio a fournir).

const RATE := 22050

var sounds: Dictionary = {}
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 1234
	sounds["explosion"] = _make_explosion(3.2, 45.0)
	sounds["petite_explosion"] = _make_explosion(1.6, 70.0)
	sounds["pioche"] = _make_pick()
	sounds["casse"] = _make_break()
	sounds["marteau"] = _make_jackhammer()
	sounds["drapeau"] = _make_flag()
	sounds["victoire"] = _make_win()
	sounds["feu_artifice"] = _make_firework()
	sounds["tonnerre"] = _make_thunder()
	sounds["pluie"] = _make_rain()
	sounds["vent"] = _make_wind()


func play(name: String, pos: Vector3, volume_db: float = 0.0, pitch: float = 1.0) -> AudioStreamPlayer3D:
	if not sounds.has(name):
		return null
	var p := AudioStreamPlayer3D.new()
	p.stream = sounds[name]
	p.volume_db = volume_db
	p.pitch_scale = pitch
	p.unit_size = 6.0
	p.max_db = 6.0
	get_tree().current_scene.add_child(p)
	p.global_position = pos
	p.play()
	if name != "marteau":
		p.finished.connect(p.queue_free)
	return p


func _wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var v: float = clampf(samples[i], -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


func _make_explosion(duration: float, thump_hz: float) -> AudioStreamWAV:
	var n := int(duration * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var cutoff := 0.02 + 0.5 * exp(-t * 3.0)
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * cutoff
		lp2 += (lp - lp2) * 0.3
		var crackle := 0.0
		if _rng.randf() < 0.002 * exp(-t * 1.5):
			crackle = _rng.randf_range(-1.0, 1.0)
		var env := exp(-t * 1.4) * minf(1.0, t * 200.0)
		var thump := sin(TAU * thump_hz * t * (1.0 - t * 0.2)) * exp(-t * 3.5)
		s[i] = (lp2 * 3.2 + thump * 0.9 + crackle * 0.5) * env
	return _wav(s)


func _make_pick() -> AudioStreamWAV:
	var n := int(0.35 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var ring := (sin(TAU * 1870.0 * t) + 0.6 * sin(TAU * 2910.0 * t) + 0.4 * sin(TAU * 4130.0 * t)) * exp(-t * 18.0)
		var knock := _rng.randf_range(-1.0, 1.0) * exp(-t * 60.0)
		var low := sin(TAU * 120.0 * t) * exp(-t * 25.0)
		s[i] = ring * 0.35 + knock * 0.7 + low * 0.5
	return _wav(s)


func _make_break() -> AudioStreamWAV:
	var n := int(0.9 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var grain := 0.0
	for i in n:
		var t := float(i) / RATE
		if i % 220 == 0:
			grain = _rng.randf_range(0.2, 1.0) if _rng.randf() < 0.7 else 0.0
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.25
		var env := exp(-t * 5.0)
		s[i] = (lp * 2.2 * grain + sin(TAU * 70.0 * t) * exp(-t * 12.0) * 0.6) * env
	return _wav(s)


func _make_jackhammer() -> AudioStreamWAV:
	var n := int(0.48 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var period := RATE / 25
	var lp := 0.0
	for i in n:
		var ph := float(i % period) / float(period)
		var hit := exp(-ph * 14.0)
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * 0.45
		var motor := sin(TAU * 95.0 * float(i) / RATE) * 0.15
		s[i] = lp * hit * 1.2 + motor + sin(TAU * 900.0 * float(i) / RATE) * hit * 0.2
	return _wav(s, true)


func _make_flag() -> AudioStreamWAV:
	var n := int(0.3 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / RATE
		ph += TAU * (300.0 + 500.0 * t) / RATE
		s[i] = sin(ph) * exp(-t * 10.0) * 0.6 + _rng.randf_range(-1.0, 1.0) * exp(-t * 40.0) * 0.3
	return _wav(s)


func _make_win() -> AudioStreamWAV:
	var notes := [523.25, 659.25, 783.99, 1046.5, 783.99, 1046.5]
	var step := 0.16
	var n := int((step * notes.size() + 0.8) * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for k in notes.size():
		var f: float = notes[k]
		var start := int(k * step * RATE)
		for i in range(start, n):
			var t := float(i - start) / RATE
			s[i] += (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.0 * t)) * exp(-t * 4.0) * 0.3
	return _wav(s)


func _make_firework() -> AudioStreamWAV:
	var n := int(1.2 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	for i in n:
		var t := float(i) / RATE
		var pop := _rng.randf_range(-1.0, 1.0) * exp(-t * 12.0)
		var crackle := _rng.randf_range(-1.0, 1.0) if _rng.randf() < 0.03 * exp(-t * 2.0) else 0.0
		s[i] = pop * 0.8 + crackle * 0.6
	return _wav(s)


## Tonnerre : un craquement puis un long grondement grave.
func _make_thunder() -> AudioStreamWAV:
	var n := int(4.5 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	var hp_prev := 0.0
	for i in n:
		var t := float(i) / RATE
		var noise := _rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.04
		lp2 += (lp - lp2) * 0.05
		var rumble := lp2 * 9.0 * (0.6 + 0.4 * sin(t * 7.0) * sin(t * 2.3))
		var crack := (noise - hp_prev) * 0.5 * exp(-t * 9.0)
		hp_prev = noise
		var env := minf(1.0, t * 30.0) * exp(-t * 0.8)
		s[i] = (rumble + crack) * env
	return _wav(s)


## Pluie : bruit doux et regulier, en boucle.
func _make_rain() -> AudioStreamWAV:
	var n := int(2.0 * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var prev := 0.0
	for i in n:
		var noise := _rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * 0.35
		var hp := lp - prev
		prev = lp
		var drop := 0.0
		if _rng.randf() < 0.004:
			drop = _rng.randf_range(-0.6, 0.6)
		s[i] = hp * 0.9 + lp * 0.15 + drop
	# fondu aux bords pour une boucle sans clic
	for i in 400:
		var k := float(i) / 400.0
		s[i] *= k
		s[n - 1 - i] *= k
	return _wav(s, true)


## Vent : souffle grave qui monte et descend, en boucle.
func _make_wind() -> AudioStreamWAV:
	var dur := 4.0
	var n := int(dur * RATE)
	var s := PackedFloat32Array()
	s.resize(n)
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / RATE
		var gust := 0.55 + 0.45 * sin(TAU * t / dur) * sin(TAU * 2.0 * t / dur + 1.0)
		var cutoff := 0.01 + 0.03 * gust
		lp += (_rng.randf_range(-1.0, 1.0) - lp) * cutoff
		lp2 += (lp - lp2) * cutoff
		s[i] = lp2 * 14.0 * gust
	for i in 600:
		var k := float(i) / 600.0
		s[i] *= k
		s[n - 1 - i] *= k
	return _wav(s, true)
