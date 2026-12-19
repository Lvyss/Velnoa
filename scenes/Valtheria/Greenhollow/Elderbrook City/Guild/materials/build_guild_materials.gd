@tool
extends EditorScript
## build_guild_materials.gd - Builder MATERIAL KAYU + LAMPU untuk Adventurers Guild (Godot 4.x)
##
## Jalankan SETELAH build_guild.gd (File > Run, atau Ctrl+Shift+X).
## Yang dihasilkan:
##   1. Tekstur albedo + roughness + normal untuk 3 mesh (structure, roof, furniture)
##   2. 3 StandardMaterial3D (.tres) yang memakai tekstur tsb
##   3. Tangent pada mesh .res (wajib agar normal map bekerja; builder mesh tidak membuatnya)
##   4. guild_scene.tscn diperbarui: material terpasang + node "GuildLights"
##      (OmniLight3D + api emissive untuk 17 lentera dan chandelier)
##
## Catatan UV: mesh memakai proyeksi kotak dari posisi dunia, UV = meter * 0.25,
## jadi 1 tile tekstur = 4 x 4 meter. Semua tekstur tile mulus (seamless).
## Jika build_guild.gd dijalankan ulang, scene ditimpa -> jalankan skrip ini lagi.

const OUT := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Guild/"
const PREFIX := "guild_"
const TEX_DIR := OUT + "materials/Textures/"
const MAT_DIR := OUT + "materials/"
const MESH_DIR := OUT + "mesh/"
const SCENE_PATH := OUT + PREFIX + "scene_lit.tscn"
const FLICKER_PATH := OUT + "materials/" + PREFIX + "light_flicker.gd"

# ---------------- PENGATURAN ----------------
const TEX_SIZE := 512              # 512 cepat; 1024 lebih tajam (generate ~4x lebih lama)
const SAVE_PNG := true             # simpan juga .png agar bisa dibuka/diedit di luar Godot
const GRAIN_ALONG_U := true        # true: serat kayu horizontal (cocok balok panjang & lantai)
								   # false: serat vertikal (cocok tiang)
const ADD_LIGHTS := true
const FLICKER := true              # lampu berkedip halus seperti api
const LANTERN_SHADOWS := false     # 17 lentera + bayangan = berat; biarkan false
const CHANDELIER_SHADOWS := true
const LANTERN_COLOR := Color(1.0, 0.70, 0.36)
const LANTERN_ENERGY := 1.1
const LANTERN_RANGE := 5.5
const CHANDELIER_ENERGY := 2.2
const CHANDELIER_RANGE := 13.0

# Posisi nyala api lentera relatif titik pasang (sudah termasuk skala 1.28 di _mk_lantern)
const LANTERN_FLAME := Vector3(0.0, -0.34, 0.33)
# Posisi chandelier (sama dengan _place di build_furniture)
const CHANDELIER_POS := Vector3(0.0, 5.5, 0.4)

var scene_root: Node
var flicker_script: Script
var flame_mesh: SphereMesh
var flame_mat: StandardMaterial3D


# ============================================================
#  ENTRY POINT
# ============================================================
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEX_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MAT_DIR))

	var kinds: Array = ["structure", "roof", "furniture"]
	var mats := {}
	for k in kinds:
		mats[k] = _build_material(String(k))
	for k in kinds:
		_ensure_tangents(MESH_DIR + PREFIX + String(k) + ".res")

	_apply_to_scene(mats)
	print("== MATERIAL & LAMPU SELESAI ==")
	get_editor_interface().get_resource_filesystem().scan()


