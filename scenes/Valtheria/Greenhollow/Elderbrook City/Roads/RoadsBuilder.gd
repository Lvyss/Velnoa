@tool
extends EditorScript
# RoadsBuilder - jalan tanah + bata Elderbrook (rumput = terrain Greenhollow)
# Output: roads.res (2 surface: hard + blend) + Roads.tscn
# Material dibaca dari roads_mat.tres + roads_mat_blend.tres (dibuat AtlasGenerator).
# Jalankan AtlasGenerator dulu, tunggu selesai, baru jalankan script ini.
#
# Region di mesh (UV2.x): 1 = tanah, 2 = bata (sesuai sel atlas dirt/cobble)

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Roads/"
const PREFIX := "roads"
const MESH_PATH := OUT_DIR + PREFIX + ".res"
const SCENE_PATH := OUT_DIR + "Roads.tscn"
const MAT_OPAQUE := OUT_DIR + PREFIX + "_mat.tres"
const MAT_BLEND := OUT_DIR + PREFIX + "_mat_blend.tres"

# ---------------- CONFIG ----------------
const SEED := 1337
const STEP := 0.8                              # jarak sampel spline (m)
const COBBLE_TILE_M := 1.6                     # harus sama dengan TILE_M.z di AtlasGenerator
const EXIT_LEN := 14.0                         # jalur tanah lanjut keluar gerbang (m)

const BASE_Y := 0.0            # tinggi permukaan terrain Greenhollow di area kota

const Y_DIRT := 0.02
const Y_ROAD := 0.04
const Y_STUB := 0.045
const Y_RING := 0.06

# --- posisi (dunia, x/z) ---
const PLAZA := Vector2(0.0, 4.6)               # pusat plaza + sumur (node Well ke (0, 0.5, 4.6))
const GUILD_DOOR := Vector2(-8.6, -10.5)       # pintu Guild (hasil baca referensi)
const INN_DOOR := Vector2(14.4, -8.3)          # pintu Inn (hasil baca referensi)

# --- ukuran ---
const RING_IN := 3.4
const RING_OUT := 8.6
const STUB_FADE := 5.0
const COBBLE_SOFT := 0.4
const FRAME_PAD := 1.2
const DIRT_SOFT := 1.0
const DIRT_WOBBLE := 0.28
const ROAD_WOBBLE := 0.08
const PATCH_COUNT := 16

var _noise := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()
var _st: Dictionary = {}
var _wall := PackedVector2Array()

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_noise.seed = SEED
	_noise.frequency = 0.08
	_rng.seed = SEED
	_wall = PackedVector2Array([
		Vector2(-22, -33), Vector2(22, -33), Vector2(44, -11), Vector2(46, 6),
		Vector2(22, 33), Vector2(-22, 33), Vector2(-46, 6), Vector2(-44, -11)
	])

	for k in ["hard", "blend"]:
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[k] = s

	_build_dirt()
	_build_patches()
	_build_cobble()

	var mesh := ArrayMesh.new()
	var opaque_mat := _load_mat(MAT_OPAQUE)
	var blend_mat := _load_mat(MAT_BLEND)
	var order := ["hard", "blend"]
	for i in order.size():
		var s: SurfaceTool = _st[order[i]]
		s.generate_tangents()
		s.commit(mesh)
		mesh.surface_set_material(i, blend_mat if order[i] == "blend" else opaque_mat)

	var err := ResourceSaver.save(mesh, MESH_PATH)
	if err != OK:
		push_error("Gagal simpan mesh: %s" % err)
		return
	mesh.take_over_path(MESH_PATH)

	_build_scene(mesh)
	EditorInterface.get_resource_filesystem().scan()
	print("RoadsBuilder selesai -> ", MESH_PATH, " + ", SCENE_PATH)

# ---------------- MATERIAL ----------------
func _load_mat(path: String) -> Material:
	if ResourceLoader.exists(path):
		return load(path) as Material
	push_warning("Material belum ada: %s (jalankan AtlasGenerator dulu). Pakai material sementara." % path)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.45, 0.33)
	m.roughness = 0.95
	return m

# ---------------- GEOMETRY HELPERS ----------------
func _vx(p: Vector2, y: float, a: float, uv: Vector2) -> Array:
	return [Vector3(p.x, y + BASE_Y, p.y), uv, a]

func _put(key: String, region: int, v: Array) -> void:
	var s: SurfaceTool = _st[key]
	s.set_normal(Vector3.UP)
	s.set_color(Color(1, 1, 1, v[2]))
	s.set_uv(v[1])
	s.set_uv2(Vector2(float(region), 0.0))
	s.add_vertex(v[0])

