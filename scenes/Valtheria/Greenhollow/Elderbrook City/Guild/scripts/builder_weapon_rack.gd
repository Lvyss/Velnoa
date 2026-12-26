@tool
extends EditorScript
## build_weapon_rack.gd - Builder Weapon Rack + 6 senjata (low-poly + atlas detail)
## Bisa dijalankan sendiri (Ctrl+Shift+X) atau dipanggil dari build_guild.gd via build().
##
## Output di OUT:
##   guild_weapon_rack.res  (ArrayMesh, 1 surface, material atlas)
##   guild_weapon_atlas.png (atlas yang bisa dilukis ulang)
##   guild_weapon_mat.tres  (StandardMaterial3D eksternal)
##
## Koordinat: +Y atas, +Z depan. Origin di lantai tengah rak.

const OUT := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Guild/weapon_rack/"
const PREFIX := "guild_"

# ================== STATE ==================
var st_r: SurfaceTool
var tris_r := 0
var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()

# ================== ATLAS ==================
const WR_ATLAS := 1024
const WR_INSET := 3.0
const WR_REGIONS := {
	"shaft": Rect2i(8, 8, 128, 1008),
	"head": Rect2i(144, 8, 256, 512),
	"rack": Rect2i(144, 528, 256, 488),
}
const WR_SOLIDS: Array = [
	"steel", "steel_dark", "gold", "gold_dark", "gold_light",
	"wood", "wood_dark", "wood_light", "leather", "black"
]
const WR_SOLID_COLORS := {
	"steel": Color(0.52, 0.53, 0.56), "steel_dark": Color(0.29, 0.30, 0.34),
	"gold": Color(0.60, 0.48, 0.23), "gold_dark": Color(0.34, 0.26, 0.12),
	"gold_light": Color(0.76, 0.64, 0.37),
	"wood": Color(0.36, 0.22, 0.11), "wood_dark": Color(0.22, 0.13, 0.06),
	"wood_light": Color(0.48, 0.31, 0.16),
	"leather": Color(0.28, 0.16, 0.08), "black": Color(0.05, 0.05, 0.07),
}
const WR_SOLID_ORIGIN := Vector2i(408, 8)
const WR_SOLID_STEP := 72
const WR_SOLID_SIZE := 64
const WR_SOLID_COLS := 7
const WR_METALS: Array = ["steel", "steel_dark", "gold", "gold_dark", "gold_light"]
const WR_WOODS: Array = ["wood", "wood_dark", "wood_light", "leather"]
const WR_DIRT := Color(0.13, 0.10, 0.08)
const WR_RUST := Color(0.40, 0.20, 0.09)


# ================== ENTRY ==================
func _run() -> void:
	var mesh := build()
	print("== WEAPON RACK SELESAI. %d segitiga ==" % tris_r)
	if mesh != null:
		print("AABB: ", mesh.get_aabb())
	get_editor_interface().get_resource_filesystem().scan()


## Dipanggil dari luar (build_guild.gd). Mengembalikan Mesh hasil load.
func build() -> Mesh:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	_begin_r()
	_build_rack()
	_weapon_leaf_spear(-0.80, 0.120, 0.024)
	_weapon_leaf_spear(-0.48, 0.100, 0.023)
	_weapon_halberd(-0.16)
	_weapon_winged_spear(0.16)
	_weapon_polearm(0.44)
	_weapon_axe(0.72)
	var mesh: ArrayMesh = st_r.commit()

	# Atlas (dilukis sekali, disimpan sebagai PNG)
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_noise.frequency = 1.0
	_noise.seed = 11
	_rng.seed = 54321
	var img := _paint_atlas()
	img.save_png(ProjectSettings.globalize_path(OUT + PREFIX + "weapon_atlas.png"))

	# Material eksternal (tidak ditanam di mesh)
	var mat := StandardMaterial3D.new()
	var tex := _load_atlas(OUT + PREFIX + "weapon_atlas.png")
	if tex != null:
		mat.albedo_texture = tex
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 0.86
	mat.metallic = 0.15
	var mat_path := OUT + PREFIX + "weapon_mat.tres"
	ResourceSaver.save(mat, mat_path)
	var mat_ext := ResourceLoader.load(mat_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	mesh.surface_set_material(0, mat_ext)

	var path := OUT + PREFIX + "weapon_rack.res"
	var err := ResourceSaver.save(mesh, path)
	if err != OK:
		push_error("Gagal menyimpan %s (error %d)" % [path, err])
	print("%s : %d segitiga" % [PREFIX + "weapon_rack.res", tris_r])
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)


