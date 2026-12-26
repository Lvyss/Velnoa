@tool
extends EditorScript
## Armor TEST builder v4.1 (weathering + helm region + tekstur TIDAK ditanam di .res): zirah ksatria (bust). Tanpa stand, tameng, pedang, singa, ukiran.
## Jalankan: Script Editor -> Ctrl+Shift+X
## Output di OUT_DIR:
##   armor_test.res      -> mesh (1 surface, 1 material, 1 draw call)
##   armor_atlas.png     -> albedo
##   armor_normal.png    -> normal map (dari height map yang dilukis lewat kode)
##   armor_orm.png       -> G = roughness, B = metallic
##   armor_test.tscn     -> scene tes (turntable + overlay FPS/draw call/objek/segitiga)
##
## ORIENTASI: +Y atas, +Z = DEPAN. origin = tepi bawah rok mail (y = 0). Satuan meter, tinggi ~0.97 m.
##
## PROPORSI (diukur dari render referensi, skala 1 px ~ 1 mm):
##   helm 0.70-0.92 (+jambul sampai 0.97) | gorget 0.60-0.72 (ujung V 0.555) | dada 0.39-0.66 (ujung V 0.28)
##   sabuk 0.24-0.32 | fauld tengah 0.19-0.24 | tassets 0.06-0.27 (celah depan & belakang) | rok mail 0-0.27
##   pauldron: kubah lebar-dalam (lebih dalam daripada lebar), flange lengkung di sisi leher, rondel di ujung depan & belakang flange
##   lengan: 3 pita di bawah kubah, ujung terbuka
##
## ATLAS (1024x1024). V=0 di ATAS bagian armor:
##   torso    (8,8,256x256)     dada: u = keliling (0 = depan, 0.5 = punggung)
##   lames    (272,8,256x128)   tassets
##   pauldron (536,8,256x96)    kubah, lapisan bahu, gorget, helm, pinggang (tepi bawah = pita perunggu)
##   mail     (800,8,128,128)   rantai mail
##   buckle   (256,272,96x96)   boss sabuk + rondel (kubah lewat normal map)
##   visor    (360,272,128x64)  muka visor
##   helm     (8,400,256x256)   kubah helm (ukiran, paku keling, pita perunggu)
##   solid cells y=300, x=500+i*48, 40x40

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Blacksmith/Armor/"
const Pal = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_palette.gd")
const Pnt = preload("res://scenes/Valtheria/Greenhollow/Elderbrook City/Materials/elderbrook_material_painter.gd")

# ring = [y, setengah_lebar, setengah_dalam, geser_depan, rusuk, kotak(superellipse; 2=elips, 3-4=kotak)]  urut ATAS -> BAWAH
const TORSO: Array = [
	[0.665, 0.090, 0.085, 0.000, 0.00, 2.0],
	[0.628, 0.150, 0.118, 0.000, 0.00, 2.4],
	[0.570, 0.182, 0.148, 0.004, 0.08, 2.6],
	[0.480, 0.184, 0.158, 0.010, 0.14, 2.7],
	[0.390, 0.172, 0.142, 0.010, 0.08, 2.6],
]
const WAIST: Array = [
	[0.400, 0.168, 0.140, 0.006, 0.0, 2.5],
	[0.300, 0.152, 0.128, 0.006, 0.0, 2.4],
]
const BELT: Array = [
	[0.318, 0.165, 0.140, 0.004, 0.0, 2.5],
	[0.236, 0.176, 0.150, 0.004, 0.0, 2.5],
]
const FAULD: Array = [
	[0.238, 0.160, 0.130, 0.004, 0.0, 2.5],
	[0.190, 0.176, 0.138, 0.004, 0.0, 2.5],
]
const TASSET_ROWS: Array = [
	[[0.274, 0.198, 0.138, 0.0, 0.0, 2.6], [0.195, 0.214, 0.150, 0.0, 0.0, 2.6]],
	[[0.215, 0.204, 0.140, 0.0, 0.0, 2.6], [0.130, 0.226, 0.160, 0.0, 0.0, 2.6]],
	[[0.150, 0.216, 0.155, 0.0, 0.0, 2.6], [0.061, 0.240, 0.172, 0.0, 0.0, 2.6]],
]
const MAIL_LEG: Array = [
	[0.270, 0.186, 0.128, 0.0, 0.0, 2.6],
	[0.000, 0.236, 0.165, 0.0, 0.0, 2.6],
]
const GAP := 0.30   # setengah sudut celah depan/belakang (rad)

const HELM_RINGS: Array = [
	[0.218, 0.000, 0.000, 0.005, 0.0, 2.0],
	[0.210, 0.036, 0.048, 0.005, 0.0, 2.1],
	[0.190, 0.070, 0.092, 0.005, 0.0, 2.3],
	[0.155, 0.092, 0.120, 0.004, 0.0, 2.5],
	[0.105, 0.098, 0.130, 0.004, 0.0, 2.6],
	[0.050, 0.094, 0.126, 0.004, 0.0, 2.6],
	[0.000, 0.084, 0.112, 0.000, 0.0, 2.4],
]
const VISOR_RINGS: Array = [
	[0.130, 0.094, 0.138, 0.004, 0.10, 2.3],
	[0.085, 0.092, 0.144, 0.008, 0.18, 2.3],
	[0.020, 0.072, 0.138, 0.016, 0.30, 2.3],
	[-0.025, 0.040, 0.112, 0.022, 0.45, 2.2],
]
const HELM_Y := 0.70
const HELM_Z := 0.012
# jambul: titik dasar (z, y) di bidang tengah helm + tinggi tonjolan
const CREST_BASE: Array = [
	Vector2(0.134, 0.105), Vector2(0.124, 0.155), Vector2(0.097, 0.190), Vector2(0.053, 0.210), Vector2(0.005, 0.218),
	Vector2(-0.043, 0.210), Vector2(-0.087, 0.190), Vector2(-0.116, 0.155), Vector2(-0.126, 0.105), Vector2(-0.122, 0.050),
]
const CREST_H: Array = [0.0, 0.020, 0.034, 0.040, 0.042, 0.044, 0.048, 0.050, 0.040, 0.012]

