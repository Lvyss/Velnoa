@tool
extends RefCounted
## Konfigurasi terpusat untuk Greenhollow Terrain Builder.
## Ubah angka tinggi, skala, pantai, sungai, atau jalan di sini lalu jalankan
## greenhollow_terrain_builder.gd (File -> Run di Godot Editor) untuk rebuild otomatis.

# ==============================================================================
# 1. TAHAP BUILD (ubah saat ingin inspect tahap tertentu)
#    2 = Tahap 2: Greybox heightmap + garis pantai + tapak kota + chunk 256 m
#    3 = Tahap 3: + Tinggi area (bukit, gua, dataran) + sungai & perataan jembatan
#    4 = Tahap 4: + Jalan tanah + material splatmap hand-painted + air laut/sungai anime
# ==============================================================================
const BUILD_STAGE := 4

# Toggle lubang visual di bawah Elderbrook/Roads.tscn (128x128 m):
# - false: Terrain utuh 100% bahkan saat dibuka standalone tanpa Elderbrook.tscn.
# - true:  Lubangi HANYA mesh visual di dalam [-62..+62] sekitar Elderbrook agar 0 Z-fighting
#          saat Roads.tscn dinyalakan (visible = true). Collision HeightMapShape3D TETAP 100% solid!
const CUT_CITY_ROADS_VISUAL_HOLE := false
const FORCE_REBUILD_TEXTURES := false

# ==============================================================================
# 2. PATH OUTPUT
# ==============================================================================
const TERRAIN_DIR := "res://scenes/Valtheria/Greenhollow/Terrain/"
const SOURCE_DIR := TERRAIN_DIR + "source/"
const CHUNKS_DIR := TERRAIN_DIR + "chunks/"
const TEX_DIR := TERRAIN_DIR + "textures/"

const MASK_PATH := SOURCE_DIR + "greenhollow_mask.png"
const MAP_REF_PATH := SOURCE_DIR + "greenhollow_map_ref.jpg"
const HEIGHTMAP_EXR_PATH := SOURCE_DIR + "greenhollow_heightmap.exr"
const LAND_MASK_OUT_PATH := SOURCE_DIR + "greenhollow_land_mask.png"
const SPLATMAP_PATH := SOURCE_DIR + "greenhollow_splatmap.png"
const WATER_DEPTH_PATH := SOURCE_DIR + "greenhollow_water_depth.png"
const RIVER_MESH_PATH := CHUNKS_DIR + "river_water.res"

const PREVIEW_STAGE2_PATH := SOURCE_DIR + "preview_topdown_stage2.png"
const PREVIEW_STAGE3_PATH := SOURCE_DIR + "preview_topdown_stage3.png"
const PREVIEW_STAGE4_PATH := SOURCE_DIR + "preview_topdown_stage4.png"

const GREYBOX_SHADER_PATH := TERRAIN_DIR + "greenhollow_greybox.gdshader"
const GREYBOX_MAT_PATH := TERRAIN_DIR + "greenhollow_greybox_mat.tres"
const TERRAIN_SHADER_PATH := TERRAIN_DIR + "greenhollow_terrain.gdshader"
const TERRAIN_MAT_PATH := TERRAIN_DIR + "greenhollow_terrain_mat.tres"
const TERRAIN_FAR_SHADER_PATH := TERRAIN_DIR + "greenhollow_terrain_far.gdshader"
const TERRAIN_FAR_MAT_PATH := TERRAIN_DIR + "greenhollow_terrain_far_mat.tres"
const CHUNK_STREAMER_SCRIPT_PATH := TERRAIN_DIR + "greenhollow_chunk_streamer.gd"
const WATER_SHADER_PATH := TERRAIN_DIR + "greenhollow_water.gdshader"
const OCEAN_MAT_PATH := TERRAIN_DIR + "greenhollow_ocean_mat.tres"
const RIVER_MAT_PATH := TERRAIN_DIR + "greenhollow_river_mat.tres"
const TERRAIN_SCENE_PATH := TERRAIN_DIR + "GreenhollowTerrain.tscn"

# ==============================================================================
# 3. SKALA & GRID CHUNK (Opsi A — Proporsional 1:1 gambar baru, kota fix 94,6 m)
#    - Peta berwarna baru: 2000 x 1333 px (aspek 3:2); koordinat spek: 2400 x 1599
#    - Lebar tembok Elderbrook di Godot: 94,63 m AABB (92 m centerline)
#    - Ukuran area peta aktif: 1152 x 768 m (0,48x dari spek 2400 x 1599 m)
#    - Total kanvas terrain: 5 x 4 chunk @ 256 m = 1280 x 1024 m
# ==============================================================================
const SPEC_W := 2400.0
const SPEC_H := 1599.0