func _tri(key: String, region: int, a: Array, b: Array, c: Array) -> void:
	# Godot: sisi depan = searah jarum jam. Normal atas => cross.y < 0
	var pa: Vector3 = a[0]
	var pb: Vector3 = b[0]
	var pc: Vector3 = c[0]
	if (pb - pa).cross(pc - pa).y > 0.0:
		var t := b
		b = c
		c = t
	_put(key, region, a)
	_put(key, region, b)
	_put(key, region, c)

func _quad(key: String, region: int, a: Array, b: Array, c: Array, d: Array) -> void:
	_tri(key, region, a, b, c)
	_tri(key, region, a, c, d)

func _area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		s += p[i].x * q.y - q.x * p[i].y
	return absf(s) * 0.5

func _grow(poly: PackedVector2Array, delta: float) -> PackedVector2Array:
	var orig := _area(poly)
	var rev := PackedVector2Array()
	for i in range(poly.size() - 1, -1, -1):
		rev.append(poly[i])
	for src in [poly, rev]:
		var res := Geometry2D.offset_polygon(src, delta, Geometry2D.JOIN_MITER)
		var best := PackedVector2Array()
		var best_area := 0.0
		for p in res:
			var a := _area(p)
			if a > best_area:
				best_area = a
				best = p
		if best.size() >= 3:
			if (delta > 0.0 and best_area > orig) or (delta < 0.0 and best_area < orig):
				return best
	return poly

func _resample(pts: PackedVector2Array) -> PackedVector2Array:
	var n := pts.size()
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
	var count := maxi(2, int(ceil(total / STEP)) + 1)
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

# Strip di sepanjang spline.
# soft>0 => tepi blend alpha; head/tail => pemudaran ujung; width_end>0 => lebar berubah linear.
func _strip(pts: PackedVector2Array, width: float, region: int, y: float, soft: float, wobble: float, head: float = 0.0, tail: float = 0.0, width_end: float = -1.0) -> void:
	var path := _resample(pts)
	var n := path.size()
	if n < 2:
		return
	var total := 0.0
	for i in range(1, n):
		total += path[i].distance_to(path[i - 1])
	var key := "blend" if (soft > 0.0 or head > 0.0 or tail > 0.0) else "hard"
	var world_uv := region == 1
	var rows: Array = []
	var dist := 0.0
	for i in n:
		if i > 0:
			dist += path[i].distance_to(path[i - 1])
		var t := (path[mini(i + 1, n - 1)] - path[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-t.y, t.x)
		var base_w := width
		if width_end > 0.0:
			base_w = lerpf(width, width_end, dist / maxf(total, 0.001))
		var w := base_w * (1.0 + wobble * _noise.get_noise_2d(path[i].x * 0.9 + 11.0, path[i].y * 0.9))
		var half := w * 0.5
		var fade := 1.0
		if tail > 0.0:
			fade = minf(fade, clampf((total - dist) / tail, 0.0, 1.0))
		if head > 0.0:
			fade = minf(fade, clampf(dist / head, 0.0, 1.0))
		var cols: Array = []
		if soft > 0.0:
			var inner := maxf(half - soft, 0.0)
			cols = [[-(half + soft), 0.0], [-inner, 1.0], [inner, 1.0], [half + soft, 0.0]]
		else:
			cols = [[-half, 1.0], [half, 1.0]]
		var row: Array = []
		for c in cols:
			var off: float = c[0]
			var p := path[i] + nrm * off
			var uv := p if world_uv else Vector2(dist, off)
			row.append(_vx(p, y, float(c[1]) * fade, uv))
		rows.append(row)
	for i in rows.size() - 1:
		for j in rows[i].size() - 1:
			_quad(key, region, rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j])

func _blob(c: Vector2, r: float, y: float) -> void:
	var segs := 14
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		var r0 := r * (1.0 + 0.3 * _noise.get_noise_2d(c.x * 3.0 + cos(a0) * 5.0, c.y * 3.0 + sin(a0) * 5.0))
		var r1 := r * (1.0 + 0.3 * _noise.get_noise_2d(c.x * 3.0 + cos(a1) * 5.0, c.y * 3.0 + sin(a1) * 5.0))
		var c0 := c + Vector2(cos(a0), sin(a0)) * r0 * 0.5
		var c1 := c + Vector2(cos(a1), sin(a1)) * r1 * 0.5
		var o0 := c + Vector2(cos(a0), sin(a0)) * r0
		var o1 := c + Vector2(cos(a1), sin(a1)) * r1
		_tri("blend", 1, _vx(c, y, 1.0, c), _vx(c0, y, 1.0, c0), _vx(c1, y, 1.0, c1))
		_quad("blend", 1, _vx(c0, y, 1.0, c0), _vx(o0, y, 0.0, o0), _vx(o1, y, 0.0, o1), _vx(c1, y, 1.0, c1))