const PAULDRON_DOME: Array = [
	[0.080, 0.000, 0.000, 0.0, 0.0, 2.4],
	[0.074, 0.030, 0.050, 0.0, 0.0, 2.4],
	[0.056, 0.064, 0.100, 0.0, 0.0, 2.4],
	[0.025, 0.088, 0.130, 0.0, 0.0, 2.4],
	[-0.020, 0.098, 0.142, 0.0, 0.0, 2.4],
	[-0.070, 0.094, 0.132, 0.0, 0.0, 2.4],
	[-0.115, 0.080, 0.106, 0.0, 0.0, 2.4],
]
const PAULDRON_LAMES: Array = [
	[[-0.100, 0.080, 0.094, 0.0, 0.0, 2.4], [-0.140, 0.090, 0.102, 0.0, 0.0, 2.4]],
	[[-0.128, 0.082, 0.092, 0.0, 0.0, 2.4], [-0.178, 0.090, 0.096, 0.0, 0.0, 2.4]],
	[[-0.165, 0.083, 0.088, 0.0, 0.0, 2.4], [-0.235, 0.090, 0.094, 0.0, 0.0, 2.4]],
]
# flange lengkung di atas kubah (z, y lokal pauldron) + tinggi
const FLANGE_BASE: Array = [
	Vector2(0.110, -0.115), Vector2(0.132, -0.070), Vector2(0.142, -0.020), Vector2(0.130, 0.025), Vector2(0.100, 0.056),
	Vector2(0.050, 0.074), Vector2(0.000, 0.080), Vector2(-0.050, 0.074), Vector2(-0.100, 0.056), Vector2(-0.130, 0.025),
	Vector2(-0.142, -0.020), Vector2(-0.132, -0.070), Vector2(-0.110, -0.115),
]
const FLANGE_H: Array = [0.0, 0.012, 0.030, 0.040, 0.046, 0.050, 0.052, 0.050, 0.046, 0.040, 0.030, 0.012, 0.0]

# ================== ATLAS ==================
const ATLAS := 1024
const INSET := 3.0
const REGIONS := {
	"torso": Rect2i(8, 8, 256, 256),
	"lames": Rect2i(272, 8, 256, 128),
	"pauldron": Rect2i(536, 8, 256, 96),
	"mail": Rect2i(800, 8, 128, 128),
	"buckle": Rect2i(256, 272, 96, 96),
	"visor": Rect2i(360, 272, 128, 64),
	"helm": Rect2i(8, 400, 256, 256),
}
const SOLIDS: Array = ["steel", "steel_dark", "steel_light", "gold", "gold_dark", "burgundy", "burgundy_dark", "black", "leather", "leather_dark"]
# palet baja tempa hand-painted (Ref 2) + perunggu + kulit oak hangat (gl_compatibility PBR calibrated!)
const SOLID_COLORS := {
	"steel": Color(0.50, 0.53, 0.57), "steel_dark": Color(0.28, 0.31, 0.35), "steel_light": Color(0.76, 0.80, 0.84),
	"gold": Color(0.58, 0.46, 0.28), "gold_dark": Color(0.36, 0.28, 0.16),
	"burgundy": Color(0.50, 0.14, 0.16), "burgundy_dark": Color(0.28, 0.08, 0.10),
	"black": Color(0.08, 0.09, 0.11),
	"leather": Color(0.35, 0.25, 0.17), "leather_dark": Color(0.22, 0.15, 0.10),
}
# (roughness, metallic) per sel polos — metallic ~0.38 menjaga baja tetap perak hidup di dalam shed Blacksmith!
const SOLID_RM := {
	"steel": Vector2(0.36, 0.38), "steel_dark": Vector2(0.45, 0.38), "steel_light": Vector2(0.28, 0.40),
	"gold": Vector2(0.38, 0.50), "gold_dark": Vector2(0.48, 0.48),
	"burgundy": Vector2(0.80, 0.0), "burgundy_dark": Vector2(0.85, 0.0),
	"black": Vector2(0.90, 0.0),
	"leather": Vector2(0.74, 0.0), "leather_dark": Vector2(0.84, 0.0),
}
const SOLID_ORIGIN := Vector2i(500, 300)
const SOLID_STEP := 48
const SOLID_SIZE := 40
const NORMAL_STRENGTH := 3.4
const SOLID_TEXEL_PER_M := 350.0   # kerapatan texel utk sel polos (jambul, flange, sabuk, dll)

var _st: SurfaceTool
var _tris := 0
var _alb: Image
var _orm: Image
var _hgt: PackedFloat32Array


func _run() -> void:
	print(build_all())


func build_all() -> Dictionary:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_paint_atlas()
	_weather()
	var nrm := _make_normal(NORMAL_STRENGTH)
	_alb.save_png(ProjectSettings.globalize_path(OUT_DIR + "armor_atlas.png"))
	_orm.save_png(ProjectSettings.globalize_path(OUT_DIR + "armor_orm.png"))
	nrm.save_png(ProjectSettings.globalize_path(OUT_DIR + "armor_normal.png"))

	_tris = 0
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_torso()
	_belt_fauld()
	_tassets()
	_gorget()
	_helm()
	for s in [-1.0, 1.0]:
		_pauldron(float(s))
	_st.index()                      # gabungkan vertex kembar -> mesh lebih kecil
	_st.generate_tangents()
	var mesh := _st.commit()

	# Tekstur dimuat dari PNG yang sudah diimpor Godot (bukan ImageTexture yang ditanam),
	# jadi .res / .tres hanya berisi path. Ukuran file turun dari ~16 MiB ke beberapa ratus KB.
	var tex_alb := _load_imported(OUT_DIR + "armor_atlas.png")
	var tex_orm := _load_imported(OUT_DIR + "armor_orm.png")
	var tex_nrm := _load_imported(OUT_DIR + "armor_normal.png")
	if tex_alb == null or tex_orm == null or tex_nrm == null:
		push_warning("PNG belum terimpor. Tunggu import selesai lalu jalankan script sekali lagi.")
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex_alb
	mat.metallic = 1.0
	mat.metallic_texture = tex_orm
	mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	mat.roughness = 1.0
	mat.roughness_texture = tex_orm
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	mat.normal_enabled = true
	mat.normal_texture = tex_nrm
	mat.normal_scale = 1.0
	# simpan material sebagai file terpisah, mesh hanya merujuk ke sana
	ResourceSaver.save(mat, OUT_DIR + "armor_mat.tres", ResourceSaver.FLAG_CHANGE_PATH)
	mesh.surface_set_material(0, mat)

	ResourceSaver.save(mesh, OUT_DIR + "armor_test.res", ResourceSaver.FLAG_COMPRESS)
	_save_scene(mesh)
	return {"tris": _tris, "aabb": mesh.get_aabb(), "surfaces": mesh.get_surface_count()}