# ============================================================
#  PRESET KAYU (3 jenis)
# ============================================================
func _preset(kind: String) -> Dictionary:
	match kind:
		"structure":
			# Kayu oak tua: papan lebar 25 cm, sambungan tiap 2 m, mata kayu, sedikit lapuk
			return {
				"type": "planks", "seed": 1101, "planks": 16, "rings": 4.0,
				"dark": Color(0.20, 0.115, 0.065), "light": Color(0.47, 0.30, 0.165),
				"rough": 0.78, "rough_var": 0.14, "groove": 2.0, "knots": 6,
				"wear": 0.35, "tone_var": 0.40, "normal": 3.0
			}
		"roof":
			# Sirap kayu (shake): 16 baris x 20 sirap per tile, tiap baris bergeser
			return {
				"type": "shingles", "seed": 2202, "rows": 16, "cols": 20,
				"dark": Color(0.25, 0.13, 0.075), "light": Color(0.56, 0.31, 0.17),
				"rough": 0.88, "rough_var": 0.08, "tone_var": 0.70,
				"wear": 0.30, "normal": 3.2
			}
		_:
			# Kayu walnut/madu halus untuk furnitur: papan 12.5 cm, lebih halus & mengilap
			return {
				"type": "planks", "seed": 3303, "planks": 32, "rings": 3.0,
				"dark": Color(0.33, 0.185, 0.10), "light": Color(0.64, 0.41, 0.22),
				"rough": 0.52, "rough_var": 0.14, "groove": 1.4, "knots": 4,
				"wear": 0.15, "tone_var": 0.30, "normal": 2.0
			}


# ============================================================
#  MATERIAL
# ============================================================
func _build_material(kind: String) -> StandardMaterial3D:
	var p: Dictionary = _preset(kind)
	print("Generate kayu '%s' (%dx%d) ..." % [kind, TEX_SIZE, TEX_SIZE])
	var maps: Dictionary = _gen_planks(p) if String(p["type"]) == "planks" else _gen_shingles(p)

	var alb: PackedByteArray = maps["albedo"]
	var rgh: PackedByteArray = maps["rough"]
	var hgt: PackedFloat32Array = maps["height"]

	if String(p["type"]) == "planks" and not GRAIN_ALONG_U:
		alb = _transpose_bytes(alb, 3)
		rgh = _transpose_bytes(rgh, 3)
		hgt = _transpose_floats(hgt)

	var nrm: PackedByteArray = _normal_from_height(hgt, float(p["normal"]))

	var base := PREFIX + "wood_" + kind
	var t_alb: Texture2D = _save_tex(_to_image(alb, false), base + "_albedo")
	var t_rgh: Texture2D = _save_tex(_to_image(rgh, false), base + "_roughness")
	var t_nrm: Texture2D = _save_tex(_to_image(nrm, true), base + "_normal")

	var m := StandardMaterial3D.new()
	m.resource_name = base
	m.albedo_texture = t_alb
	m.roughness = 1.0
	m.roughness_texture = t_rgh
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.normal_enabled = true
	m.normal_texture = t_nrm
	m.normal_scale = 1.0
	m.metallic = 0.0
	m.metallic_specular = 0.4
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var path := MAT_DIR + PREFIX + "mat_" + kind + ".tres"
	var err := ResourceSaver.save(m, path)
	if err != OK:
		push_error("Gagal menyimpan material %s (error %d)" % [path, err])
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as StandardMaterial3D


func _to_image(bytes: PackedByteArray, is_normal: bool) -> Image:
	var img := Image.create_from_data(TEX_SIZE, TEX_SIZE, false, Image.FORMAT_RGB8, bytes)
	img.generate_mipmaps(is_normal)
	return img


func _save_tex(img: Image, tname: String) -> Texture2D:
	if SAVE_PNG:
		img.save_png(ProjectSettings.globalize_path(TEX_DIR + tname + ".png"))
	var tex := ImageTexture.create_from_image(img)
	var path := TEX_DIR + tname + ".res"
	var err := ResourceSaver.save(tex, path)
	if err != OK:
		push_error("Gagal menyimpan tekstur %s (error %d)" % [path, err])
	return ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as Texture2D


# ============================================================
#  NOISE SEAMLESS (dibaca sebagai byte 0..255)
# ============================================================
func _noise_bytes(seed_v: int, freq: float, octaves: int) -> PackedByteArray:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = seed_v
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	var img: Image = n.get_seamless_image(TEX_SIZE, TEX_SIZE, false, false, 0.2)
	img.convert(Image.FORMAT_L8)
	return img.get_data()


