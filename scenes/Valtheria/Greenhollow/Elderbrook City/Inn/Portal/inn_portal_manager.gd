extends Node3D
## inn_portal_manager.gd -- Sistem Seamless Portal Penginapan E-07 (Per-Player Ready)
##
## Fitur:
##   - Setiap pemain (peer_id multiplayer) OTOMATIS mendapat ruang kamar InnRoom.tscn sendiri
##     di area terpisah (500 + slot * 25, -80, 0) tanpa bentrok dengan Inn utama.
##   - Mendukung berbagi kunci kamar (GDD Bagian 5.5): panggil set_player_room_override(peer_id, room_slot)
##     agar dua pemain yang memegang kunci sama masuk ke instance ruangan fisik yang sama.
##   - Visual portal hidup (SubViewport + shader SCREEN_UV) yang menampilkan isi kamar
##     langsung dari balik kusen pintu — hanya aktif saat kamera lokal berada dalam jarak 14 m.
##   - Teleportasi mulus tanpa layar loading + KameraRig ikut snap instan (tidak terbang menembus dinding).
##
## Cara pasang: cukup jadikan node child bernama "PortalSystem" di dalam Inn.tscn.

const INN_ROOM_PATH := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Inn/Room/InnRoom.tscn"
const PORTAL_SHADER_PATH := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Inn/Portal/inn_portal_screen.gdshader"

@export var per_player_rooms := true
@export var preview_distance := 14.0
@export var viewport_size := Vector2i(560, 1016)  # rasio persis 1.24 : 2.25, lebih tajam & minim aliasing lantai
@export var room_base_pos := Vector3(500.0, -80.0, 0.0)
@export var room_spacing_x := 25.0
@export var door_width := 1.24
@export var door_height := 2.25
@export var teleport_cooldown := 0.30
@export var teleport_push_z := 0.45  # seluruh badan kapsul (radius 0.28) bersih melewati wall_clip_pad (0.16) — tanpa terpotong/ping-pong
@export var wall_clip_pad := 0.16  # lewati ketebalan kusen/dinding 0.30 m saat kamera jauh; mengecil halus ke 0 saat lewat
@export var warm_reverse_distance := 4.5  # jaga SubViewport sisi balik tetap hangat saat dekat ambang pintu (anti flicker)
@export var same_floor_max_dy := 3.2  # hanya render portal saat kamera & pemain berada di lantai yang sama (hemat GPU di L1!)
@export var debug_portal_log := false  # aktifkan di Inspector bila perlu diagnosa ulang

var _room_scene: PackedScene
var _portal_shader: Shader
var _rooms_container: Node3D
var _rooms_by_slot: Dictionary = {}        # int slot_id -> Dictionary {root, portal}
var _slot_by_peer: Dictionary = {}         # int peer_id -> int slot_id
var _next_slot := 0
var _hall_portals: Array = []              # Array of Dictionary {id, node, vp, cam, quad}
var _cooldown_timer := 0.0
var _last_door_idx := 0                    # pintu L2 terakhir tempat pemain masuk (untuk keluar kembali)
var _in_room_slot := -1                    # -1 = di lobi/kota, >= 0 = di dalam kamar slot tersebut
var _local_player: CharacterBody3D = null
var _override_cam: Camera3D = null         # kamera virtual saat SpringArm3D mendekati/menembus ambang portal
var _prev_player_pos := Vector3.ZERO
var _has_prev_player_pos := false
var _cam_passed_active := false            # hysteresis tepi kusen agar tidak flicker keluar-masuk
var _cam_passed_door_idx := -1
var _last_cam_mode := ""                   # untuk log perubahan mode kamera (tanpa spam)
var _hidden_player_mesh: MeshInstance3D = null


