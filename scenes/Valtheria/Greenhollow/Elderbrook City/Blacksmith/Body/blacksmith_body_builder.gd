@tool
extends EditorScript
## Blacksmith layout builder v2 — LAYOUT ONLY (2 sheds + central forge).
## Proportions matched to Elderbrook diorama reference.
## Run in Script Editor (Ctrl+Shift+X).
## Writes blacksmith_body.res.
## Surface 0 = "body" (atlas). Surface 1 = "water" (isi tong; UV = sel water atlas, material bisa diganti nanti).

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Blacksmith/Body/"
const MAT_BODY := OUT_DIR + "blacksmith_atlas_mat.tres"
# ================== LAYOUT (FINAL RATIO) ==================
const DECK_X0 := -3.90
const DECK_X1 := 3.40
const DECK_Z0 := -2.00
const DECK_Z1 := 2.00
const DECK_TOP := 0.18
const CURB_W := 0.18
const CURB_H := 0.11

# ---- Left Shed (open workbench, ~30% width) ----
const L_X0 := -3.72
const L_X1 := -1.32
const L_Z0 := -1.82
const L_Z1 := 0.38
const L_POST := 0.18
const L_BACK_H := 2.2
const L_FRONT_H := 2.8

# ---- Right Shed (gable armory, ~46% width, full depth) ----
const R_X0 := 0.32
const R_X1 := 3.22
const R_Z0 := -1.82
const R_Z1 := 1.82
const R_POST := 0.20
const R_EAVE := 2.25
const R_RIDGE := 3.35

# ---- Center Forge (between sheds, ~19% width) ----
const F_X := -0.48
const F_Z := -0.875
const F_W := 1.20
const F_D := 1.15
const F_H := 0.90
const F_HOOD_TOP := 2.75
const F_CHIM_TOP := 4.35

const GENERATE_UV2 := true
const LIGHTMAP_TEXEL := 0.25
const USE_ATLAS := true
const COMPRESS_FILE := true          # simpan .res terkompres (zstd) -> file di disk jauh lebih kecil
const WATER_SURFACE := "water"       # nama surface air (assign material di surface ini)

# Sisi bata yang pasti tertutup (belakang menempel inti, bawah menempel bata bawahnya) tidak dibuat.
const BRICK_HIDDEN := ["nz", "ny"]
const BRICK_HIDDEN_MULTI := ["nz", "ny", "py"]   # baris bata yang ada baris lain di atasnya
# "Garis tinta" ala ilustrasi: sisi samping bata / batu lantai digelapkan (k < 1) -> celah terbaca gelap.
const BRICK_SIDE_K := 0.40    # bata: muka depan (pz) normal, sisi lain x0.40
const FLAG_SIDE_K := 0.45     # batu lantai: muka atas (py) normal, sisi lain x0.45

# ================== ATLAS ==================
const ATLAS_SIZE := 2048.0
const CELL_PX := 256.0
const UV_INSET_PX := 2.0
# --- UV fisik (tekstur ikut ukuran asli permukaan, tidak di-stretch) ---
const PHYS_UV_MIN := 0.05            # batas aman dalam sel (hindari garis tepi & bleeding)
const PHYS_UV_MAX := 0.95
const PHYS_TILE_DEFAULT := 1.0       # 1 sel atlas = 1 meter
const PHYS_TILE_M := { "slate": 0.8, "slate_floor": 0.8, "slate_brick": 0.8 } # batu: tile lebih rapat biar detail halus
const PHYS_UV_CELLS := [
	"slate", "slate_floor", "slate_brick", "wood_plank", "rough_beam", "wood_dark",
	"beam_worn", "beam_fresh", "beam_eroded", "plank_worn", "plank_fresh",
]
const CELLS := {
	"wood_plank": Vector2i(0, 0), "rough_beam": Vector2i(1, 0),
	"canvas_cream": Vector2i(2, 0), "canvas_red": Vector2i(3, 0),
	"iron": Vector2i(4, 0), "rope": Vector2i(5, 0),
	"burlap": Vector2i(6, 0), "basket": Vector2i(7, 0),
	"clay": Vector2i(0, 1), "bread": Vector2i(1, 1),
	"dried_herbs": Vector2i(2, 1), "lantern_glass": Vector2i(3, 1),
	"slate": Vector2i(4, 1), "wood_dark": Vector2i(5, 1),
	"beam_worn": Vector2i(6, 1), "beam_fresh": Vector2i(7, 1),
	"beam_eroded": Vector2i(0, 2), "plank_worn": Vector2i(1, 2),
	"plank_fresh": Vector2i(2, 2),
	"gold": Vector2i(3, 2),
	"steel_worn": Vector2i(4, 2),
	"gold_worn": Vector2i(5, 2),
	"leather_worn": Vector2i(6, 2),
	"water": Vector2i(7, 2),
	# v3: batu dipisah. Lantai = tan hangat terang, bata = cokelat gelap hangat.
	"slate_floor": Vector2i(0, 3),
	"slate_brick": Vector2i(1, 3),
	"log_end": Vector2i(2, 3),
	"barrel_staves": Vector2i(3, 3),
	"curb_stone": Vector2i(4, 3),
}
const CELL_REGIONS := {
	"shield_face": Rect2(1538.0 / 2048.0, 770.0 / 2048.0, 508.0 / 2048.0, 508.0 / 2048.0),
	"stone_masonry": Rect2(0.0 / 2048.0, 1030.0 / 2048.0, 512.0 / 2048.0, 1012.0 / 2048.0),
	"platform_edge": Rect2(512.0 / 2048.0, 1024.0 / 2048.0, 1024.0 / 2048.0, 256.0 / 2048.0),
	"platform_floor": Rect2(518.0 / 2048.0, 1286.0 / 2048.0, 1524.0 / 2048.0, 756.0 / 2048.0),
}
const BEAM_VARIANTS := ["rough_beam", "rough_beam", "beam_worn", "beam_eroded", "beam_fresh"]
const PLANK_VARIANTS := ["wood_plank", "wood_plank", "plank_worn", "plank_fresh"]
const CELL_TINT := {
	"wood_plank": Color(0.59, 0.39, 0.24), "rough_beam": Color(0.52, 0.34, 0.21),
	"canvas_cream": Color(0.91, 0.87, 0.75), "canvas_red": Color(0.79, 0.40, 0.38),
	"iron": Color(0.27, 0.28, 0.34), "rope": Color(0.70, 0.56, 0.37),
	"burlap": Color(0.64, 0.52, 0.38), "basket": Color(0.69, 0.50, 0.27),
	"clay": Color(0.72, 0.40, 0.26), "bread": Color(0.80, 0.53, 0.24),
	"dried_herbs": Color(0.36, 0.48, 0.21), "lantern_glass": Color(1.0, 0.75, 0.31),
	"slate": Color(0.18, 0.22, 0.20), "wood_dark": Color(0.38, 0.26, 0.16),
	"beam_worn": Color(0.55, 0.45, 0.36), "beam_fresh": Color(0.62, 0.42, 0.26),
	"beam_eroded": Color(0.46, 0.33, 0.22), "plank_worn": Color(0.58, 0.48, 0.38),
	"plank_fresh": Color(0.68, 0.46, 0.28),
	"gold": Color(0.98, 0.90, 0.74),
	"steel_worn": Color(0.50, 0.54, 0.62),
	"gold_worn": Color(0.86, 0.66, 0.30),
	"leather_worn": Color(0.36, 0.26, 0.46),
	"water": Color(0.45, 0.53, 0.53),
	"slate_floor": Color(0.66, 0.60, 0.50), "slate_brick": Color(0.74, 0.64, 0.55),
	"log_end": Color(0.92, 0.80, 0.64), "barrel_staves": Color(0.62, 0.50, 0.38),
	"curb_stone": Color(0.60, 0.56, 0.50),
	"stone_masonry": Color(0.74, 0.64, 0.55), "shield_face": Color(0.65, 0.52, 0.38),
	"platform_edge": Color(0.66, 0.60, 0.50), "platform_floor": Color(0.66, 0.60, 0.50),
}
const _FACES := {
	"pz": [[-1, -1, 1], [1, -1, 1], [1, 1, 1], [-1, 1, 1]],
	"nz": [[1, -1, -1], [-1, -1, -1], [-1, 1, -1], [1, 1, -1]],
	"px": [[1, -1, 1], [1, -1, -1], [1, 1, -1], [1, 1, 1]],
	"nx": [[-1, -1, -1], [-1, -1, 1], [-1, 1, 1], [-1, 1, -1]],
	"py": [[-1, 1, 1], [1, 1, 1], [1, 1, -1], [-1, 1, -1]],
	"ny": [[-1, -1, -1], [1, -1, -1], [1, -1, 1], [-1, -1, 1]],
}

var _st: SurfaceTool        # surface 0: body
var _stw: SurfaceTool       # surface 1: air
var _has_water := false
var _rng := RandomNumberGenerator.new()
var _trng := RandomNumberGenerator.new()
var _variety := false
var _bad_winding := 0


func _run() -> void:
	var report := build_all()
	print(report)
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		var efs = Engine.get_singleton("EditorInterface").call("get_resource_filesystem")
		efs.call("update_file", OUT_DIR + "blacksmith_body.res")
		efs.call("scan")


func build_all() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_rng.seed = 1001
	_trng.seed = 5151
	_bad_winding = 0
	var report := {}
	var mesh := _build_body()
	report["body_tris"] = _save(mesh, "blacksmith_body.res")
	report["surfaces"] = mesh.get_surface_count()
	report["file_kb"] = _file_kb(OUT_DIR + "blacksmith_body.res")
	report["path"] = ProjectSettings.globalize_path(OUT_DIR + "blacksmith_body.res")
	report["bad_winding"] = _bad_winding
	return report


func _build_body() -> ArrayMesh:
	_begin()
	_variety = true

	_platform()
	_left_shed()
	_center_forge()
	_right_shed()
	_scale_markers()

	var m := _finish()
	_variety = false
	return m


# ================== 1. PLATFORM (6.8 x 4.0) ==================

func _platform() -> void:
	# Satu kesatuan alas batu flagstone ber-bevel (top + bevel + 4 sisi tegak memakai pola batu yang 100% menyatu!)
	var cx := (DECK_X0 + DECK_X1) * 0.5
	var cz := (DECK_Z0 + DECK_Z1) * 0.5
	var lx := DECK_X1 - DECK_X0
	var lz := DECK_Z1 - DECK_Z0
	var bv := 0.026
	var y_top := DECK_TOP
	var y_bev := DECK_TOP - bv
	var u_bv := bv / lx
	var v_bv := bv / lz
	var ref_in := Vector3(cx, DECK_TOP * 0.3, cz)

	# 1. Permukaan atas utama (inset bv agar tepi punya bevel 45 derajat)
	var t_fl := Vector3(DECK_X0 + bv, y_top, DECK_Z1 - bv)
	var t_fr := Vector3(DECK_X1 - bv, y_top, DECK_Z1 - bv)
	var t_br := Vector3(DECK_X1 - bv, y_top, DECK_Z0 + bv)
	var t_bl := Vector3(DECK_X0 + bv, y_top, DECK_Z0 + bv)
	_quad_uv(t_fl, t_fr, t_br, t_bl, ref_in, "platform_floor", Color.WHITE,
		Vector2(u_bv, 1.0 - v_bv), Vector2(1.0 - u_bv, 1.0 - v_bv),
		Vector2(1.0 - u_bv, v_bv), Vector2(u_bv, v_bv))

	# 2. 4 strip bevel tepi atas (menangkap highlight cahaya seperti batu pahat di referensi)
	var o_fl := Vector3(DECK_X0, y_bev, DECK_Z1)
	var o_fr := Vector3(DECK_X1, y_bev, DECK_Z1)
	var o_br := Vector3(DECK_X1, y_bev, DECK_Z0)
	var o_bl := Vector3(DECK_X0, y_bev, DECK_Z0)
	_quad_uv(o_fl, o_fr, t_fr, t_fl, ref_in, "platform_floor", Color(0.92, 0.90, 0.88),
		Vector2(0.0, 1.0), Vector2(1.0, 1.0), Vector2(1.0 - u_bv, 1.0 - v_bv), Vector2(u_bv, 1.0 - v_bv))
	_quad_uv(o_br, o_bl, t_bl, t_br, ref_in, "platform_floor", Color(0.92, 0.90, 0.88),
		Vector2(1.0, 0.0), Vector2(0.0, 0.0), Vector2(u_bv, v_bv), Vector2(1.0 - u_bv, v_bv))
	_quad_uv(o_bl, o_fl, t_fl, t_bl, ref_in, "platform_floor", Color(0.92, 0.90, 0.88),
		Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(u_bv, 1.0 - v_bv), Vector2(u_bv, v_bv))
	_quad_uv(o_fr, o_br, t_br, t_fr, ref_in, "platform_floor", Color(0.92, 0.90, 0.88),
		Vector2(1.0, 1.0), Vector2(1.0, 0.0), Vector2(1.0 - u_bv, v_bv), Vector2(1.0 - u_bv, 1.0 - v_bv))

	# 3. 4 sisi tegak (platform_edge: celah & warna batu 100% menyambung dari permukaan atas!)
	var b_fl := Vector3(DECK_X0, 0.0, DECK_Z1)
	var b_fr := Vector3(DECK_X1, 0.0, DECK_Z1)
	var b_br := Vector3(DECK_X1, 0.0, DECK_Z0)
	var b_bl := Vector3(DECK_X0, 0.0, DECK_Z0)
	_quad_uv(b_fl, b_fr, o_fr, o_fl, ref_in, "platform_edge", Color.WHITE,
		Vector2(0.004, 0.242), Vector2(0.996, 0.242), Vector2(0.996, 0.008), Vector2(0.004, 0.008))
	_quad_uv(b_br, b_bl, o_bl, o_br, ref_in, "platform_edge", Color.WHITE,
		Vector2(0.004, 0.492), Vector2(0.996, 0.492), Vector2(0.996, 0.258), Vector2(0.004, 0.258))
	_quad_uv(b_bl, b_fl, o_fl, o_bl, ref_in, "platform_edge", Color.WHITE,
		Vector2(0.004, 0.742), Vector2(0.996, 0.742), Vector2(0.996, 0.508), Vector2(0.004, 0.508))
	_quad_uv(b_fr, b_br, o_br, o_fr, ref_in, "platform_edge", Color.WHITE,
		Vector2(0.004, 0.992), Vector2(0.996, 0.992), Vector2(0.996, 0.758), Vector2(0.004, 0.758))

# ================== 2. LEFT SHED (FRAME + ROOF — FRONT HIGH, BACK LOW) ==================

