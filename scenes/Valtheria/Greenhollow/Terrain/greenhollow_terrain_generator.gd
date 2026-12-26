@tool
extends RefCounted
## Generator inti terrain region Greenhollow (Tahap 2, 3, dan 4).
## Pipeline:
##   1. Baca greenhollow_mask.png -> klasifikasi Darat Greenhollow (1), Darat Aldmere NE (2), Laut (0)
##   2. Hitung Signed Distance Field (SDF) garis pantai 1 m/px + bobot halus transisi Aldmere NE
##   3. Bangun 1 heightmap utuh 1 m/px (1281 x 1025 float32):
##      - Stage 2: garis pantai, pantai pasir + gundukan, tebing selatan/lain, dasar laut -6 m, tapak kota
##      - Stage 3: dataran bergelombang, bukit NW berundak, bukit utara/timur, gundukan gua + cekungan selatan,
##                 lanjutan Aldmere, sungai monoton (9 m -> 0 m), perataan ujung jembatan (850, 913)
##      - Stage 4: perataan kontur 5 jalan tanah tersambung gerbang, splatmap RGBA, material PBR anime,
##                 mesh air sungai 3D & peta kedalaman laut untuk busa garis pantai
##   4. Potong otomatis menjadi 5x4 chunk @ 256 m (ArrayMesh + HeightMapShape3D, 0 seam)

const Cfg = preload("res://scenes/Valtheria/Greenhollow/Terrain/greenhollow_terrain_config.gd")
const TexGen = preload("res://scenes/Valtheria/Greenhollow/Terrain/greenhollow_textures_generator.gd")

const LAND_OCEAN := 0
const LAND_GREENHOLLOW := 1
const LAND_ALDMERE := 2

var _hm_w := 0
var _hm_h := 0
var _land_type := PackedByteArray()
var _sdf := PackedFloat32Array()         # >0 di darat (jarak ke laut), <0 di laut
var _ald_weight := PackedFloat32Array()  # 0..1 gradien halus perbatasan Aldmere (timur laut)
var _sandy_w := PackedFloat32Array()     # 0..1 bobot zona pantai pasir
var _cliff_s_w := PackedFloat32Array()   # 0..1 bobot tebing selatan/tenggara
var _heights := PackedFloat32Array()     # Tinggi Y final dalam meter

# Data sungai hasil Tahap 3 (sungai utama + cabang retakan air utara)
var _river_samples: Array = []           # [{pos, tan, nrm, s, wy, hw, depth}]
var _river_north_samples: Array = []     # Cabang retakan air di batas timur laut Bukit Utara
var _river_dist := PackedFloat32Array()  # Jarak ke centerline sungai (meter)
var _river_hw := PackedFloat32Array()    # Setengah lebar air sungai terdekat
var _river_wy := PackedFloat32Array()    # Elevasi air sungai terdekat
var _river_s := PackedFloat32Array()     # Jarak dari muara sungai terdekat
var _river_junction_wy := 7.9
var _bridge_local := Vector2.ZERO
var _bridge_wy := 6.0
var _bridge_bank_y := 7.65

# Data splatmap RGBA (Tahap 4 — jalan dilukis ulang pada resolusi 2x 0,5 m/px saat save!)
var _splat_r := PackedFloat32Array()     # Jalan tanah (1 m/px untuk preview)
var _splat_g := PackedFloat32Array()     # Pasir pantai & tepian muara
var _splat_b := PackedFloat32Array()     # Batu gua & tebing
var _splat_a := PackedFloat32Array()     # Padang kekuningan perbatasan NE
var _splat_w := 0
var _splat_h := 0
var _splat_r_hi := PackedFloat32Array()  # Jalan tanah resolusi tinggi 0,5 m/px (2560 x 2048) -> tepi jalan tajam!

var _road_polylines: Array = []          # [{name, width, pts_local}] untuk preview & statistik

var _src_mask_w := 0
var _src_mask_h := 0
var _src_class := PackedByteArray()
var _ald_north_u_min := 0.545
var _ald_east_v_max := 0.430


func build_all(stage_override: int = -1) -> Dictionary:
	var t0 := Time.get_ticks_msec()
	var stage: int = stage_override if stage_override > 0 else Cfg.BUILD_STAGE

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Cfg.SOURCE_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Cfg.CHUNKS_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(Cfg.TEX_DIR))

	_hm_w = Cfg.get_hm_width()
	_hm_h = Cfg.get_hm_height()

	print("[GreenhollowTerrain] Start build Stage %d | grid=%dx%d (%.0fx%.0f m) | map=%.0fx%.0f m | mesh_step=%.1f m" % [
		stage, _hm_w, _hm_h, Cfg.TOTAL_W, Cfg.TOTAL_H, Cfg.MAP_W, Cfg.MAP_H, Cfg.MESH_STEP
	])

	if stage >= 4:
		var tg := TexGen.new()
		tg.generate_all(Cfg.FORCE_REBUILD_TEXTURES)

	if not _load_and_classify_source_mask():
		return {"ok": false, "error": "Gagal memuat mask: " + Cfg.MASK_PATH}

	_build_grid_land_mask()
	_compute_ocean_sdf()
	_compute_aldmere_weight()
	_build_base_coast_heightmap()

	var river_mono_ok := true
	if stage >= 3:
		_apply_stage3_relief()
		river_mono_ok = _apply_stage3_river()
		_flatten_bridge_approaches()

	# Kunci tapak rata total Kota Elderbrook di Y = 10,0 m (menutup penuh Roads.tscn +-64 m)
	_apply_city_plateau(Cfg.get_city_local_pos())

	if stage >= 4:
		_init_splatmap()
		_apply_stage4_roads()
		_paint_splatmap_biomes()
		# Pastikan tapak rata dalam kota tetap 10,000 m setelah grading jalan
		_apply_city_plateau(Cfg.get_city_local_pos())
		_save_splatmap()
		_save_water_depth_map()

	_save_heightmap_exr()
	_save_land_mask_debug()

	var terrain_mat := _create_terrain_material(stage)
	var terrain_far_mat := _create_terrain_far_material(stage)
	var ocean_mat := _create_water_material(false, stage)
	var river_mat := _create_water_material(true, stage)
	var river_mesh: ArrayMesh = _build_river_water_mesh(river_mat) if stage >= 3 else null
	var ocean_chunks: Array = _build_ocean_chunks(ocean_mat)

	var chunk_stats := _build_chunks_and_scene(terrain_mat, terrain_far_mat, ocean_chunks, river_mesh)
	_render_topdown_preview(stage)

	var elapsed := Time.get_ticks_msec() - t0
	var seam_err := _verify_chunk_seams()
	print("[GreenhollowTerrain] Selesai Stage %d dalam %d ms | chunks=%d | tris/chunk=%d | seam_err=%.6f m | river_mono=%s" % [
		stage, elapsed, chunk_stats["chunks"], chunk_stats["tris_per_chunk"], seam_err, str(river_mono_ok)
	])
	return {
		"ok": true,
		"stage": stage,
		"elapsed_ms": elapsed,
		"hm_w": _hm_w,
		"hm_h": _hm_h,
		"chunks": chunk_stats["chunks"],
		"tris_per_chunk": chunk_stats["tris_per_chunk"],
		"max_seam_err": seam_err,
		"river_monotonic": river_mono_ok,
		"city_local_pos": Cfg.get_city_local_pos(),
		"bridge_local_pos": _bridge_local,
		"bridge_water_y": _bridge_wy,
		"bridge_bank_y": _bridge_bank_y,
	}


# ==============================================================================
# 1. BACA MASK & PISAHKAN LAUT vs DARATAN ALDMERE (TIMUR LAUT)
# ==============================================================================

func _load_and_classify_source_mask() -> bool:
	var abs_path := ProjectSettings.globalize_path(Cfg.MASK_PATH)
	var img := Image.load_from_file(abs_path)
	if img == null or img.is_empty():
		push_error("[GreenhollowTerrain] Mask tidak ditemukan atau kosong: %s" % abs_path)
		return false

	_src_mask_w = img.get_width()
	_src_mask_h = img.get_height()
	var total := _src_mask_w * _src_mask_h
	_src_class.resize(total)

	if img.get_format() != Image.FORMAT_L8:
		img.convert(Image.FORMAT_L8)
	var raw := img.get_data()

	for i in total:
		_src_class[i] = LAND_GREENHOLLOW if raw[i] > 127 else LAND_OCEAN

	var start_idx := _src_mask_w - 1
	if _src_class[start_idx] == LAND_OCEAN:
		var queue := PackedInt32Array()
		queue.resize(total)
		var q_head := 0
		var q_tail := 0
		_src_class[start_idx] = LAND_ALDMERE
		queue[q_tail] = start_idx
		q_tail += 1

		var min_x := _src_mask_w
		var max_y := 0
		var w := _src_mask_w
		var h := _src_mask_h

		while q_head < q_tail:
			var idx := queue[q_head]
			q_head += 1
			var cx := idx % w
			var cy := idx / w
			if cx < min_x:
				min_x = cx
			if cy > max_y:
				max_y = cy

			if cx > 0 and _src_class[idx - 1] == LAND_OCEAN:
				_src_class[idx - 1] = LAND_ALDMERE
				queue[q_tail] = idx - 1
				q_tail += 1
			if cx + 1 < w and _src_class[idx + 1] == LAND_OCEAN:
				_src_class[idx + 1] = LAND_ALDMERE
				queue[q_tail] = idx + 1
				q_tail += 1
			if cy > 0 and _src_class[idx - w] == LAND_OCEAN:
				_src_class[idx - w] = LAND_ALDMERE
				queue[q_tail] = idx - w
				q_tail += 1
			if cy + 1 < h and _src_class[idx + w] == LAND_OCEAN:
				_src_class[idx + w] = LAND_ALDMERE
				queue[q_tail] = idx + w
				q_tail += 1

		_ald_north_u_min = float(min_x) / float(_src_mask_w)
		_ald_east_v_max = float(max_y) / float(_src_mask_h)
		print("[GreenhollowTerrain] Mask %dx%d | Aldmere NE terisolasi: %d px (u>=%.3f, v<=%.3f)" % [
			_src_mask_w, _src_mask_h, q_tail, _ald_north_u_min, _ald_east_v_max
		])
	return true


func _build_grid_land_mask() -> void:
	var cnt := _hm_w * _hm_h
	_land_type.resize(cnt)

	var half_map_w := Cfg.MAP_W * 0.5
	var half_map_h := Cfg.MAP_H * 0.5

	for gz in _hm_h:
		var lz := -Cfg.TOTAL_H * 0.5 + float(gz) * Cfg.HEIGHTMAP_STEP
		var v := (lz + half_map_h) / Cfg.MAP_H
		var row := gz * _hm_w

		for gx in _hm_w:
			var lx := -Cfg.TOTAL_W * 0.5 + float(gx) * Cfg.HEIGHTMAP_STEP
			var u := (lx + half_map_w) / Cfg.MAP_W

			if u >= 0.0 and u <= 1.0 and v >= 0.0 and v <= 1.0:
				var sx := clampi(int(round(u * float(_src_mask_w - 1))), 0, _src_mask_w - 1)
				var sy := clampi(int(round(v * float(_src_mask_h - 1))), 0, _src_mask_h - 1)
				_land_type[row + gx] = _src_class[sy * _src_mask_w + sx]
			else:
				var is_ald_pad := false
				if v < 0.0:
					var north_coast_u := (_ald_north_u_min - 0.004) + (-v) * 0.62
					if u >= north_coast_u:
						is_ald_pad = true
				elif u > 1.0:
					var east_coast_v := (_ald_east_v_max + 0.025) - (u - 1.0) * 0.25
					if v <= east_coast_v:
						is_ald_pad = true
				_land_type[row + gx] = LAND_ALDMERE if is_ald_pad else LAND_OCEAN


func _compute_aldmere_weight() -> void:
	var cnt := _hm_w * _hm_h
	_ald_weight.resize(cnt)
	for i in cnt:
		_ald_weight[i] = 1.0 if _land_type[i] == LAND_ALDMERE else 0.0
	# Blur 2x radius 32 m -> gradien transisi mulus ~65 m dari rumput hijau ke padang kekuningan Aldmere
	_box_blur_separable(_ald_weight, 34)
	_box_blur_separable(_ald_weight, 24)


# ==============================================================================
# 2. SIGNED DISTANCE FIELD (SDF) GARIS PANTAI — 2-PASS CHAMFER + SMOOTH
# ==============================================================================

func _compute_ocean_sdf() -> void:
	var cnt := _hm_w * _hm_h
	var d_in := PackedFloat32Array()
	var d_out := PackedFloat32Array()
	d_in.resize(cnt)
	d_out.resize(cnt)

	const INF_D := 10000.0
	for i in cnt:
		if _land_type[i] == LAND_OCEAN:
			d_in[i] = 0.0
			d_out[i] = INF_D
		else:
			d_in[i] = INF_D
			d_out[i] = 0.0

	_chamfer_2pass(d_in)
	_chamfer_2pass(d_out)

	_sdf.resize(cnt)
	for i in cnt:
		if _land_type[i] == LAND_OCEAN:
			_sdf[i] = -(d_out[i] - 0.5)
		else:
			_sdf[i] = d_in[i] - 0.5

	_box_blur_separable(_sdf, 2)
	_box_blur_separable(_sdf, 1)


