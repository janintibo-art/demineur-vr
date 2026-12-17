extends Node
## Musique d'ambiance generee par le code, une par decor.
## La piste est calculee en arriere-plan puis jouee en boucle.

const RATE := 22050

const TRACKS := [
	# 0 Crepuscule celeste : calme, majeur, cloches
	{"bpm": 76, "root": 62, "scale": [0, 2, 4, 5, 7, 9, 11], "prog": [0, 5, 3, 4], "bars": 8,
		"pad": 0.22, "pad_kind": "doux", "bass": 0.28, "bass_pattern": [0], "arp": 0.16, "arp_kind": "cloche",
		"arp_step": 0.5, "arp_oct": 1, "kick": 0.0, "hat": 0.0, "tom": 0.0, "wind": 0.0},
	# 1 Volcan : tendu, phrygien, tambours
	{"bpm": 96, "root": 50, "scale": [0, 1, 3, 5, 7, 8, 10], "prog": [0, 1, 0, 6], "bars": 8,
		"pad": 0.16, "pad_kind": "sombre", "bass": 0.36, "bass_pattern": [0, 0.5, 1.5, 2, 2.5, 3.5], "arp": 0.10, "arp_kind": "pince",
		"arp_step": 0.25, "arp_oct": 0, "kick": 0.55, "hat": 0.0, "tom": 0.35, "wind": 0.0},
	# 2 Banquise : aerien, lydien, vent
	{"bpm": 66, "root": 64, "scale": [0, 2, 4, 6, 7, 9, 11], "prog": [0, 1, 4, 3], "bars": 8,
		"pad": 0.2, "pad_kind": "doux", "bass": 0.18, "bass_pattern": [0], "arp": 0.14, "arp_kind": "cloche",
		"arp_step": 1.0, "arp_oct": 2, "kick": 0.0, "hat": 0.0, "tom": 0.0, "wind": 0.25},
	# 3 Nuit cristalline : mineur, arpeges pinces, petit rythme
	{"bpm": 88, "root": 57, "scale": [0, 2, 3, 5, 7, 8, 10], "prog": [0, 5, 2, 6], "bars": 8,
		"pad": 0.18, "pad_kind": "doux", "bass": 0.3, "bass_pattern": [0, 2], "arp": 0.13, "arp_kind": "pince",
		"arp_step": 0.25, "arp_oct": 1, "kick": 0.3, "hat": 0.08, "tom": 0.0, "wind": 0.0},
]

var enabled := true
var _player: AudioStreamPlayer
var _cache: Dictionary = {}
var _wanted := -1
var _pending: Dictionary = {}


func _ready() -> void:
	_player = AudioStreamPlayer.new()
	_player.volume_db = -9.0
	add_child(_player)


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		_player.stop()
	elif _wanted >= 0:
		play_theme(_wanted)


func play_theme(i: int) -> void:
	_wanted = i
	if not enabled:
		return
	if _cache.has(i):
		_start(i)
		return
	if _pending.has(i):
		return
	_pending[i] = true
	var cfg: Dictionary = TRACKS[clampi(i, 0, TRACKS.size() - 1)]
	WorkerThreadPool.add_task(func() -> void:
		var data := render(cfg)
		_on_rendered.call_deferred(i, data))


func _on_rendered(i: int, data: PackedByteArray) -> void:
	_pending.erase(i)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = data.size() / 2
	_cache[i] = w
	if i == _wanted and enabled:
		_start(i)


func _start(i: int) -> void:
	var stream: AudioStreamWAV = _cache[i]
	if _player.stream == stream and _player.playing:
		return
	_player.stream = stream
	_player.volume_db = -40.0
	_player.play()
	var tw := create_tween()
	tw.tween_property(_player, "volume_db", -9.0, 2.0)


static func _freq(midi: float) -> float:
	return 440.0 * pow(2.0, (midi - 69.0) / 12.0)


