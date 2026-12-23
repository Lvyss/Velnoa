@tool
class_name StatueBuilder
extends EditorScript
# StatueBuilder v11 - gabungan v4 + Patch v10.
# Output: statue.res + Statue.tscn. Pivot di dasar, depan = +Z, kanan patung = -X.

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Statue/"
const MESH_PATH := OUT_DIR + "statue.res"
const SCENE_PATH := OUT_DIR + "Statue.tscn"

const STEP := 0.02           # perkecil = lipatan lebih tajam, build lebih lama
const BODY_STEP := 0.012
const HAND_STEP := 0.005
const HAND_SCALE := 0.82
const BLOCK := 6
const TOP := 2.17            # tinggi pedestal
const BMIN := Vector3(-1.0, 2.13, -0.98)
const BMAX := Vector3(1.0, 5.02, 1.1)
const STONE := Color(0.83, 0.80, 0.72)
const FINE := 0.008
const PILLOW_POS := Vector3(-0.085, 3.73, 0.23)
const HAND_DROP := 0.16

# loft: [y, x_kiri, x_kanan, z_belakang, z_depan]
const ROBE := [[2.17, -0.71, 0.70, -0.83, 0.66], [2.32, -0.65, 0.64, -0.81, 0.57], [2.80, -0.58, 0.58, -0.76, 0.42],
	[3.20, -0.55, 0.55, -0.74, 0.30], [3.50, -0.54, 0.50, -0.74, 0.22], [3.70, -0.55, 0.46, -0.72, 0.05],
	[3.95, -0.54, 0.43, -0.67, -0.04], [4.25, -0.38, 0.24, -0.50, -0.12]]
const CAPE := [[2.96, -0.63, 0.56, -0.82, -0.45], [3.10, -0.65, 0.57, -0.85, -0.48], [3.46, -0.62, 0.54, -0.81, -0.45],
	[3.85, -0.60, 0.50, -0.74, -0.36], [4.20, -0.48, 0.38, -0.60, -0.20], [4.45, -0.34, 0.20, -0.42, 0.0]]
# kerudung: satu lembar utuh, puncaknya maju menaungi wajah
const HOOD := [[3.86, -0.47, 0.31, -0.50, 0.00], [4.12, -0.45, 0.28, -0.44, 0.12], [4.34, -0.40, 0.23, -0.36, 0.33],
	[4.52, -0.37, 0.20, -0.30, 0.50], [4.66, -0.33, 0.16, -0.23, 0.43], [4.78, -0.26, 0.09, -0.14, 0.27], [4.85, -0.16, -0.01, -0.03, 0.13]]

var _st: SurfaceTool
var _rng := RandomNumberGenerator.new()

# badan
var _torso: Array = []
var _shoulder: Array = []
var _chest: Array = []
var _leg_a: Array = []
var _leg_b: Array = []
var _bridge: Array = []
var _drape: Array = []
var _lap: Array = []
# kerudung
var _edge_l: Array = []
var _edge_r: Array = []
var _seat: Array = []
var _hood_back: Array = []
var _hood_peak: Array = []
var _lappet: Array = []
var _hood_side: Array = []
var _brim: Array = []
# lengan, tangan, kaki
var _arm_r: Array = []
var _arm_l: Array = []
var _sleeve: Array = []
var _cuff: Array = []
var _hand: Array = []
var _foot: Array = []
# lipatan
var _front: Array = []
var _back: Array = []
var _side: Array = []
var _crease: Array = []
var _pillow_inv := Transform3D()


func _build_mesh() -> ArrayMesh:
	_rng.seed = 1337
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_define()
	_pedestal()
	_figure()
	_st.index()  # gabungkan vertex kembar, mesh jauh lebih ringan
	var mesh := _st.commit()
	mesh.surface_set_material(0, _material())
	return mesh

# ---------------- DATA BENTUK ----------------
# rantai kapsul 3D: titik [x, y, z, radius]
func _chain(list: Array, pts: Array) -> void:
	for i in pts.size() - 1:
		var a: Array = pts[i]
		var b: Array = pts[i + 1]
		list.append([Vector3(a[0], a[1], a[2]), Vector3(b[0], b[1], b[2]), float(a[3]), float(b[3])])

# lipatan 2D melengkung: titik [u, v, tinggi, lebar]. tinggi + = punggung kain, - = lembah
func _stroke(list: Array, pts: Array) -> void:
	var p: Array[Vector4] = []
	for a in pts:
		p.append(Vector4(a[0], a[1], a[2], a[3]))
	var smooth: Array[Vector4] = [p[0]]
	for i in p.size() - 1:
		for k in range(1, 5):
			var t := k / 4.0
			var v := p[i].cubic_interpolate(p[i + 1], p[maxi(i - 1, 0)], p[mini(i + 2, p.size() - 1)], t)
			var lin := p[i].lerp(p[i + 1], t)
			v.z = lin.z
			v.w = lin.w
			smooth.append(v)
	# ujung lipatan menipis
	var m := smooth.size() - 1
	var width := 0.0
	var box := Rect2(smooth[0].x, smooth[0].y, 0, 0)
	for i in smooth.size():
		smooth[i].z *= 0.35 + 0.65 * minf(1.0, mini(i, m - i) / (0.3 * m))
		width = maxf(width, smooth[i].w)
		box = box.expand(Vector2(smooth[i].x, smooth[i].y))
	var segs: Array = []
	for i in m:
		var a := smooth[i]
		var b := smooth[i + 1]
		segs.append([Vector2(a.x, a.y), Vector2(b.x, b.y), a.z, b.z, a.w, b.w])
	list.append([box.grow(width * 2.0), segs])