func _begin_r() -> void:
	st_r = SurfaceTool.new()
	st_r.begin(Mesh.PRIMITIVE_TRIANGLES)
	tris_r = 0


func _load_atlas(path: String) -> Texture2D:
	var fs := get_editor_interface().get_resource_filesystem()
	fs.update_file(path)
	fs.reimport_files(PackedStringArray([path]))
	var t = ResourceLoader.load(path, "Texture2D", ResourceLoader.CACHE_MODE_REPLACE)
	if t is Texture2D:
		return t
	push_warning("guild_weapon_atlas.png belum ter-import. Jalankan script sekali lagi.")
	return null


# ================== RAK ==================
func _build_rack() -> void:
	# Basis
	_box_tex(-1.10, 1.10, 0.0, 0.10, -0.22, 0.22, "rack")
	_box_tex(-1.14, -0.96, 0.0, 0.14, -0.25, 0.25, "rack")
	_box_tex(0.96, 1.14, 0.0, 0.14, -0.25, 0.25, "rack")

	# Tiang samping
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		_box_tex(sf * 1.03 - 0.055, sf * 1.03 + 0.055, 0.10, 2.34, -0.16, 0.16, "rack")
		_box_solid(sf * 1.03 - 0.075, sf * 1.03 + 0.075, 2.34, 2.40, -0.18, 0.18, "steel_dark")
		_box_solid(sf * 1.03 - 0.065, sf * 1.03 + 0.065, 0.10, 0.17, -0.18, 0.18, "steel_dark")
		_box_solid(sf * 1.03 - 0.065, sf * 1.03 + 0.065, 1.42, 1.58, -0.18, 0.18, "steel_dark")
		for yy in [0.13, 1.50, 2.37]:
			_box_solid(sf * 1.03 - 0.020, sf * 1.03 + 0.020, float(yy) - 0.012, float(yy) + 0.012, -0.19, 0.19, "gold")

	# Papan punggung
	_box_tex(-0.97, 0.97, 0.95, 2.20, -0.13, -0.05, "rack")
	# Rel atas
	_box_tex(-0.99, 0.99, 2.20, 2.30, -0.15, 0.15, "rack")
	_box_solid(-0.99, 0.99, 2.28, 2.33, -0.17, 0.17, "wood_dark")

	# Palang penahan senjata
	_box_tex(-0.97, 0.97, 1.42, 1.58, -0.02, 0.10, "rack")
	_box_solid(-0.97, 0.97, 1.56, 1.60, -0.04, 0.13, "wood_dark")
	for gx in [-0.97, -0.32, 0.32, 0.97]:
		var gxf: float = float(gx)
		_box_solid(gxf - 0.012, gxf + 0.012, 1.44, 1.56, 0.10, 0.125, "steel_dark")
		_box_solid(gxf - 0.008, gxf + 0.008, 1.492, 1.508, 0.120, 0.136, "gold")

	# Dudukan & klem tiap senjata
	var xs: Array = [-0.80, -0.48, -0.16, 0.16, 0.44, 0.72]
	for xv in xs:
		var xf: float = float(xv)
		_tube_cell(xf, 0.10, 0.175, 0.050, 0.050, 12, "steel_dark")
		_ring_band(xf, 0.14, 0.053, 0.022, "gold")
		_box_solid(xf - 0.052, xf - 0.028, 1.42, 1.58, -0.03, 0.145, "steel_dark")
		_box_solid(xf + 0.028, xf + 0.052, 1.42, 1.58, -0.03, 0.145, "steel_dark")
		_box_solid(xf - 0.052, xf + 0.052, 1.42, 1.45, 0.11, 0.15, "steel_dark")
		_box_solid(xf - 0.042, xf + 0.042, 1.45, 1.46, 0.11, 0.152, "gold")


# ================== 6 SENJATA ==================
func _weapon_leaf_spear(x: float, head_w: float, shaft_r: float) -> void:
	_tube_region(x, 0.12, 1.74, shaft_r, shaft_r, 10, "shaft")
	_ring_band(x, 0.32, shaft_r + 0.008, 0.030, "gold")
	_ring_band(x, 1.26, shaft_r + 0.008, 0.030, "gold")
	_ring_band(x, 1.70, shaft_r + 0.010, 0.026, "steel_dark")
	_tube_cell(x, 1.74, 1.85, 0.032, 0.021, 12, "steel")
	_tube_cell(x, 1.85, 1.87, 0.024, 0.022, 12, "gold")
	_loft_diamond_head(x, 1.85, 0.29, head_w, 0.028, "head")