func _left_shed() -> void:
	var cx := (L_X0 + L_X1) * 0.5
	var cz := (L_Z0 + L_Z1) * 0.5
	var hx := (L_X1 - L_X0) * 0.5
	var hz := (L_Z1 - L_Z0) * 0.5
	var px := hx - L_POST * 0.5
	var pz := hz - L_POST * 0.5

	var y_back := L_BACK_H
	var y_front := L_FRONT_H
	var header_cy_b := y_back - 0.09
	var header_cy_f := y_front - 0.09
	var tie_drop := 0.69                 # jarak tie beam di bawah puncak tiang
	var y_tie := y_front - tie_drop      # tie beam depan (gantung lentera + bracket besi)
	var y_tie_b := y_back - tie_drop     # tie beam belakang (tinggi relatif sama)
	var y_girt_side := DECK_TOP + 0.95   # girt tengah samping (kiri saja)
	var y_tool := 1.30                   # rel rak alat dinding belakang (di bawah tie beam belakang)
	var dado_h := 0.74
	var y_dado_top := DECK_TOP + dado_h

	# ---- 4 tiang sudut + umpak batu (depan tinggi, belakang rendah) ----
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var x: float = cx + float(sx) * px
			var z: float = cz + float(sz) * pz
			var post_top: float = (header_cy_f if sz > 0.0 else header_cy_b) + 0.06
			_prism_post(x, z, DECK_TOP, post_top, L_POST * 0.5, 0.03)
			_post_stone(x, z, 0.30)
			
	# ---- Header atas depan & belakang (overhang 0.04) ----
	add_beam(Vector3(cx - hx - 0.04, header_cy_f, cz + pz), Vector3(cx + hx + 0.04, header_cy_f, cz + pz), 0.12, 0.12, Vector3.BACK, "rough_beam")
	add_beam(Vector3(cx - hx - 0.04, header_cy_b, cz - pz), Vector3(cx + hx + 0.04, header_cy_b, cz - pz), 0.12, 0.12, Vector3.BACK, "rough_beam")

	# ---- Side top plates (miring: depan tinggi -> belakang rendah) ----
	for sx in [-1.0, 1.0]:
		var x_side: float = cx + float(sx) * px
		add_beam(Vector3(x_side, header_cy_b, cz - pz), Vector3(x_side, header_cy_f, cz + pz), 0.10, 0.11, Vector3.RIGHT, "rough_beam")

	# ---- TIE BEAM KELILING: semua datar & sejajar di ketinggian y_tie ----
	# Depan
	add_beam(
		Vector3(cx - hx - 0.05, y_tie, cz + pz),
		Vector3(cx + hx + 0.05, y_tie, cz + pz),
		0.13, 0.12, Vector3.BACK, "rough_beam"
	)
	# Belakang (digeser 0.03 ke belakang biar nggak tabrakan dengan header belakang)
	add_beam(
		Vector3(cx - hx - 0.05, y_tie, cz - pz - 0.03),
		Vector3(cx + hx + 0.05, y_tie, cz - pz - 0.03),
		0.13, 0.12, Vector3.BACK, "rough_beam"
	)
	# Kiri & kanan (DATAR dari tiang belakang ke tiang depan, bukan miring)
	for sx in [-1.0, 1.0]:
		var x_tie_side: float = cx + float(sx) * px
		add_beam(
			Vector3(x_tie_side, y_tie, cz - pz),
			Vector3(x_tie_side, y_tie, cz + pz),
			0.13, 0.12, Vector3.RIGHT, "rough_beam"
		)
		

	# ---- Side girt tengah: HANYA sisi kiri (kanan dekat tungku dibiarkan terbuka) ----
	var x_side_l: float = cx - px
	add_beam(Vector3(x_side_l, y_girt_side, cz - pz), Vector3(x_side_l, y_girt_side, cz + pz), 0.09, 0.08, Vector3.RIGHT, "rough_beam")

	# ---- Tool rack rail dinding belakang ----
	add_beam(
		Vector3(cx - px + 0.05, y_tool, cz - pz + 0.055),
		Vector3(cx + px - 0.05, y_tool, cz - pz + 0.055),
		0.09, 0.055, Vector3.BACK, "rough_beam"
	)

	# ---- Dinding papan rendah: belakang + kiri saja (kanan & depan terbuka) ----
	_plank_wall(Vector3(cx - px, 0, cz - pz - 0.015), Vector3(cx + px, 0, cz - pz - 0.015), DECK_TOP, y_dado_top, 8, 0.03, true, false)
	_plank_wall(Vector3(cx - px - 0.015, 0, cz - pz), Vector3(cx - px - 0.015, 0, cz + pz), DECK_TOP, y_dado_top, 6, 0.03, true, false)

	# ---- Cap rail atas dinding rendah (back & left) ----
	add_beam(Vector3(cx - px, y_dado_top + 0.025, cz - pz), Vector3(cx + px, y_dado_top + 0.025, cz - pz), 0.10, 0.065, Vector3.BACK, "rough_beam")
	add_beam(Vector3(cx - px, y_dado_top + 0.025, cz - pz), Vector3(cx - px, y_dado_top + 0.025, cz + pz), 0.10, 0.065, Vector3.RIGHT, "rough_beam")

	# ---- Knee braces: hanya 4 sudut atas ----
	var brace_h := 0.32
	var brace_run := 0.32
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		add_beam(
			Vector3(cx + sxf * px, y_tie - brace_h, cz + pz),
			Vector3(cx + sxf * (px - brace_run), y_tie - 0.035, cz + pz),
			0.085, 0.075, Vector3.BACK, "rough_beam"
		)
		add_beam(
			Vector3(cx + sxf * px, header_cy_b - brace_h, cz - pz),
			Vector3(cx + sxf * (px - brace_run), header_cy_b - 0.03, cz - pz),
			0.085, 0.075, Vector3.BACK, "rough_beam"
		)

	# ---- Collar / bracket besi di sambungan kolom ----
	var iron_col := Color(0.36, 0.38, 0.42)
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		for yc in [y_tie, header_cy_f]:
			var ycf: float = float(yc)
			var ppos := Vector3(cx + sxf * px, ycf, cz + pz)
			add_box(ppos, Vector3(L_POST + 0.022, 0.085, L_POST + 0.022), "iron", iron_col)
		var bpos := Vector3(cx + sxf * px, header_cy_b, cz - pz)
		add_box(bpos, Vector3(L_POST + 0.022, 0.085, L_POST + 0.022), "iron", iron_col)

	# ---- Lentera gantung (digeser ke kanan dari tengah) ----
	var lamp_x := cx + 0.28
	var lamp_z := cz + pz - 0.02
	_hanging_lantern(Vector3(lamp_x, y_tie, lamp_z))
		# ---- Isi shed: rak alat, meja kerja, pot alat ----
	_shed_contents(cx, cz, px, pz, y_tool, y_dado_top + 0.075)
	
	# ================= ROOF: PAPAN 3D ACAK + PURLIN EARS + STRAP SUDUT =================
	var ox0 := L_X0 - 0.08
	var ox1 := L_X1 + 0.06
	var oz0 := L_Z0 - 0.10
	var oz1 := L_Z1 + 0.20
	var total_w := ox1 - ox0

	var roof_back_y := y_back + 0.02
	var roof_front_y := y_front + 0.02
	var dz := oz1 - oz0
	var dy := roof_front_y - roof_back_y
	var slope_len := sqrt(dz * dz + dy * dy)

	var x_dir := Vector3(1.0, 0.0, 0.0)
	var z_dir := Vector3(0.0, dy, dz).normalized()
	var y_dir := Vector3(0.0, dz, -dy).normalized()
	var roof_basis := Basis(x_dir, y_dir, z_dir)
	var origin_back := Vector3(cx, roof_back_y, oz0)

	# Rafters 5 buah
	for i in 5:
		var t := float(i) / 4.0
		var rx := lerpf(ox0 + 0.12, ox1 - 0.12, t)
		var r0 := Vector3(rx, roof_back_y - 0.045, oz0 + 0.05)
		var r1 := Vector3(rx, roof_front_y - 0.045, oz1 - 0.05)
		add_beam(r0, r1, 0.07, 0.085, Vector3.RIGHT, "rough_beam")

	# 2 Purlin melintang + ears nongol
	var purlin_lz := [slope_len * 0.13, slope_len * 0.87]
	var ear_out := 0.065
	var px0 := ox0 - ear_out
	var px1 := ox1 + ear_out
	for lz_f in purlin_lz:
		var lz_p: float = float(lz_f)
		var pc := origin_back + y_dir * (-0.045) + z_dir * lz_p
		add_box(pc, Vector3(px1 - px0, 0.084, 0.085), "rough_beam", Color(0.92, 0.88, 0.82), roof_basis)

	# Bagi lebar papan acak
	var np := 12
	var weights: Array[float] = []
	var wsum := 0.0
	for i in np:
		var w := _rng.randf_range(0.72, 1.28)
		weights.append(w)
		wsum += w

	var gap_p := 0.006
	var strip_x0: Array[float] = []
	var strip_x1: Array[float] = []
	var x_cur := ox0
	for i in np:
		var pw := total_w * (weights[i] / wsum) - gap_p
		strip_x0.append(x_cur)
		strip_x1.append(x_cur + pw)
		x_cur += pw + gap_p

	var plank_th_base := 0.072

	for i in np:
		var xa := strip_x0[i]
		var xb := strip_x1[i]
		var pw := xb - xa
		var lx_c := (xa + xb) * 0.5 - cx
		var cell := _pick("wood_plank")

		var lz0 := _rng.randf_range(-0.022, 0.030)
		var lz1 := slope_len + _rng.randf_range(-0.028, 0.042)
		var th_base := plank_th_base + _rng.randf_range(-0.006, 0.006)

		var k_base := _rng.randf_range(0.66, 1.14)
		var tint := Color(k_base, k_base * _rng.randf_range(0.96, 1.04), k_base * _rng.randf_range(0.92, 1.02))

		var has_joint := (_rng.randf() < 0.55) and (i > 0) and (i < np - 1)
		if has_joint:
			var lj := lerpf(lz0, lz1, _rng.randf_range(0.25, 0.75))
			var jgap := 0.008

			var z1a := lz0
			var z1b := lj - jgap * 0.5
			var c1 := origin_back + x_dir * lx_c + y_dir * (th_base * 0.5) + z_dir * ((z1a + z1b) * 0.5)
			add_box(c1, Vector3(pw, th_base, z1b - z1a), cell, tint, roof_basis)

			var z2a := lj + jgap * 0.5
			var z2b := lz1
			var lx_c2 := lx_c + _rng.randf_range(-0.007, 0.007)
			var pw2 := pw + _rng.randf_range(-0.006, 0.006)
			var th2 := th_base + _rng.randf_range(-0.005, 0.005)
			var k2 := clampf(k_base * _rng.randf_range(0.68, 1.22), 0.52, 1.22)
			if absf(k2 - k_base) < 0.12:
				k2 = k_base * (0.78 if _rng.randf() < 0.5 else 1.16)
			var tint2 := Color(k2, k2 * _rng.randf_range(0.95, 1.03), k2 * _rng.randf_range(0.90, 1.00))
			var c2 := origin_back + x_dir * lx_c2 + y_dir * (th2 * 0.5) + z_dir * ((z2a + z2b) * 0.5)
			add_box(c2, Vector3(pw2, th2, z2b - z2a), cell, tint2, roof_basis)
		else:
			var c_full := origin_back + x_dir * lx_c + y_dir * (th_base * 0.5) + z_dir * ((lz0 + lz1) * 0.5)
			add_box(c_full, Vector3(pw, th_base, lz1 - lz0), cell, tint, roof_basis)

	# Dark sheathing sheet di bawah celah papan (mengisi seluruh celah memanjang & sambungan)
	var gc := origin_back + y_dir * 0.008 + z_dir * (slope_len * 0.5)
	add_box(gc, Vector3(total_w - 0.04, 0.008, slope_len - 0.04), "wood_dark", Color(0.05, 0.035, 0.025), roof_basis)

	# 4 Plat besi strap sudut (horizontal, mengapit purlin ears)
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		for lz_f in purlin_lz:
			var lz_p: float = float(lz_f)
			var ly_top := plank_th_base + 0.004
			_iron_strap_corner(origin_back, roof_basis, sxf, total_w, lz_p, ly_top)
			
func _hanging_lantern(a: Vector3) -> void:
	# a = titik gantung (tengah tie beam depan, tinggi y_tie)
	var iron_dk := Color(0.30, 0.32, 0.36)
	var iron_hi := Color(0.48, 0.50, 0.54)
	var glass := Color(1.0, 0.92, 0.70)

	# Boss besi di bawah tie beam
	add_frustum(a + Vector3(0, -0.055, 0), 0.036, 0.026, 0.024, 6, "iron", iron_dk, Basis.IDENTITY, true, false)

	# Rantai: 3 mata rantai bergantian arah
	for i in 3:
		var ly := a.y - 0.105 - float(i) * 0.058
		var sz := Vector3(0.024, 0.060, 0.009) if i % 2 == 0 else Vector3(0.009, 0.060, 0.024)
		add_box(Vector3(a.x, ly, a.z), sz, "iron", iron_hi)

	var y_top := a.y - 0.27

	# Cincin kecil di puncak + atap kerucut besi + bibir atap
	add_frustum(Vector3(a.x, y_top, a.z), 0.028, 0.020, 0.022, 6, "iron", iron_hi, Basis.IDENTITY, true, false)
	add_frustum(Vector3(a.x, y_top - 0.07, a.z), 0.090, 0.028, 0.07, 6, "iron", iron_dk, Basis.IDENTITY, false, false)
	add_frustum(Vector3(a.x, y_top - 0.082, a.z), 0.096, 0.096, 0.012, 6, "iron", iron_hi, Basis.IDENTITY, true, true)

	# Badan kaca amber
	var g_top := y_top - 0.082
	var g_h := 0.17
	var g_bot := g_top - g_h
	add_frustum(Vector3(a.x, g_bot, a.z), 0.058, 0.070, g_h, 6, "lantern_glass", glass, Basis.IDENTITY, false, false)

	# 4 rusuk besi tegak di sudut kaca
	for r in [Vector2(0.066, 0.0), Vector2(-0.066, 0.0), Vector2(0.0, 0.066), Vector2(0.0, -0.066)]:
		var rv: Vector2 = r
		add_box(Vector3(a.x + rv.x, g_bot + g_h * 0.5, a.z + rv.y), Vector3(0.013, g_h + 0.01, 0.013), "iron", iron_dk)

	# Bibir bawah + dudukan + ujung runcing
	add_frustum(Vector3(a.x, g_bot - 0.012, a.z), 0.082, 0.082, 0.012, 6, "iron", iron_hi, Basis.IDENTITY, true, true)
	add_frustum(Vector3(a.x, g_bot - 0.042, a.z), 0.045, 0.078, 0.030, 6, "iron", iron_dk, Basis.IDENTITY, false, false)
	add_frustum(Vector3(a.x, g_bot - 0.072, a.z), 0.010, 0.028, 0.030, 4, "iron", iron_hi, Basis.IDENTITY, false, false)
	