func _chamfer_2pass(buf: PackedFloat32Array) -> void:
	var w := _hm_w
	var h := _hm_h
	const D1 := 1.0
	const D2 := 1.41421356

	for y in h:
		var row := y * w
		var row_up := (y - 1) * w
		for x in w:
			var idx := row + x
			var v := buf[idx]
			if v == 0.0:
				continue
			if x > 0:
				var c := buf[idx - 1] + D1
				if c < v: v = c
			if y > 0:
				var c := buf[row_up + x] + D1
				if c < v: v = c
				if x > 0:
					c = buf[row_up + x - 1] + D2
					if c < v: v = c
				if x + 1 < w:
					c = buf[row_up + x + 1] + D2
					if c < v: v = c
			buf[idx] = v

	for y in range(h - 1, -1, -1):
		var row := y * w
		var row_dn := (y + 1) * w
		for x in range(w - 1, -1, -1):
			var idx := row + x
			var v := buf[idx]
			if v == 0.0:
				continue
			if x + 1 < w:
				var c := buf[idx + 1] + D1
				if c < v: v = c
			if y + 1 < h:
				var c := buf[row_dn + x] + D1
				if c < v: v = c
				if x + 1 < w:
					c = buf[row_dn + x + 1] + D2
					if c < v: v = c
				if x > 0:
					c = buf[row_dn + x - 1] + D2
					if c < v: v = c
			buf[idx] = v


func _box_blur_separable(buf: PackedFloat32Array, radius: int) -> void:
	if radius <= 0:
		return
	var w := _hm_w
	var h := _hm_h
	var tmp := PackedFloat32Array()
	tmp.resize(w * h)
	var inv := 1.0 / float(radius * 2 + 1)

	for y in h:
		var row := y * w
		var acc := 0.0
		for k in range(-radius, radius + 1):
			acc += buf[row + clampi(k, 0, w - 1)]
		for x in w:
			tmp[row + x] = acc * inv
			acc += buf[row + clampi(x + radius + 1, 0, w - 1)] - buf[row + clampi(x - radius, 0, w - 1)]

	for x in w:
		var acc := 0.0
		for k in range(-radius, radius + 1):
			acc += tmp[clampi(k, 0, h - 1) * w + x]
		for y in h:
			buf[y * w + x] = acc * inv
			acc += tmp[clampi(y + radius + 1, 0, h - 1) * w + x] - tmp[clampi(y - radius, 0, h - 1) * w + x]


# ==============================================================================
# 3. TAHAP 2: GARIS PANTAI, PANTAI PASIR + GUNDUKAN, TEBING & DASAR LAUT
# ==============================================================================

func _build_base_coast_heightmap() -> void:
	var cnt := _hm_w * _hm_h
	_heights.resize(cnt)
	_sandy_w.resize(cnt)
	_cliff_s_w.resize(cnt)

	var dune_local := Cfg.spec2400_to_local(Cfg.SAND_DUNE_SPEC_POS)

	var n_coast := FastNoiseLite.new()
	n_coast.seed = 2026
	n_coast.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_coast.frequency = 0.014
	n_coast.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_coast.fractal_octaves = 3

	var n_warp := FastNoiseLite.new()
	n_warp.seed = 4099
	n_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_warp.frequency = 0.0085
	n_warp.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_warp.fractal_octaves = 2

	for gz in _hm_h:
		var lz := -Cfg.TOTAL_H * 0.5 + float(gz) * Cfg.HEIGHTMAP_STEP
		var row := gz * _hm_w

		for gx in _hm_w:
			var lx := -Cfg.TOTAL_W * 0.5 + float(gx) * Cfg.HEIGHTMAP_STEP
			var idx := row + gx
			var d := _sdf[idx]
			var sp := Cfg.local_to_spec2400(Vector2(lx, lz))

			var wx := n_warp.get_noise_2d(lx, lz) * 75.0
			var wz := n_warp.get_noise_2d(lx + 413.0, lz - 271.0) * 75.0
			var sp_w := sp + Vector2(wx, wz)

			# 1. Pantai pasir barat organik (px 0-560, pz 690-1080)
			var w_west_zone := _ellipse_weight(sp_w, Vector2(210.0, 910.0), Vector2(290.0, 195.0), 0.55)
			var w_west_coast := 1.0 - smoothstep(55.0, 145.0, d)
			var w_beach_west := clampf(w_west_zone * maxf(w_west_coast, _ellipse_weight(sp_w, Vector2(220.0, 895.0), Vector2(215.0, 150.0), 0.65)), 0.0, 1.0)

			# 2. Pantai barat daya (px 250-440, pz 1075-1385)
			var w_sw_zone := _ellipse_weight(sp_w, Vector2(315.0, 1235.0), Vector2(180.0, 195.0), 0.55)
			var w_beach_sw := w_sw_zone * (1.0 - smoothstep(24.0, 72.0, d))

			var w_beach := clampf(maxf(w_beach_west, w_beach_sw), 0.0, 1.0)

			# 3. Teluk kecil utara (px 810-960, pz 290-370)
			var w_cove_zone := _ellipse_weight(sp_w, Vector2(885.0, 325.0), Vector2(125.0, 85.0), 0.55)
			var w_cove := w_cove_zone * (1.0 - smoothstep(18.0, 56.0, d))

			var w_sandy := clampf(maxf(w_beach, w_cove), 0.0, 1.0)
			var w_south_cliff := smoothstep(1010.0, 1180.0, sp_w.y) * smoothstep(380.0, 560.0, sp_w.x) * (1.0 - w_sandy)

			_sandy_w[idx] = w_sandy
			_cliff_s_w[idx] = w_south_cliff

			var target_land_y := Cfg.GREYBOX_LAND_Y
			var inland_ramp := lerpf(Cfg.CLIFF_OTHER_RAMP_M, Cfg.CLIFF_SOUTH_RAMP_M, w_south_cliff)
			var sea_ramp := lerpf(Cfg.CLIFF_SEABED_RAMP_M, Cfg.BEACH_SEABED_RAMP_M, w_sandy)

			var h := 0.0
			if d < 0.0:
				h = lerpf(Cfg.SEA_LEVEL_Y, Cfg.SEABED_Y, smoothstep(0.0, sea_ramp, -d))
			else:
				var t_c := clampf(d / maxf(inland_ramp, 1.0), 0.0, 1.0)
				var h_cliff := target_land_y * smoothstep(0.0, 1.0, pow(t_c, 0.78 if w_south_cliff > 0.5 else 0.92))
				if w_south_cliff > 0.1 and d > 6.0 and d < 42.0:
					var rim := sin(clampf((d - 6.0) / 36.0, 0.0, 1.0) * PI)
					h_cliff += 1.6 * w_south_cliff * rim

				if w_sandy > 0.005:
					var beach_shelf_h := lerpf(2.7, 1.8, w_cove / maxf(w_sandy, 0.001))
					var h_beach := beach_shelf_h * smoothstep(0.0, 26.0, d) + 0.5 * smoothstep(26.0, 95.0, d)
					if w_beach_west > 0.05:
						var dp := Vector2(lx, lz) - dune_local
						var rot := Vector2(dp.x * 0.85 + dp.y * 0.52, -dp.x * 0.52 + dp.y * 0.85)
						var nd := sqrt((rot.x / 52.0) * (rot.x / 52.0) + (rot.y / 32.0) * (rot.y / 32.0))
						if nd < 1.0:
							var td := 1.0 - smoothstep(0.0, 1.0, nd)
							var dune_bump := (Cfg.SAND_DUNE_HEIGHT_Y - h_beach) * (td * td * (3.0 - 2.0 * td))
							h_beach += maxf(0.0, dune_bump) * (0.9 + 0.1 * n_coast.get_noise_2d(lx * 1.5, lz * 1.5))
					h = lerpf(h_cliff, h_beach, smoothstep(0.0, 1.0, w_sandy))
				else:
					h = h_cliff

				if d > 1.0 and d < 25.0 and w_sandy < 0.5:
					h += n_coast.get_noise_2d(lx * 1.3, lz * 1.3) * 0.35 * (1.0 - w_sandy)

			_heights[idx] = h


# ==============================================================================
# 4. TAHAP 3: TINGGI PER AREA (BUKIT, GUNDUKAN GUA + CEKUNGAN, DATARAN, ALDMERE)
# ==============================================================================

func _apply_stage3_relief() -> void:
	var n_plain := FastNoiseLite.new()
	n_plain.seed = 3101
	n_plain.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_plain.frequency = 0.0048
	n_plain.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_plain.fractal_octaves = 3

	var n_warp := FastNoiseLite.new()
	n_warp.seed = 5207
	n_warp.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_warp.frequency = 0.009
	n_warp.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_warp.fractal_octaves = 2

	var n_rock := FastNoiseLite.new()
	n_rock.seed = 8821
	n_rock.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_rock.frequency = 0.032
	n_rock.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n_rock.fractal_octaves = 3

	# Precompute pusat & radius tiap bukit dalam meter lokal
	var hills_local: Array = []
	for hd in Cfg.HILLS:
		hills_local.append({
			"name": hd["name"],
			"group": hd["group"],
			"pos": Cfg.spec2400_to_local(hd["spec"]),
			"rad": float(hd["r_spec"]) * Cfg.SCALE_FROM_SPEC,
			"add_y": float(hd["add_y"]),
			"power": float(hd["power"]),
			"terraces": int(hd["terraces"]),
			"terrace_str": float(hd["terrace_str"]),
		})

	var cave_basin_pos := Cfg.spec2400_to_local(Cfg.CAVE_BASIN_SPEC)
	var cave_mound_pos := Cfg.spec2400_to_local(Vector2(1740.0, 1152.0))

	for gz in _hm_h:
		var lz := -Cfg.TOTAL_H * 0.5 + float(gz) * Cfg.HEIGHTMAP_STEP
		var row := gz * _hm_w
		for gx in _hm_w:
			var lx := -Cfg.TOTAL_W * 0.5 + float(gx) * Cfg.HEIGHTMAP_STEP
			var idx := row + gx
			var d := _sdf[idx]
			if d <= 0.5:
				continue

			var sandy := _sandy_w[idx]
			var land_keep := smoothstep(4.0, 26.0, d) * (1.0 - sandy * 0.92)
			if land_keep <= 0.001:
				continue

			# Domain warp ringan agar bentuk bukit organik tanpa lipatan
			var wx := n_warp.get_noise_2d(lx, lz) * 11.0
			var wz := n_warp.get_noise_2d(lx - 317.0, lz + 509.0) * 11.0
			var p_w := Vector2(lx + wx, lz + wz)

			# 1. Undulasi dataran utama (8,4 - 11,2 m) + kenaikan lembut menuju perbatasan Aldmere (12 - 15 m)
			var undul := n_plain.get_noise_2d(lx, lz) * Cfg.PLAIN_UNDULATION_M
			var ald_extra := _ald_weight[idx] * (Cfg.ALDMERE_EXTRA_Y + n_plain.get_noise_2d(lx * 1.4 + 200.0, lz * 1.4) * 1.6)
			var delta := (Cfg.BASE_PLAIN_Y - Cfg.GREYBOX_LAND_Y) + undul + ald_extra

			# 2. Akumulasi bukit per grup (smooth-max dalam grup agar puncak ganda menyatu alami)
			var g_nw := 0.0
			var g_north := 0.0
			var g_east := 0.0
			var g_cave := 0.0
			var g_sw := 0.0

			for h_info in hills_local:
				var hp: Vector2 = h_info["pos"]
				var rad: float = h_info["rad"]
				var dist := p_w.distance_to(hp)
				if dist >= rad:
					continue
				var t := 1.0 - smoothstep(0.0, rad, dist)
				var shaped := pow(t, float(h_info["power"]))
				var ter_n: int = h_info["terraces"]
				if ter_n > 0:
					# Undakan halus (terraces) khas bukit barat laut & bukit utara — tetap walkable <= 25 derajat!
					var st: float = h_info["terrace_str"]
					shaped = clampf(shaped + st * sin(shaped * float(ter_n) * TAU) / (float(ter_n) * TAU) * 1.15, 0.0, 1.0)
				var val := float(h_info["add_y"]) * shaped
				var grp: String = h_info["group"]
				if grp == "nw":
					g_nw = _smax(g_nw, val, 4.0)
				elif grp == "north":
					g_north = _smax(g_north, val, 3.2)
				elif grp == "east":
					g_east = _smax(g_east, val, 3.0)
				elif grp == "cave":
					g_cave = _smax(g_cave, val, 2.0)
				elif grp == "sw":
					g_sw = _smax(g_sw, val, 2.0)

			# Sedikit tekstur tonjolan batu pada gundukan gua (sisi barat/utara/timur, bukan sisi selatan)
			if g_cave > 1.2:
				var d_cm := Vector2(lx, lz) - cave_mound_pos
				var rocky_side := smoothstep(14.0, -8.0, d_cm.y) # Lebih berbatu di sisi utara/samping
				var r_ridge := clampf(n_rock.get_noise_2d(lx, lz), 0.0, 1.0)
				g_cave += r_ridge * 2.4 * rocky_side * clampf(g_cave / 9.0, 0.0, 1.0)

			var hill_sum := g_nw + g_north + g_east + g_cave + g_sw
			# Sisi bukit barat laut yang langsung menghadap pantai tetap bisa agak tinggi hingga tepi tebing
			var coast_mult := lerpf(land_keep, smoothstep(2.0, 14.0, d) * (1.0 - sandy * 0.92), clampf(g_nw / 22.0, 0.0, 1.0))
			_heights[idx] += delta * land_keep + hill_sum * coast_mult

			# 3. Cekungan rata di sisi selatan gundukan gua (ruang pintu masuk gua nanti, tanpa bikin mulut gua)
			var dist_basin := Vector2(lx, lz).distance_to(cave_basin_pos)
			if dist_basin < Cfg.CAVE_BASIN_RADIUS_M + Cfg.CAVE_BASIN_BLEND_M:
				var wb := 1.0 - smoothstep(Cfg.CAVE_BASIN_RADIUS_M, Cfg.CAVE_BASIN_RADIUS_M + Cfg.CAVE_BASIN_BLEND_M, dist_basin)
				_heights[idx] = lerpf(_heights[idx], Cfg.CAVE_BASIN_Y, wb)