# perpanjang segmen terakhir (a -> b) sejauh d, mulai dari b
func _ext(a: Vector2, b: Vector2, d: float) -> Vector2:
	return b + (b - a).normalized() * d

func _pv(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in arr:
		out.append(q)
	return out

# ---------------- DATA JALAN BATA ----------------
# Jalan bata: bingkai tanah di bawah + bata di atas.
# w = lebar bata, w_end = lebar akhir (-1 = tetap), tail = pemudaran ujung (0 = solid)
func _roads() -> Array:
	return [
		# selatan ke GateMain (goyang, melebar ke gerbang, lanjut keluar)
		{"pts": [Vector2(0, 11.0), Vector2(0, 12.5), Vector2(-0.6, 18), Vector2(-0.3, 24), Vector2(0.3, 30), Vector2(0, 33), Vector2(0, 44)],
			"w": 3.8, "w_end": 4.8, "tail": 0.0, "y": Y_ROAD, "wobble": ROAD_WOBBLE},
		# Guild: keluar cincin arah jam 10-11, belok pelan ke utara, berhenti di tangga
		{"pts": [Vector2(-4.6, 0.2), Vector2(-5.7, -2.2), Vector2(-6.6, -5.6), Vector2(-7.9, -8.8), GUILD_DOOR],
			"w": 3.0, "w_end": 3.6, "tail": 0.0, "y": Y_ROAD, "wobble": ROAD_WOBBLE},
		# Inn: keluar cincin arah jam 1-2, diagonal naik ke teras
		{"pts": [Vector2(5.6, 0.9), Vector2(6.8, -1.3), Vector2(10.4, -4.0), Vector2(13.4, -6.7), INN_DOOR],
			"w": 3.0, "w_end": 3.4, "tail": 0.0, "y": Y_ROAD, "wobble": ROAD_WOBBLE},
		# stub barat (memudar)
		{"pts": [Vector2(-7.5, 5.0), Vector2(-14, 5.4), Vector2(-22, 4.8)],
			"w": 3.2, "w_end": -1.0, "tail": STUB_FADE, "y": Y_STUB, "wobble": 0.06, "frame": 5.0},
		# stub timur (memudar)
		{"pts": [Vector2(7.5, 5.0), Vector2(14, 5.3), Vector2(20.5, 4.8)],
			"w": 3.4, "w_end": -1.0, "tail": STUB_FADE, "y": Y_STUB, "wobble": 0.06, "frame": 5.0},
	]

# ---------------- LAYERS ----------------
func _build_dirt() -> void:
	var gate_river := Vector2(37.41, -17.59)
	var gate_forest := Vector2(-31.91, -23.09)
	var gate_farm := Vector2(-35.15, 18.20)

	# "tail" (opsional) = pemudaran ujung jalur tanah
	var paths: Array = []

	# --- GateForest ---
	var forest := [Vector2(-16, 5), Vector2(-19.5, 2.8), Vector2(-22.4, -0.6), Vector2(-25, -5.5),
		Vector2(-27.7, -11.7), Vector2(-29.3, -17.3), gate_forest]
	forest.append(_ext(forest[forest.size() - 2], gate_forest, EXIT_LEN))
	paths.append({"pts": forest, "w": 3.2})

	# --- GateFarm ---
	var farm := [Vector2(-19.5, 3.5), Vector2(-24.6, 7.4), Vector2(-29.3, 10.5), Vector2(-33.2, 14.5), gate_farm]
	farm.append(_ext(farm[farm.size() - 2], gate_farm, EXIT_LEN))
	paths.append({"pts": farm, "w": 3.6})

	# --- GateRiver: dari halaman Inn naik ke gerbang sungai ---
	var river := [Vector2(10.4, -4.0), Vector2(15.5, -6.4), Vector2(20.9, -9.1), Vector2(28.0, -11.5),
		Vector2(33.5, -14.8), gate_river]
	river.append(_ext(river[river.size() - 2], gate_river, EXIT_LEN))
	paths.append({"pts": river, "w": 3.0})

	# --- batang utara: dari puncak cincin, melengkung S di antara Guild dan Inn ---
	paths.append({"pts": [Vector2(0.1, -2.5), Vector2(0.15, -4.0), Vector2(0.65, -7.2), Vector2(1.7, -11.0),
		Vector2(2.5, -14.8), Vector2(0.2, -18.5), Vector2(-2.1, -21.7), Vector2(-5.0, -25.5)],
		"w": 3.4, "tail": 6.0})
	# cabang timur: batang -> halaman Inn -> jalur sungai
	paths.append({"pts": [Vector2(2.2, -14.5), Vector2(6.5, -14.6), Vector2(10.0, -13.1),
		Vector2(15.0, -10.8), Vector2(20.9, -9.1)], "w": 2.4})
	# cabang barat: batang -> depan Guild
	paths.append({"pts": [Vector2(1.7, -11.0), Vector2(-2.5, -13.0), Vector2(-6.0, -13.3), Vector2(-9.5, -12.3)],
		"w": 2.2})
	# halaman Guild turun ke jalur tanah barat (GateForest)
	paths.append({"pts": [GUILD_DOOR, Vector2(-11.5, -7.0), Vector2(-14.5, -2.5), Vector2(-19.5, 2.8)],
		"w": 2.6})

	# --- spur ke bangunan lain (perkiraan) ---
	paths.append({"pts": [Vector2(-2.2, 19.5), Vector2(-5, 20.3), Vector2(-6.3, 20.7)], "w": 2.2})
	paths.append({"pts": [Vector2(2.2, 21.5), Vector2(5, 22.0), Vector2(7.1, 22.3)], "w": 2.2})
	paths.append({"pts": [Vector2(2.2, 17), Vector2(10, 18), Vector2(15.8, 20.7)], "w": 2.2})
	paths.append({"pts": [Vector2(-2.2, 12), Vector2(-10, 13), Vector2(-18, 15)], "w": 2.4})

	for d in paths:
		_strip(_pv(d["pts"]), float(d["w"]), 1, Y_DIRT, DIRT_SOFT, DIRT_WOBBLE, 0.0, float(d.get("tail", 0.0)))

	# bingkai tanah di bawah jalan bata
	for r in _roads():
		var w: float = r["w"]
		var frame_w: float = r.get("frame", w + FRAME_PAD * 2.0)
		var frame_end := -1.0
		if float(r["w_end"]) > 0.0:
			frame_end = float(r["w_end"]) + FRAME_PAD * 2.0 - 0.6
		_strip(_pv(r["pts"]), frame_w, 1, Y_DIRT, DIRT_SOFT, DIRT_WOBBLE, 0.0, 0.0, frame_end)

func _build_patches() -> void:
	var inside := _grow(_wall, -3.0)
	var placed := 0
	var tries := 0
	while placed < PATCH_COUNT and tries < 400:
		tries += 1
		var p := Vector2(_rng.randf_range(-44, 44), _rng.randf_range(-31, 31))
		if p.distance_to(PLAZA) < RING_OUT + 2.5:
			continue
		if not Geometry2D.is_point_in_polygon(p, inside):
			continue
		_blob(p, _rng.randf_range(1.2, 3.2), Y_DIRT)
		placed += 1

func _build_cobble() -> void:
	# --- jalan bata (selatan, Guild, Inn, stub) ---
	for r in _roads():
		_strip(_pv(r["pts"]), float(r["w"]), 2, float(r["y"]), COBBLE_SOFT, float(r["wobble"]),
			0.0, float(r["tail"]), float(r["w_end"]))

	# --- ring plaza (paling atas, menutup pangkal semua jalan bata) ---
	var segs := 96
	var mid := (RING_IN + RING_OUT) * 0.5
	var nt := maxf(1.0, roundf(TAU * mid / COBBLE_TILE_M))
	var u_total := nt * COBBLE_TILE_M
	for i in segs:
		var a0 := TAU * float(i) / segs
		var a1 := TAU * float(i + 1) / segs
		var ro0 := RING_OUT + 0.35 * _noise.get_noise_2d(cos(a0) * 10.0, sin(a0) * 10.0)
		var ro1 := RING_OUT + 0.35 * _noise.get_noise_2d(cos(a1) * 10.0, sin(a1) * 10.0)
		var u0 := a0 / TAU * u_total
		var u1 := a1 / TAU * u_total
		var d0 := Vector2(cos(a0), sin(a0))
		var d1 := Vector2(cos(a1), sin(a1))
		_quad("hard", 2,
			_vx(PLAZA + d0 * RING_IN, Y_RING, 1.0, Vector2(u0, RING_IN)),
			_vx(PLAZA + d0 * ro0, Y_RING, 1.0, Vector2(u0, ro0)),
			_vx(PLAZA + d1 * ro1, Y_RING, 1.0, Vector2(u1, ro1)),
			_vx(PLAZA + d1 * RING_IN, Y_RING, 1.0, Vector2(u1, RING_IN)))

# ---------------- SCENE ----------------
func _build_scene(mesh: ArrayMesh) -> void:
	var root := Node3D.new()
	root.name = "Roads"

	var mi := MeshInstance3D.new()
	mi.name = "RoadsMesh"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	mi.owner = root

	var ps := PackedScene.new()
	ps.pack(root)
	var err := ResourceSaver.save(ps, SCENE_PATH)
	if err != OK:
		push_error("Gagal simpan scene: %s" % err)
	root.free()
