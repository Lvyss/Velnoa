extends CharacterBody3D

const WALK := 1.5
const RUN := 4.5
const SPRINT := 7.0
const MOUSE_SENS := 0.003

# ---------- Zoom (Batas fokus pandangan manusia TPP) ----------
const FOV_DEFAULT := 68.0
const FOV_MIN := 20.0
const FOV_MAX := 78.0
const ZOOM_STEP := 5.0
const ZOOM_HOLD_FOV := 30.0
const ZOOM_SMOOTH := 10.0
const ZOOM_SENS_SCALE := true

# ---------- Touch ----------
const TOUCH_LOOK_SENS := 0.006   # sensitivitas geser layar
const STICK_RADIUS := 0.13       # radius joystick (rasio tinggi layar)
const BTN_RADIUS := 0.075        # radius tombol (rasio tinggi layar)
const DEADZONE := 0.12

@export var force_touch_ui := false  # centang untuk menampilkan UI touch di PC (testing)
@export var enable_planar_shadow := true

const SPRITE_SHADOW_MAT_PATH := "res://scenes/Valtheria/Greenhollow/Terrain/shadows/planar_sprite_shadow_mat.tres"

@onready var pivot: Node3D = $CameraPivot
@onready var cam: Camera3D = pivot.find_child("*", true, false) as Camera3D
@onready var sprite: AnimatedSprite3D = $AnimatedSprite3D

var _target_fov := FOV_DEFAULT
var _shadow_mi: MeshInstance3D
var _shadow_mat: ShaderMaterial
var _last_shadow_tex: Texture2D
var _smooth_floor_n := Vector3.UP

var _touch_mode := false
var _ui: Control
var _move_id := -1
var _look_id := -1
var _up_id := -1
var _down_id := -1
var _zoom_id := -1
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _stick_vec := Vector2.ZERO

func _ready() -> void:
	# Cegah duplikat Player (misal Elderbrook/Player saat Valtheria.tscn sudah punya Player utama)
	var cur := get_tree().current_scene
	if cur != null:
		var root_player := cur.get_node_or_null("Player")
		if root_player != null and root_player != self:
			queue_free()
			return
	$AnimatedSprite3D.play("default")
	max_slides = 2
	var arm := pivot.get_node_or_null("SpringArm3D") as SpringArm3D
	if arm != null:
		arm.add_excluded_object(get_rid())
	_build_sprite_shadow()
	_build_ui()
	_touch_mode = OS.has_feature("mobile") or force_touch_ui
	_ui.visible = _touch_mode
	if not _touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if cam == null:
		cam = get_viewport().get_camera_3d()
	if cam:
		cam.fov = clampf(cam.fov, FOV_MIN, FOV_MAX)
		cam.far = minf(cam.far, 1800.0)
		_target_fov = cam.fov

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_reset_touch()

# ================== INPUT ==================
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if not _touch_mode:
			_enable_touch()
		if event.pressed:
			_touch_down(event.index, event.position)
		else:
			_touch_up(event.index)
	elif event is InputEventScreenDrag:
		_touch_drag(event.index, event.position, event.relative)

func _unhandled_input(event: InputEvent) -> void:
	if _touch_mode:
		return # abaikan mouse hasil emulasi dari sentuhan
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENS
		if ZOOM_SENS_SCALE and cam:
			sens *= cam.fov / FOV_DEFAULT
		_look(event.relative, sens)
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_target_fov = clampf(_target_fov - ZOOM_STEP, FOV_MIN, FOV_MAX)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_target_fov = clampf(_target_fov + ZOOM_STEP, FOV_MIN, FOV_MAX)
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			_target_fov = FOV_DEFAULT
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _look(rel: Vector2, sens: float) -> void:
	rotate_y(-rel.x * sens)
	pivot.rotation.x = clamp(pivot.rotation.x - rel.y * sens, -1.2, 0.6)

# ================== TOUCH ==================
func _enable_touch() -> void:
	_touch_mode = true
	_ui.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_ui.queue_redraw()

func _touch_down(id: int, pos: Vector2) -> void:
	var r := _r()
	if _up_id == -1 and pos.distance_to(_btn_up()) <= r * 1.3:
		_up_id = id
	elif _down_id == -1 and pos.distance_to(_btn_down()) <= r * 1.3:
		_down_id = id
	elif _zoom_id == -1 and pos.distance_to(_btn_zoom()) <= r * 1.3:
		_zoom_id = id
	elif pos.x < _ui.size.x * 0.5 and _move_id == -1:
		_move_id = id
		_stick_origin = pos
		_stick_pos = pos
		_stick_vec = Vector2.ZERO
	elif pos.x >= _ui.size.x * 0.5 and _look_id == -1:
		_look_id = id
	_ui.queue_redraw()

