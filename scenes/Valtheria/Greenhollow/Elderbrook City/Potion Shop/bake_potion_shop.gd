@tool
extends EditorScript
## Jalankan lewat File > Run (Ctrl+Shift+X) saat skrip ini terbuka.
## Butuh potion_shop_builder.gd ada di project (class PotionShopBuilder).
## Hasil: res://potion_shop.mesh dan res://PotionShop_baked.tscn

const BASE_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Potion Shop"
const MESH_PATH := BASE_DIR + "/potion_shop.res"
const SCENE_PATH := BASE_DIR + "/PotionShop_baked.tscn"

func _run() -> void:
	var builder := PotionShopBuilder.new()
	builder.build()

	var err: int = ResourceSaver.save(builder.mesh, MESH_PATH)
	if err != OK:
		push_error("Gagal menyimpan mesh: " + str(err))
		builder.free()
		return

	var inst := MeshInstance3D.new()
	inst.name = "PotionShop"
	inst.mesh = load(MESH_PATH)

	var packed := PackedScene.new()
	packed.pack(inst)
	err = ResourceSaver.save(packed, SCENE_PATH)
	if err != OK:
		push_error("Gagal menyimpan scene: " + str(err))

	inst.free()
	builder.free()
	EditorInterface.get_resource_filesystem().scan()
	print("Selesai: ", MESH_PATH, " dan ", SCENE_PATH)