func _weapon_halberd(x: float) -> void:
	_tube_region(x, 0.12, 1.74, 0.025, 0.025, 10, "shaft")
	_ring_band(x, 0.30, 0.033, 0.030, "gold")
	_ring_band(x, 1.22, 0.033, 0.030, "gold")
	_ring_band(x, 1.68, 0.036, 0.026, "steel_dark")
	_tube_cell(x, 1.74, 1.85, 0.034, 0.022, 12, "steel")
	_loft_diamond_head(x, 1.85, 0.28, 0.092, 0.024, "head")
	# Kait samping (+X)
	_flat_curve([
		Vector2(x + 0.03, 1.95), Vector2(x + 0.11, 1.98),
		Vector2(x + 0.19, 1.94), Vector2(x + 0.22, 1.87),
		Vector2(x + 0.23, 1.80)
	], [0.034, 0.030, 0.024, 0.017, 0.004], [0.016, 0.015, 0.013, 0.011, 0.004], "steel")
	# Duri belakang (-X)
	_flat_curve([
		Vector2(x - 0.03, 1.955), Vector2(x - 0.12, 1.955), Vector2(x - 0.145, 1.955)
	], [0.042, 0.024, 0.004], [0.014, 0.012, 0.004], "steel")
	_box_solid(x - 0.040, x - 0.020, 1.86, 1.98, -0.012, 0.012, "steel_dark")
	_box_solid(x + 0.020, x + 0.040, 1.86, 1.98, -0.012, 0.012, "steel_dark")


func _weapon_winged_spear(x: float) -> void:
	_tube_region(x, 0.12, 1.74, 0.024, 0.024, 10, "shaft")
	_ring_band(x, 0.31, 0.032, 0.030, "gold")
	_ring_band(x, 1.25, 0.032, 0.030, "gold")
	_ring_band(x, 1.70, 0.034, 0.026, "steel_dark")
	_tube_cell(x, 1.74, 1.85, 0.032, 0.021, 12, "steel")
	_loft_diamond_head(x, 1.85, 0.29, 0.096, 0.026, "head")
	# Sayap kiri-kanan
	_flat_curve([Vector2(x - 0.038, 1.895), Vector2(x - 0.065, 1.895), Vector2(x - 0.095, 1.895)],
		[0.050, 0.032, 0.004], [0.014, 0.012, 0.003], "steel")
	_flat_curve([Vector2(x + 0.038, 1.895), Vector2(x + 0.065, 1.895), Vector2(x + 0.095, 1.895)],
		[0.050, 0.032, 0.004], [0.014, 0.012, 0.003], "steel")
	_box_solid(x - 0.052, x - 0.030, 1.872, 1.918, -0.018, 0.018, "steel_dark")
	_box_solid(x + 0.030, x + 0.052, 1.872, 1.918, -0.018, 0.018, "steel_dark")


func _weapon_polearm(x: float) -> void:
	_tube_region(x, 0.12, 2.00, 0.026, 0.026, 10, "shaft")
	_ring_band(x, 0.30, 0.034, 0.030, "gold")
	_ring_band(x, 1.24, 0.034, 0.030, "gold")
	_ring_band(x, 1.92, 0.034, 0.026, "steel_dark")
	_tube_cell(x, 2.00, 2.045, 0.040, 0.036, 12, "gold")
	_tube_cell(x, 2.045, 2.06, 0.036, 0.030, 12, "gold_dark")
	_loft_diamond_head(x, 2.06, 0.08, 0.050, 0.022, "head")


