class_name Menu3D
extends Node3D
## Menu flottant en 3D : on vise les boutons au laser (VR) ou au centre de
## l'ecran (bureau), puis gachette ou clic.

signal pressed(id: String)

const W := 2.0
const H := 1.5

var _buttons: Array[Dictionary] = []
var _hover := -1
var _content: Node3D
var _btn_mat: StandardMaterial3D
var _btn_sel_mat: StandardMaterial3D
var _btn_off_mat: StandardMaterial3D
var _hover_mat: StandardMaterial3D
var scores_label: Label3D


func _ready() -> void:
	var back := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(W, H, 0.03)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.07, 0.05, 0.1)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.material = m
	back.mesh = bm
	back.position = Vector3(0, 0, -0.03)
	back.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(back)
	var frame := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(W + 0.06, H + 0.06, 0.02)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.62, 0.42, 0.22)
	fmat.metallic = 0.9
	fmat.roughness = 0.3
	fm.material = fmat
	frame.mesh = fm
	frame.position = Vector3(0, 0, -0.05)
	add_child(frame)

	_btn_mat = _mat(Color(0.22, 0.2, 0.28))
	_btn_sel_mat = _mat(Color(0.75, 0.45, 0.12))
	_btn_off_mat = _mat(Color(0.12, 0.12, 0.14))
	_hover_mat = _mat(Color(0.4, 0.75, 0.95))

	# Panneau des scores, a droite du menu
	var sback := MeshInstance3D.new()
	var sbm := BoxMesh.new()
	sbm.size = Vector3(1.1, H, 0.03)
	sbm.material = m
	sback.mesh = sbm
	sback.position = Vector3(W * 0.5 + 0.65, 0, -0.03)
	add_child(sback)
	scores_label = Label3D.new()
	scores_label.font_size = 40
	scores_label.pixel_size = 0.0022
	scores_label.outline_size = 8
	scores_label.modulate = Color(1.0, 0.92, 0.7)
	scores_label.shaded = false
	scores_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	scores_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	scores_label.position = Vector3(W * 0.5 + 0.17, H * 0.5 - 0.08, 0.0)
	add_child(scores_label)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


## Efface les boutons avant de reconstruire le contenu.
func clear() -> void:
	if _content:
		_content.queue_free()
	_content = Node3D.new()
	add_child(_content)
	_buttons.clear()
	_hover = -1


func add_label(text: String, pos: Vector2, size: int = 48, color: Color = Color(1, 0.92, 0.75)) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.0022
	l.outline_size = 10
	l.modulate = color
	l.shaded = false
	l.position = Vector3(pos.x, pos.y, 0.0)
	_content.add_child(l)


## state : "normal", "selected" ou "disabled".
func add_button(id: String, text: String, pos: Vector2, size: Vector2, state: String = "normal", font: int = 40) -> void:
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(size.x, size.y, 0.03)
	b.mesh = bm
	match state:
		"selected":
			b.material_override = _btn_sel_mat
		"disabled":
			b.material_override = _btn_off_mat
		_:
			b.material_override = _btn_mat
	b.position = Vector3(pos.x, pos.y, 0.0)
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_content.add_child(b)
	var l := Label3D.new()
	l.text = text
	l.font_size = font
	l.pixel_size = 0.0022
	l.outline_size = 6
	l.modulate = Color(0.55, 0.55, 0.55) if state == "disabled" else Color(1, 1, 1)
	l.shaded = false
	l.position = Vector3(pos.x, pos.y, 0.02)
	_content.add_child(l)
	_buttons.append({"id": id, "pos": pos, "size": size, "node": b, "state": state})


## Rayon de visee : renvoie le point touche sur le menu, ou null.
func pointer(from: Vector3, dir: Vector3) -> Variant:
	var inv := global_transform.affine_inverse()
	var lf := inv * from
	var ld := (inv.basis * dir).normalized()
	if absf(ld.z) < 0.0001:
		_set_hover(-1)
		return null
	var t := -lf.z / ld.z
	if t <= 0.0:
		_set_hover(-1)
		return null
	var p := lf + ld * t
	var on_menu := absf(p.x) <= W * 0.5 + 1.25 and absf(p.y) <= H * 0.5
	var found := -1
	for i in _buttons.size():
		var b: Dictionary = _buttons[i]
		var bp: Vector2 = b["pos"]
		var bs: Vector2 = b["size"]
		if absf(p.x - bp.x) <= bs.x * 0.5 and absf(p.y - bp.y) <= bs.y * 0.5 and b["state"] != "disabled":
			found = i
			break
	_set_hover(found)
	if on_menu:
		return global_transform * p
	return null


func _set_hover(i: int) -> void:
	if i == _hover:
		return
	if _hover >= 0 and _hover < _buttons.size():
		var old: Dictionary = _buttons[_hover]
		var on: MeshInstance3D = old["node"]
		on.material_override = _btn_sel_mat if old["state"] == "selected" else _btn_mat
		on.scale = Vector3.ONE
	_hover = i
	if i >= 0:
		var nb: Dictionary = _buttons[i]
		var nn: MeshInstance3D = nb["node"]
		nn.material_override = _hover_mat
		nn.scale = Vector3(1.04, 1.08, 1.0)


func click() -> void:
	if _hover < 0 or _hover >= _buttons.size():
		return
	var id: String = _buttons[_hover]["id"]
	Sfx.play("drapeau", global_position, -6.0, 1.6)
	pressed.emit(id)


## Place le menu devant la tete du joueur.
func show_in_front(head: Vector3, forward: Vector3) -> void:
	var f := forward
	f.y = 0.0
	if f.length() < 0.01:
		f = Vector3.FORWARD
	f = f.normalized()
	var pos := head + f * 2.3 + Vector3(0, -0.15, 0)
	global_position = pos
	look_at(pos + f, Vector3.UP)
	visible = true