func _put_rgb(buf: PackedByteArray, idx: int, r: float, g: float, b: float) -> void:
	buf[idx * 3] = int(clampf(r, 0.0, 1.0) * 255.0)
	buf[idx * 3 + 1] = int(clampf(g, 0.0, 1.0) * 255.0)
	buf[idx * 3 + 2] = int(clampf(b, 0.0, 1.0) * 255.0)


# ============================================================
#  GENERATOR: PAPAN KAYU (structure & furniture)
#  Serat memanjang searah U. Tiap papan: warna, geseran serat,
#  dan titik sambungan sendiri -> rapi tapi tidak monoton.
# ============================================================
func _gen_planks(p: Dictionary) -> Dictionary:
	var S: int = TEX_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p["seed"])
	var np: int = int(p["planks"])
	var ph: float = float(S) / float(np)
	var rings: float = float(p["rings"])
	var groove_w: float = float(p["groove"])
	var wear: float = float(p["wear"])
	var tone_var: float = float(p["tone_var"])
	var rough_base: float = float(p["rough"])
	var rough_var: float = float(p["rough_var"])
	var dark: Color = p["dark"]
	var light: Color = p["light"]

	var na: PackedByteArray = _noise_bytes(int(p["seed"]) + 1, 0.006, 3)   # lengkung cincin
	var nb: PackedByteArray = _noise_bytes(int(p["seed"]) + 2, 0.020, 2)   # serat halus
	var nc: PackedByteArray = _noise_bytes(int(p["seed"]) + 3, 0.010, 4)   # bercak lapuk

	var tone := PackedFloat32Array()
	var phs := PackedFloat32Array()
	var shf := PackedInt32Array()
	var jnt := PackedInt32Array()
	for i in np:
		shf.append(rng.randi() % S)
		jnt.append(rng.randi() % S)
		for sgm in 2:
			tone.append(rng.randf())
			phs.append(rng.randf())

	# Mata kayu (kx, ky, radius_x, radius_y)
	var knots: Array = []
	for k in int(p["knots"]):
		var kp: int = rng.randi() % np
		var ry: float = ph * rng.randf_range(0.18, 0.30)
		knots.append(Vector4(rng.randf() * float(S), (float(kp) + rng.randf_range(0.4, 0.6)) * ph, ry * 2.4, ry))

	var alb := PackedByteArray()
	alb.resize(S * S * 3)
	var rgh := PackedByteArray()
	rgh.resize(S * S * 3)
	var hgt := PackedFloat32Array()
	hgt.resize(S * S)

	var half: int = S / 2
	for y in S:
		var pi: int = mini(int(float(y) / ph), np - 1)
		var yin: float = float(y) - float(pi) * ph
		var ypl: float = yin / ph
		var de: float = minf(yin, ph - 1.0 - yin)
		var sh: int = shf[pi]
		var jx: int = jnt[pi]
		var jx2: int = (jx + half) % S
		var row_a: int = ((y + pi * 97) % S) * S
		var row_b: int = ((y * 20 + pi * 131) % S) * S
		var row_c: int = y * S

		# mata kayu yang menyentuh baris ini saja
		var act: Array = []
		for k in knots:
			var kv: Vector4 = k
			var ddy: float = absf(float(y) - kv.y)
			ddy = minf(ddy, float(S) - ddy)
			if ddy < kv.w * 1.7:
				act.append(kv)

		for x in S:
			var xs: int = (x + sh) % S
			var idx: int = y * S + x
			var a: float = float(na[row_a + xs]) / 255.0
			var b: float = float(nb[row_b + xs]) / 255.0
			var c: float = float(nc[row_c + x]) / 255.0

			# segmen papan (dua potongan 2 m per papan)
			var rel: int = (xs - jx + S) % S
			var si: int = pi * 2 + (0 if rel < half else 1)

			# jarak ke sambungan ujung
			var d1: float = absf(float(xs - jx))
			d1 = minf(d1, float(S) - d1)
			var d2: float = absf(float(xs - jx2))
			d2 = minf(d2, float(S) - d2)
			var dj: float = minf(d1, d2)

			# mata kayu
			var kd: float = 0.0
			for k in act:
				var kv: Vector4 = k
				var ddx: float = absf(float(x) - kv.x)
				ddx = minf(ddx, float(S) - ddx)
				var ddy: float = absf(float(y) - kv.y)
				ddy = minf(ddy, float(S) - ddy)
				var q: float = sqrt((ddx * ddx) / (kv.z * kv.z) + (ddy * ddy) / (kv.w * kv.w))
				if q < 1.7:
					kd = maxf(kd, 1.0 - q / 1.7)

			# cincin tahun (garis melengkung searah serat)
			var rr: float = 0.5 + 0.5 * sin(TAU * (ypl * rings + a * 2.2 + kd * 3.0 + phs[si]))
			rr = rr * rr

			var grain: float = rr * 0.45 + (b - 0.5) * 0.55 + (a - 0.5) * 0.35
			var t: float = clampf(0.5 + grain + (tone[si] - 0.5) * tone_var - kd * 0.35, 0.0, 1.0)
			var col: Color = dark.lerp(light, t)

			# lapuk: bercak keabu-abuan
			var wv: float = smoothstep(0.50, 0.72, c) * wear
			col = col.lerp(Color(0.50, 0.44, 0.38), wv * 0.40)

			# alur antar papan & sambungan ujung
			var gh: float = 1.0 - smoothstep(0.0, groove_w, de)
			var gj: float = 1.0 - smoothstep(0.0, groove_w * 0.8, dj)
			var g: float = maxf(gh, gj)
			var shade: float = 1.0 - 0.6 * g

			_put_rgb(alb, idx, col.r * shade, col.g * shade, col.b * shade)

			var bev: float = minf(smoothstep(0.0, 3.0, de), smoothstep(0.0, 2.5, dj))
			hgt[idx] = bev * 0.6 + (b - 0.5) * 0.12 + rr * 0.08 - kd * 0.15

			var r: float = rough_base + (a - 0.5) * rough_var + g * 0.15 + wv * 0.12 - kd * 0.05
			r = clampf(r, 0.25, 1.0)
			_put_rgb(rgh, idx, r, r, r)

	return {"albedo": alb, "rough": rgh, "height": hgt}