func _weapon_axe(x: float) -> void:
	_tube_region(x, 0.12, 1.74, 0.026, 0.026, 10, "shaft")
	_ring_band(x, 0.30, 0.034, 0.030, "gold")
	_ring_band(x, 1.24, 0.034, 0.030, "gold")
	_ring_band(x, 1.64, 0.034, 0.026, "steel_dark")

	# Bilah kapak D-shape (+X)
	_extrude_poly_region([
		Vector2(x + 0.025, 1.70), Vector2(x + 0.085, 1.72),
		Vector2(x + 0.160, 1.78), Vector2(x + 0.220, 1.86),
		Vector2(x + 0.240, 1.92), Vector2(x + 0.220, 1.99),
		Vector2(x + 0.165, 2.06), Vector2(x + 0.090, 2.10),
		Vector2(x + 0.025, 2.12)
	], 0.022, "head")

	# Puncak tombak di atas kapak
	_tube_cell(x, 1.74, 1.96, 0.030, 0.026, 10, "steel_dark")
	_loft_diamond_head(x, 1.96, 0.18, 0.042, 0.020, "head")

	# Duri belakang
	_flat_curve([
		Vector2(x - 0.03, 1.90), Vector2(x - 0.10, 1.92), Vector2(x - 0.145, 1.94)
	], [0.060, 0.036, 0.004], [0.020, 0.016, 0.004], "steel")

	# Langet / penguat batang
	_box_solid(x - 0.038, x - 0.026, 1.66, 1.86, -0.020, 0.020, "steel_dark")
	_box_solid(x + 0.026, x + 0.038, 1.66, 1.86, -0.020, 0.020, "steel_dark")
	_box_solid(x - 0.042, x + 0.042, 1.72, 1.75, -0.022, 0.022, "gold")
	_box_solid(x - 0.042, x + 0.042, 1.80, 1.83, -0.022, 0.022, "gold")
	for yy in [1.735, 1.815]:
		_box_solid(x - 0.010, x + 0.010, float(yy) - 0.006, float(yy) + 0.006, 0.022, 0.028, "steel_dark")


# ================== PRIMITIF GEOMETRI ==================
func _tube_region(x: float, y0: float, y1: float, r0: float, r1: float, sides: int, region: String) -> void:
	var inside := Vector3(x, (y0 + y1) * 0.5, 0.0)
	for i in sides:
		var a0 := TAU * float(i) / sides
		var a1 := TAU * float(i + 1) / sides
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var b0 := Vector3(x + c0 * r0, y0, s0 * r0)
		var b1 := Vector3(x + c1 * r0, y0, s1 * r0)
		var t0 := Vector3(x + c0 * r1, y1, s0 * r1)
		var t1 := Vector3(x + c1 * r1, y1, s1 * r1)
		var n0 := Vector3(c0, 0.0, s0).normalized()
		var n1 := Vector3(c1, 0.0, s1).normalized()
		var u0 := float(i) / sides
		var u1 := float(i + 1) / sides
		var ub0 := _uv_r(region, Vector2(u0, 0.0))
		var ub1 := _uv_r(region, Vector2(u1, 0.0))
		var ut0 := _uv_r(region, Vector2(u0, 1.0))
		var ut1 := _uv_r(region, Vector2(u1, 1.0))
		_emit_r(b0, b1, t1, ub0, ub1, ut1, inside, [n0, n1, n1])
		_emit_r(b0, t1, t0, ub0, ut1, ut0, inside, [n0, n1, n0])


func _tube_cell(x: float, y0: float, y1: float, r0: float, r1: float, sides: int, cell: String) -> void:
	var inside := Vector3(x, (y0 + y1) * 0.5, 0.0)
	for i in sides:
		var a0 := TAU * float(i) / sides
		var a1 := TAU * float(i + 1) / sides
		var c0 := cos(a0); var s0 := sin(a0)
		var c1 := cos(a1); var s1 := sin(a1)
		var b0 := Vector3(x + c0 * r0, y0, s0 * r0)
		var b1 := Vector3(x + c1 * r0, y0, s1 * r0)
		var t0 := Vector3(x + c0 * r1, y1, s0 * r1)
		var t1 := Vector3(x + c1 * r1, y1, s1 * r1)
		var n0 := Vector3(c0, 0.0, s0).normalized()
		var n1 := Vector3(c1, 0.0, s1).normalized()
		var ub0 := _uv_sp(cell, b0)
		var ub1 := _uv_sp(cell, b1)
		var ut0 := _uv_sp(cell, t0)
		var ut1 := _uv_sp(cell, t1)
		_emit_r(b0, b1, t1, ub0, ub1, ut1, inside, [n0, n1, n1])
		_emit_r(b0, t1, t0, ub0, ut1, ut0, inside, [n0, n1, n0])


func _ring_band(x: float, y: float, r: float, h: float, cell: String) -> void:
	_tube_cell(x, y - h * 0.5, y + h * 0.5, r, r, 12, cell)