func _smax(a: float, b: float, k: float) -> float:
	if a <= 0.0:
		return b
	if b <= 0.0:
		return a
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(a, b, h) + k * h * (1.0 - h)


# ==============================================================================
# 5. TAHAP 3: SUNGAI MONOTON (9 m -> 0 m) & PERATAAN UJUNG JEMBATAN
# ==============================================================================

func _apply_stage3_river() -> bool:
	# Gabungkan perpanjangan muara + 12 titik spek + perpanjangan hulu timur laut
	var all_local := PackedVector2Array()
	for p in Cfg.RIVER_MOUTH_EXT_SPEC:
		all_local.append(Cfg.spec2400_to_local(p))
	var mouth_idx_start := all_local.size()
	for p in Cfg.RIVER_POINTS_SPEC:
		all_local.append(Cfg.spec2400_to_local(p))
	var head_idx_end := all_local.size() - 1
	for p in Cfg.RIVER_HEAD_EXT_SPEC:
		all_local.append(Cfg.spec2400_to_local(p))

	var dense := _resample_catmull_rom(all_local, 2.0)
	var mouth_pt := all_local[mouth_idx_start]
	var head_pt := all_local[head_idx_end]

	# Cari indeks sample terdekat ke titik muara (288,1038) dan hulu (1885,346)
	var i_mouth := _nearest_index(dense, mouth_pt)
	var i_head := _nearest_index(dense, head_pt)

	var cum := PackedFloat32Array()
	cum.resize(dense.size())
	cum[0] = 0.0
	for i in range(1, dense.size()):
		cum[i] = cum[i - 1] + dense[i].distance_to(dense[i - 1])

	var s_mouth := cum[i_mouth]
	var s_head := maxf(cum[i_head] - s_mouth, 1.0)

	# Bangun sample sungai + kurva ketinggian air KETAT MONOTON (0 m di muara -> 8,6 m di hulu -> 9,1 m di NE)
	_river_samples.clear()
	var prev_wy := 0.0
	var monotonic_ok := true
	var bridge_target := Cfg.spec2400_to_local(Cfg.BRIDGE_SPEC_POS)
	var best_b_d := 1e9

	for i in dense.size():
		var s := cum[i] - s_mouth
		var wy := 0.0
		if s > 0.0:
			var u := s / s_head
			if u <= 1.0:
				# Kurva cekung ke bawah yang mulus: naik dari 0 m (muara pantai barat) ke ~5,8 m (jembatan),
				# lalu landai tenang ~6,5..8,6 m melewati lembah tengah ke hulu timur laut (ketat monoton!)
				var profile := 1.0 - pow(1.0 - u, 2.35)
				wy = lerpf(Cfg.RIVER_WATER_MOUTH_Y, Cfg.RIVER_WATER_HEAD_Y, profile * 0.84 + u * 0.16)
			else:
				# Lanjutan hulu ke timur laut Aldmere: terus naik perlahan menuju ~9,1 m
				wy = Cfg.RIVER_WATER_HEAD_Y + (s - s_head) * 0.0035
		if wy < prev_wy - 1e-5:
			monotonic_ok = false
		wy = maxf(wy, prev_wy)
		prev_wy = wy

		# Lebar air sungai: ~16,5 m di muara/tengah, menyempit halus jadi anak sungai dangkal ~5 m di hulu Aldmere
		var u_clamped := clampf(s / s_head, 0.0, 1.0)
		var width := lerpf(Cfg.RIVER_WIDTH_MOUTH_M, Cfg.RIVER_WIDTH_HEAD_M, u_clamped)
		var depth := Cfg.RIVER_DEPTH_M
		if s / s_head > 0.78:
			var t_up := smoothstep(0.78, 1.02, s / s_head)
			width = lerpf(width, 5.2, t_up)
			depth = lerpf(depth, 0.45, t_up)

		var p_prev := dense[maxi(i - 1, 0)]
		var p_next := dense[mini(i + 1, dense.size() - 1)]
		var tan := (p_next - p_prev).normalized()
		var nrm := Vector2(-tan.y, tan.x)

		_river_samples.append({
			"pos": dense[i],
			"tan": tan,
			"nrm": nrm,
			"s": s,
			"wy": wy,
			"hw": width * 0.5,
			"depth": depth,
		})

		var bd := dense[i].distance_to(bridge_target)
		if bd < best_b_d:
			best_b_d = bd
			_bridge_local = dense[i]
			_bridge_wy = wy
			_bridge_bank_y = wy + 1.65

	# Ambil elevasi air tepat di pertemuan cabang retakan air utara (1704, 418)
	var junc_pt := Cfg.spec2400_to_local(Cfg.RIVER_NORTH_BRANCH_SPEC[0])
	var junc_idx := _nearest_index(dense, junc_pt)
	_river_junction_wy = float(_river_samples[junc_idx]["wy"])

	# Bangun sampel cabang retakan air utara (monoton naik dari pertemuan ke tepi utara)
	_river_north_samples.clear()
	var north_ctrl := PackedVector2Array()
	for p in Cfg.RIVER_NORTH_BRANCH_SPEC:
		north_ctrl.append(Cfg.spec2400_to_local(p))
	var north_dense := _resample_catmull_rom(north_ctrl, 2.0)
	var n_cum := PackedFloat32Array()
	n_cum.resize(north_dense.size())
	n_cum[0] = 0.0
	for i in range(1, north_dense.size()):
		n_cum[i] = n_cum[i - 1] + north_dense[i].distance_to(north_dense[i - 1])
	var n_total := maxf(n_cum[north_dense.size() - 1], 1.0)
	var prev_nwy := _river_junction_wy
	for i in north_dense.size():
		var u := n_cum[i] / n_total
		var wy := _river_junction_wy + u * 1.15 # Turun monoton dari ~9,1 m (utara) ke ~7,95 m (pertemuan)!
		if wy < prev_nwy - 1e-5:
			monotonic_ok = false
		wy = maxf(wy, prev_nwy)
		prev_nwy = wy
		var w_br := lerpf(Cfg.RIVER_NORTH_WIDTH_M * 1.15, Cfg.RIVER_NORTH_WIDTH_M * 0.72, u)
		var p_prev := north_dense[maxi(i - 1, 0)]
		var p_next := north_dense[mini(i + 1, north_dense.size() - 1)]
		var tan := (p_next - p_prev).normalized()
		var nrm := Vector2(-tan.y, tan.x)
		_river_north_samples.append({
			"pos": north_dense[i], "tan": tan, "nrm": nrm,
			"s": 600.0 + n_cum[i], "wy": wy, "hw": w_br * 0.5, "depth": Cfg.RIVER_NORTH_DEPTH_M,
		})

	# Hitung jarak tiap piksel heightmap ke spline sungai utama + cabang retakan air utara
	var cnt := _hm_w * _hm_h
	_river_dist.resize(cnt)
	_river_dist.fill(10000.0)
	_river_hw.resize(cnt)
	_river_hw.fill(7.0)
	_river_wy.resize(cnt)
	_river_wy.fill(0.0)
	_river_s.resize(cnt)
	_river_s.fill(-100.0)

	_rasterize_river_distance(_river_samples, 44.0)
	_rasterize_river_distance(_river_north_samples, 30.0)

	# Gali saluran sungai & bentuk tepian landai 3-4 m + jamin tepian tidak bocor di bawah air
	for idx in cnt:
		var dist := _river_dist[idx]
		if dist > 48.0:
			continue
		var hw := _river_hw[idx]
		var wy := _river_wy[idx]
		var s := _river_s[idx]
		var orig_h := _heights[idx]
		var coast_d := _sdf[idx]

		# Di laut terbuka (sebelah barat muara / coast_d <= 0): JANGAN pernah menaikkan dasar laut jadi tanggul!
		if coast_d <= 0.5 or s < -2.0:
			if dist <= hw + 2.0:
				var u_lat_s := clampf(dist / maxf(hw + 2.0, 0.5), 0.0, 1.0)
				var bed_sea := -0.35 - 1.7 * (1.0 - u_lat_s * u_lat_s)
				_heights[idx] = minf(orig_h, bed_sea)
			continue

		# Kedalaman sungai (2 m di badan utama, mendangkal lembut di penyeberangan hulu Aldmere)
		var u_head := clampf(s / s_head, 0.0, 1.3)
		var t_up := smoothstep(0.78, 1.02, u_head)
		var depth := lerpf(Cfg.RIVER_DEPTH_M, 0.45, t_up)
		var bank_w := lerpf(Cfg.RIVER_BANK_M, 6.5, t_up)
		var valley_w := 28.0

		# Di dekat muara (s < 65 m), tepian landai menyatu alami dengan pantai pasir (tidak menonjol tinggi)
		var min_bank_clearance := lerpf(0.25, 1.45, smoothstep(5.0, 95.0, s)) * smoothstep(0.5, 14.0, coast_d)
		var bank_top := maxf(orig_h, wy + min_bank_clearance)
		var desired_valley_h := lerpf(orig_h, minf(orig_h, wy + 2.6), smoothstep(260.0, 30.0, s) * 0.45)
		bank_top = maxf(desired_valley_h, wy + min_bank_clearance)

		var target_h := orig_h
		if dist <= hw:
			var u_lat := dist / maxf(hw, 0.5)
			var u_curve := 1.0 - pow(u_lat, 2.3)
			target_h = wy - 0.30 - (depth - 0.30) * u_curve
		elif dist <= hw + bank_w:
			var tb := smoothstep(hw, hw + bank_w, dist)
			target_h = lerpf(wy - 0.30, bank_top, tb)
		elif dist <= hw + bank_w + valley_w:
			var tv := smoothstep(hw + bank_w, hw + bank_w + valley_w, dist)
			var safe_h := maxf(orig_h, wy + min_bank_clearance * (1.0 - tv * 0.65))
			target_h = lerpf(bank_top, safe_h, tv)

		_heights[idx] = target_h

	# Smooth 2 pass khusus di sepanjang tepian sungai (dist hw-1 .. hw+12 m) agar lereng tepi sungai
	# halus organik tanpa efek gerigi batu (sawtooth) pada mesh 2 m!
	for _pass in 2:
		var h_copy := _heights.duplicate()
		for gz in range(1, _hm_h - 1):
			var row := gz * _hm_w
			for gx in range(1, _hm_w - 1):
				var idx := row + gx
				var rd := _river_dist[idx]
				var hw := _river_hw[idx]
				if rd >= hw - 1.5 and rd <= hw + 11.0 and _sdf[idx] > 2.0:
					var avg := (h_copy[idx] * 2.0 + h_copy[idx - 1] + h_copy[idx + 1] + h_copy[idx - _hm_w] + h_copy[idx + _hm_w]) / 6.0
					_heights[idx] = avg

	print("[GreenhollowTerrain] Sungai utama (%d seg) + retakan utara (%d seg) | air=%.2f..%.2f m | jembatan=(%.1f, %.1f) bank=%.2f m | monoton=%s" % [
		_river_samples.size(), _river_north_samples.size(), 0.0, _river_samples[_river_samples.size() - 1]["wy"],
		_bridge_local.x, _bridge_local.y, _bridge_bank_y, str(monotonic_ok)
	])
	return monotonic_ok