func _touch_up(id: int) -> void:
	if id == _move_id:
		_move_id = -1
		_stick_vec = Vector2.ZERO
	if id == _look_id: _look_id = -1
	if id == _up_id: _up_id = -1
	if id == _down_id: _down_id = -1
	if id == _zoom_id: _zoom_id = -1
	_ui.queue_redraw()

func _touch_drag(id: int, pos: Vector2, rel: Vector2) -> void:
	if id == _move_id:
		_stick_pos = pos
		var sr := _ui.size.y * STICK_RADIUS
		var d := _stick_pos - _stick_origin
		if d.length() > sr:
			d = d.normalized() * sr
			_stick_pos = _stick_origin + d
		var v := d / sr
		_stick_vec = v if v.length() > DEADZONE else Vector2.ZERO
		_ui.queue_redraw()
	elif id == _look_id:
		var sens := TOUCH_LOOK_SENS
		if ZOOM_SENS_SCALE and cam:
			sens *= cam.fov / FOV_DEFAULT
		_look(rel, sens)

func _reset_touch() -> void:
	_move_id = -1
	_look_id = -1
	_up_id = -1
	_down_id = -1
	_zoom_id = -1
	_stick_vec = Vector2.ZERO
	if _ui:
		_ui.queue_redraw()

# ================== UI (digambar lewat kode) ==================
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.draw.connect(_draw_ui)
	_ui.resized.connect(_ui.queue_redraw)
	layer.add_child(_ui)

func _r() -> float:
	return _ui.size.y * BTN_RADIUS

func _btn_up() -> Vector2:
	return Vector2(_ui.size.x - _r() * 1.8, _ui.size.y - _r() * 4.6)

func _btn_down() -> Vector2:
	return Vector2(_ui.size.x - _r() * 1.8, _ui.size.y - _r() * 1.8)

func _btn_zoom() -> Vector2:
	return Vector2(_ui.size.x - _r() * 4.6, _ui.size.y - _r() * 1.8)

func _draw_ui() -> void:
	var r := _r()
	var sr := _ui.size.y * STICK_RADIUS
	var white := Color(1, 1, 1)

	# Joystick (muncul di titik sentuh, petunjuk samar saat idle)
	if _move_id != -1:
		_ui.draw_circle(_stick_origin, sr, Color(1, 1, 1, 0.12))
		_ui.draw_arc(_stick_origin, sr, 0.0, TAU, 40, Color(1, 1, 1, 0.45), 3.0)
		_ui.draw_circle(_stick_pos, sr * 0.42, Color(1, 1, 1, 0.5))
	else:
		var hint := Vector2(sr * 1.8, _ui.size.y - sr * 1.6)
		_ui.draw_circle(hint, sr, Color(1, 1, 1, 0.06))
		_ui.draw_arc(hint, sr, 0.0, TAU, 40, Color(1, 1, 1, 0.22), 2.0)
		_ui.draw_circle(hint, sr * 0.42, Color(1, 1, 1, 0.18))

	# Tombol naik
	var c := _btn_up()
	_ui.draw_circle(c, r, Color(1, 1, 1, 0.38 if _up_id != -1 else 0.16))
	_ui.draw_arc(c, r, 0.0, TAU, 32, Color(1, 1, 1, 0.5), 2.5)
	_ui.draw_colored_polygon(PackedVector2Array([
		c + Vector2(0, -r * 0.4), c + Vector2(r * 0.45, r * 0.3), c + Vector2(-r * 0.45, r * 0.3)
	]), white)

	# Tombol turun
	c = _btn_down()
	_ui.draw_circle(c, r, Color(1, 1, 1, 0.38 if _down_id != -1 else 0.16))
	_ui.draw_arc(c, r, 0.0, TAU, 32, Color(1, 1, 1, 0.5), 2.5)
	_ui.draw_colored_polygon(PackedVector2Array([
		c + Vector2(0, r * 0.4), c + Vector2(-r * 0.45, -r * 0.3), c + Vector2(r * 0.45, -r * 0.3)
	]), white)

	# Tombol zoom (tahan)
	c = _btn_zoom()
	_ui.draw_circle(c, r, Color(1, 1, 1, 0.38 if _zoom_id != -1 else 0.16))
	_ui.draw_arc(c, r, 0.0, TAU, 32, Color(1, 1, 1, 0.5), 2.5)
	_ui.draw_arc(c + Vector2(-r * 0.08, -r * 0.08), r * 0.32, 0.0, TAU, 20, white, 3.0)
	_ui.draw_line(c + Vector2(r * 0.15, r * 0.15), c + Vector2(r * 0.42, r * 0.42), white, 4.0)

