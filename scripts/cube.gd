class_name CubeRoom
extends Node3D
## Mode Cube : on est enferme dans une piece dont le sol, les 4 murs et le
## plafond forment un seul demineur. Les chiffres comptent aussi les mines
## de l'autre cote des aretes. Pour atteindre le haut des murs et le plafond,
## il y a le rayon (troisieme outil).

const CELL := 1.2
const TILE_H := 0.3
const SIZES := [
	{"nom": "Facile", "n": 5, "mines": 16},
	{"nom": "Moyen", "n": 6, "mines": 30},
	{"nom": "Difficile", "n": 7, "mines": 46},
	{"nom": "Expert", "n": 8, "mines": 70},
]

var n := 6
var mines := 30
var board: Board
var _vein := Color(0.3, 0.9, 1.0)
var _rock: ShaderMaterial


static func size_info(difficulty: int) -> Dictionary:
	return SIZES[clampi(difficulty, 0, SIZES.size() - 1)]


func setup(difficulty: int, theme_index: int) -> void:
	var s := size_info(difficulty)
	n = int(s["n"])
	mines = int(s["mines"])
	var th := Themes.theme(theme_index)
	_vein = th["veins"]
	_rock = ShaderMaterial.new()
	_rock.shader = load("res://shaders/rock.gdshader")
	_rock.set_shader_parameter("rock_color", th["rock"])
	_rock.set_shader_parameter("strata_color", th["strata"])
	_rock.set_shader_parameter("moss_color", th["moss"])


## Demi-largeur interieure de la piece, en metres.
func inner_half() -> float:
	return n * CELL * 0.5


func _ready() -> void:
	board = Board.new()
	board.configure_cube(n, mines, CELL, TILE_H)
	board.explosion_scale = 0.6
	add_child(board)
	board.set_vein_color(_vein)
	_build_shell()
	_build_lights()


func _build_shell() -> void:
	var L := n * CELL
	# Coque de pierre derriere les cases (cache le ciel entre les joints)
	var shell := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var t := TILE_H + 0.12
	bm.size = Vector3(L + t * 2.0, L + t * 2.0, L + t * 2.0)
	bm.flip_faces = true
	shell.mesh = bm
	shell.material_override = _rock
	shell.position = Vector3(0, L * 0.5, 0)
	add_child(shell)
	# Baguettes de bronze sur les 12 aretes
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = Color(0.62, 0.42, 0.22)
	bronze.metallic = 0.85
	bronze.roughness = 0.35
	var h := L * 0.5
	var edges := [
		[Vector3(0, 0, -h), Vector3(L, 0.12, 0.12)], [Vector3(0, 0, h), Vector3(L, 0.12, 0.12)],
		[Vector3(-h, 0, 0), Vector3(0.12, 0.12, L)], [Vector3(h, 0, 0), Vector3(0.12, 0.12, L)],
		[Vector3(0, L, -h), Vector3(L, 0.12, 0.12)], [Vector3(0, L, h), Vector3(L, 0.12, 0.12)],
		[Vector3(-h, L, 0), Vector3(0.12, 0.12, L)], [Vector3(h, L, 0), Vector3(0.12, 0.12, L)],
		[Vector3(-h, h, -h), Vector3(0.12, L, 0.12)], [Vector3(h, h, -h), Vector3(0.12, L, 0.12)],
		[Vector3(-h, h, h), Vector3(0.12, L, 0.12)], [Vector3(h, h, h), Vector3(0.12, L, 0.12)],
	]
	for e in edges:
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = e[1]
		b.material = bronze
		m.mesh = b
		m.position = e[0]
		add_child(m)


func _build_lights() -> void:
	var L := n * CELL
	# Un lustre de cristal au centre et quatre lumieres dans les coins hauts
	var core := OmniLight3D.new()
	core.light_color = Color(1.0, 0.92, 0.8)
	core.light_energy = 2.2
	core.omni_range = L * 1.3
	core.position = Vector3(0, L * 0.55, 0)
	add_child(core)
	var crystal := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	sm.radial_segments = 8
	sm.rings = 4
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color(1.0, 0.95, 0.85)
	cm.emission_enabled = true
	cm.emission = Color(1.0, 0.9, 0.7)
	cm.emission_energy_multiplier = 3.0
	sm.material = cm
	crystal.mesh = sm
	crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crystal.position = core.position
	add_child(crystal)
	var spin := crystal.create_tween().set_loops()
	spin.tween_property(crystal, "position:y", core.position.y + 0.25, 2.0).set_trans(Tween.TRANS_SINE)
	spin.tween_property(crystal, "position:y", core.position.y - 0.25, 2.0).set_trans(Tween.TRANS_SINE)
	var h := L * 0.5 - 0.6
	for k in 4:
		var l := OmniLight3D.new()
		l.light_color = _vein.lerp(Color.WHITE, 0.5)
		l.light_energy = 1.0
		l.omni_range = L * 0.9
		l.position = Vector3(h if k % 2 == 0 else -h, L * 0.8, h if k < 2 else -h)
		add_child(l)


func export_state() -> Dictionary:
	return board.export_state()


func import_state(d: Dictionary) -> bool:
	return board.import_state(d)
