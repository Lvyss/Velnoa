@tool
extends Node3D
## Stand E-06 root. Visuals + interaction anchors only. Loads baked resources if they exist,
## so the scene opens without errors even before the builder / atlas have been run.

const DIR := "res://scenes/Stand Food/"
const BODY := DIR + "stand_body.res"
const STOOL := DIR + "stand_stool.res"
const BOARD := DIR + "stand_menu_board.res"
const ATLAS := DIR + "stand_atlas.png"
const EMISSION := DIR + "stand_atlas_emission.png"
const MENU_SCRIPT := DIR + "stand_menu_board.gd"

const STOOL_X := [-1.2, -0.4, 0.4, 1.2]
const STOOL_YAW := [0.05, -0.04, 0.06, -0.03]
const STOOL_Z := 1.85
const GLOW_POS := [Vector3(-2.22, 1.745, 1.31), Vector3(2.22, 1.745, 1.31)]

@export var visibility_distance := 60.0:
	set(value):
		visibility_distance = value
		if is_node_ready():
			_apply_visibility()
@export var use_real_lights := false:
	set(value):
		use_real_lights = value
		if is_node_ready():
			_apply_lights()


func _ready() -> void:
	_load_visuals()
	_apply_visibility()
	_apply_lights()
	var board := get_node_or_null("MenuBoard")
	if board and board.get_script() == null and ResourceLoader.exists(MENU_SCRIPT):
		board.set_script(load(MENU_SCRIPT))


func _place_instances() -> void:
	var mm: MultiMesh = $Stools.multimesh
	mm.instance_count = STOOL_X.size()
	for i in STOOL_X.size():
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, STOOL_YAW[i]), Vector3(STOOL_X[i], 0.0, STOOL_Z)))
	var g: MultiMesh = $LanternGlow.multimesh
	g.instance_count = GLOW_POS.size()
	for i in GLOW_POS.size():
		g.set_instance_transform(i, Transform3D(Basis.IDENTITY * 1.1, GLOW_POS[i]))


func _load_visuals() -> void:
	_place_instances()
	if ResourceLoader.exists(BODY):
		$Body.mesh = load(BODY)
	if ResourceLoader.exists(BOARD):
		$MenuBoard.mesh = load(BOARD)
	if ResourceLoader.exists(STOOL):
		$Stools.multimesh.mesh = load(STOOL)
	var mat := $Body.material_override as StandardMaterial3D
	if mat == null:
		return
	if ResourceLoader.exists(ATLAS):
		mat.albedo_texture = load(ATLAS)
		mat.albedo_color = Color.WHITE
	else:
		mat.albedo_color = Color(0.62, 0.46, 0.3)   # TODO: paint stand_atlas.png (512x512, 8x8 cells)
	if ResourceLoader.exists(EMISSION):
		mat.emission_enabled = true
		mat.emission_texture = load(EMISSION)
		mat.emission_energy_multiplier = 1.6


func _apply_visibility() -> void:
	for n in [$Body, $Stools, $MenuBoard]:
		n.visibility_range_end = visibility_distance
		n.visibility_range_end_margin = visibility_distance * 0.1
		n.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _apply_lights() -> void:
	var existing := get_node_or_null("LanternLight")
	if existing:
		existing.free()
	if use_real_lights:
		var l := OmniLight3D.new()
		l.name = "LanternLight"
		l.position = Vector3(0, 1.9, 1.0)
		l.light_color = Color(1.0, 0.68, 0.36)
		l.light_energy = 0.9
		l.omni_range = 3.5
		l.shadow_enabled = false
		add_child(l)
