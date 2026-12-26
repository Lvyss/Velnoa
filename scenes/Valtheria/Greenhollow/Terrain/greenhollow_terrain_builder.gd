@tool
extends EditorScript
## Greenhollow Terrain Builder (EditorScript — Tahap 2, 3, dan 4).
## Cara pakai di Godot Editor:
##   1. Ubah parameter tinggi, skala, pantai, sungai, jalan, atau CUT_CITY_ROADS_VISUAL_HOLE
##      di greenhollow_terrain_config.gd sesuai kebutuhan revisi.
##   2. Buka script ini -> File -> Run (Ctrl+Shift+X).
##   3. Tekstur PBR hand-painted, heightmap 1 m/px (.exr), splatmap RGBA, water depth,
##      20 chunk 256 m (ArrayMesh + HeightMapShape3D), RiverWater, GreenhollowTerrain.tscn,
##      dan preview tampak atas akan di-rebuild otomatis.

const Generator = preload("res://scenes/Valtheria/Greenhollow/Terrain/greenhollow_terrain_generator.gd")
const Cfg = preload("res://scenes/Valtheria/Greenhollow/Terrain/greenhollow_terrain_config.gd")


func _run() -> void:
	var gen := Generator.new()
	var res := gen.build_all()
	if not res.get("ok", false):
		push_error("[GreenhollowBuilder] Gagal: %s" % str(res.get("error", "unknown")))
		return

	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		var ei = Engine.get_singleton("EditorInterface")
		ei.call("get_resource_filesystem").call("scan")
		ei.call("open_scene_from_path", Cfg.TERRAIN_SCENE_PATH)
		ei.call("set_main_screen_editor", "3D")