const MAP_W := 1152.0
const MAP_H := 768.0
const SCALE_FROM_SPEC := MAP_W / SPEC_W # 0.48

const CHUNK_SIZE := 256.0
const CHUNKS_X := 5
const CHUNKS_Z := 4
const TOTAL_W := CHUNK_SIZE * float(CHUNKS_X) # 1280.0 m (X: -640 .. +640)
const TOTAL_H := CHUNK_SIZE * float(CHUNKS_Z) # 1024.0 m (Z: -512 .. +512)

const HEIGHTMAP_STEP := 1.0  # Resolusi heightmap sumber: 1 m/px (1281 x 1025)
const SPLAT_SCALE := 2       # Resolusi splatmap 2x (0,5 m/px -> 2560 x 2048) agar tepi jalan super tajam!
const MESH_STEP := 2.0       # Resolusi vertex LOD0 & HeightMapShape3D (2 m)

# Model "Penglihatan Manusia" — 4 Tingkat LOD Chunk Otomatis (visibility_range C++ native):
#   LOD0 (2 m)  : 0 .. 250 m   -> super tajam dekat pemain (full 1024px + normal + anti-tiling)
#   LOD1 (4 m)  : 250 .. 440 m -> 4x lebih ringan (shader otomatis lunakkan detail >155 m)
#   LOD2 (8 m)  : 440 .. 720 m -> 16x lebih ringan (shader Far ultra-ringan, 3 texture fetch!)
#   LOD3 (16 m) : 720 m .. inf -> 58x lebih ringan (~512 tris/chunk, bukit & gunung jauh TETAP KELIATAN!)
const LOD_SPECS := [
	{"suffix": "lod0", "step": 2.0,  "begin": 0.0,   "end": 250.0, "skirt": 0.0, "far_mat": false},
	{"suffix": "lod1", "step": 4.0,  "begin": 250.0, "end": 440.0, "skirt": 2.0, "far_mat": false},
	{"suffix": "lod2", "step": 8.0,  "begin": 440.0, "end": 720.0, "skirt": 3.0, "far_mat": true},
	{"suffix": "lod3", "step": 16.0, "begin": 720.0, "end": 0.0,   "skirt": 4.5, "far_mat": true},
]
const COLLISION_ACTIVE_RADIUS_M := 340.0

# Posisi root region Greenhollow di Valtheria.tscn (proporsional 0,48x dari (-3040, 0, 1340))
const REGION_WORLD_POS := Vector3(-1460.0, 0.0, 640.0)

# ==============================================================================
# 4. ELDERBROOK CITY (FIX — scale 1,1,1, tidak diubah)
# ==============================================================================
const CITY_SPEC_POS := Vector2(1208.0, 971.0)
const CITY_Y := 10.0
const CITY_FLAT_HALF_X := 66.0  # Menutup penuh Roads.tscn (128x128 m -> +-64 m) + margin 2 m
const CITY_FLAT_HALF_Z := 66.0
const CITY_TRANSITION_M := 22.0

# Posisi 4 gerbang di Walls.tscn (lokal terhadap pusat Elderbrook)
const CITY_GATES_LOCAL := {
	"GateMain":   Vector2(0.00, 33.00),    # Selatan (6,0 m)
	"GateFarm":   Vector2(-35.15, 18.20),  # Barat Daya (5,0 m)
	"GateRiver":  Vector2(37.41, -17.59),  # Timur Laut (2,5 m)
	"GateForest": Vector2(-31.91, -23.09), # Barat Laut (3,0 m)
}

const CITY_WALL_POLY := [
	Vector2(-22.0, -33.0), Vector2(22.0, -33.0), Vector2(44.0, -11.0), Vector2(46.0, 6.0),
	Vector2(22.0, 33.0), Vector2(-22.0, 33.0), Vector2(-46.0, 6.0), Vector2(-44.0, -11.0),
]

# ==============================================================================
# 5. PANTAI, TEBING, LAUT & PERBATASAN ALDMERE
# ==============================================================================
const SEA_LEVEL_Y := 0.0
const SEABED_Y := -6.0
const GREYBOX_LAND_Y := 10.0

const SAND_DUNE_SPEC_POS := Vector2(212.0, 875.0)
const SAND_DUNE_HEIGHT_Y := 4.5

const BEACH_SEABED_RAMP_M := 34.0
const CLIFF_SOUTH_RAMP_M := 10.5   # Tebing batu selatan & tenggara (10-13 m, curam >35 deg)
const CLIFF_OTHER_RAMP_M := 15.5   # Tebing pantai lain (4-7 m / lereng pantai sedang)
const CLIFF_SEABED_RAMP_M := 18.0