func _iron_strap_corner(origin_back: Vector3, roof_basis: Basis, sx: float, total_w: float, lz: float, ly_top: float) -> void:
	var x_dir := roof_basis.x
	var y_dir := roof_basis.y
	var z_dir := roof_basis.z
	var iron_col := Color(0.34, 0.36, 0.40)
	var iron_hi := Color(0.42, 0.44, 0.48)
	var th := 0.016

	# Posisi luar (di atas purlin ear) & dalam
	var lx_outer := sx * (total_w * 0.5 + 0.058)
	var strap_len := 0.30
	var lx_inner := lx_outer - sx * strap_len
	var lx_tip_base := lx_inner + sx * 0.055
	var zw := 0.036
	var tip_w := 0.010

	var ly_bot := ly_top
	var ly_plate := ly_top + th

	# 6 titik perimeter strap (bentuk panah/runcing ke tengah)
	var p2d: Array[Vector2] = [
		Vector2(lx_outer, lz - zw),
		Vector2(lx_tip_base, lz - zw),
		Vector2(lx_inner, lz - tip_w),
		Vector2(lx_inner, lz + tip_w),
		Vector2(lx_tip_base, lz + zw),
		Vector2(lx_outer, lz + zw),
	]
	var bot_pts: Array = []
	var top_pts: Array = []
	for v in p2d:
		bot_pts.append(origin_back + x_dir * v.x + y_dir * ly_bot + z_dir * v.y)
		top_pts.append(origin_back + x_dir * v.x + y_dir * ly_plate + z_dir * v.y)

	var lx_mid := (lx_outer + lx_inner) * 0.5
	var ref_top := origin_back + x_dir * lx_mid + y_dir * (ly_bot - 0.5) + z_dir * lz
	var ref_bot := origin_back + x_dir * lx_mid + y_dir * (ly_plate + 0.5) + z_dir * lz
	var ref_mid := origin_back + x_dir * lx_mid + y_dir * ((ly_bot + ly_plate) * 0.5) + z_dir * lz

	# Top & bottom face (hexagon convex, triangle fan via _face)
	_face(top_pts, ref_top, "iron", iron_hi)
	_face(bot_pts, ref_bot, "iron", iron_col)

	# Side walls
	for i in p2d.size():
		var j := (i + 1) % p2d.size()
		_face([top_pts[i], top_pts[j], bot_pts[j], bot_pts[i]], ref_mid, "iron", iron_col)

	# Lip turun mengapit purlin ear di sisi luar
	var lip_c := origin_back + x_dir * (lx_outer + sx * 0.006) + y_dir * (ly_top - 0.036) + z_dir * lz
	add_box(lip_c, Vector3(0.018, 0.090, zw * 2.0 + 0.008), "iron", iron_col, roof_basis)
				
# ================== 3. CENTER FORGE & CHIMNEY ==================

func _center_forge() -> void:
	var y0 := DECK_TOP
	var x0 := F_X - F_W * 0.5
	var x1 := F_X + F_W * 0.5
	var z0 := F_Z - F_D * 0.5
	var z1 := F_Z + F_D * 0.5
	var y_plinth := y0 + 0.32
	var y_hearth := y0 + F_H

	var pal_arch: Array = [
		Color(0.88, 0.84, 0.78), Color(0.78, 0.76, 0.72),
		Color(0.94, 0.88, 0.80), Color(0.72, 0.70, 0.68),
	]
	var wall_base := Color(1.0, 0.98, 0.95)

	# ================= 1. PLINTH (ash arch + firewood logs) =================
	var ash_aw := 0.14
	var ash_sill := y0 + 0.04
	var ash_spring := y0 + 0.10
	var ash_depth := 0.24
	var z_ash_back := z1 - ash_depth

	_masonry_box(Vector3(F_X, (y0 + y_plinth) * 0.5, (z0 + z_ash_back) * 0.5),
		Vector3(F_W, y_plinth - y0, z_ash_back - z0), wall_base, ["ny", "pz"])
	_masonry_box(Vector3(F_X, (y0 + ash_sill) * 0.5, (z_ash_back + z1) * 0.5),
		Vector3(F_W, ash_sill - y0, z1 - z_ash_back), wall_base, ["ny", "nz"])
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var bw := 0.5 * F_W - ash_aw
		var bx := F_X + sxf * (ash_aw + bw * 0.5)
		_masonry_box(Vector3(bx, (ash_sill + y_plinth) * 0.5, (z_ash_back + z1) * 0.5),
			Vector3(bw, y_plinth - ash_sill, z1 - z_ash_back), wall_base, ["ny", "nz"])
	var ash_top := ash_spring + ash_aw
	_masonry_box(Vector3(F_X, (ash_top + y_plinth) * 0.5, (z_ash_back + z1) * 0.5),
		Vector3(ash_aw * 2.0, y_plinth - ash_top, z1 - z_ash_back), wall_base, ["ny", "nz"])

	_arch_trim(Vector3(x0, y0, z1), Vector3.RIGHT, Vector3.UP, Vector3.BACK,
		F_W * 0.5, ash_sill - y0, ash_spring - y0, ash_aw, 0.08, 5, pal_arch, 0.085, 0.065)
	add_box(Vector3(F_X, ash_sill + 0.01, z1 + 0.03), Vector3(0.34, 0.04, 0.08),
		"curb_stone", Color(0.84, 0.80, 0.74), Basis.IDENTITY, ["ny", "nz"], 0.65, "py")
	# Kayu bakar kecil & bara di ceruk bawah (ala referensi)
	add_beam(Vector3(F_X - 0.11, ash_sill + 0.035, z1 - 0.16), Vector3(F_X + 0.06, ash_sill + 0.045, z1 - 0.03),
		0.045, 0.045, Vector3.UP, "beam_worn", Color(0.68, 0.52, 0.38))
	add_beam(Vector3(F_X + 0.09, ash_sill + 0.035, z1 - 0.16), Vector3(F_X - 0.04, ash_sill + 0.055, z1 - 0.04),
		0.042, 0.042, Vector3.UP, "beam_worn", Color(0.58, 0.44, 0.32))
	_forge_coals(Vector3(F_X, ash_sill, z1 - 0.12), 0.20, 0.14, 3, 0.7)

	# ================= 2. FIREBOX =================
	var fb_aw := 0.24
	var fb_sill := y_plinth + 0.04
	var fb_spring := y_plinth + 0.20
	var z_cav_back := z1 - 0.36

	var side_w := 0.5 * F_W - fb_aw
	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var wxs := F_X + sxf * (fb_aw + side_w * 0.5)
		_masonry_box(Vector3(wxs, (y_plinth + y_hearth) * 0.5, (z0 + z1) * 0.5),
			Vector3(side_w, y_hearth - y_plinth, z1 - z0), wall_base, ["ny"])
	_masonry_box(Vector3(F_X, (y_plinth + y_hearth) * 0.5, (z0 + z_cav_back) * 0.5),
		Vector3(fb_aw * 2.0, y_hearth - y_plinth, z_cav_back - z0), wall_base, ["ny", "px", "nx"])
	_masonry_box(Vector3(F_X, (y_plinth + fb_sill) * 0.5, (z_cav_back + z1) * 0.5),
		Vector3(fb_aw * 2.0, fb_sill - y_plinth, z1 - z_cav_back), wall_base, ["ny", "nz", "px", "nx"])
	var fb_top_open := fb_spring + fb_aw
	_masonry_box(Vector3(F_X, (fb_top_open + y_hearth) * 0.5, (z_cav_back + z1) * 0.5),
		Vector3(fb_aw * 2.0, y_hearth - fb_top_open, z1 - z_cav_back), wall_base, ["nz", "px", "nx"])

	_arch_trim(Vector3(x0, y_plinth, z1), Vector3.RIGHT, Vector3.UP, Vector3.BACK,
		F_W * 0.5, fb_sill - y_plinth, fb_spring - y_plinth, fb_aw, 0.10, 7, pal_arch, 0.095, 0.075)

	# Batu mantel tipis & bibir hearth yang lembut (menyegel transisi kotak firebox ke hood chamfered)
	add_box(Vector3(F_X, y_hearth + 0.015, F_Z), Vector3(F_W + 0.04, 0.036, F_D + 0.04),
		"curb_stone", Color(0.82, 0.78, 0.72), Basis.IDENTITY, [], 0.65, "py")
	for i in 3:
		var lx := F_X + (float(i) - 1.0) * 0.22
		add_box(Vector3(lx, fb_sill + 0.01, z1 + 0.04), Vector3(0.20, 0.06, 0.09),
			"curb_stone", Color(0.88, 0.84, 0.76), Basis.IDENTITY, ["ny", "nz"], 0.65, "py")

	# Cahaya bara belakang, batu bara, kayu, & api
	add_box(Vector3(F_X, fb_sill + 0.14, z_cav_back + 0.015), Vector3(0.40, 0.24, 0.02),
		"canvas_cream", Color(0.55, 0.20, 0.06), Basis.IDENTITY, ["nz"])
	_forge_coals(Vector3(F_X, fb_sill, (z_cav_back + z1) * 0.5 + 0.02), 0.44, 0.28, 9, 1.0)
	add_beam(Vector3(F_X - 0.18, fb_sill + 0.06, -0.50), Vector3(F_X + 0.16, fb_sill + 0.07, -0.44),
		0.055, 0.055, Vector3.UP, "wood_dark", Color(0.14, 0.09, 0.06))
	add_beam(Vector3(F_X - 0.12, fb_sill + 0.065, -0.40), Vector3(F_X + 0.18, fb_sill + 0.08, -0.52),
		0.050, 0.050, Vector3.UP, "wood_dark", Color(0.18, 0.11, 0.07))
	for i in 5:
		var fx := F_X + _rng.randf_range(-0.15, 0.15)
		var fz := -0.46 + _rng.randf_range(-0.08, 0.08)
		var fh := _rng.randf_range(0.14, 0.28)
		var fcol := Color(1.0, 0.55, 0.14) if i % 2 == 0 else Color(1.0, 0.80, 0.30)
		add_frustum(Vector3(fx, fb_sill + 0.07, fz), _rng.randf_range(0.035, 0.06), 0.008,
			fh, 4, "canvas_cream", fcol, Basis.IDENTITY, false, false)

	# ================= 3. HOOD (piramida terpancung) + CEROBONG LURUS + MAHKOTA (ala konsep) =================
	# [y, lebar, dalam, chamfer, jitter, warna] -> sudut sedikit membulat, sisi lurus, bukan bentuk vas
	var stack_rings: Array = [
		[y_hearth + 0.035, 1.18, 1.12, 0.05, 0.0, Color(1.0, 0.98, 0.95)],
		[y_hearth + 0.16, 1.14, 1.08, 0.05, 0.006, Color(1.0, 0.98, 0.95)],
		[F_HOOD_TOP - 0.20, 0.70, 0.65, 0.04, 0.008, Color(0.98, 0.96, 0.93)],
		[F_HOOD_TOP, 0.64, 0.60, 0.04, 0.006, Color(0.97, 0.95, 0.92)],
		[3.55, 0.61, 0.57, 0.035, 0.008, Color(0.96, 0.94, 0.92)],
		[F_CHIM_TOP, 0.59, 0.55, 0.035, 0.0, Color(0.95, 0.93, 0.91)],
	]
	_build_lofted_chimney(stack_rings)
	_chimney_crown(F_CHIM_TOP - 0.01, 0.74, 0.70, 0.17)

# ================== 4. RIGHT SHED (GABLE ARMORY, FULL DEPTH) ==================

