extends MeshInstance3D

@export var tinggi_naik_turun: float = 3.0      # jarak naik-turun, ubah sesuai ukuran pedang
@export var kecepatan_naik_turun: float = 0.5
@export var kecepatan_putar: float = 0.2

var posisi_awal: Vector3
var waktu: float = 0.0

func _ready() -> void:
	posisi_awal = position

func _process(delta: float) -> void:
	waktu += delta
	position.y = posisi_awal.y + sin(waktu * kecepatan_naik_turun) * tinggi_naik_turun
	rotate_y(kecepatan_putar * delta)