func bake_textures_only() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_paint_atlas()
	_weather()
	var nrm := _make_normal(NORMAL_STRENGTH)
	_alb.save_png(ProjectSettings.globalize_path(OUT_DIR + "armor_atlas.png"))
	_orm.save_png(ProjectSettings.globalize_path(OUT_DIR + "armor_orm.png"))
	nrm.save_png(ProjectSettings.globalize_path(OUT_DIR + "armor_normal.png"))
	print("[Armor] PNGs updated -> ", OUT_DIR)


func _load_imported(path: String) -> Texture2D:
	if Engine.is_editor_hint() and Engine.has_singleton("EditorInterface"):
		var fs := EditorInterface.get_resource_filesystem()
		fs.update_file(path)
		fs.reimport_files(PackedStringArray([path]))
	var t = ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	return t as Texture2D


func _tex(img: Image) -> ImageTexture:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# ================== BAGIAN-BAGIAN ==================

func _torso() -> void:
	var T := Transform3D.IDENTITY
	# dada: tepi bawah berbentuk V (peascod), ujung di y ~0.28
	_loft(T, TORSO, 16, "steel", {"region": "torso", "cap_top": "black", "vtip": 0.11, "vexp": 1.0})
	# pinggang di bawah dada
	_loft(T, WAIST, 16, "steel_dark", {"region": "pauldron", "cap_bot": "black"})


func _belt_fauld() -> void:
	var T := Transform3D.IDENTITY
	_loft(T, BELT, 16, "leather")
	_loft(T, FAULD, 16, "steel", {"region": "lames"})
	_disc(T, Vector3(0.0, 0.242, 0.0), 0.034, 0.130, 0.162, 10, "buckle", "gold", "gold_dark")


func _tassets() -> void:
	var T := Transform3D.IDENTITY
	# celah di tengah depan dan belakang (lengkung kosong seperti referensi)
	var arcs: Array = [[GAP, PI - GAP], [PI + GAP, TAU - GAP]]
	for row in TASSET_ROWS:
		for a in arcs:
			_loft(T, row, 8, "steel", {"region": "lames", "a0": float(a[0]), "a1": float(a[1])})
	for a in arcs:
		_loft(T, MAIL_LEG, 8, "steel_dark", {"region": "mail", "a0": float(a[0]), "a1": float(a[1]), "scale": 0.98})


func _gorget() -> void:
	var T := Transform3D.IDENTITY
	var a: Array = [[0.718, 0.086, 0.084, 0.0, 0.0, 2.2], [0.690, 0.106, 0.100, 0.0, 0.0, 2.3]]
	var b: Array = [[0.692, 0.114, 0.104, 0.0, 0.0, 2.3], [0.652, 0.148, 0.124, 0.002, 0.0, 2.4]]
	var c: Array = [[0.672, 0.156, 0.128, 0.002, 0.0, 2.4], [0.600, 0.190, 0.142, 0.004, 0.0, 2.5]]
	_loft(T, a, 14, "steel", {"region": "pauldron"})
	_loft(T, b, 14, "steel", {"region": "pauldron", "vtip": 0.020, "vexp": 1.5})
	_loft(T, c, 14, "steel", {"region": "pauldron", "vtip": 0.045, "vexp": 1.5})


func _helm_ring(y: float) -> Array:
	for k in HELM_RINGS.size() - 1:
		var a: Array = HELM_RINGS[k]
		var b: Array = HELM_RINGS[k + 1]
		if y <= float(a[0]) and y >= float(b[0]):
			return _lerp_ring(a, b, (float(a[0]) - y) / (float(a[0]) - float(b[0])))
	return HELM_RINGS[HELM_RINGS.size() - 1]


func _helm() -> void:
	var T := Transform3D(Basis.IDENTITY, Vector3(0.0, HELM_Y, HELM_Z))
	_loft(T, HELM_RINGS, 12, "steel", {"region": "helm", "cap_bot": "black"})
	# pita alas helm
	_loft(T, [_helm_ring(0.036), _helm_ring(0.0)], 12, "steel_dark", {"scale": 1.05})
	# visor menonjol, berujung ke bawah (celah mata + rusuk tengah ada di tekstur)
	_loft(T, VISOR_RINGS, 6, "steel_light", {"region": "visor", "a0": -0.95, "a1": 0.95, "u0": 0.0, "u1": 1.0})
	# pivot bulat di sisi
	for s in [-1.0, 1.0]:
		var Tp := Transform3D(Basis(Vector3.UP, float(s) * PI * 0.5), Vector3(0.0, HELM_Y + 0.095, HELM_Z))
		_disc(Tp, Vector3.ZERO, 0.022, 0.092, 0.108, 8, "buckle", "steel_dark", "steel_dark")
	# jambul (comb) dari depan ke belakang, menebal di belakang
	_comb(T, CREST_BASE, CREST_H, 0.006, Vector2(0.0, 0.09), "steel", 0.006)


func _pauld_T(s: float) -> Transform3D:
	return Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(14.0 * s)), Vector3(0.225 * s, 0.612, 0.0))