func _right_shed() -> void:
	var cx := (R_X0 + R_X1) * 0.5
	var cz := (R_Z0 + R_Z1) * 0.5
	var hx := (R_X1 - R_X0) * 0.5
	var hz := (R_Z1 - R_Z0) * 0.5
	var px := hx - R_POST * 0.5
	var pz := hz - R_POST * 0.5

	var oz0 := cz - pz - 0.18
	var oz1 := cz + pz + 0.18
	var ox := px + 0.24
	var ridge_y_top := R_RIDGE + 0.04
	var eave_y_top := R_EAVE + 0.04
	var y_tie := R_EAVE - 0.07        # balok ikat depan/belakang
	var wall_top := R_EAVE - 0.04

	# ---- 4 tiang sudut + umpak batu (KANAN) ----
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var x: float = cx + float(sx) * px
			var z: float = cz + float(sz) * pz
			_prism_post(x, z, DECK_TOP, y_tie, R_POST * 0.5, 0.03)
			_post_stone(x, z, 0.30)
			
	# ---- Balok samping (duduk di atas tiang) ----
	for sx in [-1.0, 1.0]:
		var x: float = cx + float(sx) * px
		add_beam(Vector3(x, R_EAVE, cz - pz - 0.14), Vector3(x, R_EAVE, cz + pz + 0.14), 0.14, 0.14, Vector3.RIGHT, "rough_beam")
		# penyangga miring samping
		for sz in [-1.0, 1.0]:
			var z: float = cz + float(sz) * pz
			add_beam(Vector3(x, y_tie - 0.42, z), Vector3(x, y_tie, z - float(sz) * 0.40), 0.09, 0.09, Vector3.RIGHT, "rough_beam")

	# ---- Rangka segitiga depan & belakang ----
	var half_x := px * 0.48
	var half_y := lerpf(ridge_y_top, eave_y_top, half_x / ox) - 0.11
	for sz in [-1.0, 1.0]:
		var z: float = cz + float(sz) * pz
		add_beam(Vector3(cx - px - 0.14, y_tie, z), Vector3(cx + px + 0.14, y_tie, z), 0.15, 0.15, Vector3.BACK, "rough_beam")
		add_beam(Vector3(cx, y_tie, z), Vector3(cx, ridge_y_top - 0.10, z), 0.13, 0.12, Vector3.RIGHT, "rough_beam")
		for sx in [-1.0, 1.0]:
			var sxf: float = float(sx)
			# kaki kuda-kuda nempel di bawah atap
			var x_end := px + 0.08
			var y_end := lerpf(ridge_y_top, eave_y_top, x_end / ox) - 0.11
			add_beam(Vector3(cx, ridge_y_top - 0.11, z), Vector3(cx + sxf * x_end, y_end, z), 0.11, 0.13, Vector3.BACK, "rough_beam")
			# skor diagonal dari tiang tengah
			add_beam(Vector3(cx, y_tie + 0.09, z), Vector3(cx + sxf * half_x, half_y, z), 0.09, 0.09, Vector3.BACK, "rough_beam")
			# penyangga miring tiang
			add_beam(Vector3(cx + sxf * px, y_tie - 0.45, z), Vector3(cx + sxf * (px - 0.43), y_tie - 0.04, z), 0.10, 0.09, Vector3.BACK, "rough_beam")

	# ---- Dinding: belakang + kanan saja (kiri terbuka) ----
	_plank_wall(Vector3(cx - px, 0, cz - pz - 0.015), Vector3(cx + px, 0, cz - pz - 0.015), DECK_TOP, wall_top, 10, 0.04, true, false)
	_plank_wall(Vector3(cx + px + 0.015, 0, cz - pz), Vector3(cx + px + 0.015, 0, cz + pz), DECK_TOP, wall_top, 10, 0.04, true, false)

	# ---- Gable belakang: papan tegak, pas mengikuti miring atap ----
	var zb := cz - pz - 0.03
	var n := 14
	for i in n:
		var xa := lerpf(-px, px, float(i) / n) + 0.005
		var xb := lerpf(-px, px, float(i + 1) / n) - 0.005
		var ya := lerpf(ridge_y_top, eave_y_top, absf(xa) / ox) - 0.05
		var yb := lerpf(ridge_y_top, eave_y_top, absf(xb) / ox) - 0.05
		var k := _vary(0.10)
		var cell := _pick("wood_plank")
		for side in [-1.0, 1.0]:
			var zf: float = zb + float(side) * 0.02
			_face([Vector3(cx + xa, wall_top, zf), Vector3(cx + xb, wall_top, zf), Vector3(cx + xb, yb, zf), Vector3(cx + xa, ya, zf)],
				Vector3(cx + (xa + xb) * 0.5, (wall_top + ya) * 0.5, zb), cell, Color(k, k, k))

	# ---- Ridge dalam + rafter ----
	add_beam(Vector3(cx, R_RIDGE - 0.09, oz0 + 0.10), Vector3(cx, R_RIDGE - 0.09, oz1 - 0.10), 0.14, 0.14, Vector3.RIGHT, "rough_beam")
	for i in 6:
		var rz := lerpf(oz0 + 0.14, oz1 - 0.14, float(i) / 5.0)
		for sx in [-1.0, 1.0]:
			add_beam(Vector3(cx, ridge_y_top - 0.07, rz), Vector3(cx + float(sx) * ox, eave_y_top - 0.07, rz), 0.085, 0.10, Vector3.BACK, "rough_beam")
	# ================= ATAP: PAPAN ACAK NATURAL =================
	var dy := ridge_y_top - eave_y_top
	var slope_len := sqrt(ox * ox + dy * dy)
	var dark_col := Color(0.05, 0.035, 0.025)

	for sx in [-1.0, 1.0]:
		var sxf: float = float(sx)
		var z_dir := Vector3(sxf * ox, -dy, 0.0).normalized() # turun dari puncak ke pinggir
		var y_dir := Vector3(sxf * dy, ox, 0.0).normalized()  # normal atap
		var bas := Basis(y_dir.cross(z_dir), y_dir, z_dir)

		var np := 11
		var weights: Array[float] = []
		var wsum := 0.0
		for i in np:
			var w := _rng.randf_range(0.72, 1.28)
			weights.append(w)
			wsum += w

		var z_cur := oz0
		for i in np:
			var full_w := (oz1 - oz0) * weights[i] / wsum
			var pw := full_w - 0.008
			var origin := Vector3(cx, ridge_y_top, z_cur + full_w * 0.5)
			var cell := _pick("wood_plank")
			var th := 0.062 + _rng.randf_range(-0.008, 0.008)
			var s0 := 0.0
			var s1 := slope_len + _rng.randf_range(-0.035, 0.075)
			var k := _rng.randf_range(0.66, 1.14)

			# Sebagian papan disambung dua potong
			var cuts: Array[float] = [s0, s1]
			if _rng.randf() < 0.5:
				cuts = [s0, slope_len * _rng.randf_range(0.30, 0.72), s1]

			for j in cuts.size() - 1:
				var a := cuts[j] + (0.004 if j > 0 else 0.0)
				var b := cuts[j + 1] - (0.004 if j < cuts.size() - 2 else 0.0)
				var kj := k if j == 0 else clampf(k * (0.78 if _rng.randf() < 0.5 else 1.18), 0.55, 1.22)
				var tint := Color(kj, kj * _rng.randf_range(0.95, 1.03), kj * _rng.randf_range(0.90, 1.00))
				var tj := th + _rng.randf_range(-0.004, 0.004)
				add_box(origin + y_dir * (tj * 0.5) + z_dir * ((a + b) * 0.5), Vector3(pw, tj, b - a), cell, tint, bas)

			z_cur += full_w

		# 1 sheathing sheet gelap per sisi atap menggantikan 10 gap strips
		var gap_sheet := Vector3(cx, ridge_y_top, (oz0 + oz1) * 0.5) + y_dir * 0.008 + z_dir * (slope_len * 0.5)
		add_box(gap_sheet, Vector3((oz1 - oz0) - 0.04, 0.008, slope_len - 0.05), "wood_dark", dark_col, bas)

		add_beam(Vector3(cx + sxf * ox, eave_y_top - 0.035, oz0), Vector3(cx + sxf * ox, eave_y_top - 0.035, oz1), 0.05, 0.08, Vector3.RIGHT, "rough_beam")

	# ================= KAYU GLONDONG DI PUNCAK =================
	var r := 0.12
	var log_len := (oz1 - oz0) + 0.24
	var start := Vector3(cx, ridge_y_top + 0.11, oz0 - 0.12)
	var log_bas := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.UP) # sumbu log = Z
	add_frustum(start, r, r * 0.92, log_len, 8, "beam_worn", Color(0.95, 0.84, 0.72), log_bas, false, false)

	# Tutup ujung log memakai log_end atlas
	var mid := start + Vector3(0, 0, log_len * 0.5)
	for end_i in 2:
		var c := start + Vector3(0, 0, log_len * float(end_i))
		var er := r if end_i == 0 else r * 0.92
		var n_out := Vector3(0, 0, -1.0 if end_i == 0 else 1.0)
		var lr := _cell_rect("log_end")
		for i in 8:
			var a0 := TAU * float(i) / 8.0
			var a1 := TAU * float(i + 1) / 8.0
			var d0 := Vector2(cos(a0), sin(a0))
			var d1 := Vector2(cos(a1), sin(a1))
			var p0 := c
			var p1 := c + Vector3(d0.x, d0.y, 0.0) * er
			var p2 := c + Vector3(d1.x, d1.y, 0.0) * er
			var u0 := Vector2(0.5, 0.5)
			var u1 := Vector2(0.5, 0.5) + d0 * 0.45
			var u2 := Vector2(0.5, 0.5) + d1 * 0.45
			if end_i == 0:
				_tri(p0, p2, p1, u0, u2, u1, "log_end", Color(1.0, 0.94, 0.86))
			else:
				_tri(p0, p1, p2, u0, u1, u2, "log_end", Color(1.0, 0.94, 0.86))
			var _m := mid; var _no := n_out


# ================== 5. PROPS HALAMAN KERJA + MARKERS ==================

func _scale_markers() -> void:
	var s := 0.78
	var sx := -2.85
	var sz := 1.15
	_stump(Vector3(sx, DECK_TOP, sz), s)
	_anvil(Vector3(sx, DECK_TOP + 0.43 * s, sz), s)
	_barrel(Vector3(sx - 0.52, DECK_TOP, 0.68))

	# Bellows di sisi kiri tungku (nozzle +X masuk ke sisi kiri tungku)
	_bellows(Vector3(-1.36, DECK_TOP, -1.08))
	# Tang panjang bersandar di sudut depan-kanan tiang shed kiri
	_long_tongs(Vector3(-1.22, DECK_TOP, 0.48))
	_ingot_pile(Vector3(F_X - 0.55, DECK_TOP, F_Z + 0.65))
	_right_interior()
	
func _stump(p: Vector3, s: float = 1.0) -> void:
	var bark := Color(0.80, 0.66, 0.52)
	add_frustum(p, 0.36 * s, 0.31 * s, 0.09 * s, 8, "beam_worn", bark, Basis.IDENTITY, false, false)
	add_frustum(p + Vector3(0, 0.09 * s, 0), 0.31 * s, 0.27 * s, 0.34 * s, 8, "beam_worn", Color(0.72, 0.58, 0.46), Basis.IDENTITY, false, false)
	var top_c := p + Vector3(0, 0.43 * s, 0)
	var rt := 0.27 * s
	for i in 8:
		var a0 := TAU * float(i) / 8.0
		var a1 := TAU * float(i + 1) / 8.0
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		_tri(top_c, top_c + Vector3(d1.x, 0.0, d1.y) * rt, top_c + Vector3(d0.x, 0.0, d0.y) * rt,
			Vector2(0.5, 0.5), Vector2(0.5, 0.5) + d1 * 0.45, Vector2(0.5, 0.5) + d0 * 0.45, "log_end", Color(1.0, 0.94, 0.86))
	for ang in [0.4, 2.3, 4.4]:
		var a: float = float(ang)
		var rp := p + Vector3(cos(a) * 0.34 * s, 0.03 * s, sin(a) * 0.34 * s)
		add_box(rp, Vector3(0.14, 0.06, 0.07) * s, "beam_worn", bark, Basis(Vector3.UP, -a), ["ny"])


func _anvil(b: Vector3, s: float = 1.0) -> void:
	# b = titik tengah alas landasan (di atas tunggul). Tanduk menghadap -X (kiri).
	var iron_dk := Color(0.40, 0.42, 0.47)
	var iron_col := Color(0.52, 0.54, 0.60)
	var iron_hi := Color(0.68, 0.70, 0.76)
	# Kaki
	add_box(b + Vector3(0, 0.03, 0) * s, Vector3(0.28, 0.06, 0.20) * s, "iron", iron_dk)
	# Pinggang
	add_box(b + Vector3(0, 0.10, 0) * s, Vector3(0.15, 0.10, 0.13) * s, "iron", iron_col)
	# Badan utama
	add_box(b + Vector3(0, 0.185, 0) * s, Vector3(0.36, 0.07, 0.20) * s, "iron", iron_col)
	# Plat tempa (permukaan atas terang)
	add_box(b + Vector3(0.02, 0.228, 0) * s, Vector3(0.30, 0.016, 0.205) * s, "iron", iron_hi)
	# Tanduk runcing ke kiri (sumbu = -X), pendek
	var horn_basis := Basis(Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 1, 0))
	add_frustum(b + Vector3(-0.18, 0.19, 0) * s, 0.052 * s, 0.012 * s, 0.14 * s, 8, "iron", iron_col, horn_basis, true, false)
	# Tumit belakang (kanan)
	add_box(b + Vector3(0.21, 0.178, 0) * s, Vector3(0.07, 0.055, 0.17) * s, "iron", iron_dk)
	# Lubang hardy kecil di plat
	add_box(b + Vector3(0.11, 0.238, 0) * s, Vector3(0.03, 0.006, 0.03) * s, "iron", Color(0.12, 0.12, 0.14))
	
func _barrel_r(y: float) -> float:
	# Radius tong di ketinggian y (0..0.52): menggembung di tengah
	if y < 0.26:
		return lerpf(0.205, 0.240, y / 0.26)
	return lerpf(0.240, 0.205, (y - 0.26) / 0.26)


func _barrel(p: Vector3) -> void:
	var wood := Color(0.82, 0.70, 0.56)
	var iron_col := Color(0.50, 0.52, 0.58)
	var seg := 12
	# Badan tong solid 12-sisi halus memakai cell barrel_staves
	add_frustum(p, 0.205, 0.240, 0.26, seg, "barrel_staves", wood, Basis.IDENTITY, false, false)
	add_frustum(p + Vector3(0, 0.26, 0), 0.240, 0.205, 0.26, seg, "barrel_staves", wood, Basis.IDENTITY, false, false)
	# 3 ring besi utama (bawah, tengah atas, bibir atas)
	for hy in [0.08, 0.34]:
		var y0: float = float(hy)
		add_frustum(p + Vector3(0, y0, 0), _barrel_r(y0) + 0.010, _barrel_r(y0 + 0.038) + 0.010, 0.038, seg, "iron", iron_col, Basis.IDENTITY, false, false)
	add_frustum(p + Vector3(0, 0.495, 0), 0.209, 0.209, 0.025, seg, "iron", iron_col, Basis.IDENTITY, false, false)
	# Bibir kayu, dinding dalam, dan permukaan air (air = surface terpisah "water")
	var pc := Vector3(p.x, 0.0, p.z)
	var y_rim := p.y + 0.52
	var y_water := p.y + 0.44
	var r_out := 0.205
	var r_in := 0.176
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var d0 := Vector3(cos(a0), 0.0, sin(a0))
		var d1 := Vector3(cos(a1), 0.0, sin(a1))
		var dm := (d0 + d1).normalized()
		var o0 := pc + d0 * r_out + Vector3(0, y_rim, 0)
		var o1 := pc + d1 * r_out + Vector3(0, y_rim, 0)
		var n1 := pc + d1 * r_in + Vector3(0, y_rim, 0)
		var n0 := pc + d0 * r_in + Vector3(0, y_rim, 0)
		_face([o0, o1, n1, n0], Vector3(p.x, y_rim - 0.3, p.z), "plank_worn", Color(0.70, 0.58, 0.46))
		var w0 := pc + d0 * r_in + Vector3(0, y_water, 0)
		var w1 := pc + d1 * r_in + Vector3(0, y_water, 0)
		_face([n0, n1, w1, w0], pc + dm * 0.8 + Vector3(0, (y_rim + y_water) * 0.5, 0), "wood_dark", Color(0.62, 0.50, 0.40))
	_water_disc(Vector3(p.x, y_water, p.z), r_in, seg)
	

func _water_disc(c: Vector3, r: float, seg: int) -> void:
	# Surface terpisah (_stw) -> bisa diganti material/shader air sendiri.
	# UV memakai sel "water" di atlas, jadi material atlas yang sama langsung menampilkan air.
	_has_water = true
	var rc := _cell_rect("water")
	for i in seg:
		var a0 := TAU * float(i) / float(seg)
		var a1 := TAU * float(i + 1) / float(seg)
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		var corners: Array[Vector3] = [c, c + Vector3(d0.x, 0.0, d0.y) * r, c + Vector3(d1.x, 0.0, d1.y) * r]
		var uvs: Array[Vector2] = [Vector2(0.5, 0.5), Vector2(0.5, 0.5) + d0 * 0.45, Vector2(0.5, 0.5) + d1 * 0.45]
		for k in 3:
			_stw.set_normal(Vector3.UP)
			_stw.set_uv(rc.position + rc.size * uvs[k])
			_stw.add_vertex(corners[k])


# ================== 5b. ISI SHED KIRI (rak alat, meja kerja, pot alat, tong air) ==================

func _shed_contents(cx: float, cz: float, px: float, pz: float, y_tool: float, y_rail_top: float) -> void:
	var z_back := cz - pz
	var z_hang := z_back + 0.11
	var y_h := y_tool - 0.02

	# Papan backing rel + kait besi
	_rail_backing(cx, z_back + 0.035, y_tool, px)

	# Palu gantung (variasi bentuk)
	_hammer_hung(Vector3(cx - 0.64, y_h, z_hang), 1.18, 0)
	_hammer_hung(Vector3(cx - 0.48, y_h, z_hang), 1.00, 1)
	_hammer_hung(Vector3(cx - 0.34, y_h, z_hang), 0.86, 0)
	_hammer_hung(Vector3(cx - 0.02, y_h, z_hang), 0.74, 2)

	# Tang gantung
	_tongs_hung(Vector3(cx + 0.40, y_h, z_hang), 1.05, true, 0.30)
	_tongs_hung(Vector3(cx + 0.54, y_h, z_hang), 0.90, false, 0.25)
	_tongs_hung(Vector3(cx + 0.68, y_h, z_hang), 1.00, true, 0.28)

	# Meja kerja
	var bx := cx + 0.20
	var bz := z_back + 0.30
	var top_y := DECK_TOP + 0.66
	_workbench(Vector3(bx, DECK_TOP, bz), 1.0, 0.50)

	# Pot alat + mini anvil di tengah meja
	_tool_cup(Vector3(bx - 0.34, top_y, bz - 0.05), 0)
	_tool_cup(Vector3(bx + 0.36, top_y, bz - 0.07), 1)
	_mini_anvil(Vector3(bx - 0.01, top_y, bz - 0.02))

	# Palu tergeletak
	var hc := Vector3(bx - 0.10, top_y + 0.014, bz + 0.11)
	var hb := Basis(Vector3.UP, 0.38)
	var hdir: Vector3 = hb.x
	add_beam(hc - hdir * 0.13, hc + hdir * 0.10, 0.024, 0.024, Vector3.UP, "rough_beam", Color(0.85, 0.70, 0.55))
	add_box(hc + hdir * 0.115, Vector3(0.05, 0.045, 0.11), "iron", Color(0.52, 0.54, 0.60), hb)

	# Tang tergeletak
	var tp := Vector3(bx + 0.16, top_y + 0.009, bz + 0.16)
	var tb := Basis(Vector3.UP, -0.28)
	var tdir: Vector3 = tb.x
	var tperp: Vector3 = tb.z
	var tcol := Color(0.44, 0.46, 0.52)
	add_beam(tp - tdir * 0.07 - tperp * 0.012, tp + tdir * 0.27 + tperp * 0.032, 0.016, 0.010, Vector3.UP, "iron", tcol)
	add_beam(tp - tdir * 0.07 + tperp * 0.012 + Vector3(0, 0.010, 0), tp + tdir * 0.27 - tperp * 0.032 + Vector3(0, 0.010, 0), 0.016, 0.010, Vector3.UP, "iron", tcol)

	# Pahat + punch tergeletak
	add_beam(Vector3(bx - 0.30, top_y + 0.008, bz + 0.20), Vector3(bx - 0.13, top_y + 0.008, bz + 0.18), 0.014, 0.014, Vector3.UP, "iron", Color(0.60, 0.62, 0.68))
	add_beam(Vector3(bx + 0.02, top_y + 0.008, bz + 0.24), Vector3(bx + 0.15, top_y + 0.008, bz + 0.22), 0.011, 0.011, Vector3.UP, "iron", Color(0.56, 0.58, 0.64))

	# Rak bawah meja
	var sy := DECK_TOP + 0.22 + 0.015
	add_box(Vector3(bx - 0.10, sy + 0.011, bz - 0.06), Vector3(0.62, 0.022, 0.022), "iron", tcol, Basis(Vector3.UP, 0.05))
	add_box(Vector3(bx - 0.05, sy + 0.011, bz + 0.04), Vector3(0.55, 0.022, 0.022), "iron", tcol, Basis(Vector3.UP, -0.04))
	add_box(Vector3(bx + 0.18, sy + 0.010, bz + 0.12), Vector3(0.32, 0.016, 0.07), "iron", Color(0.40, 0.42, 0.47))
	_ingot_pile(Vector3(bx - 0.26, sy + 0.030, bz + 0.02))

	# --- KOTAK KAYU di pojok kiri-belakang (di dado), lalu pot alat di atasnya ---
	var crate_x := cx - px + 0.24
	var crate_z := z_back + 0.26
	var crate_top := DECK_TOP + 0.74   # tinggi dado, kotak duduk di atas lantai menempel dado
	_wood_crate(Vector3(crate_x, DECK_TOP, crate_z), Vector3(0.34, 0.74, 0.34))
	_tool_cup(Vector3(crate_x, crate_top, crate_z), 1)
	
