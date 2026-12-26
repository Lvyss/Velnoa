extends Node3D
## Setup 1x saat _ready() (0 beban per-frame!):
## Menerapkan model "Penglihatan Manusia" secara otomatis ke seluruh bangunan, tembok, props,
## dan lampu lokal Elderbrook berdasarkan ukuran fisik (AABB):
##   - Detail/props kecil (<2,5 m)   : cull pada 100 m
##   - Kios/patung sedang (2,5..8 m) : cull pada 260 m
##   - Bangunan & tembok besar (>8 m): cull pada 420 m
##   - OmniLight3D lokal             : fade-out lembut di 35..55 m

func _ready() -> void:
	var is_mobile := not Engine.is_editor_hint() and OS.has_feature("mobile")
	_apply_recursive(get_node_or_null("Buildings"), is_mobile)
	_apply_recursive(get_node_or_null("Walls"), is_mobile)
	_apply_recursive(get_node_or_null("StatueLowPoly"), is_mobile)


func _apply_recursive(node: Node, is_mobile: bool = false) -> void:
	if node == null:
		return
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		if mi.visibility_range_end <= 0.0 and mi.mesh != null:
			var sz := mi.mesh.get_aabb().size
			var sc := mi.global_transform.basis.get_scale()
			var max_ext := maxf(sz.x * absf(sc.x), maxf(sz.y * absf(sc.y), sz.z * absf(sc.z)))
			if max_ext < 2.5:
				mi.visibility_range_end = 85.0 if is_mobile else 100.0
			elif max_ext < 8.5:
				mi.visibility_range_end = 220.0 if is_mobile else 260.0
			else:
				mi.visibility_range_end = 380.0 if is_mobile else 420.0
	elif node is OmniLight3D:
		var l := node as OmniLight3D
		l.distance_fade_enabled = true
		# Di HP (gl_compatibility multipass), batasi lampu real 3D hanya di dekat kamera;
		# dari jauh WarmHalo billboard tetap menyala hangat tanpa biaya multipass terrain!
		l.distance_fade_begin = 18.0 if is_mobile else 35.0
		l.distance_fade_length = 10.0 if is_mobile else 18.0
	for c in node.get_children():
		_apply_recursive(c, is_mobile)