func _pauldron(s: float) -> void:
	var T := _pauld_T(s)
	_loft(T, PAULDRON_DOME, 10, "steel", {"region": "pauldron"})
	for k in PAULDRON_LAMES.size():
		var o := {"region": "pauldron"}
		if k == PAULDRON_LAMES.size() - 1:
			o["cap_bot"] = "black"
		_loft(T, PAULDRON_LAMES[k], 10, "steel", o)
	# flange lengkung di sisi leher
	var Tf := T * Transform3D(Basis.IDENTITY, Vector3(-0.040 * s, 0.0, 0.0))
	_comb(Tf, FLANGE_BASE, FLANGE_H, 0.007, Vector2(0.0, -0.03), "steel_light", 0.010)
	# rondel di ujung depan dan belakang flange
	var Tb := T * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	_disc(T, Vector3(-0.040 * s, -0.075, 0.0), 0.030, 0.112, 0.136, 8, "buckle", "gold", "gold_dark")
	_disc(Tb, Vector3(0.040 * s, -0.075, 0.0), 0.030, 0.112, 0.136, 8, "buckle", "gold", "gold_dark")


# ================== PRIMITIF ==================

func _uv_r(region: String, local: Vector2) -> Vector2:
	var r: Rect2i = REGIONS[region]
	var p := Vector2(r.position) + Vector2(INSET, INSET) \
		+ Vector2(clampf(local.x, 0.0, 1.0), clampf(local.y, 0.0, 1.0)) * (Vector2(r.size) - Vector2(INSET * 2.0, INSET * 2.0))
	return p / float(ATLAS)


func _uv_sc(cell: String, local: Vector2) -> Vector2:
	var idx := SOLIDS.find(cell)
	var o := Vector2(SOLID_ORIGIN) + Vector2(idx * SOLID_STEP, 0) + Vector2(4.0, 4.0)
	return (o + Vector2(clampf(local.x, 0.0, 1.0), clampf(local.y, 0.0, 1.0)) * 32.0) / float(ATLAS)


func _uv_s(cell: String) -> Vector2:
	var idx := SOLIDS.find(cell)
	return (Vector2(SOLID_ORIGIN) + Vector2(idx * SOLID_STEP + SOLID_SIZE * 0.5, SOLID_SIZE * 0.5)) / float(ATLAS)


## Segitiga flat dengan winding otomatis: normal selalu menjauh dari titik `inside`.
func _emit(a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, inside: Vector3) -> void:
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-12:
		return
	var cen := (a + b + c) / 3.0
	if g.dot(cen - inside) > 0.0:
		var tp := b
		b = c
		c = tp
		var tu := ub
		ub = uc
		uc = tu
		g = -g
	var n := -g.normalized()
	_st.set_normal(n)
	_st.set_uv(ua)
	_st.add_vertex(a)
	_st.set_normal(n)
	_st.set_uv(ub)
	_st.add_vertex(b)
	_st.set_normal(n)
	_st.set_uv(uc)
	_st.add_vertex(c)
	_tris += 1


