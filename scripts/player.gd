extends CharacterBody3D

@export_group("Movement")
@export var walk_speed: float = 4.0
@export var run_speed: float = 7.5
@export var jump_velocity: float = 5.8
@export var gravity: float = 15.0

@export_group("360 Camera Orbit & Zoom")
@export var min_zoom: float = 0.4
@export var max_zoom: float = 6.0
@export var default_zoom: float = 2.8
@export var zoom_step: float = 0.35
@export var mouse_sensitivity: float = 0.0055
@export var key_rotate_speed: float = 2.4
@export var min_pitch_deg: float = -85.0
@export var max_pitch_deg: float = 70.0
@export var camera_smoothness: float = 14.0

# --- PERBAIKAN NODE PATH SESUAI GAMBAR SCENE ---
@onready var sprite_idle: AnimatedSprite3D = $SpriteIdle
@onready var sprite_attack: AnimatedSprite3D = $SpriteAttack
@onready var camera_pivot: SpringArm3D = $CameraPivot
# Catatan: $ShadowSprite tidak ada di gambar, pastikan kamu punya node ini atau hapus baris ini
var facing_dir: String = "up"
var current_anim: String = ""
var _was_jump_pressed: bool = false

# --- VARIABEL BARU UNTUK ATTACK ---
var is_attacking: bool = false
var _was_attack_pressed: bool = false

var target_zoom: float
var target_yaw: float = 0.0
var target_pitch: float = deg_to_rad(-18.0)

func _ready() -> void:
	camera_pivot.rotation_order = EULER_ORDER_YXZ
	target_zoom = default_zoom
	camera_pivot.spring_length = default_zoom
	target_yaw = camera_pivot.rotation.y
	target_pitch = camera_pivot.rotation.x
	
	# Sembunyikan sprite attack saat awal game
	sprite_attack.visible = false
	# Hubungkan sinyal animasi attack selesai
	sprite_attack.animation_finished.connect(_on_attack_animation_finished)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			target_zoom = clampf(target_zoom - zoom_step, min_zoom, max_zoom)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			target_zoom = clampf(target_zoom + zoom_step, min_zoom, max_zoom)

	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		target_yaw -= event.relative.x * mouse_sensitivity
		target_pitch -= event.relative.y * mouse_sensitivity
		target_pitch = clampf(target_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

func _physics_process(delta: float) -> void:
	_handle_camera(delta)

	# 1. Gravitasi
	if not is_on_floor():
		velocity.y -= gravity * delta

	# 2. Lompat
	var jump_pressed := Input.is_key_pressed(KEY_SPACE) or Input.is_action_pressed("ui_accept")
	if jump_pressed and not _was_jump_pressed and is_on_floor() and not is_attacking:
		velocity.y = jump_velocity
	_was_jump_pressed = jump_pressed

	# 3. Cek Input Attack (Klik Kiri Mouse atau Tombol J)
	var attack_pressed := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_key_pressed(KEY_J)
	if attack_pressed and not _was_attack_pressed and not is_attacking:
		_start_attack()
	_was_attack_pressed = attack_pressed

	# 4. Jalan & Lari (Dikunci saat nyerang)
	var input_dir := _get_move_input()
	
	if is_attacking:
		# Saat nyerang, player berhenti bergerak
		velocity.x = move_toward(velocity.x, 0.0, run_speed)
		velocity.z = move_toward(velocity.z, 0.0, run_speed)
	else:
		var is_running := Input.is_key_pressed(KEY_SHIFT) and input_dir != Vector2.ZERO
		var target_speed := run_speed if is_running else walk_speed

		if input_dir != Vector2.ZERO:
			var yaw_basis := Basis(Vector3.UP, camera_pivot.global_rotation.y)
			var forward := yaw_basis.z
			var right := yaw_basis.x
			var move_dir := (right * input_dir.x + forward * input_dir.y).normalized()

			velocity.x = move_dir.x * target_speed
			velocity.z = move_dir.z * target_speed
			_update_facing_direction(input_dir)
		else:
			velocity.x = move_toward(velocity.x, 0.0, target_speed)
			velocity.z = move_toward(velocity.z, 0.0, target_speed)

	move_and_slide()
	
	# Update animasi hanya jika tidak sedang attack
	if not is_attacking:
		_update_animation(input_dir, Input.is_key_pressed(KEY_SHIFT))

# --- FUNGSI BARU UNTUK ATTACK ---
func _start_attack() -> void:
	is_attacking = true
	sprite_idle.visible = false
	sprite_attack.visible = true

	# Mainkan animasi attack sesuai arah hadap
	var attack_anim = "attack_" + facing_dir
	if sprite_attack.sprite_frames.has_animation(attack_anim):
		sprite_attack.play(attack_anim)
	else:
		# Fallback jika nama animasi cuma "attack" tanpa arah
		sprite_attack.play("attack")

func _on_attack_animation_finished() -> void:
	# Kembalikan ke state normal setelah animasi selesai
	is_attacking = false
	sprite_attack.visible = false
	sprite_idle.visible = true
	current_anim = "" # Reset agar animasi idle/walk langsung terpanggil

func _handle_camera(delta: float) -> void:
	if Input.is_key_pressed(KEY_Q):
		target_yaw += key_rotate_speed * delta
	if Input.is_key_pressed(KEY_E):
		target_yaw -= key_rotate_speed * delta
	if Input.is_key_pressed(KEY_R):
		target_pitch -= key_rotate_speed * delta
	if Input.is_key_pressed(KEY_F):
		target_pitch += key_rotate_speed * delta

	target_pitch = clampf(target_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))

	if Input.is_key_pressed(KEY_EQUAL):
		target_zoom = clampf(target_zoom - zoom_step * 4.0 * delta, min_zoom, max_zoom)
	if Input.is_key_pressed(KEY_MINUS):
		target_zoom = clampf(target_zoom + zoom_step * 4.0 * delta, min_zoom, max_zoom)

	var weight := clampf(delta * camera_smoothness, 0.0, 1.0)
	camera_pivot.rotation.y = lerpf(camera_pivot.rotation.y, target_yaw, weight)
	camera_pivot.rotation.x = lerpf(camera_pivot.rotation.x, target_pitch, weight)
	camera_pivot.spring_length = lerpf(camera_pivot.spring_length, target_zoom, weight)

func _get_move_input() -> Vector2:
	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_action_pressed("ui_left"):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_action_pressed("ui_right"):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_action_pressed("ui_down"):
		dir.y += 1.0
	return dir.normalized()

func _update_facing_direction(input_dir: Vector2) -> void:
	if abs(input_dir.x) > abs(input_dir.y):
		facing_dir = "right" if input_dir.x > 0.0 else "left"
	else:
		facing_dir = "down" if input_dir.y > 0.0 else "up"

func _update_animation(input_dir: Vector2, is_running: bool) -> void:
	var state := "idle"
	if not is_on_floor():
		state = "jump"
	elif input_dir != Vector2.ZERO:
		state = "running" if is_running else "walking"

	var target_anim := state + "_" + facing_dir
	
	# Pastikan animasi ada di SpriteIdle sebelum dimainkan
	if current_anim != target_anim:
		if sprite_idle.sprite_frames.has_animation(target_anim):
			current_anim = target_anim
			sprite_idle.play(target_anim)
		else:
			# Jika animasi tidak ditemukan, print error agar kamu tau
			print("Animasi tidak ditemukan: ", target_anim)