func _hammer_hung(p: Vector3, s: float, kind: int = 0) -> void:
	var iron_col := Color(0.52, 0.54, 0.60)
	var iron_hi := Color(0.68, 0.70, 0.76)
	add_beam(p + Vector3(0, -0.02 * s, 0), p + Vector3(0, -0.33 * s, 0), 0.026 * s, 0.026 * s, Vector3.RIGHT, "rough_beam", Color(0.85, 0.70, 0.55))
	if kind == 0:
		add_box(p, Vector3(0.14 * s, 0.052 * s, 0.052 * s), "iron", iron_col)
		add_box(p + Vector3(-0.078 * s, 0, 0), Vector3(0.026 * s, 0.064 * s, 0.064 * s), "iron", iron_hi)
		add_box(p + Vector3(0.082 * s, 0, 0), Vector3(0.050 * s, 0.034 * s, 0.034 * s), "iron", iron_col)
	elif kind == 1:
		add_box(p, Vector3(0.12 * s, 0.056 * s, 0.050 * s), "iron", iron_col)
		add_box(p + Vector3(-0.070 * s, 0, 0), Vector3(0.024 * s, 0.070 * s, 0.066 * s), "iron", iron_hi)
		add_box(p + Vector3(0.072 * s, 0, 0), Vector3(0.024 * s, 0.070 * s, 0.066 * s), "iron", iron_hi)
	else:
		add_box(p, Vector3(0.16 * s, 0.070 * s, 0.064 * s), "iron", iron_col)
		add_box(p + Vector3(-0.088 * s, 0, 0), Vector3(0.030 * s, 0.086 * s, 0.080 * s), "iron", iron_hi)
		add_box(p + Vector3(0.092 * s, 0, 0), Vector3(0.032 * s, 0.052 * s, 0.052 * s), "iron", iron_col)
		

func _tongs_hung(p: Vector3, s: float, jaw_wide: bool, handle_len: float = 0.27) -> void:
	var iron_col := Color(0.44, 0.46, 0.52)
	var iron_hi := Color(0.60, 0.62, 0.68)
	var up := 0.06 * s
	var dn := handle_len * s
	var spread := 0.032 * s
	add_beam(p + Vector3(-0.014 * s, up, 0), p + Vector3(spread, -dn, 0), 0.016 * s, 0.012 * s, Vector3.BACK, "iron", iron_col)
	add_beam(p + Vector3(0.014 * s, up, 0), p + Vector3(-spread, -dn, 0), 0.016 * s, 0.012 * s, Vector3.BACK, "iron", iron_col)
	add_box(p + Vector3(0, 0, 0.008 * s), Vector3(0.026 * s, 0.026 * s, 0.012 * s), "iron", iron_hi)
	if jaw_wide:
		add_box(p + Vector3(-0.020 * s, up, 0), Vector3(0.022 * s, 0.030 * s, 0.014 * s), "iron", iron_hi)
		add_box(p + Vector3(0.020 * s, up, 0), Vector3(0.022 * s, 0.030 * s, 0.014 * s), "iron", iron_hi)
	else:
		add_box(p + Vector3(0, up, 0), Vector3(0.034 * s, 0.022 * s, 0.014 * s), "iron", iron_hi)

func _tool_cup(p: Vector3, variant: int) -> void:
	var cup_col := Color(0.34, 0.32, 0.30)
	var iron_hi := Color(0.60, 0.62, 0.68)
	var wood := Color(0.85, 0.70, 0.55)
	add_frustum(p, 0.048, 0.055, 0.105, 6, "iron", cup_col, Basis.IDENTITY, true, false)
	add_frustum(p + Vector3(0, 0.095, 0), 0.058, 0.058, 0.014, 6, "iron", iron_hi, Basis.IDENTITY, false, true)
	var sticks := [[0.018, 0.012, 0.15], [-0.022, 0.008, 0.19], [0.002, -0.024, 0.12], [0.026, -0.010, 0.17]]
	var k := 1.0 if variant == 0 else 1.3
	for i in 4:
		var st: Array = sticks[i]
		var ox := float(st[0]); var oz := float(st[1]); var hgt := float(st[2]) * k
		var a := p + Vector3(ox * 0.4, 0.05, oz * 0.4)
		var b := p + Vector3(ox * 2.4, 0.105 + hgt, oz * 2.4)
		var is_iron := (i % 2 == 1)
		add_beam(a, b, 0.015, 0.015, Vector3.BACK, "iron" if is_iron else "rough_beam", iron_hi if is_iron else wood)

func _workbench(c: Vector3, len_x: float, depth_z: float) -> void:
	var top_y := c.y + 0.66
	var hl := len_x * 0.5
	var hd := depth_z * 0.5
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(Vector3(c.x + float(sx) * (hl - 0.06), c.y + 0.305, c.z + float(sz) * (hd - 0.06)), Vector3(0.07, 0.61, 0.07), "rough_beam", Color.WHITE, Basis.IDENTITY, ["ny", "py"])
	for sx in [-1.0, 1.0]:
		add_box(Vector3(c.x + float(sx) * (hl - 0.06), c.y + 0.14, c.z), Vector3(0.045, 0.055, depth_z - 0.16), "rough_beam", Color(0.82, 0.74, 0.66))
	add_box(Vector3(c.x, top_y - 0.09, c.z + hd - 0.06), Vector3(len_x - 0.14, 0.07, 0.03), "rough_beam")
	add_box(Vector3(c.x, top_y - 0.09, c.z - hd + 0.06), Vector3(len_x - 0.14, 0.07, 0.03), "rough_beam")
	for sx in [-1.0, 1.0]:
		add_box(Vector3(c.x + float(sx) * (hl - 0.06), top_y - 0.09, c.z), Vector3(0.03, 0.07, depth_z - 0.14), "rough_beam")
	var n := 3
	var gap := 0.004
	var bd := (depth_z - gap * float(n - 1)) / float(n)
	var tints := [Color(1.0, 1.0, 1.0), Color(0.90, 0.86, 0.82), Color(1.04, 0.98, 0.92)]
	for i in n:
		var tc: Color = tints[i]
		var zc := c.z - hd + bd * 0.5 + float(i) * (bd + gap)
		add_box(Vector3(c.x, top_y - 0.025, zc), Vector3(len_x, 0.05, bd), "wood_plank", tc)
	add_box(Vector3(c.x, c.y + 0.22, c.z), Vector3(len_x - 0.14, 0.03, depth_z - 0.10), "wood_plank", Color(0.85, 0.80, 0.74))
	add_box(Vector3(c.x, c.y + 0.245, c.z + hd - 0.09), Vector3(len_x - 0.16, 0.035, 0.020), "rough_beam", Color(0.80, 0.72, 0.64))


# ================== 6. PLUMBING ==================

func _prism_post(cx: float, cz: float, y0: float, y1: float, half: float, ch: float) -> void:
	var prof: Array[Vector2] = [
		Vector2(half - ch, half), Vector2(-half + ch, half),
		Vector2(-half, half - ch), Vector2(-half, -half + ch),
		Vector2(-half + ch, -half), Vector2(half - ch, -half),
		Vector2(half, -half + ch), Vector2(half, half - ch)
	]
	var ref := Vector3(cx, (y0 + y1) * 0.5, cz)
	for i in 8:
		var a: Vector2 = prof[i]
		var b: Vector2 = prof[(i + 1) % 8]
		_face([Vector3(cx + a.x, y0, cz + a.y), Vector3(cx + b.x, y0, cz + b.y), Vector3(cx + b.x, y1, cz + b.y), Vector3(cx + a.x, y1, cz + a.y)], ref, _pick("rough_beam"))


func _plank_wall(p0: Vector3, p1: Vector3, y0: float, y1: float, n: int, half_t: float, top: bool, caps: bool) -> void:
	var dir := p1 - p0
	var length := dir.length()
	if length < 0.001:
		return
	var fwd := dir / length
	var normal := Vector3(fwd.z, 0.0, -fwd.x).normalized()
	var lift := Vector3(0, y1 - y0, 0)
	var base := Vector3(0, y0, 0)
	var ref := (p0 + p1) * 0.5 + Vector3(0, (y0 + y1) * 0.5, 0)
	var ws: Array[float] = []
	var sum := 0.0
	for i in n:
		var w := _rng.randf_range(0.82, 1.18)
		ws.append(w)
		sum += w
	var gap := 0.010
	var u0 := 0.0
	for i in n:
		var u1 := u0 + ws[i] / sum
		var seg0: float = u0 * length + (gap * 0.5 if i > 0 else 0.0)
		var seg1: float = u1 * length - (gap * 0.5 if i < n - 1 else 0.0)
		var a := p0 + fwd * seg0 + base
		var b := p0 + fwd * seg1 + base
		var k := _vary(0.08)
		var col := Color(k, k, k)
		var dark := Color(k * 0.42, k * 0.42, k * 0.42)
		var cell := _pick("wood_plank")
		var of := normal * half_t
		var ob := normal * (-half_t)
		var af := a + of
		var bf := b + of
		var ab := a + ob
		var bb := b + ob
		var u_l := _rng.randf_range(0.08, 0.14)
		var u_r := _rng.randf_range(0.86, 0.92)
				# --- UV fisik: U = searah serat (vertikal), V = lebar papan ---
		var pw: float = seg1 - seg0
		var ph: float = y1 - y0
		var span := PHYS_UV_MAX - PHYS_UV_MIN
		var win_u := clampf(ph / PHYS_TILE_DEFAULT, 0.06, span)
		var win_v := clampf(pw / PHYS_TILE_DEFAULT, 0.06, span)
		var off_u := PHYS_UV_MIN + _h01(a, 1.0) * (span - win_u)
		var off_v := PHYS_UV_MIN + _h01(a, 2.0) * (span - win_v)
		var ub := off_u
		var ut := off_u + win_u
		var vl := off_v
		var vr := off_v + win_v
		for offset_pair in [[af, bf], [ab, bb]]:
			var qa: Vector3 = offset_pair[0]
			var qb: Vector3 = offset_pair[1]
			_quad_uv(qa, qb, qb + lift, qa + lift, ref, cell, col, Vector2(ub, vl), Vector2(ub, vr), Vector2(ut, vr), Vector2(ut, vl))
		_quad_uv(af, ab, ab + lift, af + lift, ref, cell, dark, Vector2(0.48, 0.94), Vector2(0.52, 0.94), Vector2(0.52, 0.06), Vector2(0.48, 0.06))
		_quad_uv(bf, bb, bb + lift, bf + lift, ref, cell, dark, Vector2(0.48, 0.94), Vector2(0.52, 0.94), Vector2(0.52, 0.06), Vector2(0.48, 0.06))
		if top:
			_quad_uv(af + lift, bf + lift, bb + lift, ab + lift, ref, cell, col, Vector2(u_l, 0.06), Vector2(u_r, 0.06), Vector2(u_r, 0.10), Vector2(u_l, 0.10))
		u0 = u1
	if caps:
		for e in [p0, p1]:
			var q: Vector3 = e + base
			_face([q + normal * half_t, q - normal * half_t, q - normal * half_t + lift, q + normal * half_t + lift], ref, _pick("wood_plank"), Color.WHITE, true)


func _face(pts: Array, ref: Vector3, cell: String, col := Color.WHITE, turn := false) -> void:
	var c := Vector3.ZERO
	for p in pts:
		c += p
	c /= float(pts.size())
	var n := Vector3.ZERO
	for i in pts.size():
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[(i + 1) % pts.size()]
		n += Vector3((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y))
	if n.dot(c - ref) < 0.0:
		pts = pts.duplicate()
		pts.reverse()
	if pts.size() == 4:
		_quad(pts[0], pts[1], pts[2], pts[3], cell, col, turn)
	else:
		for i in range(1, pts.size() - 1):
			_tri(pts[0], pts[i], pts[i + 1], Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), cell, col)


func _quad_uv(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ref: Vector3, cell: String, col: Color, uva: Vector2, uvb: Vector2, uvc: Vector2, uvd: Vector2) -> void:
	var pts: Array = [a, b, c, d]
	var uvs: Array = [uva, uvb, uvc, uvd]
	var n := (b - a).cross(d - a).normalized()
	if n.dot((a + c) * 0.5 - ref) < 0.0:
		pts = [a, d, c, b]
		uvs = [uva, uvd, uvc, uvb]
		n = -n
	if Plane(pts[0], pts[2], pts[1]).normal.dot(n) <= 0.0:   # cek SETELAH flip urutan
		_bad_winding += 1
	var r := _cell_rect(cell)
	for i in [0, 2, 1, 0, 3, 2]:
		var p: Vector3 = pts[i]
		var uv: Vector2 = uvs[i]
		_vert(p, n, r.position + r.size * uv, cell, col)