func _loft_diamond_head(x: float, y0: float, length: float, width: float, thick: float, region: String) -> void:
	var ts: Array = [0.0, 0.14, 0.30, 0.66, 0.88, 1.0]
	var hw: Array = [width * 0.16, width * 0.36, width * 0.55, width * 0.34, width * 0.13, 0.001]
	var ht: Array = [thick * 0.42, thick * 0.78, thick * 1.00, thick * 0.60, thick * 0.22, 0.001]
	var rings: Array = []
	for i in ts.size():
		var y: float = y0 + length * float(ts[i])
		var w: float = float(hw[i])
		var t: float = float(ht[i])
		rings.append([
			Vector3(x - w, y, 0.0), Vector3(x, y, t),
			Vector3(x + w, y, 0.0), Vector3(x, y, -t)
		])
	var face_u: Array = [[0.0, 0.5], [0.5, 1.0], [1.0, 0.5], [0.5, 0.0]]
	var r0: Array = rings[0]
	_quad_s_r([r0[0], r0[1], r0[2], r0[3]], "steel_dark", Vector3(x, y0 + 0.01, 0.0))
	for s in rings.size() - 1:
		var v0: float = float(ts[s])
		var v1: float = float(ts[s + 1])
		var inside := Vector3(x, y0 + length * (v0 + v1) * 0.5, 0.0)
		var ra: Array = rings[s]
		var rb: Array = rings[s + 1]
		for f in 4:
			var j: int = (f + 1) % 4
			var ur: Array = face_u[f]
			_quad_r_r(region, [ra[f], ra[j], rb[j], rb[f]],
				[Vector2(ur[0], v0), Vector2(ur[1], v0), Vector2(ur[1], v1), Vector2(ur[0], v1)], inside)


func _flat_curve(points: Array, widths: Array, thicks: Array, cell: String) -> void:
	var n: int = points.size()
	if n < 2:
		return
	var rings: Array = []
	var vecs: Array = []
	for i in n:
		var p: Vector2 = points[i]
		vecs.append(Vector3(p.x, p.y, 0.0))
	for i in n:
		var prev: Vector3 = vecs[maxi(i - 1, 0)]
		var next: Vector3 = vecs[mini(i + 1, n - 1)]
		var t: Vector3 = (next - prev).normalized()
		var nn: Vector3 = Vector3(-t.y, t.x, 0.0).normalized()
		var c: Vector3 = vecs[i]
		var w: float = float(widths[i]) * 0.5
		var z: float = float(thicks[i])
		rings.append([c - nn * w, c + Vector3(0.0, 0.0, z), c + nn * w, c - Vector3(0.0, 0.0, z)])
	for k in n - 1:
		var pa: Vector3 = vecs[k]
		var pb: Vector3 = vecs[k + 1]
		var inside: Vector3 = (pa + pb) * 0.5
		var ra: Array = rings[k]
		var rb: Array = rings[k + 1]
		for f in 4:
			var j: int = (f + 1) % 4
			_quad_s_r([ra[f], ra[j], rb[j], rb[f]], cell, inside)


func _extrude_poly_region(poly: Array, thickness: float, region: String) -> void:
	var n: int = poly.size()
	if n < 3:
		return
	var cen := Vector2.ZERO
	var bmin := Vector2(9999.0, 9999.0)
	var bmax := Vector2(-9999.0, -9999.0)
	for p in poly:
		var pv: Vector2 = p
		cen += pv
		bmin.x = minf(bmin.x, pv.x); bmin.y = minf(bmin.y, pv.y)
		bmax.x = maxf(bmax.x, pv.x); bmax.y = maxf(bmax.y, pv.y)
	cen /= float(n)
	var bsize: Vector2 = bmax - bmin
	bsize.x = maxf(bsize.x, 0.001); bsize.y = maxf(bsize.y, 0.001)
	var zf: float = thickness * 0.5
	var inside := Vector3(cen.x, cen.y, 0.0)
	var cf := Vector3(cen.x, cen.y, zf)
	var cb := Vector3(cen.x, cen.y, -zf)
	var uvc := _uv_r(region, Vector2(0.5, 0.5))
	for i in range(1, n - 1):
		var p0: Vector2 = poly[0]; var p1: Vector2 = poly[i]; var p2: Vector2 = poly[i + 1]
		var f0 := Vector3(p0.x, p0.y, zf)
		var f1 := Vector3(p1.x, p1.y, zf)
		var f2 := Vector3(p2.x, p2.y, zf)
		var b0 := Vector3(p0.x, p0.y, -zf)
		var b1 := Vector3(p1.x, p1.y, -zf)
		var b2 := Vector3(p2.x, p2.y, -zf)
		var u0 := _uv_r(region, (p0 - bmin) / bsize)
		var u1 := _uv_r(region, (p1 - bmin) / bsize)
		var u2 := _uv_r(region, (p2 - bmin) / bsize)
		_emit_r(cf, f0, f1, uvc, u0, u1, inside)
		_emit_r(cf, f1, f2, uvc, u1, u2, inside)
		_emit_r(cb, b0, b1, uvc, u0, u1, inside)
		_emit_r(cb, b1, b2, uvc, u1, u2, inside)
	for i in n:
		var j: int = (i + 1) % n
		var p0: Vector2 = poly[i]; var p1: Vector2 = poly[j]
		var f0 := Vector3(p0.x, p0.y, zf)
		var f1 := Vector3(p1.x, p1.y, zf)
		var b0 := Vector3(p0.x, p0.y, -zf)
		var b1 := Vector3(p1.x, p1.y, -zf)
		_quad_s_r([f0, f1, b1, b0], "steel_dark", inside)