# ============================================================
#  GENERATOR: SIRAP KAYU (roof)
#  Baris sirap bergeser setengah lebar, tiap sirap punya warna
#  dan panjang ujung bawah sendiri. Serat searah kemiringan (V).
# ============================================================
func _gen_shingles(p: Dictionary) -> Dictionary:
	var S: int = TEX_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p["seed"])
	var R: int = int(p["rows"])
	var C: int = int(p["cols"])
	var rh: float = float(S) / float(R)
	var cw: float = float(S) / float(C)
	var tone_var: float = float(p["tone_var"])
	var wear: float = float(p["wear"])
	var rough_base: float = float(p["rough"])
	var rough_var: float = float(p["rough_var"])
	var dark: Color = p["dark"]
	var light: Color = p["light"]
	var weathered := Color(0.42, 0.36, 0.30)

	var na: PackedByteArray = _noise_bytes(int(p["seed"]) + 1, 0.012, 3)
	var nb: PackedByteArray = _noise_bytes(int(p["seed"]) + 2, 0.020, 2)
	var nc: PackedByteArray = _noise_bytes(int(p["seed"]) + 3, 0.010, 4)

	var offs := PackedInt32Array()
	for ri in R:
		var o: float = float(ri % 2) * cw * 0.5 + rng.randf() * cw * 0.3
		offs.append(int(o))
	var tone := PackedFloat32Array()
	var jag := PackedFloat32Array()
	for i in R * C:
		tone.append(rng.randf())
		jag.append(rng.randf() * 4.0)

	var alb := PackedByteArray()
	alb.resize(S * S * 3)
	var rgh := PackedByteArray()
	rgh.resize(S * S * 3)
	var hgt := PackedFloat32Array()
	hgt.resize(S * S)

	for y in S:
		var ri: int = mini(int(float(y) / rh), R - 1)
		var yin: float = float(y) - float(ri) * rh
		var off: int = offs[ri]
		for x in S:
			var xs: int = (x + off) % S
			var ci: int = mini(int(float(xs) / cw), C - 1)
			var xin: float = float(xs) - float(ci) * cw
			var si: int = ri * C + ci
			var idx: int = y * S + x

			var a: float = float(na[y * S + x]) / 255.0
			var b: float = float(nb[((y + si * 61) % S) * S + ((xs * 20 + si * 53) % S)]) / 255.0
			var c: float = float(nc[y * S + x]) / 255.0

			var gap_v: float = minf(xin, cw - 1.0 - xin)
			var gap_h: float = (rh - 1.0 - yin) - jag[si]

			var t: float = clampf(0.5 + (b - 0.5) * 0.9 + (tone[si] - 0.5) * tone_var + (a - 0.5) * 0.3, 0.0, 1.0)
			var col: Color = dark.lerp(light, t)
			if tone[si] > 0.88:
				col = col.lerp(weathered, 0.55)
			var wv: float = smoothstep(0.50, 0.72, c) * wear
			col = col.lerp(weathered, wv * 0.35)

			# bayangan: ujung bawah sirap & bagian atas yang tertutup baris di atasnya
			var gv: float = 1.0 - smoothstep(0.0, 1.8, gap_v)
			var gh: float = 1.0 - smoothstep(0.0, 3.0, gap_h)
			var top_shade: float = 1.0 - smoothstep(0.0, 6.0, yin)
			var shade: float = (1.0 - 0.6 * maxf(gv, gh)) * (1.0 - 0.25 * top_shade)

			_put_rgb(alb, idx, col.r * shade, col.g * shade, col.b * shade)

			var bev: float = minf(smoothstep(0.0, 2.5, gap_v), smoothstep(-1.0, 3.0, gap_h))
			hgt[idx] = bev * 0.6 + (b - 0.5) * 0.10 + sin(PI * yin / rh) * 0.12

			var r: float = rough_base + (a - 0.5) * rough_var + maxf(gv, gh) * 0.10 + wv * 0.08
			r = clampf(r, 0.3, 1.0)
			_put_rgb(rgh, idx, r, r, r)

	return {"albedo": alb, "rough": rgh, "height": hgt}