func _ready() -> void:
	# Pastikan _process berjalan SETELAH KameraRig._process() agar transisi kamera bebas flicker
	process_priority = 10
	_room_scene = ResourceLoader.load(INN_ROOM_PATH) as PackedScene
	_portal_shader = ResourceLoader.load(PORTAL_SHADER_PATH) as Shader
	if _room_scene == null:
		push_error("inn_portal_manager: InnRoom.tscn tidak ditemukan di %s" % INN_ROOM_PATH)
		return

	_override_cam = Camera3D.new()
	_override_cam.name = "PortalCamOverride"
	_override_cam.near = 0.08
	_override_cam.far = 1500.0
	_override_cam.current = false
	add_child(_override_cam)

	_rooms_container = Node3D.new()
	_rooms_container.name = "InnPortalRooms"
	# Letakkan di root scene agar tidak ikut ter-rotate bersama Inn
	get_tree().current_scene.call_deferred("add_child", _rooms_container)

	_setup_hall_portals.call_deferred()


func _setup_hall_portals() -> void:
	var inn_root := get_parent() as Node3D
	if inn_root == null:
		return
	var pd_grp := inn_root.get_node_or_null("PortalDoors")
	if pd_grp == null:
		push_warning("inn_portal_manager: node PortalDoors tidak ditemukan di Inn.tscn")
		return

	var idx := 0
	for ch in pd_grp.get_children():
		if ch is MeshInstance3D and ch.name.begins_with("PortalDoor_"):
			var door_mi := ch as MeshInstance3D
			# Sembunyikan daun pintu polos agar celah kusen langsung jadi jendela portal hidup
			door_mi.visible = false
			var portal_data := _create_portal_gate(
				self,
				"HallPortal_%d" % idx,
				door_mi.global_transform,
				true,
				idx
			)
			_hall_portals.append(portal_data)
			idx += 1

	# Siapkan 1 kamar awal supaya langsung ada tampilan saat pemain pertama mendekat
	_ensure_room_for_local_player()


func _create_portal_gate(parent: Node, nm: String, world_xf: Transform3D,
		is_hall_side: bool, id_val: int) -> Dictionary:
	var holder := Node3D.new()
	holder.name = nm
	parent.add_child(holder)
	# Normalisasi basis (buang offset tinggi tengah pintu -> taruh origin di ambang bawah pintu)
	var floor_pos := world_xf.origin - Vector3(0.0, door_height * 0.5, 0.0)
	holder.global_transform = Transform3D(world_xf.basis.orthonormalized(), floor_pos)

	# SubViewport & Camera3D untuk visual tembus-ruang lokal
	var vp := SubViewport.new()
	vp.size = viewport_size
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.transparent_bg = false
	vp.msaa_3d = Viewport.MSAA_2X
	holder.add_child(vp)

	var p_cam := Camera3D.new()
	p_cam.near = 0.08
	p_cam.far = 60.0
	vp.add_child(p_cam)

	# Bidang quad portal dilebarkan tipis (+0.03 m) agar tepinya masuk rapi ke kusen tanpa celah cahaya
	var quad := MeshInstance3D.new()
	quad.name = "PortalQuad"
	var qm := QuadMesh.new()
	qm.size = Vector2(door_width + 0.03, door_height + 0.03)
	quad.mesh = qm
	quad.position = Vector3(0.0, door_height * 0.5, 0.0)
	# QuadMesh menghadap +Z: putar 180° pada pintu lorong (dilihat dari -Z) agar UV kiri-kanan tidak terbalik!
	if is_hall_side:
		quad.rotation.y = PI
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _portal_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = _portal_shader
		sm.set_shader_parameter("portal_tex", vp.get_texture())
		quad.material_override = sm
	holder.add_child(quad)

	return {
		"id": id_val,
		"node": holder,
		"vp": vp,
		"cam": p_cam,
		"quad": quad,
	}


func _find_local_player() -> CharacterBody3D:
	if is_instance_valid(_local_player):
		return _local_player
	for p in get_tree().get_nodes_in_group("player"):
		if p is CharacterBody3D and p.is_multiplayer_authority():
			_local_player = p
			return p
	return null


func _get_local_peer_id() -> int:
	if multiplayer.has_multiplayer_peer():
		return multiplayer.get_unique_id()
	return 1