func _box_tex(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, region: String) -> void:
	var c := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	var u00 := _uv_r(region, Vector2(0, 0))
	var u10 := _uv_r(region, Vector2(1, 0))
	var u11 := _uv_r(region, Vector2(1, 1))
	var u01 := _uv_r(region, Vector2(0, 1))
	_quad_r_r(region, [Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)], [u00, u10, u11, u01], c)
	_quad_r_r(region, [Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0)], [u00, u10, u11, u01], c)
	_quad_r_r(region, [Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0)], [u00, u10, u11, u01], c)
	_quad_r_r(region, [Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1)], [u00, u10, u11, u01], c)
	_quad_r_r(region, [Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0)], [u00, u10, u11, u01], c)
	_quad_r_r(region, [Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1)], [u00, u10, u11, u01], c)


func _box_solid(x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, cell: String) -> void:
	var c := Vector3((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5)
	_quad_s_r([Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1)], cell, c)
	_quad_s_r([Vector3(x1, y0, z0), Vector3(x0, y0, z0), Vector3(x0, y1, z0), Vector3(x1, y1, z0)], cell, c)
	_quad_s_r([Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0)], cell, c)
	_quad_s_r([Vector3(x1, y0, z1), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1)], cell, c)
	_quad_s_r([Vector3(x0, y1, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3(x0, y1, z0)], cell, c)
	_quad_s_r([Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x0, y0, z1)], cell, c)


# ================== UV & EMIT ==================
func _uv_r(region: String, local: Vector2) -> Vector2:
	var r: Rect2i = WR_REGIONS[region]
	var p := Vector2(r.position) + Vector2(WR_INSET, WR_INSET) \
		+ Vector2(clampf(local.x, 0.0, 1.0), clampf(local.y, 0.0, 1.0)) * (Vector2(r.size) - Vector2(WR_INSET * 2.0, WR_INSET * 2.0))
	return p / float(WR_ATLAS)


@warning_ignore("integer_division")
func _solid_pos(idx: int) -> Vector2i:
	return WR_SOLID_ORIGIN + Vector2i((idx % WR_SOLID_COLS) * WR_SOLID_STEP, (idx / WR_SOLID_COLS) * WR_SOLID_STEP)


func _uv_s(cell: String) -> Vector2:
	var idx := WR_SOLIDS.find(cell)
	return (Vector2(_solid_pos(idx)) + Vector2(WR_SOLID_SIZE * 0.5, WR_SOLID_SIZE * 0.5)) / float(WR_ATLAS)


func _uv_sp(cell: String, p: Vector3) -> Vector2:
	var idx := WR_SOLIDS.find(cell)
	var o := Vector2(_solid_pos(idx))
	var lx := 3.0 + pingpong(WR_SOLID_SIZE * 0.5 + p.x * 160.0, WR_SOLID_SIZE - 6.0)
	var ly := 3.0 + pingpong(WR_SOLID_SIZE * 0.5 - p.y * 160.0, WR_SOLID_SIZE - 6.0)
	return (o + Vector2(lx, ly)) / float(WR_ATLAS)