func _lp(o: Vector3, bas: Basis, a: float, b: float, c: float, r: float) -> Array:
	var w := o + bas * Vector3(a, b, c)
	return [w.x, w.y, w.z, r]

func _make_hand(wrist: Vector3, dir: Vector3, out: Vector3) -> Array:
	var x := dir.normalized()
	var z := (out - x * out.dot(x)).normalized()
	var y := z.cross(x)
	if y.y < 0.0:
		y = -y
	var bas := Basis(x, y, z).scaled(Vector3.ONE * HAND_SCALE)
	var r := HAND_SCALE
	var palm: Array = []
	var parts: Array = [palm]
	var widths := [0.063, 0.021, -0.021, -0.063]
	var lengths := [0.145, 0.170, 0.158, 0.125]
	for i in 4:
		var b: float = widths[i]
		var l: float = lengths[i]
		_chain(palm, [_lp(wrist, bas, 0.0, b * 0.35, 0.0, 0.036 * r), _lp(wrist, bas, 0.14, b, 0.004, 0.023 * r)])
		var finger: Array = []
		_chain(finger, [_lp(wrist, bas, 0.14, b, 0.004, 0.019 * r), _lp(wrist, bas, 0.14 + l * 0.45, b * 1.10, 0.012, 0.0165 * r),
			_lp(wrist, bas, 0.14 + l * 0.75, b * 1.15, -0.004, 0.015 * r), _lp(wrist, bas, 0.14 + l, b * 1.18, -0.030, 0.012 * r)])
		parts.append(finger)
	var thumb: Array = []
	_chain(thumb, [_lp(wrist, bas, 0.03, -0.035, -0.010, 0.030 * r), _lp(wrist, bas, 0.09, -0.095, -0.015, 0.022 * r),
		_lp(wrist, bas, 0.16, -0.115, -0.034, 0.015 * r)])
	parts.append(thumb)
	return parts

# putar kaki sedikit ke luar lalu majukan
func _turn(list: Array) -> void:
	var pivot := Vector3(-0.32, 0, 0.55)
	var rot := Basis(Vector3.UP, -0.3)
	var push := Vector3(0, 0, 0.075)
	for c in list:
		c[0] = pivot + rot * (c[0] - pivot) + push
		c[1] = pivot + rot * (c[1] - pivot) + push

func _define() -> void:
	_define_body()
	_define_hood()
	_define_limbs()
	_define_folds()
	var tilt := Basis(Vector3.BACK, -0.10) * Basis(Vector3.UP, 0.14) * Basis(Vector3.RIGHT, 0.34)
	_pillow_inv = Transform3D(tilt, PILLOW_POS).affine_inverse()
	var lists: Array = [_arm_r, _arm_l, _sleeve, _cuff]
	for hand in _hand:
		lists.append_array(hand)
	for list in lists:
		for c in list:
			for i in 2:
				var v: Vector3 = c[i]
				v.y -= HAND_DROP * smoothstep(-0.10, 0.35, v.z)
				c[i] = v

func _define_body() -> void:
	_chain(_torso, [[0.0, 3.30, -0.40, 0.34], [-0.02, 3.72, -0.38, 0.32], [-0.04, 4.02, -0.28, 0.34], [-0.07, 4.28, -0.08, 0.20]])
	_chain(_shoulder, [[-0.36, 4.05, -0.26, 0.17], [-0.06, 4.16, -0.25, 0.23], [0.27, 4.07, -0.26, 0.17]])
	_chain(_chest, [[-0.07, 3.92, -0.22, 0.22], [-0.07, 3.98, 0.08, 0.15]])
	# lutut utama (kiri layar): maju, tulang kering turun ke telapak
	_chain(_leg_b, [[-0.18, 3.12, -0.25, 0.22], [-0.25, 3.27, 0.45, 0.165], [-0.31, 2.75, 0.47, 0.13], [-0.32, 2.30, 0.54, 0.11]])
	# lutut satunya (kanan layar): lebih tinggi, mundur, lebar
	_chain(_leg_a, [[0.14, 3.20, -0.30, 0.22], [0.24, 3.36, 0.22, 0.19], [0.32, 2.30, 0.30, 0.14]])
	# kain yang terentang di antara kedua lutut dan ke hem
	_chain(_bridge, [[-0.22, 3.18, 0.38, 0.09], [0.22, 3.26, 0.20, 0.10]])
	_chain(_drape, [[-0.22, 3.15, 0.40, 0.08], [0.10, 2.22, 0.40, 0.11]])
	_chain(_drape, [[-0.29, 3.12, 0.47, 0.08], [-0.54, 2.20, 0.48, 0.09]])
	_chain(_drape, [[-0.22, 3.10, 0.47, 0.08], [-0.10, 2.20, 0.53, 0.10]])
	_chain(_drape, [[-0.30, 2.70, 0.45, 0.11], [-0.32, 2.42, 0.51, 0.13]])
	_chain(_lap, [[-0.22, 3.40, 0.10, 0.19], [0.20, 3.45, 0.14, 0.20]])