## Panggil fungsi ini dari sistem kunci kamar (GDD Bagian 5.5) untuk berbagi kamar antarpemain!
func set_player_room_override(peer_id: int, room_slot: int) -> void:
	_slot_by_peer[peer_id] = room_slot
	_ensure_room_slot(room_slot)


func _ensure_room_for_local_player() -> int:
	var peer_id := _get_local_peer_id()
	if not per_player_rooms:
		_slot_by_peer[peer_id] = 0
		return _ensure_room_slot(0)
	if not _slot_by_peer.has(peer_id):
		var slot := _next_slot
		_next_slot += 1
		_slot_by_peer[peer_id] = slot
	return _ensure_room_slot(int(_slot_by_peer[peer_id]))


func _ensure_room_slot(slot_id: int) -> int:
	if _rooms_by_slot.has(slot_id):
		return slot_id
	if _rooms_container == null or not _rooms_container.is_inside_tree():
		return slot_id

	var room_root := _room_scene.instantiate() as Node3D
	room_root.name = "InnRoom_Slot_%d" % slot_id
	_rooms_container.add_child(room_root)
	room_root.global_position = room_base_pos + Vector3(float(slot_id) * room_spacing_x, 0.0, 0.0)

	# Pilih variasi kamar otomatis (0 = Tanaman, 1 = Buku, 2 = Armchair)
	var v_grp := room_root.get_node_or_null("Variants")
	if v_grp != null:
		var v_idx := posmod(slot_id, 3)
		var v_names: Array[String] = ["Variant_1_Tanaman", "Variant_2_Buku", "Variant_3_Armchair"]
		for i in v_names.size():
			var vn := v_grp.get_node_or_null(v_names[i]) as Node3D
			if vn != null:
				vn.visible = (i == v_idx)

	# Sembunyikan daun pintu polos kamar & pasang portal keluar
	var room_door := room_root.get_node_or_null("PortalDoorGroup/PortalDoor") as MeshInstance3D
	var exit_xf := room_root.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, door_height * 0.5, -3.05))
	if room_door != null:
		room_door.visible = false
		exit_xf = room_door.global_transform

	var exit_portal := _create_portal_gate(room_root, "RoomExitPortal", exit_xf, false, slot_id)
	_rooms_by_slot[slot_id] = {
		"root": room_root,
		"portal": exit_portal,
	}
	return slot_id


func _physics_process(delta: float) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer -= delta

	var player := _find_local_player()
	if player == null or _hall_portals.is_empty():
		_has_prev_player_pos = false
		return

	var curr_pos := player.global_position
	if not _has_prev_player_pos:
		_prev_player_pos = curr_pos
		_has_prev_player_pos = true
		return

	if _cooldown_timer <= 0.0:
		var my_slot := _ensure_room_for_local_player()
		if _rooms_by_slot.has(my_slot):
			var room_node := _rooms_by_slot[my_slot]["portal"]["node"] as Node3D
			if _in_room_slot == my_slot:
				# Pemain di dalam kamar -> cek persilangan tepat bidang z = 0 dari +Z ke -Z
				if _segment_crosses_door_plane(room_node, _prev_player_pos, curr_pos, true, 0.50):
					var back_idx := clampi(_last_door_idx, 0, _hall_portals.size() - 1)
					var back_node := _hall_portals[back_idx]["node"] as Node3D
					_cooldown_timer = teleport_cooldown
					_in_room_slot = -1
					var new_pos := _teleport_player_seamless(player, room_node, back_node, -teleport_push_z)
					_prev_player_pos = new_pos
					return
			else:
				# Pemain di lorong L2 -> cek persilangan tepat bidang z = 0 dari -Z ke +Z
				for i in _hall_portals.size():
					var h_node := _hall_portals[i]["node"] as Node3D
					if _segment_crosses_door_plane(h_node, _prev_player_pos, curr_pos, false, 0.50):
						_cooldown_timer = teleport_cooldown
						_last_door_idx = i
						_in_room_slot = my_slot
						var new_pos := _teleport_player_seamless(player, h_node, room_node, teleport_push_z)
						_prev_player_pos = new_pos
						return

	_prev_player_pos = curr_pos