# ============================================================
#  NORMAL MAP dari height map (tile mulus, format OpenGL / Y+ = Godot)
# ============================================================
func _normal_from_height(h: PackedFloat32Array, strength: float) -> PackedByteArray:
	var S: int = TEX_SIZE
	var out := PackedByteArray()
	out.resize(S * S * 3)
	for y in S:
		var ym: int = ((y - 1 + S) % S) * S
		var yp: int = ((y + 1) % S) * S
		var yc: int = y * S
		for x in S:
			var xm: int = (x - 1 + S) % S
			var xp: int = (x + 1) % S
			var dx: float = (h[yc + xp] - h[yc + xm]) * 0.5 * strength
			var dy: float = (h[yp + x] - h[ym + x]) * 0.5 * strength
			var inv: float = 1.0 / sqrt(dx * dx + dy * dy + 1.0)
			var idx: int = yc + x
			out[idx * 3] = int(clampf((-dx * inv) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			out[idx * 3 + 1] = int(clampf((dy * inv) * 0.5 + 0.5, 0.0, 1.0) * 255.0)
			out[idx * 3 + 2] = int(clampf(inv * 0.5 + 0.5, 0.0, 1.0) * 255.0)
	return out


func _transpose_bytes(src: PackedByteArray, ch: int) -> PackedByteArray:
	var S: int = TEX_SIZE
	var dst := PackedByteArray()
	dst.resize(src.size())
	for y in S:
		for x in S:
			var si: int = (y * S + x) * ch
			var di: int = (x * S + y) * ch
			for c in ch:
				dst[di + c] = src[si + c]
	return dst


func _transpose_floats(src: PackedFloat32Array) -> PackedFloat32Array:
	var S: int = TEX_SIZE
	var dst := PackedFloat32Array()
	dst.resize(src.size())
	for y in S:
		for x in S:
			dst[x * S + y] = src[y * S + x]
	return dst


# ============================================================
#  TANGENT (normal map butuh tangent; SurfaceTool di builder mesh belum membuatnya)
# ============================================================
func _ensure_tangents(path: String) -> void:
	var mesh := ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE) as ArrayMesh
	if mesh == null or mesh.get_surface_count() == 0:
		push_error("Mesh tidak ditemukan / kosong: " + path)
		return
	var arr: Array = mesh.surface_get_arrays(0)
	var tg = arr[Mesh.ARRAY_TANGENT]
	if tg is PackedFloat32Array and (tg as PackedFloat32Array).size() > 0:
		return
	var st := SurfaceTool.new()
	st.create_from(mesh, 0)
	st.generate_tangents()
	var nm: ArrayMesh = st.commit()
	var err := ResourceSaver.save(nm, path)
	if err != OK:
		push_error("Gagal menyimpan tangent %s (error %d)" % [path, err])
	else:
		print("Tangent dibuat: " + path)


# ============================================================
#  SCENE: pasang material + lampu
# ============================================================
func _apply_to_scene(mats: Dictionary) -> void:
	var ps := ResourceLoader.load(SCENE_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as PackedScene
	if ps == null:
		push_error("Scene tidak ditemukan: " + SCENE_PATH + " (jalankan build_guild.gd dulu)")
		return
	scene_root = ps.instantiate()

	var map := {"GuildStructure": "structure", "GuildRoof": "roof", "GuildFurniture": "furniture"}
	for nm in map.keys():
		var mi := scene_root.get_node_or_null(NodePath(String(nm))) as MeshInstance3D
		if mi:
			mi.set_surface_override_material(0, mats[map[nm]])

	var old := scene_root.get_node_or_null("GuildLights")
	if old:
		scene_root.remove_child(old)
		old.free()

	if ADD_LIGHTS:
		_build_lights()

	var out := PackedScene.new()
	var perr := out.pack(scene_root)
	if perr == OK:
		var err := ResourceSaver.save(out, SCENE_PATH)
		if err != OK:
			push_error("Gagal menyimpan scene (error %d)" % err)
	else:
		push_error("Gagal pack scene (error %d)" % perr)
	scene_root.free()


# ============================================================
#  LAMPU
# ============================================================
func _prepare_flicker() -> void:
	flicker_script = null
	if not FLICKER:
		return
	if not FileAccess.file_exists(FLICKER_PATH):
		var f := FileAccess.open(FLICKER_PATH, FileAccess.WRITE)
		if f:
			f.store_string(
"""extends OmniLight3D
## Kedip api halus. Atur amount (0..0.4) dan speed di Inspector.
@export var amount: float = 0.12
@export var speed: float = 6.0
var _base: float = 1.0
var _t: float = 0.0

func _ready() -> void:
	_base = light_energy
	_t = randf() * 100.0

func _process(delta: float) -> void:
	_t += delta * speed
	light_energy = _base * (1.0 + amount * (sin(_t) * 0.6 + sin(_t * 2.7 + 1.3) * 0.4))
""")
			f.close()
	flicker_script = ResourceLoader.load(FLICKER_PATH, "", ResourceLoader.CACHE_MODE_REPLACE) as Script
	if flicker_script == null:
		push_warning("Skrip kedip gagal dimuat; lampu dibuat tanpa kedip.")


func _build_lights() -> void:
	_prepare_flicker()

	flame_mesh = SphereMesh.new()
	flame_mesh.radius = 0.04
	flame_mesh.height = 0.10
	flame_mesh.radial_segments = 8
	flame_mesh.rings = 4

	flame_mat = StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = Color(1.0, 0.82, 0.48)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.62, 0.22)
	flame_mat.emission_energy_multiplier = 3.0

	var lights := Node3D.new()
	lights.name = "GuildLights"
	scene_root.add_child(lights)
	lights.owner = scene_root

	# --- Lentera ---
	var lant := Node3D.new()
	lant.name = "Lanterns"
	lights.add_child(lant)
	lant.owner = scene_root

	var i := 0
	for entry in _lantern_list():
		var pos: Vector3 = entry[0]
		var rot: float = float(entry[1])
		var wp: Vector3 = pos + Basis(Vector3.UP, deg_to_rad(rot)) * LANTERN_FLAME
		var l := _add_omni(lant, "Lantern_%02d" % i, wp, LANTERN_COLOR, LANTERN_ENERGY, LANTERN_RANGE, LANTERN_SHADOWS)
		_add_flame(l, 1.0)
		i += 1

	# --- Chandelier 2 tingkat ---
	var ch := Node3D.new()
	ch.name = "Chandelier"
	ch.position = CHANDELIER_POS
	lights.add_child(ch)
	ch.owner = scene_root

	_add_omni(ch, "ChandelierUpper", Vector3(0.0, 0.45, 0.0), Color(1.0, 0.74, 0.42), CHANDELIER_ENERGY, CHANDELIER_RANGE, CHANDELIER_SHADOWS)
	_add_omni(ch, "ChandelierLower", Vector3(0.0, -0.35, 0.0), Color(1.0, 0.70, 0.38), CHANDELIER_ENERGY * 0.5, CHANDELIER_RANGE * 0.6, false)

	# Api lilin: 5 di cincin atas (R=1.88), 3 di cincin bawah (R=1.20), sesuai _mk_chandelier
	for k in 5:
		var ang: float = TAU * float(k) / 5.0
		_add_flame_at(ch, "FlameU_%d" % k, Vector3(cos(ang) * 1.88, 0.73, sin(ang) * 1.88), 0.75)
	for k in 3:
		var ang2: float = TAU * (float(k) + 0.5) / 3.0
		_add_flame_at(ch, "FlameL_%d" % k, Vector3(cos(ang2) * 1.20, 0.16, sin(ang2) * 1.20), 0.75)


func _add_omni(parent: Node, nm: String, pos: Vector3, col: Color, energy: float, rng_m: float, shadows: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = nm
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.3
	l.light_specular = 0.4
	l.shadow_enabled = shadows
	l.distance_fade_enabled = true
	l.distance_fade_begin = 30.0
	l.distance_fade_length = 10.0
	parent.add_child(l)
	l.owner = scene_root
	if flicker_script:
		l.set_script(flicker_script)
	return l


func _add_flame(parent: Node, sc: float) -> void:
	_add_flame_at(parent, "Flame", Vector3.ZERO, sc)


func _add_flame_at(parent: Node, nm: String, pos: Vector3, sc: float) -> void:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = flame_mesh
	mi.material_override = flame_mat
	mi.position = pos
	mi.scale = Vector3(sc, sc * 1.5, sc)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.owner = scene_root


# Posisi & rotasi lentera: SAMA dengan _place(...) + _mk_lantern() di build_guild.gd.
# Jika ada lentera yang kamu geser/tambah di sana, ubah juga daftar ini.
func _lantern_list() -> Array:
	var L: Array = []
	L.append([Vector3(-9.98, 3.2, 7.2), 90.0])
	L.append([Vector3(9.98, 3.2, 7.2), -90.0])
	L.append([Vector3(-9.98, 3.2, -7.2), 90.0])
	L.append([Vector3(-9.98, 7.55, 7.2), 90.0])
	L.append([Vector3(9.98, 7.55, 7.2), -90.0])
	L.append([Vector3(9.98, 7.55, -7.2), -90.0])
	L.append([Vector3(0.0, 7.55, 7.98), 180.0])
	for pz in [-6.4, 0.3, 4.5]:
		var pzf: float = float(pz)
		L.append([Vector3(-5.34, 3.2, pzf), -90.0])
		L.append([Vector3(5.34, 3.2, pzf), 90.0])
	for s in [-1.0, 1.0]:
		var sf: float = float(s)
		for bz in [-1.35, 1.35]:
			L.append([Vector3(sf * 10.51, 6.8, float(bz)), sf * 90.0])
	return L