func _define_hood() -> void:
	# tepi kain kerudung panjang + gulungan di dudukan
	_chain(_edge_l, [[-0.30, 4.46, 0.02, 0.045], [-0.45, 4.20, -0.24, 0.045], [-0.57, 3.85, -0.42, 0.034],
		[-0.61, 3.40, -0.50, 0.032], [-0.63, 3.00, -0.50, 0.050]])
	_chain(_edge_r, [[0.15, 4.46, 0.02, 0.045], [0.31, 4.20, -0.24, 0.045], [0.47, 3.85, -0.42, 0.034],
		[0.52, 3.40, -0.50, 0.032], [0.56, 3.00, -0.50, 0.050]])
	_chain(_seat, [[-0.63, 3.00, -0.50, 0.05], [-0.45, 2.96, -0.77, 0.05], [-0.05, 2.93, -0.82, 0.055],
		[0.35, 2.97, -0.77, 0.05], [0.56, 3.00, -0.50, 0.05]])
	_chain(_hood_back, [[-0.08, 4.58, -0.02, 0.26], [-0.07, 4.32, -0.28, 0.27], [-0.05, 4.00, -0.46, 0.24]])
	_chain(_hood_peak, [[-0.08, 4.60, 0.08, 0.27], [-0.085, 4.53, 0.32, 0.19]])
	_chain(_lappet, [[-0.24, 4.62, 0.12, 0.11], [-0.31, 4.37, 0.13, 0.072], [-0.36, 4.14, 0.03, 0.055]])
	_chain(_lappet, [[0.07, 4.62, 0.12, 0.11], [0.14, 4.39, 0.13, 0.072], [0.21, 4.17, 0.03, 0.055]])
	_chain(_hood_side, [[-0.34, 4.22, 0.04, 0.060], [-0.45, 4.07, -0.13, 0.050]])
	_chain(_hood_side, [[0.19, 4.24, 0.04, 0.060], [0.33, 4.10, -0.13, 0.050]])
	_chain(_brim, [[-0.30, 4.20, 0.17, 0.020], [-0.26, 4.36, 0.33, 0.024], [-0.19, 4.45, 0.45, 0.028],
		[-0.085, 4.48, 0.50, 0.030], [0.02, 4.45, 0.45, 0.028], [0.09, 4.36, 0.33, 0.024], [0.13, 4.20, 0.17, 0.020]])

func _define_limbs() -> void:
	# lengan jubah longgar, mengecil hanya di pergelangan
	_chain(_arm_r, [[-0.33, 4.13, -0.22, 0.160], [-0.47, 3.92, -0.13, 0.140], [-0.50, 3.80, 0.02, 0.135],
		[-0.39, 3.96, 0.24, 0.105], [-0.24, 4.13, 0.40, 0.048]])
	_chain(_arm_l, [[0.24, 4.13, -0.22, 0.160], [0.37, 3.92, -0.11, 0.140], [0.39, 3.80, 0.05, 0.135],
		[0.28, 3.91, 0.26, 0.105], [0.13, 4.05, 0.39, 0.048]])
	_chain(_sleeve, [[-0.49, 3.82, 0.03, 0.120], [-0.45, 3.50, 0.00, 0.040]])
	_chain(_sleeve, [[0.38, 3.82, 0.06, 0.120], [0.35, 3.50, 0.03, 0.040]])
	_chain(_sleeve, [[-0.46, 3.86, -0.09, 0.11], [-0.28, 3.90, -0.22, 0.14]])
	_chain(_sleeve, [[0.35, 3.86, -0.07, 0.11], [0.18, 3.90, -0.20, 0.14]])
	_chain(_cuff, [[-0.29, 4.075, 0.355, 0.065], [-0.265, 4.10, 0.375, 0.062]])
	_chain(_cuff, [[0.18, 4.005, 0.350, 0.065], [0.158, 4.025, 0.367, 0.062]])

	# tangan bertumpuk
	_hand.append(_make_hand(Vector3(0.13, 4.05, 0.39), Vector3(-1, -0.02, 0.22), Vector3(0, 0.6, 0.8)))
	_hand.append(_make_hand(Vector3(-0.24, 4.135, 0.41), Vector3(1, -0.22, 0.20), Vector3(0, 0.6, 0.8)))

	# telapak kaki, pangkalnya masuk ke dalam hem
	var sole: Array = []
	_chain(sole, [[-0.32, 2.24, 0.56, 0.065], [-0.32, 2.27, 0.66, 0.075], [-0.32, 2.23, 0.85, 0.052]])
	_chain(sole, [[-0.33, 2.23, 0.62, 0.062], [-0.26, 2.212, 0.88, 0.040]])
	_chain(sole, [[-0.33, 2.23, 0.62, 0.062], [-0.385, 2.208, 0.84, 0.036]])
	_chain(sole, [[-0.31, 2.40, 0.48, 0.095], [-0.32, 2.26, 0.70, 0.072]])
	_turn(sole)
	_foot.append(sole)
	for t in [[-0.25, 0.031, 0.88, 1.01], [-0.303, 0.021, 0.885, 0.995], [-0.344, 0.019, 0.875, 0.97],
			[-0.381, 0.018, 0.86, 0.945], [-0.415, 0.016, 0.845, 0.915]]:
		var toe: Array = []
		var y: float = TOP + t[1]
		_chain(toe, [[t[0], y + 0.008, t[2], t[1]], [t[0], y - 0.002, t[3], t[1] * 0.92]])
		_turn(toe)
		_foot.append(toe)
	for list in _foot:
		for c in list:
			c[0] += Vector3(0, 0, -0.05)
			c[1] += Vector3(0, 0, -0.05)