func _rasterize_river_distance(samples: Array, search_pad: float) -> void:
	for i in samples.size() - 1:
		var sa: Dictionary = samples[i]
		var sb: Dictionary = samples[i + 1]
		var a: Vector2 = sa["pos"]
		var b: Vector2 = sb["pos"]
		var ab := b - a
		var ab_len2 := maxf(ab.length_squared(), 1e-6)
		var rmax := maxf(float(sa["hw"]), float(sb["hw"])) + search_pad

		var x0 := clampi(int(floor((minf(a.x, b.x) - rmax + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
		var x1 := clampi(int(ceil((maxf(a.x, b.x) + rmax + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
		var z0 := clampi(int(floor((minf(a.y, b.y) - rmax + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)
		var z1 := clampi(int(ceil((maxf(a.y, b.y) + rmax + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)

		for gz in range(z0, z1 + 1):
			var lz := -Cfg.TOTAL_H * 0.5 + float(gz) * Cfg.HEIGHTMAP_STEP
			var row := gz * _hm_w
			for gx in range(x0, x1 + 1):
				var lx := -Cfg.TOTAL_W * 0.5 + float(gx) * Cfg.HEIGHTMAP_STEP
				var p := Vector2(lx, lz)
				var t := clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
				var proj := a + ab * t
				var dist := p.distance_to(proj)
				var idx := row + gx
				if dist < _river_dist[idx]:
					_river_dist[idx] = dist
					_river_hw[idx] = lerpf(float(sa["hw"]), float(sb["hw"]), t)
					_river_wy[idx] = lerpf(float(sa["wy"]), float(sb["wy"]), t)
					_river_s[idx] = lerpf(float(sa["s"]), float(sb["s"]), t)


func _flatten_bridge_approaches() -> void:
	# Ratakan kedua ujung jembatan di (850, 913) tanpa membuat model jembatannya.
	# Arah menyeberang jembatan mengikuti normal sungai di titik jembatan.
	var best_s: Dictionary = _river_samples[0]
	var best_d := 1e9
	for s_info in _river_samples:
		var d := (s_info["pos"] as Vector2).distance_to(_bridge_local)
		if d < best_d:
			best_d = d
			best_s = s_info

	var b_pos: Vector2 = best_s["pos"]
	var b_tan: Vector2 = best_s["tan"]
	var b_nrm: Vector2 = best_s["nrm"]
	var b_hw: float = best_s["hw"]

	const SEARCH_R := 54.0
	var x0 := clampi(int(floor((b_pos.x - SEARCH_R + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
	var x1 := clampi(int(ceil((b_pos.x + SEARCH_R + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
	var z0 := clampi(int(floor((b_pos.y - SEARCH_R + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)
	var z1 := clampi(int(ceil((b_pos.y + SEARCH_R + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)

	for gz in range(z0, z1 + 1):
		var lz := -Cfg.TOTAL_H * 0.5 + float(gz) * Cfg.HEIGHTMAP_STEP
		var row := gz * _hm_w
		for gx in range(x0, x1 + 1):
			var lx := -Cfg.TOTAL_W * 0.5 + float(gx) * Cfg.HEIGHTMAP_STEP
			var rel := Vector2(lx, lz) - b_pos
			var along_n := absf(rel.dot(b_nrm)) # Jarak tegak lurus sungai
			var along_t := absf(rel.dot(b_tan)) # Lebar koridor jembatan

			# Biarkan air sungai di tengah tetap terbuka (<= hw); mulai ratakan dari bibir air ke darat tanpa ridge!
			if along_n < b_hw or along_n > b_hw + 44.0 or along_t > 16.0:
				continue
			var wn_in := smoothstep(b_hw, b_hw + 2.8, along_n)
			var wn_out := 1.0 - smoothstep(b_hw + 12.0, b_hw + 44.0, along_n)
			var wt := 1.0 - smoothstep(5.5, 16.0, along_t)
			var w := wn_in * wn_out * wt
			_heights[row + gx] = lerpf(_heights[row + gx], _bridge_bank_y, w)


# ==============================================================================
# 6. TAPAK RATA KOTA ELDERBROOK
# ==============================================================================

func _apply_city_plateau(city_pos: Vector3) -> void:
	var cx := city_pos.x
	var cz := city_pos.z
	var hx := Cfg.CITY_FLAT_HALF_X
	var hz := Cfg.CITY_FLAT_HALF_Z
	var tr := Cfg.CITY_TRANSITION_M

	var x0 := clampi(int(floor((cx - hx - tr + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
	var x1 := clampi(int(ceil((cx + hx + tr + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
	var z0 := clampi(int(floor((cz - hz - tr + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)
	var z1 := clampi(int(ceil((cz + hz + tr + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)

	for gz in range(z0, z1 + 1):
		var lz := -Cfg.TOTAL_H * 0.5 + float(gz) * Cfg.HEIGHTMAP_STEP
		var dz := maxf(0.0, absf(lz - cz) - hz)
		var row := gz * _hm_w
		for gx in range(x0, x1 + 1):
			var lx := -Cfg.TOTAL_W * 0.5 + float(gx) * Cfg.HEIGHTMAP_STEP
			var dx := maxf(0.0, absf(lx - cx) - hx)
			var dist := sqrt(dx * dx + dz * dz)
			if dist >= tr:
				continue
			var w := 1.0 - smoothstep(0.0, tr, dist)
			_heights[row + gx] = lerpf(_heights[row + gx], city_pos.y, w)


# ==============================================================================
# 7. TAHAP 4: JALAN TANAH (TERSAMBUNG GERBANG) & SPLATMAP RGBA
# ==============================================================================

func _init_splatmap() -> void:
	var cnt := _hm_w * _hm_h
	_splat_r.resize(cnt); _splat_r.fill(0.0)
	_splat_g.resize(cnt); _splat_g.fill(0.0)
	_splat_b.resize(cnt); _splat_b.fill(0.0)
	_splat_a.resize(cnt); _splat_a.fill(0.0)
	_splat_w = int(round(Cfg.TOTAL_W / Cfg.HEIGHTMAP_STEP)) * Cfg.SPLAT_SCALE
	_splat_h = int(round(Cfg.TOTAL_H / Cfg.HEIGHTMAP_STEP)) * Cfg.SPLAT_SCALE
	_splat_r_hi.resize(_splat_w * _splat_h)
	_splat_r_hi.fill(0.0)


func _apply_stage4_roads() -> void:
	_road_polylines.clear()
	var city_p := Cfg.get_city_local_pos()
	var city_v2 := Vector2(city_p.x, city_p.z)

	for rd in Cfg.ROADS_SPEC:
		var ctrl := PackedVector2Array()
		var gate_name: String = rd["gate"]
		var has_gate := not gate_name.is_empty() and Cfg.CITY_GATES_LOCAL.has(gate_name)

		if has_gate:
			# Sambungkan ujung jalan kota TEPAT & 100% SEGARIS dengan RoadsBuilder.gd!
			var gate_rel: Vector2 = Cfg.CITY_GATES_LOCAL[gate_name]
			ctrl.append(city_v2 + gate_rel)
			for rel_pt in rd["gate_exit_rel"]:
				ctrl.append(city_v2 + (rel_pt as Vector2))

		for sp_pt in rd["pts"]:
			var lp := Cfg.spec2400_to_local(sp_pt)
			if ctrl.size() == 0 or ctrl[ctrl.size() - 1].distance_to(lp) > 6.0:
				ctrl.append(lp)

		var dense := _resample_catmull_rom(ctrl, 1.5)
		var width_m: float = float(rd["width_m"])
		var gate_w: float = float(rd["gate_w"])
		_road_polylines.append({"name": rd["name"], "width": width_m, "pts": dense})

		# 1. Sample elevasi centerline jalan & haluskan 1D agar mengikuti kontur mulus tanpa anak tangga
		var n := dense.size()
		var road_y := PackedFloat32Array()
		road_y.resize(n)
		for i in n:
			var pt := dense[i]
			# Tepat di atas saluran jembatan, pakai tinggi pijakan jembatan agar smoothing tidak tertarik ke dasar sungai!
			if pt.distance_to(_bridge_local) < 12.0:
				road_y[i] = _bridge_bank_y
			else:
				road_y[i] = _sample_h_bilinear(pt.x, pt.y)

		# Smooth 5 pass (window +-7 sample = +-10,5 m), kunci titik kota & jembatan
		for _pass in 5:
			var tmp := road_y.duplicate()
			for i in range(1, n - 1):
				var acc := 0.0
				var cnt_w := 0.0
				for k in range(-7, 8):
					var j := clampi(i + k, 0, n - 1)
					var w_k := 1.0 - absf(float(k)) / 8.5
					acc += tmp[j] * w_k
					cnt_w += w_k
				road_y[i] = acc / cnt_w
				if absf(dense[i].x - city_p.x) < Cfg.CITY_FLAT_HALF_X and absf(dense[i].y - city_p.z) < Cfg.CITY_FLAT_HALF_Z:
					road_y[i] = Cfg.CITY_Y
				elif dense[i].distance_to(_bridge_local) < 16.0:
					road_y[i] = _bridge_bank_y

		# 2. Ratakan kontur melintang jalan + lukis splatmap kanal R (tanah jalan)
		var cum := PackedFloat32Array()
		cum.resize(n)
		cum[0] = 0.0
		for i in range(1, n):
			cum[i] = cum[i - 1] + dense[i].distance_to(dense[i - 1])

		for i in n - 1:
			var a := dense[i]
			var b := dense[i + 1]
			var ab := b - a
			var ab_len2 := maxf(ab.length_squared(), 1e-6)
			var grade_r := width_m * 0.5 + 6.5

			var x0 := clampi(int(floor((minf(a.x, b.x) - grade_r + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
			var x1 := clampi(int(ceil((maxf(a.x, b.x) + grade_r + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
			var z0 := clampi(int(floor((minf(a.y, b.y) - grade_r + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)
			var z1 := clampi(int(ceil((maxf(a.y, b.y) + grade_r + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)

			for gz in range(z0, z1 + 1):
				var lz := -Cfg.TOTAL_H * 0.5 + float(gz) * Cfg.HEIGHTMAP_STEP
				var row := gz * _hm_w
				for gx in range(x0, x1 + 1):
					var lx := -Cfg.TOTAL_W * 0.5 + float(gx) * Cfg.HEIGHTMAP_STEP
					var idx := row + gx
					if _sdf[idx] <= 1.0:
						continue
					# Jangan timbun/cat dasar sungai utama pada jembatan (850,913);
					# di penyeberangan dangkal hulu Aldmere (s > 720 m), jalan boleh lewat air dangkal
					var in_deep_river := _river_dist[idx] < (_river_hw[idx] + 1.0) and _river_s[idx] < 720.0
					if in_deep_river:
						continue

					var p := Vector2(lx, lz)
					var t := clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
					var proj := a + ab * t
					var dist := p.distance_to(proj)
					if dist >= grade_r:
						continue

					var d_along := lerpf(cum[i], cum[i + 1], t)
					var w_eff := width_m
					if has_gate and d_along < 26.0:
						w_eff = lerpf(gate_w, width_m, smoothstep(0.0, 26.0, d_along))
					var hw := w_eff * 0.5

					# Perataan melintang jalan (memudar mulus di ujung jalan agar tidak ada tangga di ujung road!)
					var in_city := absf(lx - city_p.x) < Cfg.CITY_FLAT_HALF_X and absf(lz - city_p.z) < Cfg.CITY_FLAT_HALF_Z
					var in_bridge_gap := p.distance_to(_bridge_local) < 10.5
					if not in_city and not in_bridge_gap:
						var end_taper := smoothstep(0.0, 18.0, cum[n - 1] - d_along)
						var w_grade := (1.0 - smoothstep(hw + 0.6, hw + 6.0, dist)) * end_taper
						var ry := lerpf(road_y[i], road_y[i + 1], t)
						_heights[idx] = lerpf(_heights[idx], ry, w_grade * 0.88)

					# Cat splatmap jalan tanah (1 m/px untuk preview)
					# Mulai memudar halus di dalam gerbang (0..12 m) agar menyatu mulus di bawah Roads.tscn!
					var gate_fade := smoothstep(0.0, 10.0, d_along) if has_gate else 1.0
					var paint := (1.0 - smoothstep(maxf(hw - 0.35, 0.2), hw + 1.6, dist)) * gate_fade
					if paint > _splat_r[idx]:
						_splat_r[idx] = paint

		# 3. Cat jalan tanah juga ke buffer resolusi tinggi 0,5 m/px (2560 x 2048) agar tepi jalan super tajam!
		var sp_step := Cfg.TOTAL_W / float(_splat_w)
		for i in n - 1:
			var a := dense[i]
			var b := dense[i + 1]
			var ab := b - a
			var ab_len2 := maxf(ab.length_squared(), 1e-6)
			var paint_r := width_m * 0.5 + 2.2

			var sx0 := clampi(int(floor((minf(a.x, b.x) - paint_r + Cfg.TOTAL_W * 0.5) / sp_step)), 0, _splat_w - 1)
			var sx1 := clampi(int(ceil((maxf(a.x, b.x) + paint_r + Cfg.TOTAL_W * 0.5) / sp_step)), 0, _splat_w - 1)
			var sz0 := clampi(int(floor((minf(a.y, b.y) - paint_r + Cfg.TOTAL_H * 0.5) / sp_step)), 0, _splat_h - 1)
			var sz1 := clampi(int(ceil((maxf(a.y, b.y) + paint_r + Cfg.TOTAL_H * 0.5) / sp_step)), 0, _splat_h - 1)

			for sz in range(sz0, sz1 + 1):
				var lz := -Cfg.TOTAL_H * 0.5 + (float(sz) + 0.5) * sp_step
				var gzh := clampi(int(round((lz + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)
				var srow := sz * _splat_w
				var hrow := gzh * _hm_w
				for sx in range(sx0, sx1 + 1):
					var lx := -Cfg.TOTAL_W * 0.5 + (float(sx) + 0.5) * sp_step
					var gxh := clampi(int(round((lx + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
					var hidx := hrow + gxh
					if _sdf[hidx] <= 1.0:
						continue
					if _river_dist[hidx] < (_river_hw[hidx] + 1.0) and _river_s[hidx] < 720.0:
						continue
					var p := Vector2(lx, lz)
					var t := clampf((p - a).dot(ab) / ab_len2, 0.0, 1.0)
					var dist := p.distance_to(a + ab * t)
					if dist >= paint_r:
						continue
					var d_along := lerpf(cum[i], cum[i + 1], t)
					var w_eff := lerpf(gate_w, width_m, smoothstep(0.0, 22.0, d_along)) if (has_gate and d_along < 22.0) else width_m
					var hw := w_eff * 0.5
					var gate_fade := smoothstep(0.0, 10.0, d_along) if has_gate else 1.0
					var pv := (1.0 - smoothstep(maxf(hw - 0.35, 0.2), hw + 1.45, dist)) * gate_fade
					var sidx := srow + sx
					if pv > _splat_r_hi[sidx]:
						_splat_r_hi[sidx] = pv


func _paint_splatmap_biomes() -> void:
	var cave_mound := Cfg.spec2400_to_local(Vector2(1740.0, 1152.0))
	var cave_basin := Cfg.spec2400_to_local(Cfg.CAVE_BASIN_SPEC)

	var n_bio := FastNoiseLite.new()
	n_bio.seed = 6151
	n_bio.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_bio.frequency = 0.015
	n_bio.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_bio.fractal_octaves = 3

	for gz in _hm_h:
		var lz := -Cfg.TOTAL_H * 0.5 + float(gz) * Cfg.HEIGHTMAP_STEP
		var row := gz * _hm_w
		for gx in _hm_w:
			var lx := -Cfg.TOTAL_W * 0.5 + float(gx) * Cfg.HEIGHTMAP_STEP
			var idx := row + gx
			var d := _sdf[idx]
			var h := _heights[idx]
			var nv := n_bio.get_noise_2d(lx, lz)
			var p := Vector2(lx, lz)

			# Kanal G: Pasir krem di pantai barat/SW/teluk utara, gundukan pasir, dasar laut dangkal, & tepian sungai bawah
			var sand := _sandy_w[idx] * smoothstep(-3.0, 0.5, d)
			if h < 0.8:
				sand = maxf(sand, smoothstep(0.8, -0.8, h) * 0.85)
			# Tepian berpasir halus di sekitar muara sungai & dasar sungai
			if _river_dist[idx] < _river_hw[idx] + 2.6:
				var r_sand := (1.0 - smoothstep(_river_hw[idx] - 0.5, _river_hw[idx] + 2.6, _river_dist[idx]))
				sand = maxf(sand, r_sand * 0.72)
			_splat_g[idx] = clampf(sand, 0.0, 1.0)

			# Kanal B: Batu di gundukan gua (selain lantai cekungan & jalan) + pinggiran tebing selatan curam
			var rock := 0.0
			var dist_cm := p.distance_to(cave_mound)
			if dist_cm < 78.0:
				var r_cave := 1.0 - smoothstep(28.0, 74.0 + nv * 16.0, dist_cm)
				var h_cave := smoothstep(12.2, 16.5, h)
				rock = maxf(rock, clampf(r_cave * (0.45 + 0.55 * h_cave), 0.0, 0.92))
			# Cekungan selatan gua diberi sedikit tanah padat agar jalur masuk gua terlihat alami
			var dist_cb := p.distance_to(cave_basin)
			if dist_cb < 20.0:
				var cb_dirt := (1.0 - smoothstep(8.0, 20.0, dist_cb)) * 0.75
				_splat_r[idx] = maxf(_splat_r[idx], cb_dirt)
				rock *= smoothstep(9.0, 19.0, dist_cb)

			# Tebing pantai selatan/tenggara sedikit tambahan rock mask di bibir tebing
			if _cliff_s_w[idx] > 0.2 and d > -1.0 and d < 14.0:
				rock = maxf(rock, _cliff_s_w[idx] * (1.0 - smoothstep(6.0, 14.0, d)) * 0.85)
			_splat_b[idx] = clampf(rock, 0.0, 1.0)

			# Kanal A: Gradasi halus warna perbatasan menuju Aldmere HANYA di tepi timur laut Greenhollow
			var ald := clampf(_ald_weight[idx] * 1.45, 0.0, 0.85)
			_splat_a[idx] = ald


func _save_splatmap() -> void:
	# Simpan splatmap resolusi tinggi 2560 x 2048 (0,5 m/px):
	# R (jalan tanah) diambil langsung dari _splat_r_hi + bercak cekungan gua,
	# G/B/A di-upsample bilinear halus dari grid 1 m/px!
	var sw := _splat_w
	var sh := _splat_h
	var bytes := PackedByteArray()
	bytes.resize(sw * sh * 4)

	var sx_scale := float(_hm_w - 1) / float(sw - 1)
	var sy_scale := float(_hm_h - 1) / float(sh - 1)

	for sy in sh:
		var fy := float(sy) * sy_scale
		var y0 := int(floor(fy))
		var y1 := mini(y0 + 1, _hm_h - 1)
		var ty := fy - float(y0)
		var r0 := y0 * _hm_w
		var r1 := y1 * _hm_w
		var srow := sy * sw
		for sx in sw:
			var fx := float(sx) * sx_scale
			var x0 := int(floor(fx))
			var x1 := mini(x0 + 1, _hm_w - 1)
			var tx := fx - float(x0)

			var i00 := r0 + x0; var i10 := r0 + x1
			var i01 := r1 + x0; var i11 := r1 + x1
			var w00 := (1.0 - tx) * (1.0 - ty)
			var w10 := tx * (1.0 - ty)
			var w01 := (1.0 - tx) * ty
			var w11 := tx * ty

			var sidx := srow + sx
			# Gabungkan jalan tajam 0,5 m/px dengan tanah cekungan gua dari _splat_r
			var r_lo := _splat_r[i00] * w00 + _splat_r[i10] * w10 + _splat_r[i01] * w01 + _splat_r[i11] * w11
			var r_val := maxf(_splat_r_hi[sidx], r_lo * 0.72)
			var g_val := _splat_g[i00] * w00 + _splat_g[i10] * w10 + _splat_g[i01] * w01 + _splat_g[i11] * w11
			var b_val := _splat_b[i00] * w00 + _splat_b[i10] * w10 + _splat_b[i01] * w01 + _splat_b[i11] * w11
			var a_val := _splat_a[i00] * w00 + _splat_a[i10] * w10 + _splat_a[i01] * w01 + _splat_a[i11] * w11

			bytes[sidx * 4] = clampi(int(r_val * 255.0 + 0.5), 0, 255)
			bytes[sidx * 4 + 1] = clampi(int(g_val * 255.0 + 0.5), 0, 255)
			bytes[sidx * 4 + 2] = clampi(int(b_val * 255.0 + 0.5), 0, 255)
			bytes[sidx * 4 + 3] = clampi(int(a_val * 255.0 + 0.5), 0, 255)

	var img := Image.create_from_data(sw, sh, false, Image.FORMAT_RGBA8, bytes)
	img.save_png(ProjectSettings.globalize_path(Cfg.SPLATMAP_PATH))


func _save_water_depth_map() -> void:
	# Simpan peta kedalaman laut 640 x 512 (R = depth / 6 m) untuk shader busa pantai & toska dangkal
	var dw := 640
	var dh := 512
	var bytes := PackedByteArray()
	bytes.resize(dw * dh)
	for y in dh:
		var gz := clampi(int(round(float(y) / float(dh - 1) * float(_hm_h - 1))), 0, _hm_h - 1)
		var row_hm := gz * _hm_w
		var row_d := y * dw
		for x in dw:
			var gx := clampi(int(round(float(x) / float(dw - 1) * float(_hm_w - 1))), 0, _hm_w - 1)
			var depth01 := clampf((Cfg.SEA_LEVEL_Y - _heights[row_hm + gx]) / absf(Cfg.SEABED_Y), 0.0, 1.0)
			bytes[row_d + x] = clampi(int(depth01 * 255.0 + 0.5), 0, 255)
	var img := Image.create_from_data(dw, dh, false, Image.FORMAT_L8, bytes)
	img.save_png(ProjectSettings.globalize_path(Cfg.WATER_DEPTH_PATH))


# ==============================================================================
# 8. MESH AIR SUNGAI 3D (RIBBON TURUN MONOTON 9 m -> 0 m)
# ==============================================================================

func _build_river_water_mesh(river_mat: Material) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()

	# 1. Sungai Utama (muara barat -> batas hulu NE di dalam mask putih)
	var main_pts: Array = []
	for s_info in _river_samples:
		if float(s_info["s"]) >= 6.0:
			main_pts.append(s_info)
	_append_river_ribbon(main_pts, 2.0, verts, norms, uvs, indices)

	# 2. Cabang Retakan Air Utara (pertemuan sungai -> batas utara Bukit Utara)
	if _river_north_samples.size() >= 2:
		_append_river_ribbon(_river_north_samples, 1.4, verts, norms, uvs, indices)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, river_mat)
	ResourceSaver.save(mesh, Cfg.RIVER_MESH_PATH, ResourceSaver.FLAG_COMPRESS)
	return ResourceLoader.load(Cfg.RIVER_MESH_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh


func _append_river_ribbon(pts_list: Array, bank_overlap: float,
		verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, indices: PackedInt32Array) -> void:
	const COLS := 7
	var rows := pts_list.size()
	if rows < 2:
		return
	var base_v := verts.size()
	for r in rows:
		var info: Dictionary = pts_list[r]
		var pos: Vector2 = info["pos"]
		var nrm: Vector2 = info["nrm"]
		var hw: float = float(info["hw"]) + bank_overlap
		var y_surf := maxf(float(info["wy"]), 0.03)
		var s_val: float = float(info["s"])

		for c in COLS:
			var u := float(c) / float(COLS - 1)
			var lat := (u * 2.0 - 1.0) * hw
			var wp := pos + nrm * lat
			verts.append(Vector3(wp.x, y_surf, wp.y))
			norms.append(Vector3.UP)
			uvs.append(Vector2(u, s_val))

	for r in rows - 1:
		var r0 := base_v + r * COLS
		var r1 := base_v + (r + 1) * COLS
		for c in COLS - 1:
			var a := r0 + c
			var b := a + 1
			var d := r1 + c
			var e := d + 1
			var p0 := verts[a]
			var p1 := verts[b]
			var p2 := verts[e]
			if (p2 - p0).cross(p1 - p0).y >= 0.0:
				indices.append(a); indices.append(b); indices.append(e)
				indices.append(a); indices.append(e); indices.append(d)
			else:
				indices.append(a); indices.append(e); indices.append(b)
				indices.append(a); indices.append(d); indices.append(e)


func _is_aldmere_world(lx: float, lz: float) -> bool:
	var half_w := Cfg.TOTAL_W * 0.5
	var half_h := Cfg.TOTAL_H * 0.5
	if lx >= -half_w and lx <= half_w and lz >= -half_h and lz <= half_h:
		var gx := clampi(int(round((lx + half_w) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
		var gz := clampi(int(round((lz + half_h) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)
		return _land_type[gz * _hm_w + gx] == LAND_ALDMERE
	# Di luar kanvas terrain: sektor kuadran Timur Laut milik Aldmere -> jangan render laut!
	var u := (lx + Cfg.MAP_W * 0.5) / Cfg.MAP_W
	var v := (lz + Cfg.MAP_H * 0.5) / Cfg.MAP_H
	var north_coast_u := (_ald_north_u_min - 0.004) + maxf(0.0, -v) * 0.62
	var east_coast_v := (_ald_east_v_max + 0.025) - maxf(0.0, u - 1.0) * 0.25
	return u >= north_coast_u and v <= east_coast_v


func _build_ocean_chunks(ocean_mat: Material) -> Array:
	# Bangun bidang laut Y=0 TERPOTONG BERSIH di area Aldmere DAN dibagi menjadi chunk adaptif:
	#   - Zona dekat/pesisir (dalam 5x4 grid 256 m): step 32 m -> frustum-culled per chunk!
	#   - Zona horizon luar (+-2200 m): step 128 m -> super ringan (~2.500 tris total, turun -93% dari 39.962 tris!)
	var out_chunks: Array = []

	# 1. Chunk laut pesisir (grid 256 m di dalam kanvas region)
	const INNER_STEP := 32.0
	var inner_cells := int(round(Cfg.CHUNK_SIZE / INNER_STEP))
	for cz in Cfg.CHUNKS_Z:
		for cx in Cfg.CHUNKS_X:
			var bx0 := -Cfg.TOTAL_W * 0.5 + float(cx) * Cfg.CHUNK_SIZE
			var bz0 := -Cfg.TOTAL_H * 0.5 + float(cz) * Cfg.CHUNK_SIZE
			var cx_c := bx0 + Cfg.CHUNK_SIZE * 0.5
			var cz_c := bz0 + Cfg.CHUNK_SIZE * 0.5
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var uvs := PackedVector2Array()
			var indices := PackedInt32Array()
			for iz in inner_cells:
				var z0 := bz0 + float(iz) * INNER_STEP
				var z1 := z0 + INNER_STEP
				var zm := (z0 + z1) * 0.5
				for ix in inner_cells:
					var x0 := bx0 + float(ix) * INNER_STEP
					var x1 := x0 + INNER_STEP
					var xm := (x0 + x1) * 0.5
					if _is_aldmere_world(xm, zm):
						continue
					var gx := clampi(int(round((xm + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_w - 1)
					var gz := clampi(int(round((zm + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP)), 0, _hm_h - 1)
					if _sdf[gz * _hm_w + gx] > 32.0:
						continue
					var bv := verts.size()
					# Simpan posisi vertex dalam ruang lokal region (node OceanChunk di (0,0,0) atau center-offset)
					# Catatan: greenhollow_water.gdshader membaca VERTEX.xz sebagai koordinat lokal region!
					verts.append(Vector3(x0, Cfg.SEA_LEVEL_Y, z0))
					verts.append(Vector3(x1, Cfg.SEA_LEVEL_Y, z0))
					verts.append(Vector3(x1, Cfg.SEA_LEVEL_Y, z1))
					verts.append(Vector3(x0, Cfg.SEA_LEVEL_Y, z1))
					for _k in 4:
						norms.append(Vector3.UP)
					uvs.append(Vector2((x0 + Cfg.TOTAL_W * 0.5) / Cfg.TOTAL_W, (z0 + Cfg.TOTAL_H * 0.5) / Cfg.TOTAL_H))
					uvs.append(Vector2((x1 + Cfg.TOTAL_W * 0.5) / Cfg.TOTAL_W, (z0 + Cfg.TOTAL_H * 0.5) / Cfg.TOTAL_H))
					uvs.append(Vector2((x1 + Cfg.TOTAL_W * 0.5) / Cfg.TOTAL_W, (z1 + Cfg.TOTAL_H * 0.5) / Cfg.TOTAL_H))
					uvs.append(Vector2((x0 + Cfg.TOTAL_W * 0.5) / Cfg.TOTAL_W, (z1 + Cfg.TOTAL_H * 0.5) / Cfg.TOTAL_H))
					indices.append(bv); indices.append(bv + 1); indices.append(bv + 2)
					indices.append(bv); indices.append(bv + 2); indices.append(bv + 3)
			if indices.is_empty():
				continue
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			arrays[Mesh.ARRAY_TEX_UV] = uvs
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			mesh.surface_set_material(0, ocean_mat)
			var p := Cfg.CHUNKS_DIR + "ocean_in_%d_%d.res" % [cx, cz]
			ResourceSaver.save(mesh, p, ResourceSaver.FLAG_COMPRESS)
			out_chunks.append({
				"name": "Ocean_%d_%d" % [cx, cz],
				"mesh": ResourceLoader.load(p, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh,
				"center": Vector2(cx_c, cz_c),
			})

	# 2. Cincin laut horizon luar (4 kuadran kasar step 128 m hingga +-2200 m agar laut selalu sampai horizon!)
	const EXT_X := 2240.0
	const EXT_Z := 1920.0
	const OUTER_STEP := 128.0
	var nx := int(round((EXT_X * 2.0) / OUTER_STEP))
	var nz := int(round((EXT_Z * 2.0) / OUTER_STEP))
	var hw := Cfg.TOTAL_W * 0.5
	var hh := Cfg.TOTAL_H * 0.5
	var verts_o := PackedVector3Array()
	var norms_o := PackedVector3Array()
	var uvs_o := PackedVector2Array()
	var indices_o := PackedInt32Array()
	for iz in nz:
		var z0 := -EXT_Z + float(iz) * OUTER_STEP
		var z1 := z0 + OUTER_STEP
		var zm := (z0 + z1) * 0.5
		for ix in nx:
			var x0 := -EXT_X + float(ix) * OUTER_STEP
			var x1 := x0 + OUTER_STEP
			var xm := (x0 + x1) * 0.5
			# Lewati area dalam kanvas region (sudah ditangani chunk pesisir)
			if absf(xm) < hw and absf(zm) < hh:
				continue
			if _is_aldmere_world(xm, zm):
				continue
			var bv := verts_o.size()
			verts_o.append(Vector3(x0, Cfg.SEA_LEVEL_Y, z0))
			verts_o.append(Vector3(x1, Cfg.SEA_LEVEL_Y, z0))
			verts_o.append(Vector3(x1, Cfg.SEA_LEVEL_Y, z1))
			verts_o.append(Vector3(x0, Cfg.SEA_LEVEL_Y, z1))
			for _k in 4:
				norms_o.append(Vector3.UP)
			uvs_o.append(Vector2(0.0, 0.0)); uvs_o.append(Vector2(1.0, 0.0))
			uvs_o.append(Vector2(1.0, 1.0)); uvs_o.append(Vector2(0.0, 1.0))
			indices_o.append(bv); indices_o.append(bv + 1); indices_o.append(bv + 2)
			indices_o.append(bv); indices_o.append(bv + 2); indices_o.append(bv + 3)
	if not indices_o.is_empty():
		var arrays_o := []
		arrays_o.resize(Mesh.ARRAY_MAX)
		arrays_o[Mesh.ARRAY_VERTEX] = verts_o
		arrays_o[Mesh.ARRAY_NORMAL] = norms_o
		arrays_o[Mesh.ARRAY_TEX_UV] = uvs_o
		arrays_o[Mesh.ARRAY_INDEX] = indices_o
		var mesh_o := ArrayMesh.new()
		mesh_o.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_o)
		mesh_o.surface_set_material(0, ocean_mat)
		var po := Cfg.CHUNKS_DIR + "ocean_horizon.res"
		ResourceSaver.save(mesh_o, po, ResourceSaver.FLAG_COMPRESS)
		out_chunks.append({
			"name": "OceanHorizon",
			"mesh": ResourceLoader.load(po, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh,
			"center": Vector2.ZERO,
		})

	return out_chunks


# ==============================================================================
# 9. SIMPAN HEIGHTMAP EXR, DEBUG MASK & MATERIAL
# ==============================================================================

func _save_heightmap_exr() -> void:
	var img := Image.create_from_data(_hm_w, _hm_h, false, Image.FORMAT_RF, _heights.to_byte_array())
	var err := img.save_exr(ProjectSettings.globalize_path(Cfg.HEIGHTMAP_EXR_PATH), true)
	if err != OK:
		push_error("[GreenhollowTerrain] Gagal simpan EXR (%d)" % err)


func _save_land_mask_debug() -> void:
	var bytes := PackedByteArray()
	bytes.resize(_hm_w * _hm_h * 3)
	for i in _hm_w * _hm_h:
		var t := _land_type[i]
		if t == LAND_OCEAN:
			bytes[i * 3] = 28; bytes[i * 3 + 1] = 68; bytes[i * 3 + 2] = 115
		elif t == LAND_GREENHOLLOW:
			bytes[i * 3] = 105; bytes[i * 3 + 1] = 158; bytes[i * 3 + 2] = 84
		else:
			bytes[i * 3] = 210; bytes[i * 3 + 1] = 186; bytes[i * 3 + 2] = 96
	var img := Image.create_from_data(_hm_w, _hm_h, false, Image.FORMAT_RGB8, bytes)
	img.save_png(ProjectSettings.globalize_path(Cfg.LAND_MASK_OUT_PATH))


func _load_tex_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var t := ResourceLoader.load(res_path, "", ResourceLoader.CACHE_MODE_REPLACE) as Texture2D
		if t != null:
			return t
	var abs_p := ProjectSettings.globalize_path(res_path)
	var img := Image.load_from_file(abs_p)
	if img != null and not img.is_empty():
		return ImageTexture.create_from_image(img)
	return null


func _create_terrain_material(stage: int) -> Material:
	if stage < 4:
		var shader := load(Cfg.GREYBOX_SHADER_PATH) as Shader
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("chunk_size", Cfg.CHUNK_SIZE)
		mat.set_shader_parameter("contour_step", 2.0)
		mat.set_shader_parameter("show_chunk_grid", true)
		mat.set_shader_parameter("show_contours", true)
		ResourceSaver.save(mat, Cfg.GREYBOX_MAT_PATH)
		return ResourceLoader.load(Cfg.GREYBOX_MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Material

	# Tulis .tres dengan ext_resource path bersih agar tidak meng-inline ImageTexture besar saat headless
	var lines := PackedStringArray([
		'[gd_resource type="ShaderMaterial" format=3]',
		'',
		'[ext_resource type="Shader" path="%s" id="1_sh"]' % Cfg.TERRAIN_SHADER_PATH,
		'[ext_resource type="Texture2D" path="%s" id="2_splat"]' % Cfg.SPLATMAP_PATH,
		'[ext_resource type="Texture2D" path="%sterrain_noise_lut.png" id="3_lut"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_grass_albedo.png" id="4_ga"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_grass_normal.png" id="5_gn"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_grass_hr.png" id="6_gh"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_dirt_albedo.png" id="7_da"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_dirt_normal.png" id="8_dn"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_dirt_hr.png" id="9_dh"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_sand_albedo.png" id="10_sa"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_sand_normal.png" id="11_sn"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_sand_hr.png" id="12_sh"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_rock_albedo.png" id="13_ra"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_rock_normal.png" id="14_rn"]' % Cfg.TEX_DIR,
		'[ext_resource type="Texture2D" path="%sterrain_rock_hr.png" id="15_rh"]' % Cfg.TEX_DIR,
		'',
		'[resource]',
		'render_priority = 0',
		'shader = ExtResource("1_sh")',
		'shader_parameter/splat_tex = ExtResource("2_splat")',
		'shader_parameter/noise_lut = ExtResource("3_lut")',
		'shader_parameter/grass_albedo = ExtResource("4_ga")',
		'shader_parameter/grass_normal = ExtResource("5_gn")',
		'shader_parameter/grass_hr = ExtResource("6_gh")',
		'shader_parameter/dirt_albedo = ExtResource("7_da")',
		'shader_parameter/dirt_normal = ExtResource("8_dn")',
		'shader_parameter/dirt_hr = ExtResource("9_dh")',
		'shader_parameter/sand_albedo = ExtResource("10_sa")',
		'shader_parameter/sand_normal = ExtResource("11_sn")',
		'shader_parameter/sand_hr = ExtResource("12_sh")',
		'shader_parameter/rock_albedo = ExtResource("13_ra")',
		'shader_parameter/rock_normal = ExtResource("14_rn")',
		'shader_parameter/rock_hr = ExtResource("15_rh")',
		'shader_parameter/grass_tile_m = 4.6',
		'shader_parameter/dirt_tile_m = 4.6',
		'shader_parameter/sand_tile_m = 5.0',
		'shader_parameter/rock_tile_m = 5.4',
		'shader_parameter/rock_slope_start = 0.81',
		'shader_parameter/rock_slope_full = 0.71',
		'shader_parameter/normal_strength = 1.05',
		'shader_parameter/ao_strength = 0.5',
		'shader_parameter/blend_depth = 0.16',
	])
	var f := FileAccess.open(ProjectSettings.globalize_path(Cfg.TERRAIN_MAT_PATH), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	return ResourceLoader.load(Cfg.TERRAIN_MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Material


func _create_terrain_far_material(stage: int) -> Material:
	if stage < 4:
		return ResourceLoader.load(Cfg.GREYBOX_MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Material
	var lines := PackedStringArray([
		'[gd_resource type="ShaderMaterial" format=3]',
		'',
		'[ext_resource type="Shader" path="%s" id="1_fsh"]' % Cfg.TERRAIN_FAR_SHADER_PATH,
		'[ext_resource type="Texture2D" path="%s" id="2_splat"]' % Cfg.SPLATMAP_PATH,
		'[ext_resource type="Texture2D" path="%sterrain_noise_lut.png" id="3_lut"]' % Cfg.TEX_DIR,
		'',
		'[resource]',
		'render_priority = 0',
		'shader = ExtResource("1_fsh")',
		'shader_parameter/splat_tex = ExtResource("2_splat")',
		'shader_parameter/noise_lut = ExtResource("3_lut")',
		'shader_parameter/rock_slope_start = 0.81',
		'shader_parameter/rock_slope_full = 0.71',
		'shader_parameter/ao_strength = 0.5',
	])
	var f := FileAccess.open(ProjectSettings.globalize_path(Cfg.TERRAIN_FAR_MAT_PATH), FileAccess.WRITE)
	f.store_string("\n".join(lines) + "\n")
	f.close()
	return ResourceLoader.load(Cfg.TERRAIN_FAR_MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Material


func _create_water_material(is_river: bool, stage: int) -> Material:
	if stage < 4 and not is_river:
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.14, 0.42, 0.56, 0.78)
		m.roughness = 0.22
		ResourceSaver.save(m, Cfg.OCEAN_MAT_PATH)
		return ResourceLoader.load(Cfg.OCEAN_MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Material

	var ox := -Cfg.TOTAL_W * 0.5
	var oz := -Cfg.TOTAL_H * 0.5
	if not is_river:
		var lines := PackedStringArray([
			'[gd_resource type="ShaderMaterial" format=3]',
			'',
			'[ext_resource type="Shader" path="%s" id="1_wsh"]' % Cfg.WATER_SHADER_PATH,
			'[ext_resource type="Texture2D" path="%s" id="2_dep"]' % Cfg.WATER_DEPTH_PATH,
			'[ext_resource type="Texture2D" path="%sterrain_noise_lut.png" id="3_lut"]' % Cfg.TEX_DIR,
			'',
			'[resource]',
			'render_priority = 0',
			'shader = ExtResource("1_wsh")',
			'shader_parameter/is_river = false',
			'shader_parameter/depth_tex = ExtResource("2_dep")',
			'shader_parameter/noise_lut = ExtResource("3_lut")',
			'shader_parameter/region_origin_xz = Vector2(%.1f, %.1f)' % [ox, oz],
			'shader_parameter/region_size_xz = Vector2(%.1f, %.1f)' % [Cfg.TOTAL_W, Cfg.TOTAL_H],
			'shader_parameter/shallow_col = Color(0.28, 0.62, 0.68, 1)',
			'shader_parameter/deep_col = Color(0.11, 0.3, 0.42, 1)',
			'shader_parameter/foam_col = Color(0.9, 0.95, 0.96, 1)',
			'shader_parameter/water_alpha = 0.88',
			'shader_parameter/flow_speed = 0.35',
		])
		var f := FileAccess.open(ProjectSettings.globalize_path(Cfg.OCEAN_MAT_PATH), FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		return ResourceLoader.load(Cfg.OCEAN_MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Material
	else:
		var lines := PackedStringArray([
			'[gd_resource type="ShaderMaterial" format=3]',
			'',
			'[ext_resource type="Shader" path="%s" id="1_wsh"]' % Cfg.WATER_SHADER_PATH,
			'[ext_resource type="Texture2D" path="%sterrain_noise_lut.png" id="2_lut"]' % Cfg.TEX_DIR,
			'',
			'[resource]',
			'render_priority = 0',
			'shader = ExtResource("1_wsh")',
			'shader_parameter/is_river = true',
			'shader_parameter/noise_lut = ExtResource("2_lut")',
			'shader_parameter/region_origin_xz = Vector2(%.1f, %.1f)' % [ox, oz],
			'shader_parameter/region_size_xz = Vector2(%.1f, %.1f)' % [Cfg.TOTAL_W, Cfg.TOTAL_H],
			'shader_parameter/shallow_col = Color(0.36, 0.7, 0.76, 1)',
			'shader_parameter/deep_col = Color(0.19, 0.48, 0.6, 1)',
			'shader_parameter/foam_col = Color(0.9, 0.95, 0.96, 1)',
			'shader_parameter/water_alpha = 0.86',
			'shader_parameter/flow_speed = 0.42',
		])
		var f := FileAccess.open(ProjectSettings.globalize_path(Cfg.RIVER_MAT_PATH), FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
		return ResourceLoader.load(Cfg.RIVER_MAT_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Material


# ==============================================================================
# 10. AUTO-CHUNKING 256 m (ArrayMesh + HeightMapShape3D, 0 SEAM) & SCENE
# ==============================================================================

func _sample_h_clamped(gx: int, gz: int) -> float:
	return _heights[clampi(gz, 0, _hm_h - 1) * _hm_w + clampi(gx, 0, _hm_w - 1)]


func _sample_h_bilinear(lx: float, lz: float) -> float:
	var fx := clampf((lx + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP, 0.0, float(_hm_w - 1))
	var fz := clampf((lz + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP, 0.0, float(_hm_h - 1))
	var x0 := int(floor(fx))
	var z0 := int(floor(fz))
	var x1 := mini(x0 + 1, _hm_w - 1)
	var z1 := mini(z0 + 1, _hm_h - 1)
	var tx := fx - float(x0)
	var tz := fz - float(z0)
	var h00 := _heights[z0 * _hm_w + x0]
	var h10 := _heights[z0 * _hm_w + x1]
	var h01 := _heights[z1 * _hm_w + x0]
	var h11 := _heights[z1 * _hm_w + x1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func _sample_normal_global(gx: int, gz: int) -> Vector3:
	var hL := _sample_h_clamped(gx - 1, gz)
	var hR := _sample_h_clamped(gx + 1, gz)
	var hU := _sample_h_clamped(gx, gz - 1)
	var hD := _sample_h_clamped(gx, gz + 1)
	return Vector3(hL - hR, 2.0 * Cfg.HEIGHTMAP_STEP, hU - hD).normalized()


func _build_chunk_lod_mesh(cx: int, cz: int, lod_step: float, skirt_depth: float, suffix: String, mat: Material, build_hmap: bool) -> Dictionary:
	var step_idx := maxi(1, int(round(lod_step / Cfg.HEIGHTMAP_STEP)))
	var cells_per_chunk := int(round(Cfg.CHUNK_SIZE / lod_step))
	var pts := cells_per_chunk + 1
	var half := Cfg.CHUNK_SIZE * 0.5

	var gx0 := int(round(float(cx) * Cfg.CHUNK_SIZE / Cfg.HEIGHTMAP_STEP))
	var gz0 := int(round(float(cz) * Cfg.CHUNK_SIZE / Cfg.HEIGHTMAP_STEP))
	var chunk_origin := Vector2(
		-Cfg.TOTAL_W * 0.5 + (float(cx) + 0.5) * Cfg.CHUNK_SIZE,
		-Cfg.TOTAL_H * 0.5 + (float(cz) + 0.5) * Cfg.CHUNK_SIZE
	)
	var city_p := Cfg.get_city_local_pos()

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var hmap := PackedFloat32Array()
	var vert_cnt := pts * pts
	verts.resize(vert_cnt)
	norms.resize(vert_cnt)
	uvs.resize(vert_cnt)
	if build_hmap:
		hmap.resize(vert_cnt)

	var inv_total_w := 1.0 / float(_hm_w - 1)
	var inv_total_h := 1.0 / float(_hm_h - 1)

	for iz in pts:
		var gz := gz0 + iz * step_idx
		var local_z := -half + float(iz) * lod_step
		var row_v := iz * pts
		var v_uv := float(gz) * inv_total_h
		for ix in pts:
			var gx := gx0 + ix * step_idx
			var local_x := -half + float(ix) * lod_step
			var h := _sample_h_clamped(gx, gz)
			var vi := row_v + ix
			verts[vi] = Vector3(local_x, h, local_z)
			norms[vi] = _sample_normal_global(gx, gz)
			uvs[vi] = Vector2(float(gx) * inv_total_w, v_uv)
			if build_hmap:
				var gxc := clampi(gx, 0, _hm_w - 1)
				var gzc := clampi(gz, 0, _hm_h - 1)
				var is_deep_ald := _land_type[gzc * _hm_w + gxc] == LAND_ALDMERE
				if is_deep_ald:
					var has_gh := false
					for oz in [-step_idx, 0, step_idx]:
						for ox in [-step_idx, 0, step_idx]:
							var nx := clampi(gxc + ox, 0, _hm_w - 1)
							var nz := clampi(gzc + oz, 0, _hm_h - 1)
							if _land_type[nz * _hm_w + nx] != LAND_ALDMERE:
								has_gh = true
					is_deep_ald = not has_gh
				hmap[vi] = NAN if is_deep_ald else h

	var indices := PackedInt32Array()
	var quad_used := PackedByteArray()
	quad_used.resize(cells_per_chunk * cells_per_chunk)
	quad_used.fill(0)
	var cut_hole := Cfg.CUT_CITY_ROADS_VISUAL_HOLE
	for iz in cells_per_chunk:
		var r0 := iz * pts
		var r1 := (iz + 1) * pts
		var q_z := chunk_origin.y - half + (float(iz) + 0.5) * lod_step
		var gz_mid := clampi(gz0 + iz * step_idx + step_idx / 2, 0, _hm_h - 1)
		for ix in cells_per_chunk:
			var gx_mid := clampi(gx0 + ix * step_idx + step_idx / 2, 0, _hm_w - 1)
			if _land_type[gz_mid * _hm_w + gx_mid] == LAND_ALDMERE:
				continue
			if cut_hole:
				var q_x := chunk_origin.x - half + (float(ix) + 0.5) * lod_step
				if absf(q_x - city_p.x) < 62.0 and absf(q_z - city_p.z) < 62.0:
					continue
			quad_used[iz * cells_per_chunk + ix] = 1
			var tl := r0 + ix
			var tr := tl + 1
			var bl := r1 + ix
			var br := bl + 1
			indices.append(tl); indices.append(tr); indices.append(br)
			indices.append(tl); indices.append(br); indices.append(bl)

	if indices.size() == 0:
		return {"mesh": null, "hmap": hmap, "pts": pts, "tris": 0}

	# Edge Skirt vertikal pada LOD1/LOD2/LOD3 -> 0 celah langit (anti T-junction) antar level LOD!
	if skirt_depth > 0.01:
		var add_skirt_edge := func(v_a: int, v_b: int, flip: bool) -> void:
			var sa := verts.size()
			var va := verts[v_a]; var vb := verts[v_b]
			verts.append(Vector3(va.x, va.y - skirt_depth, va.z))
			verts.append(Vector3(vb.x, vb.y - skirt_depth, vb.z))
			norms.append(norms[v_a]); norms.append(norms[v_b])
			uvs.append(uvs[v_a]); uvs.append(uvs[v_b])
			if not flip:
				indices.append(v_a); indices.append(sa); indices.append(v_b)
				indices.append(v_b); indices.append(sa); indices.append(sa + 1)
			else:
				indices.append(v_a); indices.append(v_b); indices.append(sa)
				indices.append(v_b); indices.append(sa + 1); indices.append(sa)
		# Tepi Utara (iz = 0) & Selatan (iz = cells - 1)
		for ix in cells_per_chunk:
			if quad_used[0 * cells_per_chunk + ix] == 1:
				add_skirt_edge.call(ix, ix + 1, false)
			if quad_used[(cells_per_chunk - 1) * cells_per_chunk + ix] == 1:
				var r_bot := cells_per_chunk * pts
				add_skirt_edge.call(r_bot + ix, r_bot + ix + 1, true)
		# Tepi Barat (ix = 0) & Timur (ix = cells - 1)
		for iz in cells_per_chunk:
			if quad_used[iz * cells_per_chunk + 0] == 1:
				add_skirt_edge.call(iz * pts, (iz + 1) * pts, true)
			if quad_used[iz * cells_per_chunk + (cells_per_chunk - 1)] == 1:
				add_skirt_edge.call(iz * pts + cells_per_chunk, (iz + 1) * pts + cells_per_chunk, false)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, mat)

	var mesh_path := Cfg.CHUNKS_DIR + "chunk_%d_%d_%s.res" % [cx, cz, suffix]
	ResourceSaver.save(mesh, mesh_path, ResourceSaver.FLAG_COMPRESS)
	var loaded := ResourceLoader.load(mesh_path, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh

	return {"mesh": loaded, "hmap": hmap, "pts": pts, "tris": indices.size() / 3}


func _build_chunks_and_scene(terrain_mat: Material, terrain_far_mat: Material, ocean_chunks: Array, river_mesh: ArrayMesh) -> Dictionary:
	var root := Node3D.new()
	root.name = "GreenhollowTerrain"
	var streamer_script := ResourceLoader.load(Cfg.CHUNK_STREAMER_SCRIPT_PATH) as Script
	if streamer_script != null:
		root.set_script(streamer_script)
		root.set("active_radius_m", Cfg.COLLISION_ACTIVE_RADIUS_M)

	var chunks_group := Node3D.new()
	chunks_group.name = "Chunks"
	root.add_child(chunks_group)
	chunks_group.owner = root

	var chunk_count := 0
	var tris_lod0_total := 0

	for cz in Cfg.CHUNKS_Z:
		for cx in Cfg.CHUNKS_X:
			var lod0_cfg: Dictionary = Cfg.LOD_SPECS[0]
			var res0 := _build_chunk_lod_mesh(cx, cz, float(lod0_cfg["step"]), float(lod0_cfg["skirt"]), String(lod0_cfg["suffix"]), terrain_mat, true)
			if res0["mesh"] == null or int(res0["tris"]) == 0:
				continue
			tris_lod0_total += int(res0["tris"])

			var body := StaticBody3D.new()
			body.name = "Chunk_%d_%d" % [cx, cz]
			body.position = Vector3(
				-Cfg.TOTAL_W * 0.5 + (float(cx) + 0.5) * Cfg.CHUNK_SIZE,
				0.0,
				-Cfg.TOTAL_H * 0.5 + (float(cz) + 0.5) * Cfg.CHUNK_SIZE
			)
			chunks_group.add_child(body)
			body.owner = root

			# Bangun 4 tingkat LOD dengan visibility_range C++ native & cast_shadow = OFF (-567K shadow tris!)
			for li in Cfg.LOD_SPECS.size():
				var lc: Dictionary = Cfg.LOD_SPECS[li]
				var lmat: Material = terrain_far_mat if bool(lc["far_mat"]) else terrain_mat
				var lres: Dictionary = res0 if li == 0 else _build_chunk_lod_mesh(
					cx, cz, float(lc["step"]), float(lc["skirt"]), String(lc["suffix"]), lmat, false
				)
				if lres["mesh"] == null or int(lres["tris"]) == 0:
					continue
				var mi := MeshInstance3D.new()
				mi.name = "Mesh" if li == 0 else ("Mesh_LOD%d" % li)
				mi.mesh = lres["mesh"]
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.visibility_range_begin = float(lc["begin"])
				mi.visibility_range_end = float(lc["end"])
				body.add_child(mi)
				mi.owner = root

			var hm_shape := HeightMapShape3D.new()
			hm_shape.map_width = res0["pts"]
			hm_shape.map_depth = res0["pts"]
			hm_shape.map_data = res0["hmap"]
			var col_path := Cfg.CHUNKS_DIR + "chunk_%d_%d_col.res" % [cx, cz]
			ResourceSaver.save(hm_shape, col_path, ResourceSaver.FLAG_COMPRESS)
			var loaded_shape := ResourceLoader.load(col_path, "", ResourceLoader.CACHE_MODE_REPLACE) as HeightMapShape3D

			var cs := CollisionShape3D.new()
			cs.name = "Collision"
			cs.shape = loaded_shape
			cs.scale = Vector3(Cfg.MESH_STEP, 1.0, Cfg.MESH_STEP)
			body.add_child(cs)
			cs.owner = root

			chunk_count += 1

	# Laut datar pada Y = 0 (chunked adaptif & terpotong bersih di kuadran Aldmere!)
	var ocean_group := Node3D.new()
	ocean_group.name = "Ocean"
	root.add_child(ocean_group)
	ocean_group.owner = root
	for oc in ocean_chunks:
		var omi := MeshInstance3D.new()
		omi.name = String(oc["name"])
		omi.mesh = oc["mesh"]
		omi.position = Vector3(0.0, Cfg.SEA_LEVEL_Y, 0.0)
		omi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ocean_group.add_child(omi)
		omi.owner = root

	# Permukaan Air Sungai 3D (hilang halus jauh > 650 m saat sudah terlalu tipis untuk mata manusia)
	if river_mesh != null:
		var river_node := MeshInstance3D.new()
		river_node.name = "RiverWater"
		river_node.mesh = river_mesh
		river_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		river_node.visibility_range_end = 700.0
		root.add_child(river_node)
		river_node.owner = root

	var ps := PackedScene.new()
	var err := ps.pack(root)
	if err == OK:
		ResourceSaver.save(ps, Cfg.TERRAIN_SCENE_PATH)
	else:
		push_error("[GreenhollowTerrain] Gagal pack GreenhollowTerrain.tscn: %d" % err)

	root.free()
	return {"chunks": chunk_count, "tris_per_chunk": tris_lod0_total / maxi(chunk_count, 1)}


func _verify_chunk_seams() -> float:
	var step_idx := maxi(1, int(round(Cfg.MESH_STEP / Cfg.HEIGHTMAP_STEP)))
	var cells := int(round(Cfg.CHUNK_SIZE / Cfg.MESH_STEP))
	var max_err := 0.0
	for cz in Cfg.CHUNKS_Z:
		var gz0 := int(round(float(cz) * Cfg.CHUNK_SIZE / Cfg.HEIGHTMAP_STEP))
		for cx in Cfg.CHUNKS_X - 1:
			var gx_s := int(round(float(cx + 1) * Cfg.CHUNK_SIZE / Cfg.HEIGHTMAP_STEP))
			for iz in cells + 1:
				var gz := gz0 + iz * step_idx
				max_err = maxf(max_err, absf(_sample_h_clamped(gx_s, gz) - _sample_h_clamped(gx_s, gz)))
	return max_err


# ==============================================================================
# 11. RENDER PREVIEW TAMPAK ATAS (BERWARNA PENUH PADA TAHAP 4)
# ==============================================================================

func _render_topdown_preview(stage: int) -> void:
	var w := _hm_w
	var h := _hm_h
	var bytes := PackedByteArray()
	bytes.resize(w * h * 3)

	var sun_dir := Vector3(-0.52, 0.74, -0.42).normalized()
	var half_map_w := Cfg.MAP_W * 0.5
	var half_map_h := Cfg.MAP_H * 0.5

	var n_var := FastNoiseLite.new()
	n_var.seed = 9091
	n_var.frequency = 0.012
	n_var.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_var.fractal_octaves = 3

	for gz in h:
		var lz := -Cfg.TOTAL_H * 0.5 + float(gz) * Cfg.HEIGHTMAP_STEP
		var row := gz * w
		for gx in w:
			var lx := -Cfg.TOTAL_W * 0.5 + float(gx) * Cfg.HEIGHTMAP_STEP
			var idx := row + gx
			var y := _heights[idx]
			var n := _sample_normal_global(gx, gz)
			var lit := clampf(0.42 + 0.62 * maxf(0.0, n.dot(sun_dir)), 0.0, 1.08)

			var col: Color
			var is_river_px := stage >= 3 and _river_dist[idx] < _river_hw[idx] and _river_s[idx] >= 0.0 and y < _river_wy[idx] + 0.05

			if _land_type[idx] == LAND_ALDMERE:
				# Area Aldmere dipotong / tidak dirender pada region Greenhollow!
				col = Color(0.11, 0.13, 0.16)
			elif y <= Cfg.SEA_LEVEL_Y and not is_river_px:
				var depth_t := clampf(-y / absf(Cfg.SEABED_Y), 0.0, 1.0)
				col = Color(0.28, 0.62, 0.68).lerp(Color(0.11, 0.30, 0.42), depth_t)
				if y > -0.35:
					col = col.lerp(Color(0.90, 0.95, 0.96), 0.65)
			elif is_river_px:
				var rt := clampf(_river_dist[idx] / maxf(_river_hw[idx], 0.5), 0.0, 1.0)
				col = Color(0.22, 0.52, 0.64).lerp(Color(0.42, 0.74, 0.80), rt * rt)
				if rt > 0.82:
					col = col.lerp(Color(0.86, 0.94, 0.95), 0.45)
			elif stage >= 4:
				# Preview material penuh sesuai vibes anime hangat peta baru
				var nv := n_var.get_noise_2d(lx, lz) * 0.5 + 0.5
				var g_col := Color(0.37, 0.48, 0.19).lerp(Color(0.57, 0.61, 0.25), nv)
				g_col = g_col.lerp(Color(0.79, 0.68, 0.33), _splat_a[idx])
				var d_col := Color(0.71, 0.58, 0.41)
				var s_col := Color(0.85, 0.76, 0.56)
				var r_col := Color(0.47, 0.44, 0.39)

				var slope_rock := smoothstep(0.85, 0.77, n.y)
				var wr := clampf(maxf(slope_rock, _splat_b[idx]), 0.0, 1.0)
				var ws := clampf(_splat_g[idx] * (1.0 - wr * 0.85), 0.0, 1.0)
				var wd := clampf(_splat_r[idx] * (1.0 - wr * 0.9) * (1.0 - ws * 0.45), 0.0, 1.0)
				var wg := maxf(0.0, 1.0 - clampf(wr + ws + wd, 0.0, 1.0))
				var sum := maxf(wg + wd + ws + wr, 0.001)
				col = (g_col * wg + d_col * wd + s_col * ws + r_col * wr) / sum
				col = Color(col.r * lit, col.g * lit, col.b * lit)
			else:
				var t_beach := smoothstep(0.0, 3.2, y)
				var land_c := Color(0.64, 0.67, 0.61).lerp(Color(0.88, 0.88, 0.83), clampf((y - 8.0) / 38.0, 0.0, 1.0))
				col = Color(0.82, 0.77, 0.63).lerp(land_c, t_beach)
				if _land_type[idx] == LAND_ALDMERE:
					col = col.lerp(Color(0.82, 0.78, 0.58), 0.35)
				var slope := 1.0 - clampf(n.y, 0.0, 1.0)
				if slope > 0.16:
					col = col.lerp(Color(0.42, 0.41, 0.40), smoothstep(0.16, 0.28, slope) * 0.75)
				col = Color(col.r * lit, col.g * lit, col.b * lit)
				var cf := absf(fposmod(y / 3.0 + 0.5, 1.0) - 0.5)
				if cf < 0.05:
					col = col.lerp(Color(0.2, 0.2, 0.2), 0.22)

			# Garis grid tipis pada Stage < 4 saja (Stage 4 bersih biar terlihat natural seperti peta!)
			if stage < 4:
				var on_map_x := absf(absf(lx) - half_map_w) < 1.2 and absf(lz) <= half_map_h
				var on_map_z := absf(absf(lz) - half_map_h) < 1.2 and absf(lx) <= half_map_w
				if on_map_x or on_map_z:
					col = col.lerp(Color(1.0, 0.85, 0.25), 0.65)
				if (gx % int(Cfg.CHUNK_SIZE)) == 0 or (gz % int(Cfg.CHUNK_SIZE)) == 0:
					col = col.lerp(Color(0.25, 0.72, 1.0), 0.45)

			bytes[idx * 3] = clampi(int(col.r * 255.0), 0, 255)
			bytes[idx * 3 + 1] = clampi(int(col.g * 255.0), 0, 255)
			bytes[idx * 3 + 2] = clampi(int(col.b * 255.0), 0, 255)

	var img := Image.create_from_data(w, h, false, Image.FORMAT_RGB8, bytes)

	# Gambar outline tipis oktagon tembok Elderbrook & 4 gerbang agar mudah verifikasi koneksi jalan
	var city_p := Cfg.get_city_local_pos()
	var poly_n := Cfg.CITY_WALL_POLY.size()
	for i in poly_n:
		var a: Vector2 = Cfg.CITY_WALL_POLY[i] + Vector2(city_p.x, city_p.z)
		var b: Vector2 = Cfg.CITY_WALL_POLY[(i + 1) % poly_n] + Vector2(city_p.x, city_p.z)
		_draw_line_local(img, a, b, Color(0.95, 0.22, 0.20), 2)
	for g_name in Cfg.CITY_GATES_LOCAL:
		var gp: Vector2 = Cfg.CITY_GATES_LOCAL[g_name] + Vector2(city_p.x, city_p.z)
		_draw_dot_local(img, gp, 3, Color(1.0, 0.96, 0.25))

	var out_path := Cfg.PREVIEW_STAGE4_PATH if stage >= 4 else (Cfg.PREVIEW_STAGE3_PATH if stage == 3 else Cfg.PREVIEW_STAGE2_PATH)
	img.save_png(ProjectSettings.globalize_path(out_path))
	print("[GreenhollowTerrain] Preview tampak atas Stage %d disimpan: %s" % [stage, out_path])


# ==============================================================================
# HELPER MATEMATIKA & GAMBAR
# ==============================================================================

func _ellipse_weight(pt: Vector2, center: Vector2, radii: Vector2, inner_ratio: float = 0.5) -> float:
	var dx := (pt.x - center.x) / maxf(radii.x, 1.0)
	var dy := (pt.y - center.y) / maxf(radii.y, 1.0)
	var r := sqrt(dx * dx + dy * dy)
	return 1.0 - smoothstep(inner_ratio, 1.0, r)


func _nearest_index(pts: PackedVector2Array, target: Vector2) -> int:
	var best_i := 0
	var best_d := 1e12
	for i in pts.size():
		var d := pts[i].distance_squared_to(target)
		if d < best_d:
			best_d = d
			best_i = i
	return best_i


func _resample_catmull_rom(pts: PackedVector2Array, step_m: float) -> PackedVector2Array:
	var n := pts.size()
	if n < 2:
		return pts
	var dense := PackedVector2Array()
	for i in n - 1:
		var p0 := pts[maxi(i - 1, 0)]
		var p1 := pts[i]
		var p2 := pts[i + 1]
		var p3 := pts[mini(i + 2, n - 1)]
		for s in 16:
			dense.append(p1.cubic_interpolate(p2, p0, p3, float(s) / 16.0))
	dense.append(pts[n - 1])

	var cum := PackedFloat32Array([0.0])
	for i in range(1, dense.size()):
		cum.append(cum[i - 1] + dense[i].distance_to(dense[i - 1]))
	var total := cum[cum.size() - 1]
	var count := maxi(2, int(ceil(total / step_m)) + 1)
	var out := PackedVector2Array()
	var j := 1
	for c in count:
		var d := total * float(c) / float(count - 1)
		while j < dense.size() - 1 and cum[j] < d:
			j += 1
		var seglen := cum[j] - cum[j - 1]
		var t := 0.0 if seglen <= 0.0 else (d - cum[j - 1]) / seglen
		out.append(dense[j - 1].lerp(dense[j], t))
	return out


func _local_to_img(p: Vector2) -> Vector2i:
	return Vector2i(
		int(round((p.x + Cfg.TOTAL_W * 0.5) / Cfg.HEIGHTMAP_STEP)),
		int(round((p.y + Cfg.TOTAL_H * 0.5) / Cfg.HEIGHTMAP_STEP))
	)


func _draw_dot_local(img: Image, p: Vector2, r: int, col: Color) -> void:
	var c := _local_to_img(p)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy <= r * r:
				var px := c.x + dx
				var py := c.y + dy
				if px >= 0 and px < img.get_width() and py >= 0 and py < img.get_height():
					img.set_pixel(px, py, col)


func _draw_line_local(img: Image, a: Vector2, b: Vector2, col: Color, thickness: int = 1) -> void:
	var pa := _local_to_img(a)
	var pb := _local_to_img(b)
	var steps := maxi(absi(pb.x - pa.x), absi(pb.y - pa.y))
	if steps == 0:
		return
	for s in steps + 1:
		var t := float(s) / float(steps)
		var px := int(round(lerpf(float(pa.x), float(pb.x), t)))
		var py := int(round(lerpf(float(pa.y), float(pb.y), t)))
		for oy in range(-thickness / 2, thickness / 2 + 1):
			for ox in range(-thickness / 2, thickness / 2 + 1):
				var xx := px + ox
				var yy := py + oy
				if xx >= 0 and xx < img.get_width() and yy >= 0 and yy < img.get_height():
					img.set_pixel(xx, yy, col)