func _emit_r(a: Vector3, b: Vector3, c: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, inside: Vector3, nrm: Array = []) -> void:
	var g := (b - a).cross(c - a)
	if g.length_squared() < 1e-12:
		return
	var cen := (a + b + c) / 3.0
	var has_n := nrm.size() == 3
	var na := Vector3.ZERO
	var nb := Vector3.ZERO
	var nc := Vector3.ZERO
	if has_n:
		na = nrm[0]; nb = nrm[1]; nc = nrm[2]
	if g.dot(cen - inside) > 0.0:
		var tp := b; b = c; c = tp
		var tu := ub; ub = uc; uc = tu
		var tn := nb; nb = nc; nc = tn
		g = -g
	if not has_n:
		var n := -g.normalized()
		na = n; nb = n; nc = n
	st_r.set_normal(na); st_r.set_uv(ua); st_r.add_vertex(a)
	st_r.set_normal(nb); st_r.set_uv(ub); st_r.add_vertex(b)
	st_r.set_normal(nc); st_r.set_uv(uc); st_r.add_vertex(c)
	tris_r += 1


func _quad_r_r(region: String, p: Array, uvs: Array, inside: Vector3) -> void:
	var u: Array = []
	for i in 4:
		u.append(_uv_r(region, uvs[i]))
	_emit_r(p[0], p[1], p[2], u[0], u[1], u[2], inside)
	_emit_r(p[0], p[2], p[3], u[0], u[2], u[3], inside)


func _quad_s_r(p: Array, cell: String, inside: Vector3) -> void:
	var u: Array = []
	for i in 4:
		u.append(_uv_sp(cell, p[i]))
	_emit_r(p[0], p[1], p[2], u[0], u[1], u[2], inside)
	_emit_r(p[0], p[2], p[3], u[0], u[2], u[3], inside)


# ================== ATLAS PAINT ==================
func _nz(x: float, y: float, f: float, off: float) -> float:
	return _noise.get_noise_2d(x * f + off, y * f + off * 0.7)


func _wear(c: Color, x: float, y: float, metal: bool) -> Color:
	var b := _nz(x, y, 0.035, 0.0)
	var g := _nz(x, y, 0.12, 40.0)
	var out := c.darkened(clampf(b, 0.0, 1.0) * 0.30)
	out = out.lerp(WR_DIRT, clampf((g - 0.15) * 1.2, 0.0, 0.5))
	if metal:
		var r := _nz(x, y, 0.07, 90.0)
		if r > 0.38:
			out = out.lerp(WR_RUST, clampf((r - 0.38) * 3.0, 0.0, 0.8))
	return out


func _scratches(img: Image, r: Rect2i, n: int, col: Color, lmin: float, lmax: float, mostly_vertical: bool) -> void:
	for i in n:
		var p := Vector2(_rng.randf_range(r.position.x + 2.0, r.end.x - 3.0), _rng.randf_range(r.position.y + 2.0, r.end.y - 3.0))
		var ang := _rng.randf_range(0.0, PI)
		if mostly_vertical:
			ang = PI * 0.5 + _rng.randf_range(-0.3, 0.3)
		var d := Vector2(cos(ang), sin(ang))
		var l := _rng.randf_range(lmin, lmax)
		var k := 0.0
		while k < l:
			var q := p + d * k
			var xi := int(q.x); var yi := int(q.y)
			if xi >= r.position.x and xi < r.end.x and yi >= r.position.y and yi < r.end.y:
				img.set_pixel(xi, yi, img.get_pixel(xi, yi).lerp(col, 0.5))
			k += 1.0


func _paint_atlas() -> Image:
	var img := Image.create(WR_ATLAS, WR_ATLAS, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.10, 0.10, 0.12))
	_paint_solids(img)
	_paint_shaft(img)
	_paint_head(img)
	_paint_rack(img)
	return img


func _paint_solids(img: Image) -> void:
	for i in WR_SOLIDS.size():
		var cell_name: String = WR_SOLIDS[i]
		var p := _solid_pos(i)
		var base: Color = WR_SOLID_COLORS[cell_name]
		var metal := WR_METALS.has(cell_name)
		var wood := WR_WOODS.has(cell_name)
		for y in WR_SOLID_SIZE:
			for x in WR_SOLID_SIZE:
				var c := base
				if cell_name != "black":
					c = _wear(base, float(p.x + x), float(p.y + y), metal)
					if wood:
						var grain := _nz(float(p.x + x), float(p.y + y), 0.18, 300.0)
						c = c.lerp(base.lightened(0.25), clampf(grain * 0.5 + 0.3, 0.0, 0.5))
				img.set_pixel(p.x + x, p.y + y, c)
		if metal:
			var cr := Rect2i(p.x, p.y, WR_SOLID_SIZE, WR_SOLID_SIZE)
			_scratches(img, cr, 14, base.lightened(0.35), 8.0, 30.0, false)
			_scratches(img, cr, 8, base.darkened(0.45), 6.0, 22.0, false)