## Segitiga dengan normal per-vertex (smooth). Winding mengikuti normal yang diberikan.
func _emit_n(a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-12:
		return
	if (-g).dot(na + nb + nc) < 0.0:
		var tp := b
		b = c
		c = tp
		var tu := ub
		ub = uc
		uc = tu
		var tn := nb
		nb = nc
		nc = tn
	_st.set_normal(na)
	_st.set_uv(ua)
	_st.add_vertex(a)
	_st.set_normal(nb)
	_st.set_uv(ub)
	_st.add_vertex(b)
	_st.set_normal(nc)
	_st.set_uv(uc)
	_st.add_vertex(c)
	_tris += 1


func _quad_s(p: Array, cell: String, inside: Vector3) -> void:
	var p0: Vector3 = p[0]
	var p1: Vector3 = p[1]
	var p3: Vector3 = p[3]
	var w := minf((p1 - p0).length() * SOLID_TEXEL_PER_M, 30.0)
	var h := minf((p3 - p0).length() * SOLID_TEXEL_PER_M, 30.0)
	var h1 := fposmod(sin(p0.x * 127.1 + p0.y * 311.7 + p0.z * 74.7) * 43758.5453, 1.0)
	var h2 := fposmod(sin(p0.x * 269.5 + p0.y * 183.3 + p0.z * 246.1) * 43758.5453, 1.0)
	var idx := SOLIDS.find(cell)
	var o := Vector2(SOLID_ORIGIN) + Vector2(idx * SOLID_STEP, 0) + Vector2(4.0 + h1 * (32.0 - w), 4.0 + h2 * (32.0 - h))
	var a := o / float(ATLAS)
	var b := (o + Vector2(w, 0.0)) / float(ATLAS)
	var c := (o + Vector2(w, h)) / float(ATLAS)
	var d := (o + Vector2(0.0, h)) / float(ATLAS)
	_emit(p[0], p[1], p[2], a, b, c, inside)
	_emit(p[0], p[2], p[3], a, c, d, inside)


func _lerp_ring(a: Array, b: Array, t: float) -> Array:
	var out: Array = []
	for k in a.size():
		out.append(lerpf(float(a[k]), float(b[k]), t))
	return out


func _spow(x: float, e: float) -> float:
	return signf(x) * pow(absf(x), e)


func _u_at(a0: float, a1: float, k: int, n: int) -> float:
	var u := (a0 + (a1 - a0) * float(k) / float(n)) / TAU
	if a0 < 0.0:
		u += 1.0
	return u


func _ring_points(T: Transform3D, r: Array, n: int, cols: int, a0: float, a1: float, scl: float, o: Dictionary, is_last: bool) -> Array:
	var sq := 2.0
	if r.size() > 5:
		sq = float(r[5])
	var ridge := 0.0
	if r.size() > 4:
		ridge = float(r[4])
	var e := 2.0 / sq
	var pts: Array = []
	for i in cols:
		var a := a0 + (a1 - a0) * float(i) / float(n)
		var s := sin(a)
		var c := cos(a)
		var hd := float(r[2]) * scl * (1.0 + ridge * pow(maxf(c, 0.0), 8.0))
		var y := float(r[0])
		if is_last:
			y -= float(o.get("vtip", 0.0)) * pow(maxf(c, 0.0), float(o.get("vexp", 6.0)))   # ujung V di depan
			y -= float(o.get("wave", 0.0)) * float(i % 2)                                    # tepi bergerigi
		pts.append(T * Vector3(_spow(s, e) * float(r[1]) * scl, y, _spow(c, e) * hd + float(r[3])))
	return pts


## Loft: sambung ring superellipse (urut atas -> bawah) jadi selubung dengan normal smooth.
## opsi o: region (UV atlas) | cap_top, cap_bot (sel polos penutup) | invert | scale |
##         a0, a1 (busur sebagian, rad; 0 = depan) | u0, u1 (paksa rentang U) |
##         vtip, vexp (ujung V di ring terakhir) | wave (gerigi di ring terakhir)
func _loft(T: Transform3D, rings: Array, n: int, cell: String, o: Dictionary = {}) -> void:
	var region: String = o.get("region", "")
	var cap_top: String = o.get("cap_top", "")
	var cap_bot: String = o.get("cap_bot", "")
	var invert: bool = o.get("invert", false)
	var scl: float = o.get("scale", 1.0)
	var a0: float = o.get("a0", 0.0)
	var a1: float = o.get("a1", TAU)
	var has_u: bool = o.has("u0")
	var uu0: float = o.get("u0", 0.0)
	var uu1: float = o.get("u1", 1.0)
	var full: bool = (a1 - a0) >= TAU - 0.001
	var cols: int = n if full else n + 1
	var last: int = rings.size() - 1

	var pts: Array = []
	var ctrs: Array = []
	for j in rings.size():
		var r: Array = rings[j]
		pts.append(_ring_points(T, r, n, cols, a0, a1, scl, o, j == last))
		ctrs.append(T * Vector3(0.0, float(r[0]), float(r[3])))

	# normal smooth per titik grid
	var nrm: Array = []
	for j in rings.size():
		var row: Array = []
		var jd: int = maxi(j - 1, 0)
		var ju: int = mini(j + 1, last)
		for i in cols:
			var il: int
			var ir: int
			if full:
				il = (i - 1 + n) % n
				ir = (i + 1) % n
			else:
				il = maxi(i - 1, 0)
				ir = mini(i + 1, cols - 1)
			var tu: Vector3 = pts[j][ir] - pts[j][il]
			var tv: Vector3 = pts[ju][i] - pts[jd][i]
			var nn: Vector3 = tu.cross(tv)
			if nn.length_squared() < 1e-14:
				nn = T.basis * (Vector3.UP if j == 0 else Vector3.DOWN)
			else:
				var outv: Vector3 = pts[j][i] - ctrs[j]
				if nn.dot(outv) < 0.0:
					nn = -nn
			nn = nn.normalized()
			if invert:
				nn = -nn
			row.append(nn)
		nrm.append(row)

	for j in last:
		var v0 := float(j) / float(last)
		var v1 := float(j + 1) / float(last)
		for i in n:
			var i2: int = (i + 1) % n if full else i + 1
			var p: Array = [pts[j][i], pts[j][i2], pts[j + 1][i2], pts[j + 1][i]]
			var q: Array = [nrm[j][i], nrm[j][i2], nrm[j + 1][i2], nrm[j + 1][i]]
			var u: Array = []
			if region != "":
				var ua: float
				var ub: float
				if has_u:
					ua = uu0 + (uu1 - uu0) * float(i) / float(n)
					ub = uu0 + (uu1 - uu0) * float(i + 1) / float(n)
				else:
					ua = _u_at(a0, a1, i, n)
					ub = _u_at(a0, a1, i + 1, n)
				u = [_uv_r(region, Vector2(ua, v0)), _uv_r(region, Vector2(ub, v0)),
					_uv_r(region, Vector2(ub, v1)), _uv_r(region, Vector2(ua, v1))]
			else:
				var ca := float(i) / float(n)
				var cb := float(i + 1) / float(n)
				u = [_uv_sc(cell, Vector2(ca, v0)), _uv_sc(cell, Vector2(cb, v0)),
					_uv_sc(cell, Vector2(cb, v1)), _uv_sc(cell, Vector2(ca, v1))]
			_emit_n(p[0], p[1], p[2], u[0], u[1], u[2], q[0], q[1], q[2])
			_emit_n(p[0], p[2], p[3], u[0], u[2], u[3], q[0], q[2], q[3])

	if full:
		var core := Vector3.ZERO
		for m in ctrs:
			core += m
		core /= float(ctrs.size())
		if cap_top != "":
			var ut := _uv_s(cap_top)
			for i in n:
				_emit(ctrs[0], pts[0][i], pts[0][(i + 1) % n], ut, ut, ut, core)
		if cap_bot != "":
			var ubt := _uv_s(cap_bot)
			for i in n:
				_emit(ctrs[last], pts[last][i], pts[last][(i + 1) % n], ubt, ubt, ubt, core)


## Silinder pipih sepanjang Z. Muka depan (z1) pakai region atlas (kubah lewat normal map).
func _disc(T: Transform3D, c: Vector3, r: float, z0: float, z1: float, sides: int, front_region: String, side_cell: String, back_cell: String) -> void:
	var inside := T * Vector3(c.x, c.y, (z0 + z1) * 0.5)
	var ub := _uv_s(back_cell)
	var ctr_f := T * Vector3(c.x, c.y, z1)
	var ctr_b := T * Vector3(c.x, c.y, z0)
	for i in sides:
		var a0 := TAU * float(i) / sides
		var a1 := TAU * float(i + 1) / sides
		var p0 := Vector2(cos(a0), sin(a0))
		var p1 := Vector2(cos(a1), sin(a1))
		var f0 := T * Vector3(c.x + p0.x * r, c.y + p0.y * r, z1)
		var f1 := T * Vector3(c.x + p1.x * r, c.y + p1.y * r, z1)
		var b0 := T * Vector3(c.x + p0.x * r, c.y + p0.y * r, z0)
		var b1 := T * Vector3(c.x + p1.x * r, c.y + p1.y * r, z0)
		_emit(ctr_f, f0, f1,
			_uv_r(front_region, Vector2(0.5, 0.5)),
			_uv_r(front_region, Vector2(0.5 + 0.5 * p0.x, 0.5 - 0.5 * p0.y)),
			_uv_r(front_region, Vector2(0.5 + 0.5 * p1.x, 0.5 - 0.5 * p1.y)), inside)
		_emit(ctr_b, b0, b1, ub, ub, ub, inside)
		_quad_s([f0, f1, b1, b0], side_cell, inside)


func _zy(T: Transform3D, p: Vector2, x: float) -> Vector3:
	return T * Vector3(x, p.y, p.x)


## Jambul/flange: pita tipis mengikuti polyline di bidang (z, y), tebal 2*hz di X,
## tinggi tonjolan per titik (heights) menjauhi `ctr`. `sink` membenamkan dasar supaya tidak ada celah.
func _comb(T: Transform3D, base: Array, heights: Array, hz: float, ctr: Vector2, cell: String, sink: float = 0.0) -> void:
	var bs: Array = []
	var tops: Array = []
	for k in base.size():
		var b: Vector2 = base[k]
		var dir := (b - ctr).normalized()
		bs.append(b - dir * sink)
		tops.append(b + dir * float(heights[k]))
	for k in base.size() - 1:
		var b0: Vector2 = bs[k]
		var b1: Vector2 = bs[k + 1]
		var t0: Vector2 = tops[k]
		var t1: Vector2 = tops[k + 1]
		var mid := _zy(T, (b0 + b1) * 0.5, 0.0)
		_quad_s([_zy(T, t0, -hz), _zy(T, t1, -hz), _zy(T, t1, hz), _zy(T, t0, hz)], cell, mid)
		_quad_s([_zy(T, b0, hz), _zy(T, b1, hz), _zy(T, t1, hz), _zy(T, t0, hz)], cell, mid)
		_quad_s([_zy(T, b0, -hz), _zy(T, b1, -hz), _zy(T, t1, -hz), _zy(T, t0, -hz)], cell, mid)


# ================== LUKIS ATLAS (albedo + height + roughness/metallic) ==================

func _col(name: String) -> Color:
	return SOLID_COLORS[name]


func _px(x: int, y: int, c: Color, h: float, rough: float, metal: float) -> void:
	_alb.set_pixel(x, y, c)
	_orm.set_pixel(x, y, Color(1.0, rough, metal))
	_hgt[y * ATLAS + x] = h


func _paint_atlas() -> void:
	_alb = Image.create(ATLAS, ATLAS, false, Image.FORMAT_RGBA8)
	_orm = Image.create(ATLAS, ATLAS, false, Image.FORMAT_RGBA8)
	_hgt = PackedFloat32Array()
	_hgt.resize(ATLAS * ATLAS)
	_alb.fill(Color(0.10, 0.10, 0.12))
	_orm.fill(Color(1.0, 0.8, 0.0))
	_hgt.fill(0.5)
	for i in SOLIDS.size():
		var nm: String = SOLIDS[i]
		var rm: Vector2 = SOLID_RM[nm]
		for y in SOLID_SIZE:
			for x in SOLID_SIZE:
				_px(SOLID_ORIGIN.x + i * SOLID_STEP + x, SOLID_ORIGIN.y + y, _col(nm), 0.5, rm.x, rm.y)
	_paint_torso()
	_paint_lames()
	_paint_pauldron()
	_paint_mail()
	_paint_buckle()
	_paint_visor()
	_paint_helm()


func _paint_torso() -> void:
	var r: Rect2i = REGIONS["torso"]
	for y in r.size.y:
		for x in r.size.x:
			var u := float(x) / float(r.size.x)
			var v := float(y) / float(r.size.y)
			var a := u * TAU
			var fr := maxf(cos(a), 0.0)
			var c := _col("steel").lerp(_col("steel_light"), 0.40 * fr * fr)
			c = c.lerp(_col("steel_dark"), 0.25 * pow(absf(sin(a)), 2.0))
			var h := 0.55
			var rg := 0.40
			if v < 0.025:                           # tepi atas (tertutup gorget)
				c = _col("steel_light")
				h = 0.8
			elif v > 0.972:                         # pita perunggu di tepi bawah V
				c = _col("gold")
				h = 0.85
			elif v > 0.945:                         # alur di bawah tepi
				c = c.darkened(0.35)
				h = 0.3
			var du := minf(u, 1.0 - u)
			if du < 0.008:                          # rusuk tengah depan
				c = _col("steel_light")
				h = 0.85
			elif du < 0.022:
				h = 0.65
			_px(r.position.x + x, r.position.y + y, c, h, rg, 0.75)


func _paint_lames() -> void:
	var r: Rect2i = REGIONS["lames"]
	for y in r.size.y:
		for x in r.size.x:
			var v := float(y) / float(r.size.y)
			var c := _col("steel_light").lerp(_col("steel_dark"), v * 0.6)
			var h := 0.55
			var rg := 0.42
			if v > 0.95:                            # tepi bawah menonjol
				c = _col("steel_light")
				h = 0.88
			elif v > 0.89:                          # alur di atas tepi
				c = c.darkened(0.3)
				h = 0.3
				rg = 0.65
			_px(r.position.x + x, r.position.y + y, c, h, rg, 0.75)


func _paint_pauldron() -> void:
	var r: Rect2i = REGIONS["pauldron"]
	for y in r.size.y:
		for x in r.size.x:
			var v := float(y) / float(r.size.y)
			var c := _col("steel_light").lerp(_col("steel"), v * 0.6)
			var h := 0.55
			var rg := 0.40
			if v > 0.93:                            # pita perunggu di tepi bawah pelat
				c = _col("gold")
				h = 0.85
				rg = 0.42
			elif v > 0.87:
				c = c.darkened(0.3)
				h = 0.28
				rg = 0.6
			elif v < 0.04:
				h = 0.7
			_px(r.position.x + x, r.position.y + y, c, h, rg, 0.8)


func _paint_mail() -> void:
	var r: Rect2i = REGIONS["mail"]
	for y in r.size.y:
		for x in r.size.x:
			if y > 118:                             # tepi bawah kulit
				_px(r.position.x + x, r.position.y + y, _col("leather"), 0.8, 0.75, 0.0)
				continue
			var row := y / 6
			var xo := x + (row % 2) * 3
			var dx := float(xo % 6) - 3.0
			var dy := float(y % 6) - 3.0
			var d := sqrt(dx * dx + dy * dy)
			if d > 1.4 and d < 3.2:
				_px(r.position.x + x, r.position.y + y, _col("steel_dark").lerp(_col("steel"), 0.5), 0.8, 0.5, 0.9)
			else:
				_px(r.position.x + x, r.position.y + y, _col("black"), 0.2, 0.8, 0.3)


func _paint_buckle() -> void:
	var r: Rect2i = REGIONS["buckle"]
	for y in r.size.y:
		for x in r.size.x:
			var dx := float(x) - 48.0
			var dy := float(y) - 48.0
			var d := sqrt(dx * dx + dy * dy)
			var c := _col("gold")
			var h := 0.5
			if d > 44.0:
				c = _col("gold_dark")
				h = 0.4
			elif d > 36.0:
				h = 0.8                              # bingkai menonjol
			else:
				var t := 1.0 - d / 36.0              # kubah halus
				h = 0.55 + 0.35 * sqrt(maxf(t, 0.0))
				c = _col("gold").lerp(_col("gold_dark"), 0.3 * (d / 36.0))
			_px(r.position.x + x, r.position.y + y, c, h, 0.42, 1.0)


func _paint_visor() -> void:
	var r: Rect2i = REGIONS["visor"]
	for y in r.size.y:
		for x in r.size.x:
			var c := _col("steel_light").lerp(_col("steel"), float(y) / float(r.size.y) * 0.5)
			var h := 0.55
			var rg := 0.38
			var mt := 0.85
			if x < 3 or x > 124 or y < 2 or y > 61:
				c = _col("steel")
				h = 0.8
			elif y >= 7 and y <= 15 and x >= 8 and x <= 119:        # celah mata
				c = _col("black")
				h = 0.0
				rg = 0.9
				mt = 0.0
			elif absf(float(x) - 63.5) < 1.6:                         # rusuk tengah visor
				c = _col("steel_light")
				h = 0.8
			_px(r.position.x + x, r.position.y + y, c, h, rg, mt)


func _paint_helm() -> void:
	var r: Rect2i = REGIONS["helm"]
	var sz := float(r.size.x)
	for y in r.size.y:
		for x in r.size.x:
			var u := float(x) / float(r.size.x)
			var v := float(y) / float(r.size.y)
			var a := u * TAU
			var fr := maxf(cos(a), 0.0)
			var c := _col("steel").lerp(_col("steel_light"), 0.30 * fr * fr)
			c = c.lerp(_col("steel_dark"), 0.30 * pow(absf(sin(a)), 2.0) + 0.25 * v)
			var h := 0.55
			var rg := 0.55
			var du := minf(u, 1.0 - u)
			# ukiran filigree bergelombang (alur dangkal)
			var wv := 0.47 + 0.07 * sin(u * TAU * 6.0)
			if du > 0.05 and v > 0.22 and v < 0.72 and absf(v - wv) * sz < 1.6:
				c = _col("gold_dark")
				h = 0.2
				rg = 0.6
			if v > 0.955:                            # pita perunggu di tepi bawah
				c = _col("gold")
				h = 0.85
				rg = 0.5
			elif v > 0.90:                           # alur di atas pita
				c = c.darkened(0.4)
				h = 0.25
			if du < 0.008:                           # rusuk tengah
				c = _col("steel_light")
				h = 0.85
			elif du < 0.02:
				h = 0.65
			# baris paku keling
			var cx := roundf(float(x) / 11.0) * 11.0
			var dxr := float(x) - cx
			var dyr := float(y) - 0.82 * float(r.size.y)
			if dxr * dxr + dyr * dyr < 6.0:
				c = _col("steel_light")
				h = 0.95
				rg = 0.45
			_px(r.position.x + x, r.position.y + y, c, h, rg, 0.9)


func _blur_height(rad: int) -> PackedFloat32Array:
	var tmp := PackedFloat32Array()
	var out := PackedFloat32Array()
	tmp.resize(ATLAS * ATLAS)
	out.resize(ATLAS * ATLAS)
	var norm := 1.0 / float(2 * rad + 1)
	for y in ATLAS:
		for x in ATLAS:
			var sm := 0.0
			for k in range(-rad, rad + 1):
				sm += _hgt[y * ATLAS + clampi(x + k, 0, ATLAS - 1)]
			tmp[y * ATLAS + x] = sm * norm
	for y in ATLAS:
		for x in ATLAS:
			var sm := 0.0
			for k in range(-rad, rad + 1):
				sm += tmp[clampi(y + k, 0, ATLAS - 1) * ATLAS + x]
			out[y * ATLAS + x] = sm * norm
	return out


## Pass weathering: butiran halus, bercak/penyok, kotoran di cekungan, aus di tepi, roughness bervariasi, baret.
## Jalan SETELAH semua _paint_*, SEBELUM _make_normal. (GDScript: beberapa detik sampai belasan detik.)
func _weather() -> void:
	var n_fine := FastNoiseLite.new()
	n_fine.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_fine.frequency = 0.45
	n_fine.seed = 11
	var n_mid := FastNoiseLite.new()
	n_mid.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n_mid.fractal_type = FastNoiseLite.FRACTAL_FBM
	n_mid.fractal_octaves = 3
	n_mid.frequency = 0.035
	n_mid.seed = 23
	var blur := _blur_height(3)
	var dirt := Color(0.07, 0.06, 0.05)
	for y in ATLAS:
		for x in ATLAS:
			var i := y * ATLAS + x
			var f := n_fine.get_noise_2d(x, y)
			var m := n_mid.get_noise_2d(x, y)
			var edge := clampf((_hgt[i] - blur[i]) * 6.0, -1.0, 1.0)
			var wear := maxf(edge, 0.0)
			var cav := maxf(-edge, 0.0)
			var c := _alb.get_pixel(x, y)
			var o := _orm.get_pixel(x, y)
			if o.b > 0.25:
				var k := 0.88 + 0.18 * m + 0.06 * f
				c = Color(clampf(c.r * k, 0.0, 1.0), clampf(c.g * k, 0.0, 1.0), clampf(c.b * k, 0.0, 1.0))
				c = c.lerp(Color(0.18, 0.17, 0.16), cav * 0.42)
				c = c.lerp(c.lightened(0.32), wear * 0.48)
				o.g = clampf(o.g + 0.08 * m + 0.05 * f + cav * 0.18 - wear * 0.14, 0.24, 0.72)
				o.b = clampf(o.b - cav * 0.12, 0.22, 0.55)
			else:
				o.g = clampf(o.g + 0.06 * f, 0.4, 1.0)
			_alb.set_pixel(x, y, c)
			_orm.set_pixel(x, y, o)
			_hgt[i] += f * 0.018 + m * 0.032
	_scratches(140)


func _scratches(count: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var names := ["torso", "lames", "pauldron", "helm"]
	for n in count:
		var key: String = names[rng.randi() % names.size()]
		var r: Rect2i = REGIONS[key]
		var p := Vector2(r.position) + Vector2(rng.randf() * r.size.x, rng.randf() * r.size.y)
		var ang := rng.randf() * TAU
		var dir := Vector2(cos(ang), sin(ang))
		for st in rng.randi_range(8, 40):
			var q := p + dir * float(st)
			var px := int(q.x)
			var py := int(q.y)
			if px < r.position.x or py < r.position.y or px >= r.end.x or py >= r.end.y:
				break
			_alb.set_pixel(px, py, _alb.get_pixel(px, py).lerp(_col("steel_light"), 0.5))
			var o := _orm.get_pixel(px, py)
			o.g = maxf(o.g * 0.7, 0.2)
			_orm.set_pixel(px, py, o)
			_hgt[py * ATLAS + px] -= 0.06


## Height map -> normal map (konvensi OpenGL / Godot: +Y hijau = atas gambar).
func _make_normal(strength: float) -> Image:
	var img := Image.create(ATLAS, ATLAS, false, Image.FORMAT_RGBA8)
	for y in ATLAS:
		var yu := maxi(y - 1, 0)
		var yd := mini(y + 1, ATLAS - 1)
		for x in ATLAS:
			var xl := maxi(x - 1, 0)
			var xr := mini(x + 1, ATLAS - 1)
			var dx := (_hgt[y * ATLAS + xr] - _hgt[y * ATLAS + xl]) * 0.5
			var dy := (_hgt[yd * ATLAS + x] - _hgt[yu * ATLAS + x]) * 0.5
			var n := Vector3(-dx * strength, dy * strength, 1.0).normalized()
			img.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	return img


# ================== SCENE TES ==================
## Armor + kamera + lampu hidup di SubViewport sendiri; statistik dibaca dari viewport itu,
## jadi huruf label (digambar di viewport utama) TIDAK ikut terhitung.

func _save_scene(mesh: ArrayMesh) -> void:
	var root := Node.new()
	root.name = "ArmorTest"

	var cont := SubViewportContainer.new()
	cont.name = "View"
	cont.stretch = true
	cont.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(cont)
	cont.owner = root

	var vp := SubViewport.new()
	vp.name = "Vp"
	vp.size = Vector2i(1280, 720)
	cont.add_child(vp)
	vp.owner = root

	var pivot := Node3D.new()
	pivot.name = "Turntable"
	var spin := GDScript.new()
	spin.source_code = "extends Node3D\n@export var speed := 0.6\nfunc _process(d: float) -> void:\n\trotate_y(d * speed)\n"
	spin.reload()
	pivot.set_script(spin)
	vp.add_child(pivot)
	pivot.owner = root

	var mi := MeshInstance3D.new()
	mi.name = "Armor"
	var saved := ResourceLoader.load(OUT_DIR + "armor_test.res", "", ResourceLoader.CACHE_MODE_REPLACE)
	mi.mesh = saved if saved is Mesh else mesh
	mi.position = Vector3(0, -0.485, 0)   # pusatkan supaya berputar di tengah
	pivot.add_child(mi)
	mi.owner = root

	var light := DirectionalLight3D.new()
	light.name = "Sun"
	light.rotation_degrees = Vector3(-40, -30, 0)
	vp.add_child(light)
	light.owner = root

	# sky prosedural dipakai untuk ambient + pantulan (logam butuh sesuatu untuk dipantulkan)
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.25, 0.27, 0.32)
	psm.sky_horizon_color = Color(0.35, 0.34, 0.33)
	psm.ground_horizon_color = Color(0.20, 0.19, 0.18)
	psm.ground_bottom_color = Color(0.08, 0.08, 0.09)
	psm.energy_multiplier = 0.7
	sky.sky_material = psm
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.18, 0.19, 0.22)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.name = "Env"
	we.environment = env
	vp.add_child(we)
	we.owner = root

	var cam := Camera3D.new()
	cam.name = "Cam"
	cam.position = Vector3(0, 0, 1.6)
	vp.add_child(cam)
	cam.owner = root

	var hud := CanvasLayer.new()
	hud.name = "Hud"
	root.add_child(hud)
	hud.owner = root

	var lbl := Label.new()
	lbl.name = "Stats"
	lbl.position = Vector2(14, 12)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	lbl.add_theme_constant_override("outline_size", 5)
	var hud_lines: Array = [
		"extends Label",
		"const MESH_TRIS := " + str(_tris),
		"@onready var vp: SubViewport = get_node(\"../../View/Vp\")",
		"func _process(_d: float) -> void:",
		"\tvar T := Viewport.RENDER_INFO_TYPE_VISIBLE",
		"\tvar S := Viewport.RENDER_INFO_TYPE_SHADOW",
		"\tvar dc := vp.get_render_info(T, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)",
		"\tvar obj := vp.get_render_info(T, Viewport.RENDER_INFO_OBJECTS_IN_FRAME)",
		"\tvar tri := vp.get_render_info(T, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)",
		"\tvar shadow := vp.get_render_info(S, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)",
		"\ttext = \"FPS: %d\\nDraw calls: %d\\nObjects: %d\\nTriangles (render): %d\\nTriangles (mesh): %d\\nShadow tris: %d\" % [int(Engine.get_frames_per_second()), dc, obj, tri, MESH_TRIS, shadow]",
		"",
	]
	var hud_script := GDScript.new()
	hud_script.source_code = "\n".join(hud_lines)
	hud_script.reload()
	lbl.set_script(hud_script)
	hud.add_child(lbl)
	lbl.owner = root

	var packed := PackedScene.new()
	packed.pack(root)
	ResourceSaver.save(packed, OUT_DIR + "armor_test.tscn")
	root.free()