## Calcule la piste complete (fonction pure, appelee hors du fil principal).
static func render(cfg: Dictionary) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var beat := 60.0 / float(cfg["bpm"])
	var bars: int = cfg["bars"]
	var n := int(bars * 4 * beat * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var scale: Array = cfg["scale"]
	var prog: Array = cfg["prog"]
	var root: int = cfg["root"]
	var chord_len := bars / prog.size()

	for ci in prog.size():
		var deg: int = prog[ci]
		var notes: Array[float] = []
		for k in [0, 2, 4, 6]:
			var d: int = deg + k
			notes.append(float(root + scale[d % scale.size()] + 12 * (d / scale.size())))
		var start := ci * chord_len * 4 * beat
		var dur := chord_len * 4 * beat

		# Nappe
		if cfg["pad"] > 0.0:
			for k in 3:
				_pad(buf, start, dur + 0.6, _freq(notes[k] - 12.0), cfg["pad"] / 3.0, cfg["pad_kind"])
		# Basse
		if cfg["bass"] > 0.0:
			for bar in chord_len:
				for pos in cfg["bass_pattern"]:
					var t0 := start + (bar * 4 + float(pos)) * beat
					_bass(buf, t0, beat * 0.9, _freq(notes[0] - 24.0), cfg["bass"])
		# Arpeges
		if cfg["arp"] > 0.0:
			var step: float = cfg["arp_step"]
			var count := int(dur / (step * beat))
			for s in count:
				var t0 := start + s * step * beat
				var note := notes[s % 4] + 12.0 * float(cfg["arp_oct"])
				if cfg["arp_step"] >= 1.0:
					note = notes[rng.randi_range(0, 3)] + 12.0 * float(cfg["arp_oct"])
				var amp: float = cfg["arp"] * (1.0 if s % 4 == 0 else 0.7)
				if cfg["arp_kind"] == "cloche":
					_bell(buf, t0, 2.2, _freq(note), amp)
				else:
					_pluck(buf, t0, 0.5, _freq(note), amp)

	# Rythmes
	var beats := bars * 4
	for b in beats:
		var t0 := b * beat
		if cfg["kick"] > 0.0 and (b % 2 == 0 or cfg["tom"] > 0.0):
			_kick(buf, t0, cfg["kick"])
		if cfg["hat"] > 0.0:
			_hat(buf, t0 + beat * 0.5, cfg["hat"], rng)
		if cfg["tom"] > 0.0 and b % 4 == 3:
			_tom(buf, t0 + beat * 0.5, cfg["tom"], 110.0)
			_tom(buf, t0 + beat * 0.75, cfg["tom"] * 0.8, 85.0)
	if cfg["wind"] > 0.0:
		_wind(buf, cfg["wind"], rng)

	# Normalisation douce et conversion 16 bits
	var peak := 0.001
	for i in n:
		peak = maxf(peak, absf(buf[i]))
	var g := 0.85 / peak
	var out := PackedByteArray()
	out.resize(n * 2)
	for i in n:
		var v := tanh(buf[i] * g)
		out.encode_s16(i * 2, int(v * 30000.0))
	return out


## Ecrit en boucle : ce qui depasse la fin repart au debut (boucle sans coupure).
static func _pad(buf: PackedFloat32Array, start: float, dur: float, f: float, amp: float, kind: String) -> void:
	var n := buf.size()
	var s0 := int(start * RATE)
	var nlen := int(dur * RATE)
	var att := 0.8 * RATE
	var rel := 0.8 * RATE
	var ph1 := 0.0
	var ph2 := 0.0
	var ph3 := 0.0
	var d1 := TAU * f * 1.003 / RATE
	var d2 := TAU * f * 0.997 / RATE
	var d3 := TAU * f * 2.0 / RATE
	for i in nlen:
		var env := minf(1.0, i / att) * minf(1.0, (nlen - i) / rel)
		var v := sin(ph1) + sin(ph2)
		if kind == "sombre":
			v += 0.35 * sin(ph1 * 3.0) + 0.2 * sin(ph2 * 5.0)
		else:
			v += 0.25 * sin(ph3)
		buf[(s0 + i) % n] += v * env * amp * 0.5
		ph1 += d1
		ph2 += d2
		ph3 += d3


static func _bass(buf: PackedFloat32Array, start: float, dur: float, f: float, amp: float) -> void:
	var n := buf.size()
	var s0 := int(start * RATE)
	var nlen := int(dur * RATE)
	var ph := 0.0
	var d := TAU * f / RATE
	for i in nlen:
		var t := float(i) / RATE
		var env := minf(1.0, t * 200.0) * exp(-t * 3.0) * minf(1.0, (nlen - i) / 400.0)
		buf[(s0 + i) % n] += tanh(sin(ph) * 2.0) * env * amp
		ph += d


static func _bell(buf: PackedFloat32Array, start: float, dur: float, f: float, amp: float) -> void:
	var n := buf.size()
	var s0 := int(start * RATE)
	var nlen := int(dur * RATE)
	var ph := 0.0
	var d := TAU * f / RATE
	for i in nlen:
		var t := float(i) / RATE
		var env := minf(1.0, t * 400.0) * exp(-t * 2.6)
		buf[(s0 + i) % n] += (sin(ph) + 0.4 * sin(ph * 2.76) * exp(-t * 6.0) + 0.2 * sin(ph * 5.4) * exp(-t * 10.0)) * env * amp
		ph += d


static func _pluck(buf: PackedFloat32Array, start: float, dur: float, f: float, amp: float) -> void:
	var n := buf.size()
	var s0 := int(start * RATE)
	var nlen := int(dur * RATE)
	var ph := 0.0
	var lp := 0.0
	for i in nlen:
		var t := float(i) / RATE
		var saw := 2.0 * (ph - floorf(ph)) - 1.0
		var k := 0.25 * exp(-t * 9.0) + 0.02
		lp += (saw - lp) * k
		buf[(s0 + i) % n] += lp * exp(-t * 5.0) * minf(1.0, t * 500.0) * amp
		ph += f / RATE


static func _kick(buf: PackedFloat32Array, start: float, amp: float) -> void:
	var n := buf.size()
	var s0 := int(start * RATE)
	var nlen := int(0.35 * RATE)
	var ph := 0.0
	for i in nlen:
		var t := float(i) / RATE
		var f := 45.0 + 90.0 * exp(-t * 30.0)
		ph += TAU * f / RATE
		buf[(s0 + i) % n] += sin(ph) * exp(-t * 9.0) * amp


static func _tom(buf: PackedFloat32Array, start: float, amp: float, base: float) -> void:
	var n := buf.size()
	var s0 := int(start * RATE)
	var nlen := int(0.4 * RATE)
	var ph := 0.0
	for i in nlen:
		var t := float(i) / RATE
		ph += TAU * (base + 60.0 * exp(-t * 15.0)) / RATE
		buf[(s0 + i) % n] += sin(ph) * exp(-t * 7.0) * amp


static func _hat(buf: PackedFloat32Array, start: float, amp: float, rng: RandomNumberGenerator) -> void:
	var n := buf.size()
	var s0 := int(start * RATE)
	var nlen := int(0.06 * RATE)
	var prev := 0.0
	for i in nlen:
		var t := float(i) / RATE
		var x := rng.randf_range(-1.0, 1.0)
		buf[(s0 + i) % n] += (x - prev) * exp(-t * 60.0) * amp
		prev = x


static func _wind(buf: PackedFloat32Array, amp: float, rng: RandomNumberGenerator) -> void:
	var n := buf.size()
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / float(n)
		var gust := 0.5 + 0.5 * sin(TAU * t * 3.0) * sin(TAU * t * 7.0 + 1.0)
		lp += (rng.randf_range(-1.0, 1.0) - lp) * (0.02 + 0.03 * gust)
		lp2 += (lp - lp2) * 0.1
		buf[i] += lp2 * amp * 6.0 * (0.4 + 0.6 * gust)
