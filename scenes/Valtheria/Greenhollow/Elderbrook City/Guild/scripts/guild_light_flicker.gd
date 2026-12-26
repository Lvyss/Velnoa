extends OmniLight3D
## Kedip api halus. Atur amount (0..0.4) dan speed di Inspector.
@export var amount: float = 0.12
@export var speed: float = 6.0
var _base: float = 1.0
var _t: float = 0.0

func _ready() -> void:
	_base = light_energy
	_t = randf() * 100.0

func _process(delta: float) -> void:
	_t += delta * speed
	light_energy = _base * (1.0 + amount * (sin(_t) * 0.6 + sin(_t * 2.7 + 1.3) * 0.4))