func _define_folds() -> void:
	# ---- depan (x, y): kain jatuh dari lutut ----
	_stroke(_front, [[-0.20, 3.20, 0.020, 0.025], [0.00, 2.80, 0.065, 0.040], [0.14, 2.17, 0.065, 0.060]])
	_stroke(_front, [[-0.16, 2.90, -0.015, 0.025], [-0.06, 2.62, -0.060, 0.040], [-0.04, 2.17, -0.060, 0.050]])
	_stroke(_front, [[-0.08, 3.18, 0.020, 0.025], [0.20, 2.86, 0.070, 0.040], [0.40, 2.17, 0.065, 0.065]])
	_stroke(_front, [[0.06, 2.92, -0.015, 0.025], [0.20, 2.66, -0.065, 0.040], [0.26, 2.17, -0.055, 0.045]])
	# lengkungan U
	_stroke(_front, [[-0.14, 3.20, 0.010, 0.025], [0.04, 3.02, 0.050, 0.035], [0.30, 3.22, 0.010, 0.025]])
	_stroke(_front, [[-0.08, 3.00, -0.006, 0.022], [0.08, 2.88, -0.040, 0.030], [0.34, 3.06, -0.008, 0.022]])
	# sisi kanan dan kiri
	_stroke(_front, [[0.30, 3.14, 0.015, 0.025], [0.46, 2.72, 0.060, 0.040], [0.58, 2.17, 0.060, 0.055]])
	_stroke(_front, [[-0.42, 3.00, -0.010, 0.025], [-0.47, 2.72, -0.055, 0.035], [-0.45, 2.17, -0.060, 0.050]])
	_stroke(_front, [[-0.44, 3.08, 0.015, 0.025], [-0.56, 2.66, 0.060, 0.035], [-0.62, 2.17, 0.060, 0.050]])
	_stroke(_front, [[-0.30, 2.92, 0.008, 0.022], [-0.24, 2.60, 0.035, 0.032], [-0.18, 2.28, 0.040, 0.040]])
	_stroke(_front, [[-0.52, 2.46, 0.015, 0.025], [-0.34, 2.36, 0.050, 0.035], [-0.12, 2.46, 0.015, 0.025]])
	# lipatan tambahan di bawah
	_stroke(_front, [[0.10, 2.70, 0.010, 0.020], [0.09, 2.45, 0.050, 0.030], [0.05, 2.17, 0.060, 0.040]])
	_stroke(_front, [[0.33, 2.75, 0.010, 0.020], [0.35, 2.45, 0.045, 0.028], [0.33, 2.17, 0.055, 0.038]])
	_stroke(_front, [[-0.52, 2.55, 0.010, 0.020], [-0.53, 2.35, 0.040, 0.028], [-0.52, 2.17, 0.050, 0.035]])
	# kain menumpuk di dudukan
	_stroke(_front, [[-0.04, 2.34, 0.010, 0.022], [0.16, 2.24, 0.050, 0.030], [0.38, 2.32, 0.010, 0.022]])
	_stroke(_front, [[0.30, 2.46, 0.008, 0.020], [0.46, 2.30, 0.045, 0.028], [0.64, 2.26, 0.010, 0.022]])

	# ---- belakang (x, y): ayunan U di kerudung ----
	_stroke(_back, [[-0.40, 4.06, 0.01, 0.030], [-0.50, 3.55, 0.040, 0.040], [-0.50, 3.02, 0.030, 0.045]])
	_stroke(_back, [[0.30, 4.04, 0.01, 0.030], [0.42, 3.55, 0.040, 0.040], [0.44, 3.02, 0.030, 0.045]])
	_stroke(_back, [[-0.26, 4.42, 0.02, 0.035], [-0.08, 4.24, 0.045, 0.040], [0.12, 4.40, 0.02, 0.035]])
	_stroke(_back, [[-0.36, 4.14, 0.02, 0.035], [-0.12, 3.82, 0.05, 0.050], [0.06, 3.80, 0.045, 0.050], [0.28, 4.10, 0.02, 0.035]])
	_stroke(_back, [[-0.34, 3.98, -0.01, 0.035], [-0.08, 3.62, -0.05, 0.040], [0.26, 3.90, -0.01, 0.035]])
	_stroke(_back, [[-0.45, 3.85, 0.02, 0.035], [-0.18, 3.42, 0.05, 0.050], [0.08, 3.36, 0.045, 0.050], [0.36, 3.62, 0.02, 0.035]])
	_stroke(_back, [[-0.40, 3.70, -0.02, 0.035], [-0.30, 3.30, -0.045, 0.040], [-0.36, 3.02, -0.03, 0.040]])
	_stroke(_back, [[0.28, 3.55, -0.02, 0.035], [0.24, 3.25, -0.045, 0.040], [0.34, 3.02, -0.03, 0.040]])
	# di bawah dudukan
	_stroke(_back, [[-0.45, 2.90, 0.02, 0.030], [-0.18, 2.68, 0.065, 0.045], [0.12, 2.66, 0.065, 0.045], [0.42, 2.90, 0.02, 0.030]])
	_stroke(_back, [[-0.48, 2.76, -0.01, 0.030], [-0.18, 2.52, -0.06, 0.040], [0.18, 2.52, -0.06, 0.040], [0.48, 2.78, -0.01, 0.030]])
	_stroke(_back, [[-0.56, 2.72, 0.02, 0.030], [-0.26, 2.38, 0.065, 0.050], [0.10, 2.32, 0.070, 0.050], [0.52, 2.66, 0.03, 0.035]])
	_stroke(_back, [[-0.55, 2.48, -0.01, 0.030], [-0.20, 2.20, -0.055, 0.040], [0.25, 2.20, -0.055, 0.040], [0.55, 2.45, -0.01, 0.030]])

	# ---- samping (z, y): kain menjuntai dari dudukan ----
	_stroke(_side, [[-0.64, 2.94, 0.01, 0.030], [-0.68, 2.55, 0.055, 0.045], [-0.70, 2.17, 0.055, 0.055]])
	_stroke(_side, [[-0.50, 2.90, -0.01, 0.030], [-0.50, 2.55, -0.055, 0.040], [-0.54, 2.17, -0.055, 0.045]])
	_stroke(_side, [[-0.38, 2.94, 0.02, 0.030], [-0.34, 2.55, 0.060, 0.045], [-0.40, 2.17, 0.055, 0.055]])
	_stroke(_side, [[-0.34, 2.86, -0.02, 0.030], [-0.14, 2.55, -0.060, 0.040], [-0.16, 2.17, -0.055, 0.045]])
	_stroke(_side, [[-0.26, 2.96, 0.02, 0.030], [0.04, 2.62, 0.060, 0.045], [0.10, 2.17, 0.055, 0.055]])
	_stroke(_side, [[-0.12, 2.98, -0.02, 0.030], [0.18, 2.70, -0.055, 0.040], [0.36, 2.17, -0.055, 0.045]])
	_stroke(_side, [[0.00, 3.02, 0.02, 0.030], [0.34, 2.78, 0.055, 0.040], [0.52, 2.25, 0.050, 0.050]])
	_stroke(_side, [[-0.50, 3.36, 0.02, 0.030], [-0.20, 3.04, 0.050, 0.040], [0.30, 3.08, 0.020, 0.030]])
	_stroke(_side, [[-0.48, 3.22, -0.01, 0.030], [-0.20, 2.94, -0.045, 0.035], [0.26, 2.94, -0.01, 0.030]])

	# ---- kerutan bantal (x, z lokal) ----
	_stroke(_crease, [[-0.05, 0.02, 0.022, 0.04], [-0.20, 0.34, 0.012, 0.035]])
	_stroke(_crease, [[0.02, 0.0, 0.022, 0.04], [0.10, 0.36, 0.012, 0.035]])
	_stroke(_crease, [[0.06, 0.02, 0.018, 0.04], [0.36, 0.22, 0.010, 0.035]])