func add_box(c: Vector3, size: Vector3, cell: String, col := Color.WHITE, bas := Basis.IDENTITY, skip: Array = [], side_k := 1.0, lit_face := "pz") -> void:
	var h := size * 0.5
	var faces := {
		"px": Vector3(h.x, 0, 0), "nx": Vector3(-h.x, 0, 0),
		"py": Vector3(0, h.y, 0), "ny": Vector3(0, -h.y, 0),
		"pz": Vector3(0, 0, h.z), "nz": Vector3(0, 0, -h.z),
	}
	for key in faces:
		if key in skip:
			continue
		var pts: Array = []
		var fdata: Array = _FACES[key]
		for fd in fdata:
			var lv := Vector3(fd[0] * h.x, fd[1] * h.y, fd[2] * h.z)
			pts.append(c + bas * lv)
		# ref = pusat box (di dalam solid) → normal mengarah keluar
		var fc := col
		if side_k < 1.0 and key != lit_face:          # sisi samping digelapkan = efek garis tinta
			fc = Color(col.r * side_k, col.g * side_k, col.b * side_k, col.a)
		_face(pts, c, cell, fc)

func add_beam(a: Vector3, b: Vector3, w: float, d: float, right_hint: Vector3, cell: String, col := Color.WHITE) -> void:
	var diff := b - a
	var length := diff.length()
	if length < 0.0001:
		return
	var t := diff / length
	var hint := right_hint.normalized()
	if absf(hint.dot(t)) > 0.96:
		hint = Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT
	var right := hint.cross(t).normalized()
	var up := t.cross(right).normalized()
	var bas := Basis(right, up, t)
	add_box((a + b) * 0.5, Vector3(w, d, length), cell, col, bas)


func add_frustum(base: Vector3, r0: float, r1: float, h: float, sides: int, cell: String, col := Color.WHITE, bas := Basis.IDENTITY, top_cap := true, bot_cap := true) -> void:
	var axis := bas.y.normalized()
	var side0 := bas.x.normalized()
	var side1 := bas.z.normalized()
	var seg := TAU / float(sides)
	var mid := base + axis * (h * 0.5)   # titik di DALAM benda, patokan arah luar
	var top_c := base + axis * h
	for i in sides:
		var a0 := seg * float(i)
		var a1 := seg * float(i + 1)
		var d0 := side0 * cos(a0) + side1 * sin(a0)
		var d1 := side0 * cos(a1) + side1 * sin(a1)
		_face([base + d0 * r0, base + d1 * r0, top_c + d1 * r1, top_c + d0 * r1], mid, cell, col)
		if top_cap and r1 > 0.0001:
			_face([top_c, top_c + d0 * r1, top_c + d1 * r1], mid, cell, col)
		if bot_cap and r0 > 0.0001:
			_face([base, base + d0 * r0, base + d1 * r0], mid, cell, col)

func _pick(cell: String) -> String:
	if not _variety:
		return cell
	if cell == "rough_beam":
		return BEAM_VARIANTS[_trng.randi() % BEAM_VARIANTS.size()]
	if cell == "wood_plank":
		return PLANK_VARIANTS[_trng.randi() % PLANK_VARIANTS.size()]
	return cell


func _vary(amount: float) -> float:
	return 1.0 + _rng.randf_range(-amount, amount)


func _cell_rect(cell: String) -> Rect2:
	if CELL_REGIONS.has(cell):
		return CELL_REGIONS[cell]
	var c: Vector2i = CELLS[cell]
	var o := Vector2(c) * CELL_PX + Vector2(UV_INSET_PX, UV_INSET_PX)
	var s := Vector2(CELL_PX, CELL_PX) - Vector2(UV_INSET_PX, UV_INSET_PX) * 2.0
	return Rect2(o / ATLAS_SIZE, s / ATLAS_SIZE)


func _shade(base: Color, p: Vector3, cell: String) -> Color:
	var c := base
	if not USE_ATLAS:
		c *= CELL_TINT[cell]
	var k := lerpf(0.72, 1.0, clampf(p.y / 0.85, 0.0, 1.0))
	if cell in ["slate", "slate_floor", "slate_brick", "stone_masonry", "platform_floor", "platform_edge", "curb_stone"]:
		k = lerpf(0.95, 1.0, clampf(p.y / 0.85, 0.0, 1.0))   # batu: hampir tidak digelapkan
	if cell == "lantern_glass" or cell == "water":
		k = 1.0
	return Color(c.r * k, c.g * k, c.b * k, 1.0)


func _vert(p: Vector3, n: Vector3, uv: Vector2, cell: String, col: Color) -> void:
	_st.set_normal(n)
	_st.set_color(_shade(col, p, cell))
	_st.set_uv(uv)
	_st.add_vertex(p)


func _h01(p: Vector3, salt: float) -> float:
	var s := sin(p.x * 127.1 + p.y * 311.7 + p.z * 74.7 + salt * 19.19) * 43758.5453
	return s - floorf(s)


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, cell: String, col := Color.WHITE, turn := false) -> void:
	var n := (b - a).cross(d - a).normalized()
	if Plane(a, c, b).normal.dot(n) <= 0.0:
		_bad_winding += 1
	var r := _cell_rect(cell)
	var uvs: Array[Vector2] = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var len_ab := (b - a).length()
	var len_ad := (d - a).length()
	var long_ab := len_ab >= len_ad
	if long_ab == turn:
		uvs = [uvs[1], uvs[2], uvs[3], uvs[0]]

	# --- UV fisik: window di dalam sel sesuai ukuran asli permukaan ---
	var win_u := 1.0
	var win_v := 1.0
	var off_u := 0.0
	var off_v := 0.0
	if PHYS_UV_CELLS.has(cell):
		var tile: float = PHYS_TILE_M.get(cell, PHYS_TILE_DEFAULT)
		var len_l := maxf(len_ab, len_ad)
		var len_s := minf(len_ab, len_ad)
		var dx := len_s if turn else len_l   # sisi panjang = sumbu U (searah serat)
		var dy := len_l if turn else len_s
		var span := PHYS_UV_MAX - PHYS_UV_MIN
		win_u = clampf(dx / tile, 0.06, span)
		win_v = clampf(dy / tile, 0.06, span)
		var ctr := (a + c) * 0.5
		off_u = PHYS_UV_MIN + _h01(ctr, 1.0) * (span - win_u)   # offset acak tapi deterministik
		off_v = PHYS_UV_MIN + _h01(ctr, 2.0) * (span - win_v)

	var ps := [a, b, c, d]
	for i in [0, 2, 1, 0, 3, 2]:
		var uv: Vector2 = uvs[i]
		uv = Vector2(off_u + uv.x * win_u, off_v + uv.y * win_v)
		_vert(ps[i], n, r.position + r.size * uv, cell, col)