func _segment_crosses_door_plane(door_node: Node3D, p0_world: Vector3, p1_world: Vector3,
		from_plus_z: bool, width_ratio: float) -> bool:
	var inv := door_node.global_transform.affine_inverse()
	var a := inv * p0_world
	var b := inv * p1_world
	if from_plus_z:
		if a.z <= 0.0 or b.z > 0.0:
			return false
	else:
		if a.z >= 0.0 or b.z < 0.0:
			return false
	var denom := a.z - b.z
	if absf(denom) < 0.00001:
		return false
	var t := clampf(a.z / denom, 0.0, 1.0)
	var hit := a.lerp(b, t)
	return absf(hit.x) <= door_width * width_ratio and hit.y >= -0.25 and hit.y <= door_height


func _process(_delta: float) -> void:
	var rig := get_tree().current_scene.get_node_or_null("KameraRig") as Node3D
	var arm := rig.get_node_or_null("Lengan") as SpringArm3D if rig != null else null
	var main_cam := arm.get_node_or_null("Kamera") as Camera3D if arm != null else null
	if main_cam == null:
		main_cam = get_viewport().get_camera_3d()
	if main_cam == null:
		return

	var my_slot := _ensure_room_for_local_player()
	if not _rooms_by_slot.has(my_slot):
		return
	var room_portal: Dictionary = _rooms_by_slot[my_slot]["portal"]
	var room_holder := room_portal["node"] as Node3D
	var r_vp := room_portal["vp"] as SubViewport
	var r_cam := room_portal["cam"] as Camera3D
	var r_quad := room_portal["quad"] as MeshInstance3D

	# Catat portal mana yang aktif/dihangatkan pada frame ini (jangan matikan-lalu-nyalakan VP yang sama!)
	var show_room_quad := false
	var active_hall_idx := -1
	var show_all_hall_quads := false
	var warm_vp_list: Array = []
	var player := _find_local_player()

	# 1. Hitung segmen kamera ideal (bebas lag 60 Hz SpringArm3D)
	var cam_passed := false
	var cam_clamped := false
	var active_eye_cam: Camera3D = main_cam
	if rig != null and arm != null and _override_cam != null and not _hall_portals.is_empty():
		var desired_len := float(rig.get("jarak")) if rig.get("jarak") != null else arm.spring_length
		var back_dir := arm.global_transform.basis.z.normalized()
		var p0 := rig.global_position
		var p1 := p0 + back_dir * desired_len
		var desired_basis := main_cam.global_transform.basis.orthonormalized()
		var desired_xf := Transform3D(desired_basis, p1)
		# Hysteresis lebar: masuk saat di dalam kusen (0.50), lepas saat agak keluar (0.68)
		var w_ratio := 0.68 if _cam_passed_active else 0.50

		if _in_room_slot == my_slot:
			var back_idx := clampi(_last_door_idx, 0, _hall_portals.size() - 1)
			var back_node := _hall_portals[back_idx]["node"] as Node3D
			var bhp: Dictionary = _hall_portals[back_idx]
			if _ray_crosses_doorway(room_holder, p0, p1, true, w_ratio):
				# Pass-through mulus: kamera mundur keluar ke lorong L2, menghadap balik ke dalam kamar
				var mapped_xf := back_node.global_transform * room_holder.global_transform.affine_inverse() * desired_xf
				mapped_xf.origin = _clamp_ray_in_dest(back_node, mapped_xf.origin, -1.0)
				_override_cam.global_transform = mapped_xf
				_override_cam.fov = main_cam.fov
				_override_cam.current = true
				active_eye_cam = _override_cam
				show_all_hall_quads = true
				active_hall_idx = back_idx
				_update_off_axis_portal(_override_cam, back_node, room_holder,
					bhp["vp"] as SubViewport, bhp["cam"] as Camera3D, true)
				warm_vp_list.append(bhp["vp"])
				_update_off_axis_portal(main_cam, room_holder, back_node, r_vp, r_cam, false)
				warm_vp_list.append(r_vp)
				cam_passed = true
				_cam_passed_door_idx = back_idx
			else:
				# Safety anti-bocor: jangan pernah izinkan kamera keluar melewati dinding Utara kamar (z < 0.28)!
				var safe_pos := _clamp_pos_inside_portal_side(room_holder, p0, p1, 1.0, 0.28)
				if safe_pos.distance_squared_to(p1) > 0.0004:
					_override_cam.global_transform = Transform3D(desired_basis, safe_pos)
					_override_cam.fov = main_cam.fov
					_override_cam.current = true
					active_eye_cam = _override_cam
					cam_clamped = true
		else:
			# Utamakan pintu terakhir bila hysteresis sedang aktif
			var candidate_order: Array[int] = []
			if _cam_passed_active and _cam_passed_door_idx >= 0 and _cam_passed_door_idx < _hall_portals.size():
				candidate_order.append(_cam_passed_door_idx)
			for i in _hall_portals.size():
				if i != _cam_passed_door_idx:
					candidate_order.append(i)
			for i in candidate_order:
				var hp: Dictionary = _hall_portals[i]
				var h_node := hp["node"] as Node3D
				if _ray_crosses_doorway(h_node, p0, p1, false, w_ratio):
					# Pass-through mulus: kamera mundur masuk ke dalam kamar, menghadap balik ke lorong L2
					var mapped_xf := room_holder.global_transform * h_node.global_transform.affine_inverse() * desired_xf
					mapped_xf.origin = _clamp_ray_in_dest(room_holder, mapped_xf.origin, 1.0)
					_override_cam.global_transform = mapped_xf
					_override_cam.fov = main_cam.fov
					_override_cam.current = true
					active_eye_cam = _override_cam
					show_room_quad = true
					_update_off_axis_portal(_override_cam, room_holder, h_node, r_vp, r_cam, false)
					warm_vp_list.append(r_vp)
					_update_off_axis_portal(main_cam, h_node, room_holder,
						hp["vp"] as SubViewport, hp["cam"] as Camera3D, true)
					warm_vp_list.append(hp["vp"])
					cam_passed = true
					_cam_passed_door_idx = i
					break
			# Safety anti-bocor bila pemain dekat salah satu pintu lorong dan kamera menyerempet tepi luar kusen
			if not cam_passed and player != null:
				var near_h: Node3D = null
				var best_d := 3.5
				for hp in _hall_portals:
					var hn := hp["node"] as Node3D
					var d := player.global_position.distance_to(hn.global_position)
					if d < best_d:
						best_d = d
						near_h = hn
				if near_h != null:
					var safe_pos := _clamp_pos_inside_portal_side(near_h, p0, p1, -1.0, 0.28)
					if safe_pos.distance_squared_to(p1) > 0.0004:
						_override_cam.global_transform = Transform3D(desired_basis, safe_pos)
						_override_cam.fov = main_cam.fov
						_override_cam.current = true
						active_eye_cam = _override_cam
						cam_clamped = true

	_cam_passed_active = cam_passed
	if not cam_passed:
		_cam_passed_door_idx = -1
		if not cam_clamped and _override_cam != null and _override_cam.current:
			_override_cam.current = false
			main_cam.current = true

		if _in_room_slot == my_slot and not _hall_portals.is_empty():
			show_room_quad = true
			var back_idx := clampi(_last_door_idx, 0, _hall_portals.size() - 1)
			var back_node := _hall_portals[back_idx]["node"] as Node3D
			var dist := active_eye_cam.global_position.distance_to(room_holder.global_position)
			if dist <= preview_distance:
				_update_off_axis_portal(active_eye_cam, room_holder, back_node, r_vp, r_cam, false)
				warm_vp_list.append(r_vp)
			# Hangatkan HallPortal tujuan saat pemain dekat pintu agar shader/render target siap (anti flicker)
			if player != null and player.global_position.distance_to(room_holder.global_position) <= warm_reverse_distance:
				var bhp: Dictionary = _hall_portals[back_idx]
				var rev_local := room_holder.global_transform.affine_inverse() * active_eye_cam.global_position
				rev_local.z = -maxf(absf(rev_local.z), 1.0)
				var rev_eye := back_node.global_transform * rev_local
				_update_off_axis_portal_from_pos(rev_eye, back_node, room_holder,
					bhp["vp"] as SubViewport, bhp["cam"] as Camera3D, true)
				warm_vp_list.append(bhp["vp"])
		else:
			show_all_hall_quads = true
			var nearest_idx := -1
			var nearest_d := warm_reverse_distance
			var cam_fwd := (-active_eye_cam.global_transform.basis.z).normalized()
			var eye_pos := active_eye_cam.global_position
			for i in _hall_portals.size():
				var hp: Dictionary = _hall_portals[i]
				var h_node := hp["node"] as Node3D
				var door_center := h_node.global_position + Vector3(0.0, door_height * 0.5, 0.0)
				# Culling lantai (hemat drastis di L1/luar gedung!) + cek arah hadap kamera
				var on_same_floor := absf(eye_pos.y - door_center.y) <= same_floor_max_dy
				if player != null and player.global_position.y < h_node.global_position.y - 1.2:
					on_same_floor = false
				if on_same_floor:
					var dist_h := eye_pos.distance_to(door_center)
					var to_door := (door_center - eye_pos).normalized()
					var facing_door := dist_h < 2.2 or cam_fwd.dot(to_door) > 0.15
					if dist_h <= preview_distance and facing_door:
						_update_off_axis_portal(active_eye_cam, h_node, room_holder,
							hp["vp"] as SubViewport, hp["cam"] as Camera3D, true)
						warm_vp_list.append(hp["vp"])
					if player != null:
						var pd := player.global_position.distance_to(h_node.global_position)
						if pd < nearest_d:
							nearest_d = pd
							nearest_idx = i
			# Hangatkan RoomExitPortal saat pemain di L2 & dekat salah satu pintu lorong
			if nearest_idx >= 0:
				var hn := _hall_portals[nearest_idx]["node"] as Node3D
				var rev_local := hn.global_transform.affine_inverse() * active_eye_cam.global_position
				rev_local.z = maxf(absf(rev_local.z), 1.0)
				var rev_eye := room_holder.global_transform * rev_local
				_update_off_axis_portal_from_pos(rev_eye, room_holder, hn, r_vp, r_cam, false)
				warm_vp_list.append(r_vp)

	# Sembunyikan mesh kapsul lokal bila kamera terlalu dekat (< 0.90 m) agar layar tidak tertutup dinding kapsul
	_update_local_player_near_fade(player, active_eye_cam)

	if debug_portal_log:
		var mode := "PASS(door=%d)" % _cam_passed_door_idx if cam_passed else ("CLAMP" if cam_clamped else "NORMAL")
		mode += " slot=%d" % _in_room_slot
		if mode != _last_cam_mode:
			_last_cam_mode = mode
			var pl_z := 0.0
			if player != null:
				var ref_n := room_holder if _in_room_slot == my_slot else (_hall_portals[clampi(_last_door_idx, 0, _hall_portals.size() - 1)]["node"] as Node3D if not _hall_portals.is_empty() else null)
				if ref_n != null:
					pl_z = (ref_n.global_transform.affine_inverse() * player.global_position).z
			print("[Portal] %s | pl_local_z=%.2f | eye=%s" % [mode, pl_z, str(active_eye_cam.global_position.snapped(Vector3(0.01, 0.01, 0.01)))])

	# Terapkan visibilitas & mode update secara bersih (tanpa toggle mati->nyala pada VP yang sama)
	r_quad.visible = show_room_quad
	if not warm_vp_list.has(r_vp):
		r_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for i in _hall_portals.size():
		var hp: Dictionary = _hall_portals[i]
		(hp["quad"] as MeshInstance3D).visible = show_all_hall_quads or (i == active_hall_idx)
		var h_vp := hp["vp"] as SubViewport
		if not warm_vp_list.has(h_vp):
			h_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _update_local_player_near_fade(player: CharacterBody3D, cam: Camera3D) -> void:
	if player == null:
		if is_instance_valid(_hidden_player_mesh):
			_hidden_player_mesh.visible = true
			_hidden_player_mesh = null
		return
	var mesh := player.get_node_or_null("Tampilan") as MeshInstance3D
	if mesh == null:
		return
	var dist := cam.global_position.distance_to(player.global_position + Vector3.UP * 0.8)
	var should_hide := dist < 0.90
	if should_hide:
		mesh.visible = false
		_hidden_player_mesh = mesh
	elif _hidden_player_mesh == mesh or not mesh.visible:
		mesh.visible = true
		_hidden_player_mesh = null