# ================== GERAK & ZOOM ==================
func _build_sprite_shadow() -> void:
	if not enable_planar_shadow or sprite == null or sprite.sprite_frames == null:
		return
	var base_mat := ResourceLoader.load(SPRITE_SHADOW_MAT_PATH) as ShaderMaterial
	if base_mat == null:
		return
	_shadow_mat = base_mat.duplicate() as ShaderMaterial
	var tex := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
	var w := 1.65
	var h := 1.75
	if tex != null:
		var sz := tex.get_size() * sprite.pixel_size
		w = sz.x
		h = sz.y
		_shadow_mat.set_shader_parameter("sprite_tex", tex)
		_last_shadow_tex = tex

	# Bangun Quad 2 segitiga dgn dasar kaki di Y=0, puncak kepala di Y=h, UV cocok dgn Sprite3D!
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := w * 0.5
	var tl := Vector3(-hw, h, 0.0)
	var tr := Vector3(hw, h, 0.0)
	var br := Vector3(hw, 0.0, 0.0)
	var bl := Vector3(-hw, 0.0, 0.0)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(tr)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
	st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(tl)
	st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(br)
	st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(bl)

	_shadow_mi = MeshInstance3D.new()
	_shadow_mi.name = "PlanarSpriteShadow"
	_shadow_mi.mesh = st.commit()
	_shadow_mi.material_override = _shadow_mat
	_shadow_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow_mi.extra_cull_margin = 8.0
	add_child(_shadow_mi)


func _process(delta: float) -> void:
	if _shadow_mat != null and sprite != null and sprite.sprite_frames != null:
		var tex := sprite.sprite_frames.get_frame_texture(sprite.animation, sprite.frame)
		if tex != null and tex != _last_shadow_tex:
			_shadow_mat.set_shader_parameter("sprite_tex", tex)
			_last_shadow_tex = tex
		var target_n := get_floor_normal() if is_on_floor() else Vector3.UP
		_smooth_floor_n = _smooth_floor_n.lerp(target_n, minf(delta * 10.0, 1.0)).normalized()
		_shadow_mat.set_shader_parameter("floor_normal", _smooth_floor_n)
	if cam == null:
		return
	var goal := _target_fov
	if Input.is_key_pressed(KEY_Z) or _zoom_id != -1:
		goal = minf(goal, ZOOM_HOLD_FOV)
	cam.fov = lerpf(cam.fov, goal, 1.0 - exp(-ZOOM_SMOOTH * delta))

func _physics_process(_delta: float) -> void:
	var key_speed := RUN
	if Input.is_key_pressed(KEY_SHIFT):
		key_speed = SPRINT
	elif Input.is_key_pressed(KEY_CTRL):
		key_speed = WALK

	var move_dir := Vector2.ZERO
	var speed := key_speed

	if _stick_vec != Vector2.ZERO:
		# Analog: makin jauh digeser, makin cepat (jalan -> lari -> sprint)
		var m := minf(_stick_vec.length(), 1.0)
		move_dir = _stick_vec / _stick_vec.length()
		if m < 0.8:
			speed = lerpf(WALK, RUN, m / 0.8)
		else:
			speed = lerpf(RUN, SPRINT, (m - 0.8) / 0.2)
	else:
		move_dir = Vector2(
			float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
			float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))
		).limit_length(1.0)

	var dir := (transform.basis * Vector3(move_dir.x, 0, move_dir.y)).normalized()
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed

	var vertical := float(Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_E) or _up_id != -1) \
		- float(Input.is_key_pressed(KEY_C) or Input.is_key_pressed(KEY_Q) or _down_id != -1)
	velocity.y = vertical * key_speed

	# Skip sweep collision Jolt sepenuhnya saat karakter diam 100% (0 ms Physics saat idle!)
	if velocity.length_squared() < 1e-6:
		return
	move_and_slide()