# ---------------- SDF ----------------
func _smin(a: float, b: float, k: float) -> float:
	var h := clampf(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
	return lerpf(b, a, h) - k * h * (1.0 - h)

func _caps(p: Vector3, list: Array, k: float) -> float:
	var d := 9.0
	for c in list:
		var a: Vector3 = c[0]
		var ab: Vector3 = c[1] - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var e := p.distance_to(a + ab * t) - lerpf(c[2], c[3], t)
		d = _smin(d, e, k) if k > 0.0 else minf(d, e)
	return d

func _ell(p: Vector3, c: Vector3, r: Vector3) -> float:
	return (((p - c) / r).length() - 1.0) * minf(r.x, minf(r.y, r.z))

# interpolasi halus antar baris tabel (ini yang menghilangkan garis-garis belang)
func _at(table: Array, y: float, col: int) -> float:
	var last := table.size() - 1
	var i := 0
	while i < last - 1 and y > float(table[i + 1][0]):
		i += 1
	var y0: float = table[i][0]
	var y1: float = table[i + 1][0]
	var v0: float = table[i][col]
	var v1: float = table[i + 1][col]
	var i0 := maxi(i - 1, 0)
	var i1 := mini(i + 2, last)
	var m0: float = (v1 - float(table[i0][col])) / (y1 - float(table[i0][0]))
	var m1: float = (float(table[i1][col]) - v0) / (float(table[i1][0]) - y0)
	var h := y1 - y0
	var t := clampf((y - y0) / h, 0.0, 1.0)
	var t2 := t * t
	var t3 := t2 * t
	return (2.0 * t3 - 3.0 * t2 + 1.0) * v0 + (t3 - 2.0 * t2 + t) * h * m0 + (-2.0 * t3 + 3.0 * t2) * v1 + (t3 - t2) * h * m1

# penampang superellipse di tiap ketinggian
func _loft(p: Vector3, table: Array, ex: float) -> float:
	var left := _at(table, p.y, 1)
	var right := _at(table, p.y, 2)
	var back := _at(table, p.y, 3)
	var front := _at(table, p.y, 4)
	var hw := maxf((right - left) * 0.5, 0.02)
	var rz := maxf((front - back) * 0.5, 0.02)
	var u := absf(p.x - (left + right) * 0.5) / hw
	var v := absf(p.z - (front + back) * 0.5) / rz
	var d := (pow(pow(u, ex) + pow(v, ex), 1.0 / ex) - 1.0) * minf(hw, rz)
	return maxf(maxf(d, p.y - float(table[table.size() - 1][0])), float(table[0][0]) - p.y)

func _strokes(q: Vector2, list: Array) -> float:
	var up := 0.0
	var down := 0.0
	for group in list:
		var box: Rect2 = group[0]
		if not box.has_point(q):
			continue
		for f in group[1]:
			var a: Vector2 = f[0]
			var ab: Vector2 = f[1] - a
			var t := clampf((q - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			var x: float = q.distance_to(a + ab * t) / lerpf(f[4], f[5], t)
			if x < 2.0:
				var fall := 1.0 - x * x * 0.25
				var v: float = lerpf(f[2], f[3], t) * fall * fall * fall
				up = maxf(up, v)
				down = minf(down, v)
	return up + down

# kerudung: satu lembar utuh, puncaknya maju menaungi wajah
func _hood(p: Vector3) -> float:
	var h := _loft(p, HOOD, 2.2)
	return -_smin(-h, _ell(p, Vector3(-0.085, 4.11, 0.47), Vector3(0.175, 0.30, 0.40)), 0.02)

# satu jubah longgar
func _cloth(p: Vector3) -> float:
	var d := _loft(p, ROBE, 2.4)
	d = _smin(d, _caps(p, _shoulder, 0.08), 0.14)
	var legs := _smin(_caps(p, _leg_b, 0.10), _caps(p, _leg_a, 0.10), 0.16)
	legs = _smin(legs, _caps(p, _bridge, 0.0), 0.14)
	legs = _smin(legs, _caps(p, _drape, 0.0), 0.14)
	d = _smin(d, maxf(legs, TOP - p.y), 0.11)

	if p.z > -0.20:
		d -= _strokes(Vector2(p.x, p.y), _front) * smoothstep(-0.20, 0.05, p.z)
	var side_w := smoothstep(0.30, 0.48, absf(p.x + 0.02))
	if side_w > 0.0 and p.y < 3.4:
		d -= _strokes(Vector2(p.z, p.y), _side) * side_w * 0.8 * (1.0 - smoothstep(0.15, 0.40, p.z))
	if p.z < -0.42:
		d -= _strokes(Vector2(p.x, p.y), _back) * smoothstep(-0.42, -0.58, p.z) * 0.5

	if p.y > 3.6:
		d = _smin(d, _caps(p, _hood_back, 0.08), 0.12)
	if p.y > 3.85:
		d = _smin(d, _hood(p), 0.05)
	return d

# bantal empuk: empat sudut lancip, cekung di bawah tangan
func _pillow(p: Vector3) -> float:
	var far := p.distance_to(PILLOW_POS) - 0.65
	if far > 0.1:
		return far
	var q := _pillow_inv * p
	var u := clampf(q.x / 0.44, -1.0, 1.0)
	var w := clampf(q.z / 0.31, -1.0, 1.0)
	var y := q.y - 0.02
	var puff := pow(clampf((1.0 - u * u) * (1.0 - w * w), 0.0, 1.0), 0.5)
	var h := 0.028 + 0.200 * puff
	if y > 0.0:
		h -= 0.050 * exp(-(q.x * q.x / 0.040 + pow(q.z - 0.02, 2.0) / 0.014))
	var ex := absf(q.x) - 0.44 * (0.84 + 0.16 * w * w)
	var ez := absf(q.z) - 0.31 * (0.80 + 0.20 * u * u)
	var edge := maxf(ex, ez)
	var d := maxf(absf(y) - h, edge) * 0.55
	d = minf(d, (Vector2(edge + 0.008, y).length() - 0.013) * 0.8)
	if y > 0.0:
		d += _strokes(Vector2(q.x, q.z), _crease) * smoothstep(0.0, 0.05, y)
	return d

# lengan baju lebar
func _arms(p: Vector3) -> float:
	if p.y < 3.3:
		return 9.0
	var d := _smin(_caps(p, _arm_r, 0.05), _caps(p, _sleeve, 0.06), 0.07)
	d = _smin(d, _caps(p, _arm_l, 0.05), 0.06)
	d = _smin(d, _caps(p, _cuff, 0.0), 0.01)
	# kerutan di siku
	for elbow in [Vector3(-0.55, 3.79, 0.05), Vector3(0.43, 3.79, 0.08)]:
		var c: Vector3 = elbow
		var r := p.distance_to(c + Vector3(0, 0.06, 0.06))
		if r < 0.34:
			d += 0.014 * sin(r * 55.0 + (p.x - c.x) * 9.0) * (1.0 - r / 0.34)
	return d

func _field(p: Vector3) -> float:
	var d := minf(_cloth(p), _pillow(p))
	d = minf(d, _arms(p))
	return maxf(d, TOP - 0.01 - p.y)

func _limb(p: Vector3, parts: Array) -> float:
	var d := _caps(p, parts[0], 0.025)
	for i in range(1, parts.size()):
		d = _smin(d, _caps(p, parts[i], 0.006), 0.006)
	return maxf(d, TOP - 0.01 - p.y)

# muka polos, menunduk
func _face(p: Vector3) -> float:
	var q := Basis(Vector3.RIGHT, 0.42).inverse() * (p - Vector3(-0.085, 4.335, 0.225))
	var d := _ell(q, Vector3.ZERO, Vector3(0.135, 0.18, 0.15))
	d = _smin(d, _ell(q, Vector3(0, -0.08, 0.03), Vector3(0.092, 0.10, 0.11)), 0.06)
	return _smin(d, _caps(q, [[Vector3(0, -0.08, -0.04), Vector3(0, -0.22, -0.12), 0.08, 0.10]], 0.0), 0.05)

# ---------------- FIGUR ----------------
func _bounds(parts: Array) -> AABB:
	var box := AABB(parts[0][0][0], Vector3.ZERO)
	for list in parts:
		for c in list:
			box = box.expand(c[0]).expand(c[1])
	return box.grow(0.08)

func _figure() -> void:
	_mesh(_field, BMIN, BMAX, BODY_STEP)
	_mesh(_face, Vector3(-0.26, 4.0, -0.08), Vector3(0.09, 4.58, 0.48), FINE)
	for parts in _hand + [_foot]:
		var box := _bounds(parts)
		_mesh(_limb.bind(parts), box.position, box.end, HAND_STEP)

# ---------------- SURFACE NETS ----------------
func _mesh(field: Callable, bmin: Vector3, bmax: Vector3, step: float) -> void:
	var size := Vector3i(((bmax - bmin) / step).ceil()) + Vector3i.ONE
	var sx := size.x
	var sxy := size.x * size.y
	var off := PackedInt32Array([0, 1, sx, sx + 1, sxy, sxy + 1, sxy + sx, sxy + sx + 1])
	var val := PackedFloat32Array()
	val.resize(sxy * size.z)
	val.fill(INF)
	var verts := {}
	var norms := {}
	var cols := {}
	var cells: Array[Vector3i] = []

	for bz in range(0, size.z - 1, BLOCK):
		for by in range(0, size.y - 1, BLOCK):
			for bx in range(0, size.x - 1, BLOCK):
				var mid := bmin + (Vector3(bx, by, bz) + Vector3.ONE * BLOCK * 0.5) * step
				var dm: float = field.call(mid)
				if absf(dm) > step * BLOCK * 1.7:
					continue
				for z in range(bz, mini(bz + BLOCK, size.z - 1)):
					for y in range(by, mini(by + BLOCK, size.y - 1)):
						for x in range(bx, mini(bx + BLOCK, size.x - 1)):
							var id := x + y * sx + z * sxy
							var c: Array[float] = []
							var inside := 0
							for n in 8:
								var vi := id + off[n]
								if val[vi] == INF:
									val[vi] = field.call(bmin + Vector3(x + (n & 1), y + ((n >> 1) & 1), z + (n >> 2)) * step)
								c.append(val[vi])
								if val[vi] < 0.0:
									inside += 1
							if inside == 0 or inside == 8:
								continue
							var sum := Vector3.ZERO
							var count := 0
							for n in 8:
								for bit in [1, 2, 4]:
									if n & bit:
										continue
									var m: int = n | bit
									if (c[n] < 0.0) != (c[m] < 0.0):
										var t := c[n] / (c[n] - c[m])
										sum += Vector3(n & 1, (n >> 1) & 1, n >> 2).lerp(Vector3(m & 1, (m >> 1) & 1, m >> 2), t)
										count += 1
							var p := bmin + (Vector3(x, y, z) + sum / count) * step
							var e := step * 0.4
							var nrm := Vector3.ZERO
							for axis in 3:
								var o := Vector3.ZERO
								o[axis] = e
								var hi: float = field.call(p + o)
								var lo: float = field.call(p - o)
								nrm[axis] = hi - lo
							nrm = nrm.normalized()
							var far: float = field.call(p + nrm * step * 4.0)
							var ao := clampf(far / (step * 4.0), 0.0, 1.0)
							verts[id] = p
							norms[id] = nrm
							cols[id] = STONE.darkened(0.45 * (1.0 - ao))
							cells.append(Vector3i(x, y, z))

	var step_id := [1, sx, sxy]
	for cell in cells:
		var id := cell.x + cell.y * sx + cell.z * sxy
		for axis in 3:
			var u := (axis + 1) % 3
			var v := (axis + 2) % 3
			if cell[u] == 0 or cell[v] == 0:
				continue
			if (val[id] < 0.0) == (val[id + step_id[axis]] < 0.0):
				continue
			var du: int = step_id[u]
			var dv: int = step_id[v]
			var q := [id, id - du, id - du - dv, id - dv]
			if not (verts.has(q[1]) and verts.has(q[2]) and verts.has(q[3])):
				continue
			for t in [[0, 1, 2], [0, 2, 3]]:
				var a: int = q[t[0]]
				var b: int = q[t[1]]
				var c: int = q[t[2]]
				var face: Vector3 = (verts[b] - verts[a]).cross(verts[c] - verts[a])
				if face.dot(norms[a] + norms[b] + norms[c]) > 0.0:
					var tmp := b
					b = c
					c = tmp
				for i in [a, b, c]:
					_st.set_color(cols[i])
					_st.set_normal(norms[i])
					_st.add_vertex(verts[i])

# ---------------- PEDESTAL BATA ----------------
func _tri(a: Vector3, b: Vector3, c: Vector3, out: Vector3, col: Color) -> void:
	var n := (c - a).cross(b - a)
	if n.dot(out) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	for p in [a, b, c]:
		_st.set_color(col)
		_st.set_normal(n.normalized())
		_st.add_vertex(p)

# balok batu dengan tepi dipangkas; c = pusat, h = setengah ukuran
func _stone(c: Vector3, h: Vector3) -> void:
	var col := Color(0.62, 0.59, 0.52).lerp(Color(0.72, 0.64, 0.52), _rng.randf()).darkened(_rng.randf() * 0.18)
	var b := minf(0.025, minf(h.x, minf(h.y, h.z)) * 0.5)
	var pts := {}
	for i in 8:
		var s := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
		for axis in 3:
			var q := s * (h - Vector3.ONE * b)
			q[axis] = s[axis] * h[axis]
			pts[Vector2i(i, axis)] = c + q
	# 6 sisi
	for axis in 3:
		var u := 1 << ((axis + 1) % 3)
		var v := 1 << ((axis + 2) % 3)
		for side in [0, 1 << axis]:
			var f := [pts[Vector2i(side, axis)], pts[Vector2i(side + u, axis)], pts[Vector2i(side + u + v, axis)], pts[Vector2i(side + v, axis)]]
			var out := Vector3.ZERO
			out[axis] = 1.0 if side > 0 else -1.0
			_tri(f[0], f[1], f[2], out, col)
			_tri(f[0], f[2], f[3], out, col)
	# 12 rusuk miring
	for i in 8:
		for axis in 3:
			if i & (1 << axis):
				continue
			var j := i | (1 << axis)
			var a1 := (axis + 1) % 3
			var a2 := (axis + 2) % 3
			var p0: Vector3 = pts[Vector2i(i, a1)]
			var p1: Vector3 = pts[Vector2i(j, a1)]
			var p2: Vector3 = pts[Vector2i(j, a2)]
			var p3: Vector3 = pts[Vector2i(i, a2)]
			var out := (p0 + p2) * 0.5 - c
			_tri(p0, p1, p2, out, col)
			_tri(p0, p2, p3, out, col)
	# 8 sudut
	for i in 8:
		var p0: Vector3 = pts[Vector2i(i, 0)]
		_tri(p0, pts[Vector2i(i, 1)], pts[Vector2i(i, 2)], p0 - c, col)

# satu lapis batu keliling + isi nat
func _course(y0: float, y1: float, hx: float, hz: float, length: float, shift: float) -> void:
	var y := (y0 + y1) * 0.5
	var hy := (y1 - y0) * 0.5 - 0.007
	_stone(Vector3(0, y, 0), Vector3(hx - 0.04, (y1 - y0) * 0.5, hz - 0.04))
	for side in [-1.0, 1.0]:
		for along_x in [true, false]:
			var half: float = hx if along_x else hz - 0.14
			var cur := -half
			var w := length * (shift if shift > 0.0 else 1.0)
			while cur < half - 0.01:
				var end := minf(cur + w, half)
				if half - end < 0.14:
					end = half
				var mid := (cur + end) * 0.5
				var len_half := (end - cur) * 0.5 - 0.007
				if along_x:
					_stone(Vector3(mid, y, side * (hz - 0.07)), Vector3(len_half, hy, 0.07))
				else:
					_stone(Vector3(side * (hx - 0.07), y, mid), Vector3(0.07, hy, len_half))
				cur = end
				w = length * _rng.randf_range(0.8, 1.2)

func _pedestal() -> void:
	_course(0.0, 0.24, 1.13, 1.2, 0.42, 0.0)
	_course(0.24, 0.46, 1.02, 1.08, 0.42, 0.6)
	for i in 5:
		var y := 0.46 + 0.248 * i
		_course(y, y + 0.248, 0.85, 0.88, 0.36, 0.55 if i % 2 == 1 else 0.0)
	_course(1.70, 1.96, 1.0, 1.04, 0.55, 0.0)
	_course(1.96, TOP, 0.87, 0.93, 0.7, 0.6)

# ---------------- MATERIAL + SCENE ----------------
func _material() -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.seed = 1337
	noise.frequency = 0.008
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 40.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.46, 0.5, 0.54, 1.0])
	ramp.colors = PackedColorArray([Color(0.94, 0.94, 0.94), Color.WHITE, Color(0.82, 0.82, 0.83),
		Color.WHITE, Color(0.91, 0.9, 0.89)])
	var tex := NoiseTexture2D.new()
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.45, 0.45, 0.45)
	m.roughness = 0.65
	return m

func _save_scene(mesh: ArrayMesh) -> void:
	var root := Node3D.new()
	root.name = "Statue"
	var mi := MeshInstance3D.new()
	mi.name = "StatueMesh"
	mi.mesh = mesh
	root.add_child(mi)
	mi.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	if ResourceSaver.save(ps, SCENE_PATH) != OK:
		push_error("Gagal simpan scene")
	root.free()