# ==============================================================================
# 6. TINGGI PER AREA — DISESUAIKAN PROPORSIONAL OPSI A (Tahap 3)
#    Pusat & radius dalam koordinat spek 2400x1599 (radius otomatis x 0,48)
# ==============================================================================
const BASE_PLAIN_Y := 9.8
const PLAIN_UNDULATION_M := 1.4    # Gelombang halus ~8,4 - 11,2 m
const ALDMERE_EXTRA_Y := 3.6       # Timur laut Aldmere naik halus ke ~12,5 - 15,5 m (daratan berlanjut)

const HILLS := [
	# Bukit barat laut (tertinggi, sedikit berundak ala foto peta baru, puncak ~40 m, lereng walkable <= 25 deg)
	{"name": "NW_Main",    "spec": Vector2(390.0, 430.0),  "r_spec": 485.0, "add_y": 29.5, "power": 1.15, "terraces": 4, "terrace_str": 0.12, "group": "nw"},
	{"name": "NW_Ridge",   "spec": Vector2(280.0, 290.0),  "r_spec": 240.0, "add_y": 20.0, "power": 1.20, "terraces": 3, "terrace_str": 0.10, "group": "nw"},
	# Bukit utara (2-3 gundukan berbaur halus, puncak ~26-28 m)
	{"name": "North_A",    "spec": Vector2(1245.0, 245.0), "r_spec": 245.0, "add_y": 18.5, "power": 1.65, "terraces": 2, "terrace_str": 0.14, "group": "north"},
	{"name": "North_B",    "spec": Vector2(1430.0, 325.0), "r_spec": 175.0, "add_y": 15.0, "power": 1.75, "terraces": 0, "terrace_str": 0.0,  "group": "north"},
	{"name": "North_C",    "spec": Vector2(1320.0, 120.0), "r_spec": 165.0, "add_y": 13.0, "power": 1.75, "terraces": 0, "terrace_str": 0.0,  "group": "north"},
	# Bukit timur (~25 m, landai luas)
	{"name": "East_Hill",  "spec": Vector2(2130.0, 700.0), "r_spec": 380.0, "add_y": 15.5, "power": 1.70, "terraces": 0, "terrace_str": 0.0,  "group": "east"},
	# Gundukan gua (~20,5 m, berbatu; cekungan rata di sisi selatan dipahat terpisah)
	{"name": "Cave_Mound", "spec": Vector2(1740.0, 1152.0),"r_spec": 175.0, "add_y": 11.2, "power": 1.35, "terraces": 0, "terrace_str": 0.0,  "group": "cave"},
	# Selatan & barat daya (~14-16 m, bergelombang lembut)
	{"name": "South_SW",   "spec": Vector2(600.0, 1390.0), "r_spec": 320.0, "add_y": 5.8,  "power": 1.80, "terraces": 0, "terrace_str": 0.0,  "group": "sw"},
]

# Cekungan rata di sisi selatan gundukan gua (ruang siap untuk mulut gua nanti, tanpa bikin mulut gua)
const CAVE_BASIN_SPEC := Vector2(1746.0, 1212.0)
const CAVE_BASIN_RADIUS_M := 16.0
const CAVE_BASIN_BLEND_M := 18.0
const CAVE_BASIN_Y := 11.2

# ==============================================================================
# 7. SUNGAI UTAMA, CABANG RETAKAN AIR UTARA & JEMBATAN (STRICTLY INSIDE WHITE MASK)
#    Titik dari muara barat (Y=0) ke perbatasan hulu NE (Y=8,6 m) — monoton turun ke barat
# ==============================================================================
const RIVER_MOUTH_EXT_SPEC := [
	Vector2(140.0, 1110.0), Vector2(225.0, 1068.0),
]
const RIVER_POINTS_SPEC := [
	Vector2(288.0, 1038.0), Vector2(385.0, 981.0),  Vector2(577.0, 952.0),
	Vector2(846.0, 908.0),  Vector2(1000.0, 846.0), Vector2(1106.0, 750.0),
	Vector2(1087.0, 615.0), Vector2(1173.0, 548.0), Vector2(1346.0, 577.0),
	Vector2(1538.0, 558.0), Vector2(1712.0, 413.0), Vector2(1885.0, 355.0),
	Vector2(1955.0, 342.0),
]
const RIVER_HEAD_EXT_SPEC := []

