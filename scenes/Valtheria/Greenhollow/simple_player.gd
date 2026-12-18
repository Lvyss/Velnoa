extends CharacterBody3D
## WASD/panah = gerak, Space = lompat (walk) / naik (fly), Ctrl/Q = turun (fly)
## Shift = ngebut, F = toggle fly/walk, mouse = lihat, Esc = lepas kursor.

@export var speed := 8.0
@export var fast_multiplier := 3.0
@export var fly_speed := 20.0
@export var vertical_speed := 15.0
@export var jump_velocity := 6.0
@export var gravity := 20.0
@export var mouse_sensitivity := 0.0025
@export var start_in_fly_mode := false

var flying := false

@onready var pivot: Node3D = $CamPivot

func _ready() -> void:
	flying = start_in_fly_mode
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity)
		pivot.rotate_x(-event.relative.y * mouse_sensitivity)
		pivot.rotation.x = clampf(pivot.rotation.x, -1.4, 1.4)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_F:
			flying = not flying
			velocity = Vector3.ZERO
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)

func _physics_process(delta: float) -> void:
	var input_x := 0.0
	var input_z := 0.0
	if _key(KEY_D) or _key(KEY_RIGHT): input_x += 1.0
	if _key(KEY_A) or _key(KEY_LEFT):  input_x -= 1.0
	if _key(KEY_S) or _key(KEY_DOWN):  input_z += 1.0
	if _key(KEY_W) or _key(KEY_UP):    input_z -= 1.0

	var cur_speed := fly_speed if flying else speed
	if _key(KEY_SHIFT):
		cur_speed *= fast_multiplier

	var forward := -global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := global_transform.basis.x
	right.y = 0.0
	right = right.normalized()

	var move := forward * (-input_z) + right * input_x
	if move.length() > 0.001:
		move = move.normalized() * cur_speed

	velocity.x = move.x
	velocity.z = move.z

	if flying:
		var vy := 0.0
		if _key(KEY_SPACE) or _key(KEY_E):
			vy += 1.0
		if _key(KEY_CTRL) or _key(KEY_Q):
			vy -= 1.0
		velocity.y = vy * vertical_speed
		global_position += velocity * delta  # tembus collision
	else:
		if not is_on_floor():
			velocity.y -= gravity * delta
		elif _key(KEY_SPACE):
			velocity.y = jump_velocity
		move_and_slide()