func _paint_shaft(img: Image) -> void:
	var r: Rect2i = WR_REGIONS["shaft"]
	var W := r.size.x; var H := r.size.y
	var wood: Color = WR_SOLID_COLORS["wood"]
	var wood_l: Color = WR_SOLID_COLORS["wood_light"]
	var wood_d: Color = WR_SOLID_COLORS["wood_dark"]
	for y in H:
		for x in W:
			var u := float(x) / float(W - 1)
			var grain := _nz(float(x), float(y), 0.08, 10.0)
			var fine := _nz(float(x), float(y), 0.35, 50.0)
			var c := wood.lerp(wood_l, clampf(grain * 0.5 + 0.5, 0.0, 1.0) * 0.45)
			c = c.lerp(wood_d, clampf(fine * 0.5 + 0.5, 0.0, 1.0) * 0.25)
			c = c.darkened(clampf(absf(u - 0.5) * 0.8, 0.0, 0.35))
			var gx := float(r.position.x + x); var gy := float(r.position.y + y)
			c = _wear(c, gx, gy, false)
			img.set_pixel(r.position.x + x, r.position.y + y, c)
	_scratches(img, r, 40, wood_l.lightened(0.2), 10.0, 60.0, true)
	_scratches(img, r, 25, wood_d.darkened(0.2), 8.0, 40.0, true)


func _paint_head(img: Image) -> void:
	var r: Rect2i = WR_REGIONS["head"]
	var W := r.size.x; var H := r.size.y
	var steel: Color = WR_SOLID_COLORS["steel"]
	var steel_l: Color = steel.lightened(0.20)
	var steel_d: Color = WR_SOLID_COLORS["steel_dark"]
	for y in H:
		for x in W:
			var u := float(x) / float(W - 1)
			var v := float(y) / float(H - 1)
			var c: Color
			if u < 0.5:
				c = steel_l.lerp(steel, u * 2.0)
			else:
				c = steel.lerp(steel_d, (u - 0.5) * 1.6)
			var dx := absf(u - 0.5)
			if dx < 0.03:
				c = c.lightened(0.20 * (1.0 - dx / 0.03))
			if u < 0.06 or u > 0.94:
				c = steel_d
			var gx := float(r.position.x + x); var gy := float(r.position.y + y)
			c = _wear(c, gx, gy, true)
			c = c.lerp(WR_DIRT, clampf(1.0 - v / 0.25, 0.0, 1.0) * 0.25)
			img.set_pixel(r.position.x + x, r.position.y + y, c)
	_scratches(img, r, 80, steel_l.lightened(0.25), 12.0, 70.0, true)
	_scratches(img, r, 45, steel_d.darkened(0.3), 8.0, 40.0, true)


func _paint_rack(img: Image) -> void:
	var r: Rect2i = WR_REGIONS["rack"]
	var W := r.size.x; var H := r.size.y
	var wood: Color = WR_SOLID_COLORS["wood"]
	var wood_l: Color = WR_SOLID_COLORS["wood_light"]
	var wood_d: Color = WR_SOLID_COLORS["wood_dark"]
	for y in H:
		for x in W:
			var grain := _nz(float(x), float(y), 0.06, 20.0)
			var fine := _nz(float(x), float(y), 0.25, 70.0)
			var c := wood.lerp(wood_l, clampf(grain * 0.5 + 0.5, 0.0, 1.0) * 0.35)
			c = c.lerp(wood_d, clampf(fine * 0.5 + 0.5, 0.0, 1.0) * 0.25)
			var px := x % 64
			if px < 2:
				c = wood_d.darkened(0.25)
			elif px < 5:
				c = c.lightened(0.10)
			var gx := float(r.position.x + x); var gy := float(r.position.y + y)
			c = _wear(c, gx, gy, false)
			img.set_pixel(r.position.x + x, r.position.y + y, c)
	_scratches(img, r, 50, wood_l.lightened(0.2), 10.0, 50.0, false)
	_scratches(img, r, 30, wood_d.darkened(0.2), 8.0, 35.0, false)