func _ray_crosses_doorway(door_node: Node3D, p0_world: Vector3, p1_world: Vector3,
		from_plus_z: bool, width_ratio: float) -> bool:
	var inv := door_node.global_transform.affine_inverse()
	var a := inv * p0_world
	var b := inv * p1_world
	# Tanpa dead-zone di z = 0..0.02 supaya tidak pernah bocor keluar dinding Utara kamar!
	if from_plus_z:
		if a.z < -0.05 or b.z >= -0.02:
			return false
	else:
		if a.z > 0.05 or b.z <= 0.02:
			return false
	var denom := a.z - b.z
	if absf(denom) < 0.0001:
		return false
	var t := clampf(a.z / denom, 0.0, 1.0)
	var hit := a.lerp(b, t)
	return absf(hit.x) <= door_width * width_ratio and hit.y >= -0.15 and hit.y <= door_height + 0.15


func _clamp_pos_inside_portal_side(door_node: Node3D, p0_world: Vector3, p1_world: Vector3,
		side_z_sign: float, min_dist: float) -> Vector3:
	# Pastikan posisi kamera selalu di sisi pemain (>= min_dist dari bidang pintu z = 0)
	var inv := door_node.global_transform.affine_inverse()
	var a := inv * p0_world
	var b := inv * p1_world
	var az := side_z_sign * a.z
	var bz := side_z_sign * b.z
	if bz >= min_dist:
		return p1_world
	var clamped_local := b
	if az > min_dist and (az - bz) > 0.0001:
		var t := clampf((az - min_dist) / (az - bz), 0.0, 1.0)
		clamped_local = a.lerp(b, t)
	else:
		clamped_local.z = side_z_sign * min_dist
	var clamped_world := door_node.global_transform * clamped_local
	# Mulai raycast dari titik aman di dalam ruangan (jangan dari dalam dinding tebal 0.30 m!)
	var safe_start_local := a
	if az < min_dist:
		safe_start_local.z = side_z_sign * min_dist
	var safe_start_world := door_node.global_transform * safe_start_local
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(safe_start_world, clamped_world)
	q.collide_with_areas = false
	var p := _find_local_player()
	if p != null:
		q.exclude = [p.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		clamped_world = (hit["position"] as Vector3) + (hit["normal"] as Vector3) * 0.20
	# Re-clamp bidang pintu setelah raycast agar pantulan normal dinding tidak pernah melempar kamera ke luar!
	var final_local := inv * clamped_world
	if side_z_sign * final_local.z < min_dist:
		final_local.z = side_z_sign * min_dist
		clamped_world = door_node.global_transform * final_local
	return clamped_world


func _clamp_ray_in_dest(dest_door: Node3D, target_world: Vector3, dest_z_sign: float) -> Vector3:
	# Pastikan kamera virtual tidak menembus dinding seberang bila pemain zoom jauh (jarak = 8 m)
	var start_local := Vector3(0.0, 1.2, dest_z_sign * 0.40)
	var start_world := dest_door.global_transform * start_local
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(start_world, target_world)
	q.collide_with_areas = false
	var p := _find_local_player()
	if p != null:
		q.exclude = [p.get_rid()]
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return target_world
	var hit_pos: Vector3 = hit["position"]
	var hit_n: Vector3 = hit["normal"]
	return hit_pos + hit_n * 0.22


func _update_off_axis_portal(active_cam: Camera3D, src: Node3D, dst: Node3D,
		vp: SubViewport, p_cam: Camera3D, look_into_plus_z: bool) -> void:
	_update_off_axis_portal_from_pos(active_cam.global_position, src, dst, vp, p_cam, look_into_plus_z)


func _update_off_axis_portal_from_pos(eye_world: Vector3, src: Node3D, dst: Node3D,
		vp: SubViewport, p_cam: Camera3D, look_into_plus_z: bool) -> void:
	# Posisi mata kamera aktif di koordinat lokal bidang pintu sumber
	var eye_local := src.global_transform.affine_inverse() * eye_world
	var z_dist := -eye_local.z if look_into_plus_z else eye_local.z
	if z_dist <= 0.01:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return

	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# Kamera portal ditaruh di sisi cermin yang sama terhadap pintu tujuan, menghadap tegak lurus bidang pintu
	var dst_basis := dst.global_transform.basis.orthonormalized()
	var cam_pos := dst.global_transform * eye_local
	var cam_basis := dst_basis * Basis(Vector3.UP, PI) if look_into_plus_z else dst_basis
	p_cam.global_transform = Transform3D(cam_basis, cam_pos)

	# Near plane sejajar penuh dengan bidang pintu; wall_clip_pad mengecil halus ke 0 saat kamera mendekat menembus pintu
	var z_near := maxf(0.02, z_dist)
	var effective_pad := clampf(z_dist - 0.05, 0.0, wall_clip_pad)
	var off_x := eye_local.x if look_into_plus_z else -eye_local.x
	var off_y := door_height * 0.5 - eye_local.y
	# Sesuaikan ukuran frustum dengan rasio jarak bila near plane digeser melewati tebal dinding
	var clip_near := z_near + effective_pad
	var scale_f := clip_near / z_near
	p_cam.keep_aspect = Camera3D.KEEP_HEIGHT
	p_cam.set_frustum(door_height * scale_f, Vector2(off_x * scale_f, off_y * scale_f), clip_near, 60.0)


func _teleport_player_seamless(player: CharacterBody3D, src: Node3D, dst: Node3D, push_z: float) -> Vector3:
	# Pertahankan posisi menyamping (X) & tinggi (Y), hanya dorong tipis melewati wall_clip_pad
	var local_pos := src.global_transform.affine_inverse() * player.global_position
	local_pos.z = push_z
	local_pos.y = maxf(local_pos.y, 0.02)
	var new_pos := dst.global_transform * local_pos
	player.global_position = new_pos

	# Hitung selisih sudut Y (penting karena Inn diputar -75° di Greenhollow, sedangkan InnRoom 0°)
	var f_src := (-src.global_transform.basis.z)
	f_src.y = 0.0
	f_src = f_src.normalized()
	var f_dst := (-dst.global_transform.basis.z)
	f_dst.y = 0.0
	f_dst = f_dst.normalized()
	var delta_yaw := atan2(Vector3.UP.dot(f_src.cross(f_dst)), f_src.dot(f_dst))

	var rot_b := Basis(Vector3.UP, delta_yaw)
	player.velocity = rot_b * player.velocity

	# Snap posisi, _yaw, DAN rotation KameraRig seketika agar tidak ada 1 frame telat
	var rig := get_tree().current_scene.get_node_or_null("KameraRig") as Node3D
	if rig != null:
		var tinggi := 1.2
		if rig.get("tinggi_pandang") != null:
			tinggi = float(rig.get("tinggi_pandang"))
		rig.global_position = new_pos + Vector3.UP * tinggi
		if rig.get("_yaw") != null:
			var new_yaw := float(rig.get("_yaw")) + delta_yaw
			rig.set("_yaw", new_yaw)
			rig.rotation = Vector3(rig.rotation.x, new_yaw, 0.0)
	if debug_portal_log:
		print("[Portal] TELEPORT push_z=%.2f | new_pos=%s | delta_yaw=%.1f deg" % [
			push_z, str(new_pos.snapped(Vector3(0.01, 0.01, 0.01))), rad_to_deg(delta_yaw)
		])
	return new_pos