func _tri(a: Vector3, b: Vector3, c: Vector3, uva: Vector2, uvb: Vector2, uvc: Vector2, cell: String, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized()
	if Plane(a, c, b).normal.dot(n) <= 0.0:
		_bad_winding += 1
	var r := _cell_rect(cell)
	_vert(a, n, r.position + r.size * uva, cell, col)
	_vert(c, n, r.position + r.size * uvc, cell, col)
	_vert(b, n, r.position + r.size * uvb, cell, col)


func _begin() -> void:
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_stw = SurfaceTool.new()
	_stw.begin(Mesh.PRIMITIVE_TRIANGLES)
	_has_water = false


const MASONRY_W := 2.30   # lebar fisik region stone_masonry (m), harus sama dengan generator
const MASONRY_H := 4.65   # tinggi fisik region (DECK_TOP -> puncak), v = 0 di puncak


func _masonry_v(y: float) -> float:
	return clampf(1.0 - (y - DECK_TOP) / MASONRY_H, 0.0, 1.0)


func _masonry_box(c: Vector3, size: Vector3, col := Color.WHITE, skip: Array = []) -> void:
	var h := size * 0.5
	var u_off := {"pz": 0.0, "px": 0.48, "nz": 0.24, "nx": 0.70}
	for key in _FACES:
		if key in skip:
			continue
		var fdata: Array = _FACES[key]
		var pts: Array[Vector3] = []
		for fd in fdata:
			pts.append(c + Vector3(fd[0] * h.x, fd[1] * h.y, fd[2] * h.z))
		if key == "py" or key == "ny":
			_face(pts, c, "curb_stone", Color(col.r * 0.82, col.g * 0.82, col.b * 0.82))
			continue
		var p0: Vector3 = pts[0]
		var p1: Vector3 = pts[1]
		var p2: Vector3 = pts[2]
		var p3: Vector3 = pts[3]
		var wu := clampf((p1 - p0).length() / MASONRY_W, 0.02, 1.0)
		var ou := minf(float(u_off[key]), 1.0 - wu)
		var vb := _masonry_v(p0.y)
		var vt := _masonry_v(p3.y)
		_quad_uv(p0, p1, p2, p3, c, "stone_masonry", col,
			Vector2(ou, vb), Vector2(ou + wu, vb), Vector2(ou + wu, vt), Vector2(ou, vt))


func _chamfer_pts(y: float, w: float, d: float, ch: float, jitter: float, ring_idx: int) -> Array[Vector3]:
	var hx := w * 0.5
	var hz := d * 0.5
	var c := minf(ch, minf(hx * 0.45, hz * 0.45))
	var base2d: Array[Vector2] = [
		Vector2(-hx + c, hz), Vector2(hx - c, hz),
		Vector2(hx, hz - c), Vector2(hx, -hz + c),
		Vector2(hx - c, -hz), Vector2(-hx + c, -hz),
		Vector2(-hx, -hz + c), Vector2(-hx, hz - c),
	]
	var out: Array[Vector3] = []
	for i in 8:
		var pt := base2d[i]
		var jx := (_h01(Vector3(float(i), float(ring_idx), 1.0), 3.1) - 0.5) * 2.0 * jitter
		var jz := (_h01(Vector3(float(i), float(ring_idx), 2.0), 7.3) - 0.5) * 2.0 * jitter
		out.append(Vector3(F_X + pt.x + jx, y, F_Z + pt.y + jz))
	return out


func _build_lofted_chimney(rings: Array) -> void:
	var n := rings.size()
	var pts_list: Array = []
	for i in n:
		var r: Array = rings[i]
		pts_list.append(_chamfer_pts(float(r[0]), float(r[1]), float(r[2]), float(r[3]), float(r[4]), i))
	for si in n - 1:
		var r0: Array = rings[si]
		var r1: Array = rings[si + 1]
		var p0: Array[Vector3] = pts_list[si]
		var p1: Array[Vector3] = pts_list[si + 1]
		var y0 := float(r0[0])
		var y1 := float(r1[0])
		var v0 := _masonry_v(y0)
		var v1 := _masonry_v(y1)
		var col: Color = (r0[5] as Color).lerp(r1[5] as Color, 0.5)
		var mid := Vector3(F_X, (y0 + y1) * 0.5, F_Z)
		var lens: Array[float] = []
		var per := 0.0
		for k in 8:
			var L := (p0[(k + 1) % 8] - p0[k]).length()
			lens.append(L)
			per += L
		var acc := 0.0
		for k in 8:
			var kn := (k + 1) % 8
			var ua := acc / per
			acc += lens[k]
			var ub := acc / per
			_quad_uv(p0[k], p0[kn], p1[kn], p1[k], mid, "stone_masonry", col,
				Vector2(ua, v0), Vector2(ub, v0), Vector2(ub, v1), Vector2(ua, v1))


# Mahkota cerobong: blok batu lebih lebar + lubang asap berongga gelap (ala konsep)
func _chimney_crown(y0: float, w: float, d: float, hgt: float) -> void:
	var c := Vector3(F_X, y0 + hgt * 0.5, F_Z)
	_masonry_box(c, Vector3(w, hgt, d), Color(0.92, 0.90, 0.88), ["py"])
	var yt := y0 + hgt
	var hx := w * 0.5
	var hz := d * 0.5
	var ix := 0.20
	var iz := 0.18
	var axis := Vector3(F_X, yt, F_Z)
	var o: Array[Vector3] = [Vector3(F_X - hx, yt, F_Z + hz), Vector3(F_X + hx, yt, F_Z + hz),
		Vector3(F_X + hx, yt, F_Z - hz), Vector3(F_X - hx, yt, F_Z - hz)]
	var ii: Array[Vector3] = [Vector3(F_X - ix, yt, F_Z + iz), Vector3(F_X + ix, yt, F_Z + iz),
		Vector3(F_X + ix, yt, F_Z - iz), Vector3(F_X - ix, yt, F_Z - iz)]
	var depth := Vector3(0, 0.24, 0)
	for k in 4:
		var kn := (k + 1) % 4
		# bibir atas (menghadap atas)
		_quad_uv(o[k], o[kn], ii[kn], ii[k], axis - Vector3(0, 0.5, 0), "curb_stone", Color(0.58, 0.56, 0.53),
			Vector2(0.1, 0.9), Vector2(0.9, 0.9), Vector2(0.9, 0.1), Vector2(0.1, 0.1))
		# dinding lubang asap (normal ke dalam)
		var m := (ii[k] + ii[kn]) * 0.5 - depth * 0.5
		var out_dir := Vector3(m.x - F_X, 0.0, m.z - F_Z).normalized()
		_quad_uv(ii[k], ii[kn], ii[kn] - depth, ii[k] - depth, m + out_dir * 0.3, "iron", Color(0.07, 0.065, 0.06),
			Vector2(0.2, 0.2), Vector2(0.8, 0.2), Vector2(0.8, 0.8), Vector2(0.2, 0.8))
	# dasar lubang (gelap, menghadap atas)
	var fb: Array[Vector3] = []
	for k in 4:
		fb.append(ii[k] - depth)
	_face([fb[0], fb[1], fb[2], fb[3]], axis - depth - Vector3(0, 0.5, 0), "iron", Color(0.04, 0.04, 0.04))


func _finish() -> ArrayMesh:
	_st.generate_tangents()
	_st.index()
	var mesh := _st.commit()
	if _has_water:
		_stw.index()
		_stw.commit(mesh)                    # jadi surface 1
	if GENERATE_UV2:
		mesh.lightmap_unwrap(Transform3D.IDENTITY, LIGHTMAP_TEXEL)
	# nama surface diset SETELAH unwrap (unwrap membangun ulang surface)
	mesh.surface_set_name(0, "body")
	if _has_water:
		mesh.surface_set_name(1, WATER_SURFACE)
	_assign_materials(mesh)
	return mesh


func _save(mesh: ArrayMesh, file: String) -> int:
	var flags := ResourceSaver.FLAG_COMPRESS if COMPRESS_FILE else ResourceSaver.FLAG_NONE
	var err := ResourceSaver.save(mesh, OUT_DIR + file, flags)
	if err != OK:
		push_error("save failed %s: %d" % [file, err])
	var tris := 0
	for i in mesh.get_surface_count():
		var arrays := mesh.surface_get_arrays(i)
		tris += (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return tris


func _file_kb(path: String) -> float:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return -1.0
	return snappedf(float(f.get_length()) / 1024.0, 0.1)


func _rail_backing(cx: float, z_line: float, y_tool: float, px: float) -> void:
	add_box(Vector3(cx, y_tool + 0.01, z_line), Vector3(px * 2.0 - 0.10, 0.16, 0.028), "plank_worn", Color(0.86, 0.78, 0.68))
	for i in 4:
		var kx := lerpf(cx - px + 0.18, cx + px - 0.18, float(i) / 3.0)
		add_box(Vector3(kx, y_tool - 0.085, z_line + 0.030), Vector3(0.018, 0.060, 0.020), "iron", Color(0.46, 0.48, 0.54))
		add_box(Vector3(kx, y_tool - 0.110, z_line + 0.045), Vector3(0.020, 0.016, 0.030), "iron", Color(0.52, 0.54, 0.60))
func _mini_anvil(p: Vector3) -> void:
	var iron_dk := Color(0.38, 0.40, 0.45)
	var iron_hi := Color(0.62, 0.64, 0.70)
	add_box(p + Vector3(0, 0.02, 0), Vector3(0.11, 0.04, 0.09), "iron", iron_dk)
	add_box(p + Vector3(0, 0.065, 0), Vector3(0.055, 0.055, 0.050), "iron", Color(0.46, 0.48, 0.54))
	add_box(p + Vector3(0, 0.10, 0), Vector3(0.13, 0.022, 0.06), "iron", iron_hi)
	add_frustum(p + Vector3(-0.085, 0.10, 0), 0.018, 0.004, 0.06, 6, "iron", iron_dk, Basis(Vector3(0,0,1), Vector3(-1,0,0), Vector3(0,1,0)), true, false)


func _ingot_pile(p: Vector3) -> void:
	var col := Color(0.42, 0.44, 0.49)
	var hi := Color(0.56, 0.58, 0.63)
	for i in 2:
		for j in 2:
			add_box(p + Vector3(float(i) * 0.10 - 0.05, 0.018, float(j) * 0.075 - 0.036), Vector3(0.085, 0.034, 0.060), "iron", col, Basis(Vector3.UP, 0.04 * float(i - j)), ["ny"])
	add_box(p + Vector3(0.0, 0.052, 0.0), Vector3(0.082, 0.030, 0.058), "iron", hi, Basis(Vector3.UP, 0.18), ["ny"])


func _bellows(p: Vector3) -> void:
	# Bellows wedge/teardrop: ujung nozzle ke FORGE (+X,-Z lokal -X),
	# buntut lebar + tuas menghadap kamera/shed (lokal +X, kiri-depan-atas)
	var wood_top := Color(0.78, 0.58, 0.38)
	var wood_dk := Color(0.46, 0.32, 0.22)
	var leather := Color(0.74, 0.60, 0.53)
	var leather_dk := Color(0.50, 0.40, 0.35)
	var iron := Color(0.30, 0.32, 0.36)
	var iron_hi := Color(0.46, 0.48, 0.52)
	var stud := Color(0.72, 0.64, 0.48)

	# Arahkan nozzle ke tungku (kanan-belakang), buntut ke kiri-depan
	var yaw := deg_to_rad(-110.0)
	var bas := Basis(Vector3.UP, yaw)

	# ---- 1. Kaki pendek di bawah ----
	for sz in [-0.13, 0.13]:
		add_box(p + bas * Vector3(0.14, 0.05, float(sz)), Vector3(0.09, 0.10, 0.07), "rough_beam", wood_dk, bas, ["ny"])
	for sz in [-0.06, 0.06]:
		add_box(p + bas * Vector3(-0.04, 0.04, float(sz)), Vector3(0.07, 0.08, 0.055), "rough_beam", wood_dk, bas, ["ny"])

	# ---- 2. Papan bawah (trapesium, lebar ke belakang) ----
	_add_wedge_prism(p, bas, -0.20, 0.22, 0.11, 0.14, 0.11, 0.15, 0.14, 0.40, "wood_dark", wood_dk)

	# ---- 3. Papan atas (miring turun ke depan/nozzle) ----
	_add_wedge_prism(p, bas, -0.18, 0.22, 0.32, 0.355, 0.49, 0.53, 0.12, 0.40, "wood_plank", wood_top)

	# ---- 4. Inti kulit gelap (wedge) ----
	_add_wedge_prism(p, bas, -0.17, 0.20, 0.14, 0.32, 0.15, 0.49, 0.11, 0.37, "burlap", leather_dk)

	# ---- 5. Lipatan akordeon kulit (5 rib melebar ke belakang) ----
	for i in 5:
		var t := float(i) / 4.0
		var rx := lerpf(-0.15, 0.17, t)
		var w := lerpf(0.15, 0.39, t)
		var y0 := lerpf(0.14, 0.15, t)
		var y1 := lerpf(0.325, 0.505, t)
		var col := leather if (i % 2 == 0) else leather_dk
		_add_wedge_prism(p, bas, rx - 0.022, rx + 0.022, y0, y1, y0, y1, w + 0.022, w + 0.022, "burlap", col)

	# ---- 6. Nose leather gelap di ujung depan ----
	_add_wedge_prism(p, bas, -0.21, -0.14, 0.22, 0.265, 0.15, 0.315, 0.085, 0.13, "burlap", leather_dk)

	# ---- 7. Nozzle pipa besi panjang mengarah ke depan (-X lokal, turun dikit) ----
	var n_axis := Vector3(-1.0, -0.10, 0.0).normalized()
	var n_bas := bas * Basis(Vector3(0, 0, 1), n_axis, Vector3(0, 1, 0))
	# Collar ring
	add_frustum(p + bas * Vector3(-0.185, 0.285, 0.0), 0.062, 0.050, 0.045, 6, "iron", iron_hi, n_bas, true, false)
	# Pipa utama
	add_frustum(p + bas * Vector3(-0.22, 0.28, 0.0), 0.044, 0.022, 0.32, 6, "iron", iron, n_bas, true, false)

	# ---- 8. Palang melintang di papan atas (2 buah) ----
	# Depan
	add_beam(
		p + bas * Vector3(-0.04, 0.445, -0.13),
		p + bas * Vector3(-0.04, 0.445, 0.13),
		0.055, 0.028, Vector3.UP, "rough_beam", wood_dk
	)
	# Belakang
	add_beam(
		p + bas * Vector3(0.14, 0.525, -0.20),
		p + bas * Vector3(0.14, 0.525, 0.20),
		0.060, 0.032, Vector3.UP, "rough_beam", wood_dk
	)

	# ---- 9. Tuas kayu nongol dari buntut atas (+X, +Y) ----
	var h_a := p + bas * Vector3(0.16, 0.54, 0.0)
	var h_b := p + bas * Vector3(0.38, 0.76, 0.0)
	add_beam(h_a, h_b, 0.034, 0.034, Vector3.BACK, "rough_beam", Color(0.82, 0.60, 0.38))
	# Grip/knob di ujung tuas
	add_frustum(h_b, 0.026, 0.030, 0.07, 6, "wood_dark", Color(0.62, 0.44, 0.28), bas * Basis(Vector3(0,0,1), Vector3(1,1,0).normalized(), Vector3(0,1,0)), true, false)
	# Dudukan tuas di papan atas
	add_box(p + bas * Vector3(0.16, 0.555, 0.0), Vector3(0.075, 0.04, 0.085), "iron", iron_hi, bas, ["ny"])
	
func _long_tongs(p: Vector3) -> void:
	# Tang panjang sedang (~1.10 m): dua batang menyilang di engsel, atas menyatu, bawah membuka.
	var iron := Color(0.42, 0.44, 0.50)
	var iron_dk := Color(0.32, 0.34, 0.40)
	var hi := Color(0.60, 0.62, 0.68)

	var a := p                                    # ujung bawah di lantai
	var b := p + Vector3(-0.10, 1.08, -0.08)      # ujung atas nyender tiang (lebih pendek)
	var dir := (b - a).normalized()

	var side := dir.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()

	var mid := a + dir * 0.62           # engsel agak ke atas
	var bot_l := a - side * 0.040
	var bot_r := a + side * 0.040

	# Batang kiri bawah -> engsel -> atas
	add_beam(bot_l, mid - side * 0.010, 0.020, 0.015, Vector3.BACK, "iron", iron)
	add_beam(mid - side * 0.010, b - side * 0.008, 0.020, 0.015, Vector3.BACK, "iron", iron_dk)
	# Batang kanan bawah -> engsel -> atas
	add_beam(bot_r, mid + side * 0.010, 0.020, 0.015, Vector3.BACK, "iron", iron)
	add_beam(mid + side * 0.010, b + side * 0.008, 0.020, 0.015, Vector3.BACK, "iron", iron_dk)

	# Engsel tengah
	add_box(mid, Vector3(0.042, 0.036, 0.030), "iron", hi)
	# Ujung atas menyatu + loop kecil
	add_box(b, Vector3(0.036, 0.050, 0.026), "iron", hi)
	add_frustum(b + Vector3(0, 0.030, 0), 0.026, 0.026, 0.014, 6, "iron", hi, Basis(Vector3(0,0,1), Vector3(1,0,0), Vector3(0,1,0)), true, true)
	# Rahang bawah
	add_box(bot_l, Vector3(0.032, 0.045, 0.026), "iron", hi)
	add_box(bot_r, Vector3(0.032, 0.045, 0.026), "iron", hi)
		

func _wood_crate(c: Vector3, size: Vector3) -> void:
	# Kotak kayu solid (badan + papan tepi + sudut besi)
	var wood := Color(0.78, 0.62, 0.46)
	var wood_hi := Color(0.86, 0.72, 0.54)
	var iron := Color(0.46, 0.48, 0.54)
	var h := size * 0.5
	add_box(c + Vector3(0, h.y, 0), size, "plank_worn", wood, Basis.IDENTITY, ["ny"])
	# Papan tepi atas & bawah (bingkai)
	add_box(c + Vector3(0, size.y - 0.03, 0), Vector3(size.x + 0.03, 0.055, size.z + 0.03), "rough_beam", wood_hi)
	add_box(c + Vector3(0, 0.03, 0), Vector3(size.x + 0.03, 0.055, size.z + 0.03), "rough_beam", wood_hi, Basis.IDENTITY, ["ny"])
	# Plat besi sudut
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			add_box(c + Vector3(float(sx) * h.x, h.y, float(sz) * h.z), Vector3(0.045, size.y * 0.9, 0.045), "iron", iron, Basis.IDENTITY, ["ny", "py"])

func _add_wedge_prism(p: Vector3, bas: Basis, x0: float, x1: float, y0_f: float, y1_f: float, y0_b: float, y1_b: float, w_f: float, w_b: float, cell: String, col: Color) -> void:
	var f_bl := p + bas * Vector3(x0, y0_f, -w_f * 0.5)
	var f_br := p + bas * Vector3(x0, y0_f,  w_f * 0.5)
	var f_tr := p + bas * Vector3(x0, y1_f,  w_f * 0.5)
	var f_tl := p + bas * Vector3(x0, y1_f, -w_f * 0.5)
	var b_bl := p + bas * Vector3(x1, y0_b, -w_b * 0.5)
	var b_br := p + bas * Vector3(x1, y0_b,  w_b * 0.5)
	var b_tr := p + bas * Vector3(x1, y1_b,  w_b * 0.5)
	var b_tl := p + bas * Vector3(x1, y1_b, -w_b * 0.5)
	var ref := p + bas * Vector3((x0 + x1) * 0.5, (y0_f + y1_f + y0_b + y1_b) * 0.25, 0.0)

	_face([f_bl, f_br, f_tr, f_tl], ref, cell, col)   # depan
	_face([b_br, b_bl, b_tl, b_tr], ref, cell, col)   # belakang
	_face([f_tl, f_tr, b_tr, b_tl], ref, cell, col)   # atas
	_face([f_bl, b_bl, b_br, f_br], ref, cell, col)   # bawah
	_face([f_bl, f_tl, b_tl, b_bl], ref, cell, col)   # kiri
	_face([f_br, b_br, b_tr, f_tr], ref, cell, col)   # kanan

func _brick_face(origin: Vector3, right: Vector3, up: Vector3, normal: Vector3,
		width: float, height: float, brick_h: float, palette: Array, phase: int,
		depth: float = 0.040, arch_skip: Dictionary = {}) -> void:
	var gap := 0.012
	var rows := maxi(1, int(round(height / brick_h)))
	var rh := (height - gap * float(rows - 1)) / float(rows)
	var bw_target := clampf(rh * 1.8, 0.13, 0.30)
	var bas := Basis(right, up, normal)
	for r in rows:
		var v := float(r) * (rh + gap)
		var u := 0.0
		var hide: Array = BRICK_HIDDEN_MULTI if r < rows - 1 else BRICK_HIDDEN
		if (phase + r) % 2 == 1:
			var hw := bw_target * _rng.randf_range(0.42, 0.58)
			_add_brick(origin, right, up, normal, bas, u, v, hw, rh, depth, palette, arch_skip, hide)
			u += hw + gap
		while u < width - 0.005:
			var w := bw_target * _rng.randf_range(0.80, 1.20)
			var rem := width - u
			if rem < bw_target * 1.35:
				w = rem
			_add_brick(origin, right, up, normal, bas, u, v, w, rh, depth, palette, arch_skip, hide)
			u += w + gap


func _add_brick(origin: Vector3, right: Vector3, up: Vector3, normal: Vector3, bas: Basis,
		u: float, v: float, w: float, h: float, depth: float, palette: Array, arch_skip: Dictionary, hide: Array) -> void:
	if w < 0.015 or h < 0.015:
		return
	var uc := u + w * 0.5
	var vc := v + h * 0.5
	if not arch_skip.is_empty():
		var xc: float = float(arch_skip["xc"])
		var aw: float = float(arch_skip["aw"])
		var yb: float = float(arch_skip["yb"])
		var ys: float = float(arch_skip["ys"])
		if _in_arch(uc, vc, xc, yb, ys, aw, 0.035):
			return
	var col: Color = palette[_rng.randi() % palette.size()]
	var k := _rng.randf_range(0.84, 1.12)
	col = Color(col.r * k, col.g * k, col.b * k)
	var dp := depth + _rng.randf_range(-0.004, 0.008)
	var center := origin + right * uc + up * vc + normal * (dp * 0.5 - 0.016)
	add_box(center, Vector3(w, h, dp), "slate_brick", col, bas, hide, BRICK_SIDE_K)


func _in_arch(u: float, v: float, xc: float, yb: float, ys: float, aw: float, margin: float) -> bool:
	var dx := absf(u - xc)
	if dx > aw + margin:
		return false
	if v < yb - margin:
		return false
	if v <= ys:
		return true
	var dy := v - ys
	var rr := aw + margin
	return dx * dx + dy * dy <= rr * rr


func _arch_trim(origin: Vector3, right: Vector3, up: Vector3, normal: Vector3,
		xc: float, y_sill: float, y_spring: float, radius: float, stone_t: float,
		count: int, palette: Array, jamb_w: float, depth: float) -> void:
	var gap := 0.010
	# Jamb stones (kiri & kanan)
	var jh := y_spring - y_sill
	var n_j := maxi(1, int(round(jh / 0.085)))
	var sh := (jh - gap * float(n_j - 1)) / float(n_j)
	for side in [-1.0, 1.0]:
		var sxf: float = float(side)
		var jx := xc + sxf * (radius + jamb_w * 0.5)
		for i in n_j:
			var vy := y_sill + float(i) * (sh + gap)
			var col: Color = palette[_rng.randi() % palette.size()]
			var k := _rng.randf_range(0.86, 1.10)
			col = Color(col.r * k, col.g * k, col.b * k)
			var c := origin + right * jx + up * (vy + sh * 0.5) + normal * (depth * 0.5 - 0.014)
			add_box(c, Vector3(jamb_w, sh, depth), "curb_stone", col, Basis(right, up, normal), ["nz"], 0.62)
	# Voussoirs (ring arch)
	var R := radius + stone_t * 0.5
	for i in count:
		var a := PI * (float(i) + 0.5) / float(count)
		var radial := right * cos(a) + up * sin(a)
		var tangent := right * (-sin(a)) + up * cos(a)
		var c := origin + right * (xc + R * cos(a)) + up * (y_spring + R * sin(a)) + normal * (depth * 0.5 - 0.014)
		var col: Color = palette[_rng.randi() % palette.size()]
		var k := _rng.randf_range(0.88, 1.12)
		col = Color(col.r * k, col.g * k, col.b * k)
		var arc_w := (PI * R / float(count)) * 0.92
		add_box(c, Vector3(arc_w, stone_t, depth), "curb_stone", col, Basis(tangent, radial, normal), ["nz"], 0.62)


func _stone_course(c: Vector3, size: Vector3, palette: Array, phase: int, brick_h: float) -> void:
	var core_col := Color(0.13, 0.12, 0.11)
	add_box(c, Vector3(size.x - 0.02, size.y, size.z - 0.02), "slate_brick", core_col, Basis.IDENTITY, ["ny"])
	var h := size.y
	_brick_face(c + Vector3(-size.x * 0.5, -h * 0.5, size.z * 0.5), Vector3.RIGHT, Vector3.UP, Vector3.BACK,
		size.x, h, brick_h, palette, phase)
	_brick_face(c + Vector3(size.x * 0.5, -h * 0.5, -size.z * 0.5), Vector3.LEFT, Vector3.UP, Vector3.FORWARD,
		size.x, h, brick_h, palette, phase + 1)
	_brick_face(c + Vector3(size.x * 0.5, -h * 0.5, size.z * 0.5), Vector3.FORWARD, Vector3.UP, Vector3.RIGHT,
		size.z, h, brick_h, palette, phase + 2)
	_brick_face(c + Vector3(-size.x * 0.5, -h * 0.5, -size.z * 0.5), Vector3.BACK, Vector3.UP, Vector3.LEFT,
		size.z, h, brick_h, palette, phase + 3)


func _forge_coals(c: Vector3, width: float, depth: float, count: int, glow: float) -> void:
	for i in count:
		var u := _rng.randf_range(-0.5, 0.5) * width
		var v := _rng.randf_range(-0.5, 0.5) * depth
		var s := _rng.randf_range(0.035, 0.075)
		var h := s * _rng.randf_range(0.6, 1.0)
		var base_y := c.y + h * 0.5 + _rng.randf_range(0.0, 0.07)
		var col := Color(0.07, 0.065, 0.06)
		var cell := "iron"
		if _rng.randf() < 0.28 * glow:
			var k := _rng.randf_range(0.7, 1.0)
			col = Color(1.0 * k, _rng.randf_range(0.28, 0.45) * k, 0.06)
			cell = "canvas_cream"
		add_box(Vector3(c.x + u, base_y, c.z + v),
			Vector3(s, h, s * _rng.randf_range(0.7, 1.1)), cell, col,
			Basis(Vector3.UP, _rng.randf_range(0.0, 3.0)))

func _post_stone(x: float, z: float, size: float) -> void:
	var k := _vary(0.06) * 0.95
	# batu utama
	add_box(Vector3(x, DECK_TOP + 0.08, z), Vector3(size, 0.16, size), "slate_floor", Color(k, k, k * 0.96), Basis.IDENTITY, ["ny"])
	# bibir atas lebih kecil biar kelihatan dipahat
	add_box(Vector3(x, DECK_TOP + 0.175, z), Vector3(size - 0.05, 0.03, size - 0.05), "slate_floor", Color(k * 1.12, k * 1.12, k * 1.08), Basis.IDENTITY, ["ny"])

# ================== ISI RUMAH KANAN ==================

func _right_interior() -> void:
	var y := DECK_TOP
	var wood := Color(0.82, 0.68, 0.52)
	var dark := Color(0.60, 0.48, 0.36)
	var iron := Color(0.48, 0.45, 0.42)
	var steel := Color(1.15, 1.08, 0.96)
	var clay := Color(0.62, 0.45, 0.34)
	var face_z := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.UP)

	# ---- Rak belakang: 3 tingkat ----
	for x in [1.20, 2.30]:
		add_box(Vector3(x, y + 0.80, -1.53), Vector3(0.07, 1.60, 0.30), "rough_beam", dark, Basis.IDENTITY, ["ny"])
	for h in [0.40, 0.92, 1.44]:
		add_box(Vector3(1.75, y + h, -1.53), Vector3(1.16, 0.05, 0.32), "wood_plank", wood)
	# mangkok, panci, gelas (semua berongga agar tidak tembus pandang dari atas)
	for i in 3:
		var x := 1.42 + i * 0.33
		_pot(Vector3(x, y + 0.425, -1.50), 0.07, 0.12, 0.09, "clay", clay, false, 8)
		_pot(Vector3(x, y + 0.945, -1.51), 0.095, 0.11, 0.13 if i != 1 else 0.18, "iron", iron, true, 8)
		_pot(Vector3(x, y + 1.465, -1.52), 0.06, 0.07, 0.15, "iron", iron * 1.2, false, 8)
	_pot(Vector3(1.55, y, -1.48), 0.11, 0.17, 0.20, "clay", clay, false, 10)

	# ---- Wajan gantung ----
	add_box(Vector3(0.82, y + 1.62, -1.67), Vector3(0.66, 0.08, 0.04), "rough_beam", dark)
	for x in [0.66, 1.00]:
		add_box(Vector3(x, y + 1.46, -1.64), Vector3(0.035, 0.28, 0.02), "iron", iron)
		add_frustum(Vector3(x, y + 1.19, -1.67), 0.13, 0.15, 0.05, 8, "iron", iron * 0.8, face_z)

	# ---- Peti + ingot + tong ----
	_wood_crate(Vector3(0.78, y, -1.38), Vector3(0.52, 0.42, 0.44))
	_wood_crate(Vector3(0.74, y + 0.42, -1.40), Vector3(0.34, 0.26, 0.32))
	for row in 3:
		for i in 3 - row:
			add_box(Vector3(0.66 + i * 0.17 + row * 0.085, y + 0.05 + row * 0.085, -0.45),
				Vector3(0.15, 0.08, 0.36), "iron", steel * (0.9 + 0.08 * row), Basis.IDENTITY, ["ny"])
	_barrel(Vector3(2.66, y, -1.38))

	# ---- Tumpukan kayu bakar ----
	for row in 4:
		for i in 4 - row:
			_log(Vector3(0.62 + i * 0.15 + row * 0.075, y + 0.075 + row * 0.128, 0.30), 0.074, 0.55)

	# ---- Kotak kayu bakar depan ----
	for sz in [-1.0, 1.0]:
		add_box(Vector3(1.40, y + 0.20, 1.10 + sz * 0.22), Vector3(0.56, 0.40, 0.04), "wood_plank", wood)
		add_box(Vector3(1.40 + sz * 0.27, y + 0.20, 1.10), Vector3(0.05, 0.42, 0.48), "rough_beam", dark)
	add_box(Vector3(1.40, y + 0.15, 1.10), Vector3(0.50, 0.30, 0.40), "wood_dark", dark * 0.5)
	for i in 4:
		_log(Vector3(1.23 + i * 0.115, y + 0.36, 0.90), 0.058, 0.40)
	for i in 3:
		_log(Vector3(1.29 + i * 0.115, y + 0.45, 0.93), 0.055, 0.36)

	# ---- Rak senjata (dinding kanan) ----
	for h in [0.25, 0.95]:
		add_box(Vector3(2.99, y + h, -0.70), Vector3(0.08, 0.07, 0.90), "rough_beam", dark)
	for i in 2:   # tombak
		var z := -1.02 + i * 0.18
		add_beam(Vector3(2.84, y, z), Vector3(3.05, y + 1.75, z), 0.03, 0.03, Vector3.BACK, "rough_beam", wood)
		add_frustum(Vector3(3.05, y + 1.73, z), 0.045, 0.004, 0.19, 4, "iron", steel)
	_shield(Vector3(2.82, y + 0.30, -0.28), 0.29)


	# ---- Rak dinding (helm dibuang, rak dibiarkan kosong) ----
	add_box(Vector3(2.95, y + 1.52, 0.55), Vector3(0.28, 0.05, 0.90), "wood_plank", wood)
	for z in [0.20, 0.90]:
		add_beam(Vector3(3.08, y + 1.28, z), Vector3(2.86, y + 1.50, z), 0.05, 0.05, Vector3.BACK, "rough_beam", dark)

	# ---- 2 penyangga armor (armor-nya dibuang) ----
	_armor_stand(Vector3(2.55, y, 0.40))
	_armor_stand(Vector3(2.62, y, 1.12))

func _shield(p: Vector3, r: float) -> void:
	# menghadap -X. u = samping (Z), v = atas, d = tebal ke depan
	var face := Basis(Vector3.UP, Vector3.LEFT, Vector3.BACK)
	var iron := Color(0.62, 0.62, 0.64)
	var iron_dk := Color(0.40, 0.40, 0.43)
	var steel := Color(1.10, 1.08, 1.04)
	var seg := 16

	# Pinggiran luar 3D besi + papan depan/belakang memakai shield_face atlas (9 papan + 16 paku keling)
	add_frustum(p, r, r, 0.055, seg, "iron", iron_dk, face, false, false)
	for side_x in [-0.055, 0.0]:
		var xf: float = float(side_x)
		var is_front := (xf < -0.01)
		var c_face := p + Vector3(xf, 0.0, 0.0)
		for i in seg:
			var a0 := TAU * float(i) / float(seg)
			var a1 := TAU * float(i + 1) / float(seg)
			var v0 := Vector2(cos(a0), sin(a0))
			var v1 := Vector2(cos(a1), sin(a1))
			var p0 := c_face
			var p1 := c_face + Vector3(0.0, v0.y, v0.x) * r
			var p2 := c_face + Vector3(0.0, v1.y, v1.x) * r
			var u0 := Vector2(0.5, 0.5)
			var u1 := Vector2(0.5 + v0.x * 0.495, 0.5 - v0.y * 0.495)
			var u2 := Vector2(0.5 + v1.x * 0.495, 0.5 - v1.y * 0.495)
			if is_front:
				_tri(p0, p1, p2, u0, u1, u2, "shield_face", Color.WHITE)
			else:
				_tri(p0, p2, p1, u0, u2, u1, "wood_dark", Color(0.45, 0.35, 0.25))

	# ---- Palang besi 3D ----
	add_box(p + Vector3(-0.050, 0, 0), Vector3(0.022, r * 1.80, 0.048), "iron", iron)
	add_box(p + Vector3(-0.0505, 0, 0), Vector3(0.022, 0.048, r * 1.80), "iron", iron)

	# ujung runcing + paku belah ketupat 3D
	var diamond := Basis(Vector3.RIGHT, PI * 0.25)
	for dir in [Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var d: Vector3 = dir
		add_box(p + d * (r * 0.90) + Vector3(-0.058, 0, 0), Vector3(0.022, 0.072, 0.072), "iron", iron, diamond, ["px"])
		add_box(p + d * (r * 0.38) + Vector3(-0.064, 0, 0), Vector3(0.016, 0.042, 0.042), "iron", steel, diamond, ["px"])

	# ---- Pusat 3D: ring + kubah kerucut besi ----
	var c := p + Vector3(-0.055, 0, 0)
	add_frustum(c, 0.100, 0.095, 0.018, 10, "wood_dark", Color(0.85, 0.45, 0.30), face, true, false)
	add_frustum(c + Vector3(-0.018, 0, 0), 0.068, 0.048, 0.032, 10, "iron", steel, face, false, false)
	add_frustum(c + Vector3(-0.050, 0, 0), 0.048, 0.018, 0.020, 10, "iron", steel, face, true, false)
	
func _log(p: Vector3, r: float, length: float) -> void:
	# kayu gelondong searah Z, tutup ujung pakai log_end atlas (hemat 2 frustum per batang)
	var b := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.UP)
	var seg := 6
	add_frustum(p, r, r, length, seg, "beam_worn", Color(0.66, 0.50, 0.38), b, false, false)
	for end_i in 2:
		var ec := p + Vector3(0.0, 0.0, length * float(end_i))
		for i in seg:
			var a0 := TAU * float(i) / float(seg)
			var a1 := TAU * float(i + 1) / float(seg)
			var d0 := Vector2(cos(a0), sin(a0))
			var d1 := Vector2(cos(a1), sin(a1))
			var p0 := ec
			var p1 := ec + Vector3(d0.x, d0.y, 0.0) * r
			var p2 := ec + Vector3(d1.x, d1.y, 0.0) * r
			var u0 := Vector2(0.5, 0.5)
			var u1 := Vector2(0.5, 0.5) + d0 * 0.45
			var u2 := Vector2(0.5, 0.5) + d1 * 0.45
			if end_i == 0:
				_tri(p0, p2, p1, u0, u2, u1, "log_end", Color(0.95, 0.88, 0.78))
			else:
				_tri(p0, p1, p2, u0, u1, u2, "log_end", Color(1.0, 0.92, 0.82))

func _pot(p: Vector3, r0: float, r1: float, h: float, cell: String, col: Color, handles: bool, sides: int = 8) -> void:
	var t := 0.016                      # tebal dinding
	var top := p + Vector3(0, h, 0)
	var floor_c := p + Vector3(0, 0.02, 0)
	var mid := p + Vector3(0, h * 0.5, 0)
	var inside := Color(col.r * 0.55, col.g * 0.55, col.b * 0.55)
	for i in sides:
		var a0 := TAU * float(i) / sides
		var a1 := TAU * float(i + 1) / sides
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var dm := (d0 + d1).normalized()
		var o0 := top + d0 * r1
		var o1 := top + d1 * r1
		var n0 := top + d0 * (r1 - t)
		var n1 := top + d1 * (r1 - t)
		var f0 := floor_c + d0 * (r0 - t)
		var f1 := floor_c + d1 * (r0 - t)
		_face([p + d0 * r0, p + d1 * r0, o1, o0], mid, cell, col)        # dinding luar
		_face([n0, n1, f1, f0], mid + dm, cell, inside)                  # dinding dalam
		_face([o0, o1, n1, n0], mid, cell, col * 1.2)                    # bibir
		_face([floor_c, f0, f1], p, cell, inside)                        # dasar dalam (anti tembus pandang)
	if handles:
		for sx in [-1.0, 1.0]:
			add_box(p + Vector3(sx * (r1 + 0.018), h - 0.035, 0), Vector3(0.035, 0.022, 0.07), cell, col)
			
func _armor_stand(p: Vector3) -> void:
	# Hanya penyangga (kaki silang + tiang). Armor, helm, pedang sudah dibuang.
	var b := Basis(Vector3.UP, deg_to_rad(-30.0))
	var wood := Color(0.62, 0.46, 0.32)
	add_box(p + Vector3(0, 0.025, 0), Vector3(0.44, 0.05, 0.08), "rough_beam", wood, b, ["ny"])
	add_box(p + Vector3(0, 0.025, 0), Vector3(0.08, 0.05, 0.40), "rough_beam", wood, b, ["ny"])
	add_box(p + b * Vector3(0, 0.55, -0.05), Vector3(0.05, 1.05, 0.05), "rough_beam", wood, b, ["ny"])

func _assign_materials(mesh: ArrayMesh) -> void:
	if not ResourceLoader.exists(MAT_BODY):
		return
	var mat := load(MAT_BODY)
	for i in mesh.get_surface_count():     # body + air pakai material yang sama
		mesh.surface_set_material(i, mat)