# Cabang retakan air utara (mengikuti tepat batas timur laut Bukit Utara pada foto & mask putih!)
# Mengalir monoton dari pertemuan sungai utama (1704, 418) naik ke utara (1326, 22)
const RIVER_NORTH_BRANCH_SPEC := [
	Vector2(1704.0, 418.0), Vector2(1642.0, 392.0), Vector2(1602.0, 315.0),
	Vector2(1564.0, 248.0), Vector2(1498.0, 188.0), Vector2(1426.0, 118.0),
	Vector2(1370.0, 68.0),  Vector2(1326.0, 22.0),
]
const RIVER_WATER_MOUTH_Y := 0.0
const RIVER_WATER_HEAD_Y := 8.6
const RIVER_WIDTH_MOUTH_M := 16.5
const RIVER_WIDTH_HEAD_M := 11.0
const RIVER_NORTH_WIDTH_M := 7.8
const RIVER_NORTH_DEPTH_M := 1.45
const RIVER_DEPTH_M := 2.0
const RIVER_BANK_M := 5.6         # Tepian landai 5-6 m agar halus tanpa gerigi batu
const BRIDGE_SPEC_POS := Vector2(850.0, 913.0)

# ==============================================================================
# 8. JALAN TANAH (Tahap 4 — ujung kota 100% SEGARIS dengan RoadsBuilder.gd!)
#    gate_exit_rel: titik keluar lokal relatif pusat Elderbrook (identik dgn RoadsBuilder.gd!)
# ==============================================================================
const ROADS_SPEC := [
	{"name": "South", "width_m": 4.8, "gate": "GateMain", "gate_w": 4.8,
		"gate_exit_rel": [Vector2(0.0, 46.0), Vector2(1.2, 58.0)], "pts": [
		Vector2(1215.0, 1192.0), Vector2(1269.0, 1327.0), Vector2(1375.0, 1490.0),
	]},
	{"name": "WestNW", "width_m": 4.0, "gate": "GateFarm", "gate_w": 4.0,
		"gate_exit_rel": [Vector2(-48.0, 28.3), Vector2(-60.0, 30.8)], "pts": [
		Vector2(962.0, 1038.0), Vector2(894.0, 1000.0), Vector2(850.0, 913.0),
		Vector2(808.0, 846.0), Vector2(654.0, 798.0), Vector2(519.0, 760.0), Vector2(471.0, 683.0),
	]},
	{"name": "AldmereNE", "width_m": 4.0, "gate": "GateRiver", "gate_w": 3.4,
		"gate_exit_rel": [Vector2(48.0, -28.2), Vector2(58.5, -42.5)], "pts": [
		Vector2(1385.0, 808.0), Vector2(1635.0, 721.0),
		Vector2(1808.0, 577.0), Vector2(1878.0, 425.0), Vector2(1896.0, 355.0),
	]},
	{"name": "CaveBranch", "width_m": 4.0, "gate": "", "gate_w": 4.0,
		"gate_exit_rel": [], "pts": [
		Vector2(1500.0, 760.0), Vector2(1538.0, 865.0), Vector2(1731.0, 990.0),
		Vector2(1785.0, 1085.0), Vector2(1808.0, 1165.0), Vector2(1764.0, 1212.0),
	]},
	{"name": "CaveSouthTrail", "width_m": 3.0, "gate": "", "gate_w": 3.0,
		"gate_exit_rel": [], "pts": [
		Vector2(1269.0, 1327.0), Vector2(1385.0, 1337.0), Vector2(1538.0, 1269.0),
		Vector2(1692.0, 1250.0), Vector2(1744.0, 1218.0),
	]},
]


# ==============================================================================
# HELPER KONVERSI KOORDINAT
# ==============================================================================

static func spec2400_to_local(spec_pt: Vector2) -> Vector2:
	return Vector2(
		(spec_pt.x / SPEC_W - 0.5) * MAP_W,
		(spec_pt.y / SPEC_H - 0.5) * MAP_H
	)


static func local_to_spec2400(local_pt: Vector2) -> Vector2:
	return Vector2(
		(local_pt.x / MAP_W + 0.5) * SPEC_W,
		(local_pt.y / MAP_H + 0.5) * SPEC_H
	)


static func get_city_local_pos() -> Vector3:
	var p := spec2400_to_local(CITY_SPEC_POS)
	return Vector3(p.x, CITY_Y, p.y)


static func get_hm_width() -> int:
	return int(round(TOTAL_W / HEIGHTMAP_STEP)) + 1


static func get_hm_height() -> int:
	return int(round(TOTAL_H / HEIGHTMAP_STEP)) + 1


static func grid_to_local(gx: int, gz: int) -> Vector2:
	return Vector2(
		-TOTAL_W * 0.5 + float(gx) * HEIGHTMAP_STEP,
		-TOTAL_H * 0.5 + float(gz) * HEIGHTMAP_STEP
	)
