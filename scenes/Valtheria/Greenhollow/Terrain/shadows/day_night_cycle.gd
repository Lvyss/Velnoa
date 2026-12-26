@tool
extends DirectionalLight3D
## Sistem Atmosfer & Siklus Siang-Malam Realistis HD-2D Valtheria (1 menit = 24 jam):
##   - Langit Volumetrik & Awan 3D Berbayang (valtheria_sky.gdshader): sisi awan kena matahari menyala
##     putih/emas/oranye (Silver Lining), bagian bawah & ketutupan gelap bervolume!
##   - Bayangan Awan Bergerak di Tanah, Bukit, & Jalan (sinkron arah angin langit!)
##   - Air Sungai & Laut Memantulkan Warna Langit + Kilau Matahari/Bulan Real-Time (Fresnel!)
##   - 4K PSSM 4-Split Soft Real-Time Shadows (bisa toggle [R] <-> Planar Shadow Cepat kapan saja!)
##   - Lentera Kota Otomatis Nyala + Halo Cahaya Hangat + Serbuk Emas / Kunang-Kunang Malam!
##   - Hotkey: [1]Pagi [2]Siang [3]Sore [4]Malam | [C]Awan | [F]Kabut | [R]Shadow | [P]Pause | [T]Speed

@export_range(0.0, 24.0, 0.05) var time_of_day: float = 16.95:
	set(v):
		time_of_day = fposmod(v, 24.0)
		if is_inside_tree():
			_apply_time(time_of_day, true)

@export var day_duration_seconds: float = 60.0    # 1 menit = 24 jam penuh untuk langsung melihat siklus!
@export var auto_advance: bool = true
@export var animate_in_editor: bool = false
@export var sun_tilt_deg: float = 25.0
@export_range(0.0, 1.0, 0.02) var cloud_coverage: float = 0.56:
	set(v):
		cloud_coverage = clampf(v, 0.0, 1.0)
		if is_inside_tree():
			_apply_time(time_of_day, true)
@export var extra_fog_boost: bool = false
@export var use_realtime_shadows: bool = false:
	set(v):
		use_realtime_shadows = v
		if is_inside_tree():
			_apply_shadow_mode()

@export var world_env_path: NodePath = NodePath("../WorldEnvironment")
@export var lanterns_root_path: NodePath = NodePath("../Elderbrook")
@export var randomize_weather_daily: bool = true

var _env: Environment
var _sky_mat: ShaderMaterial
var _lanterns: Array = [] # [{light: OmniLight3D, halo: MeshInstance3D, base_energy: float, is_forge: bool, phase: float}]
var _elapsed: float = 0.0
var _last_lantern_factor: float = -1.0
var _last_hour: float = -1.0
var _rng := RandomNumberGenerator.new()

# 5 Tipe Pola Awan Dunia Nyata (otomatis teracak tiap hari baru + bisa diganti instan via [C]!)
const CLOUD_TYPES := [
	{"name": "Campuran Natural",  "cov": 0.56, "cum": 0.78, "str": 0.55, "cir": 0.65},
	{"name": "Cumulus Menjulang", "cov": 0.54, "cum": 1.00, "str": 0.16, "cir": 0.35},
	{"name": "Senja Berombak",    "cov": 0.64, "cum": 0.28, "str": 0.96, "cir": 0.55},
	{"name": "Cirrus Tipis",      "cov": 0.34, "cum": 0.22, "str": 0.14, "cir": 0.95},
	{"name": "Mendung Merata",    "cov": 0.82, "cum": 0.58, "str": 0.94, "cir": 0.20},
]
var _cloud_preset_idx: int = 0
var _cur_cumulus: float = 0.78
var _cur_strato: float = 0.55
var _cur_cirrus: float = 0.65
var _target_cov: float = 0.56
var _target_cum: float = 0.78
var _target_str: float = 0.55
var _target_cir: float = 0.65
var _cloud_seed := Vector2(0.13, 0.47)

# Keyframe 24 jam realistis + awan berbayang dramatis (sisi kena cahaya vs sisi ketutupan!)
const KEYS := [
	# 00:00 — Tengah Malam (Blue Hour kobalt dalam, bintang + bulan + awan perak gelap)
	{
		"h": 0.0,
		"sun_col": Color(0.44, 0.62, 0.94), "sun_e": 0.46,
		"sky_top": Color(0.02, 0.04, 0.13), "sky_hor": Color(0.09, 0.15, 0.34), "gnd_bot": Color(0.03, 0.05, 0.11),
		"sun_disc": Color(0.82, 0.90, 1.00),
		"cl_lit": Color(0.34, 0.48, 0.78), "cl_shd": Color(0.02, 0.04, 0.10), "cl_amb": Color(0.09, 0.14, 0.28),
		"halo": 0.45, "night": 1.0, "sky_e": 0.95,
		"amb_e": 0.36, "exp": 0.96, "sat": 1.10, "con": 1.08,
		"fog_col": Color(0.08, 0.15, 0.31), "fog_dens": 0.86, "fog_begin": 48.0, "fog_end": 460.0, "fog_scatter": 0.12,
		"shd_col": Color(0.03, 0.06, 0.15, 0.34), "cl_shd_str": 0.16, "lantern": 1.55,
		"mote_col": Color(1.0, 0.78, 0.32), "mote_i": 1.15,
	},
	# 04:30 — Menjelang Fajar (kabut subuh turun tebal)
	{
		"h": 4.5,
		"sun_col": Color(0.52, 0.60, 0.88), "sun_e": 0.30,
		"sky_top": Color(0.05, 0.09, 0.22), "sky_hor": Color(0.24, 0.22, 0.40), "gnd_bot": Color(0.05, 0.07, 0.15),
		"sun_disc": Color(0.95, 0.74, 0.62),
		"cl_lit": Color(0.48, 0.42, 0.64), "cl_shd": Color(0.05, 0.06, 0.15), "cl_amb": Color(0.16, 0.17, 0.31),
		"halo": 0.75, "night": 0.72, "sky_e": 0.96,
		"amb_e": 0.40, "exp": 0.96, "sat": 1.08, "con": 1.07,
		"fog_col": Color(0.20, 0.22, 0.38), "fog_dens": 0.89, "fog_begin": 38.0, "fog_end": 370.0, "fog_scatter": 0.22,
		"shd_col": Color(0.06, 0.08, 0.18, 0.20), "cl_shd_str": 0.12, "lantern": 1.40,
		"mote_col": Color(1.0, 0.78, 0.38), "mote_i": 0.85,
	},
	# 06:00 — Subuh / Pagi Berkabut Emas (awan peach menyala + perut awan ungu sejuk + kabut pagi!)
	{
		"h": 6.0,
		"sun_col": Color(1.00, 0.68, 0.38), "sun_e": 1.28,
		"sky_top": Color(0.16, 0.28, 0.54), "sky_hor": Color(0.96, 0.66, 0.46), "gnd_bot": Color(0.16, 0.19, 0.24),
		"sun_disc": Color(1.00, 0.78, 0.48),
		"cl_lit": Color(0.96, 0.68, 0.42), "cl_shd": Color(0.32, 0.29, 0.46), "cl_amb": Color(0.56, 0.48, 0.62),
		"halo": 0.75, "night": 0.0, "sky_e": 0.86,
		"amb_e": 0.50, "exp": 0.95, "sat": 1.08, "con": 1.07,
		"fog_col": Color(0.80, 0.62, 0.48), "fog_dens": 0.88, "fog_begin": 38.0, "fog_end": 360.0, "fog_scatter": 0.20,
		"shd_col": Color(0.12, 0.13, 0.26, 0.38), "cl_shd_str": 0.36, "lantern": 0.75,
		"mote_col": Color(1.0, 0.84, 0.50), "mote_i": 0.72,
	},
	# 08:30 — Pagi Cerah Hangat (awan putih-krem segar + perut biru-abu, kabut mulai naik)
	{
		"h": 8.5,
		"sun_col": Color(1.00, 0.87, 0.66), "sun_e": 1.52,
		"sky_top": Color(0.18, 0.43, 0.80), "sky_hor": Color(0.82, 0.83, 0.79), "gnd_bot": Color(0.16, 0.26, 0.31),
		"sun_disc": Color(1.00, 0.94, 0.80),
		"cl_lit": Color(0.96, 0.91, 0.84), "cl_shd": Color(0.42, 0.49, 0.63), "cl_amb": Color(0.64, 0.71, 0.82),
		"halo": 0.55, "night": 0.0, "sky_e": 0.88,
		"amb_e": 0.58, "exp": 0.95, "sat": 1.06, "con": 1.06,
		"fog_col": Color(0.76, 0.78, 0.76), "fog_dens": 0.74, "fog_begin": 115.0, "fog_end": 1150.0, "fog_scatter": 0.14,
		"shd_col": Color(0.10, 0.14, 0.23, 0.42), "cl_shd_str": 0.40, "lantern": 0.05,
		"mote_col": Color(1.0, 0.92, 0.68), "mote_i": 0.45,
	},
	# 12:30 — Siang Cerah Realistis (langit biru dalam, awan cumulus putih menyala vs bayangan abu-biru!)
	{
		"h": 12.5,
		"sun_col": Color(1.00, 0.95, 0.86), "sun_e": 1.62,
		"sky_top": Color(0.13, 0.39, 0.78), "sky_hor": Color(0.68, 0.82, 0.92), "gnd_bot": Color(0.13, 0.26, 0.34),
		"sun_disc": Color(1.00, 0.98, 0.92),
		"cl_lit": Color(0.97, 0.96, 0.93), "cl_shd": Color(0.46, 0.54, 0.68), "cl_amb": Color(0.68, 0.76, 0.88),
		"halo": 0.45, "night": 0.0, "sky_e": 0.88,
		"amb_e": 0.60, "exp": 0.94, "sat": 1.05, "con": 1.06,
		"fog_col": Color(0.68, 0.80, 0.88), "fog_dens": 0.68, "fog_begin": 180.0, "fog_end": 1750.0, "fog_scatter": 0.10,
		"shd_col": Color(0.09, 0.14, 0.23, 0.44), "cl_shd_str": 0.42, "lantern": 0.0,
		"mote_col": Color(1.0, 0.96, 0.80), "mote_i": 0.30,
	},
	# 15:30 — Sore Awal (cahaya mulai keemasan, bayangan awan di padang makin dramatis!)
	{
		"h": 15.5,
		"sun_col": Color(1.00, 0.84, 0.58), "sun_e": 1.60,
		"sky_top": Color(0.18, 0.38, 0.72), "sky_hor": Color(0.88, 0.76, 0.62), "gnd_bot": Color(0.16, 0.22, 0.26),
		"sun_disc": Color(1.00, 0.88, 0.62),
		"cl_lit": Color(0.96, 0.82, 0.60), "cl_shd": Color(0.38, 0.42, 0.56), "cl_amb": Color(0.60, 0.60, 0.74),
		"halo": 0.60, "night": 0.0, "sky_e": 0.86,
		"amb_e": 0.54, "exp": 0.95, "sat": 1.08, "con": 1.07,
		"fog_col": Color(0.80, 0.70, 0.58), "fog_dens": 0.76, "fog_begin": 120.0, "fog_end": 1150.0, "fog_scatter": 0.16,
		"shd_col": Color(0.11, 0.13, 0.24, 0.44), "cl_shd_str": 0.42, "lantern": 0.20,
		"mote_col": Color(1.0, 0.86, 0.52), "mote_i": 0.62,
	},
	# 17:30 — SORE GOLDEN HOUR (AWAN ORANYE HANGAT DI SISI MATAHARI vs UNGU-PLUM GELAP — NATURAL TANPA SILAU!)
	{
		"h": 17.5,
		"sun_col": Color(0.98, 0.58, 0.28), "sun_e": 1.38,
		"sky_top": Color(0.15, 0.21, 0.44), "sky_hor": Color(0.84, 0.46, 0.28), "gnd_bot": Color(0.13, 0.11, 0.18),
		"sun_disc": Color(1.00, 0.72, 0.38),
		"cl_lit": Color(0.98, 0.58, 0.26), "cl_shd": Color(0.28, 0.23, 0.39), "cl_amb": Color(0.50, 0.36, 0.48),
		"halo": 0.82, "night": 0.0, "sky_e": 0.84,
		"amb_e": 0.46, "exp": 0.94, "sat": 1.10, "con": 1.08,
		"fog_col": Color(0.76, 0.49, 0.34), "fog_dens": 0.82, "fog_begin": 68.0, "fog_end": 680.0, "fog_scatter": 0.22,
		"shd_col": Color(0.13, 0.11, 0.25, 0.46), "cl_shd_str": 0.44, "lantern": 1.15,
		"mote_col": Color(1.0, 0.74, 0.34), "mote_i": 0.95,
	},
	# 19:00 — Senja / Twilight (puncak awan merah-mawar, bawah awan kobalt gelap, lentera penuh!)
	{
		"h": 19.0,
		"sun_col": Color(0.72, 0.48, 0.74), "sun_e": 0.38,
		"sky_top": Color(0.06, 0.09, 0.26), "sky_hor": Color(0.42, 0.26, 0.46), "gnd_bot": Color(0.05, 0.06, 0.15),
		"sun_disc": Color(0.95, 0.48, 0.44),
		"cl_lit": Color(0.84, 0.44, 0.42), "cl_shd": Color(0.16, 0.17, 0.32), "cl_amb": Color(0.32, 0.28, 0.46),
		"halo": 0.55, "night": 0.48, "sky_e": 0.86,
		"amb_e": 0.40, "exp": 0.94, "sat": 1.10, "con": 1.08,
		"fog_col": Color(0.20, 0.19, 0.36), "fog_dens": 0.85, "fog_begin": 55.0, "fog_end": 480.0, "fog_scatter": 0.14,
		"shd_col": Color(0.06, 0.08, 0.20, 0.24), "cl_shd_str": 0.18, "lantern": 1.55,
		"mote_col": Color(1.0, 0.76, 0.30), "mote_i": 1.05,
	},
	# 21:00 — Malam Blue Hour Penuh (bintang kelap-kelip, bulan berkawah, kabut biru, kunang-kunang!)
	{
		"h": 21.0,
		"sun_col": Color(0.44, 0.62, 0.94), "sun_e": 0.46,
		"sky_top": Color(0.02, 0.04, 0.13), "sky_hor": Color(0.09, 0.15, 0.34), "gnd_bot": Color(0.03, 0.05, 0.11),
		"sun_disc": Color(0.82, 0.90, 1.00),
		"cl_lit": Color(0.34, 0.48, 0.78), "cl_shd": Color(0.02, 0.04, 0.10), "cl_amb": Color(0.09, 0.14, 0.28),
		"halo": 0.45, "night": 1.0, "sky_e": 0.95,
		"amb_e": 0.36, "exp": 0.96, "sat": 1.10, "con": 1.08,
		"fog_col": Color(0.08, 0.15, 0.31), "fog_dens": 0.86, "fog_begin": 48.0, "fog_end": 460.0, "fog_scatter": 0.12,
		"shd_col": Color(0.03, 0.06, 0.15, 0.34), "cl_shd_str": 0.16, "lantern": 1.55,
		"mote_col": Color(1.0, 0.78, 0.32), "mote_i": 1.15,
	},
	# 24:00 — Wrap mulus ke 00:00
	{
		"h": 24.0,
		"sun_col": Color(0.44, 0.62, 0.94), "sun_e": 0.46,
		"sky_top": Color(0.02, 0.04, 0.13), "sky_hor": Color(0.09, 0.15, 0.34), "gnd_bot": Color(0.03, 0.05, 0.11),
		"sun_disc": Color(0.82, 0.90, 1.00),
		"cl_lit": Color(0.34, 0.48, 0.78), "cl_shd": Color(0.02, 0.04, 0.10), "cl_amb": Color(0.09, 0.14, 0.28),
		"halo": 0.45, "night": 1.0, "sky_e": 0.95,
		"amb_e": 0.36, "exp": 0.96, "sat": 1.10, "con": 1.08,
		"fog_col": Color(0.08, 0.15, 0.31), "fog_dens": 0.86, "fog_begin": 48.0, "fog_end": 460.0, "fog_scatter": 0.12,
		"shd_col": Color(0.03, 0.06, 0.15, 0.34), "cl_shd_str": 0.16, "lantern": 1.55,
		"mote_col": Color(1.0, 0.78, 0.32), "mote_i": 1.15,
	},
]


func _apply_mobile_viewport_scale() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var win_sz := DisplayServer.window_get_size()
	var vis_sz := vp.get_visible_rect().size
	var long_side := maxf(float(maxi(win_sz.x, win_sz.y)), maxf(vis_sz.x, vis_sz.y))
	var short_side := maxf(float(mini(win_sz.x, win_sz.y)), minf(vis_sz.x, vis_sz.y))
	# Hitung berdasarkan total piksel layar ultrawide 20:9 HP (setara ~750K piksel seperti laptop iGPU!)
	var scale_by_short := 600.0 / maxf(short_side, 1.0)
	var scale_by_long := 1280.0 / maxf(long_side, 1.0)
	vp.scaling_3d_scale = clampf(minf(scale_by_short, scale_by_long), 0.50, 0.85)


func _ready() -> void:
	if not Engine.is_editor_hint():
		add_to_group("day_night_cycle")
		_rng.randomize()
		_cloud_seed = Vector2(_rng.randf(), _rng.randf())
		# Otomatis optimasi semua HP/Android (720p/1080p/1440p):
		# - Matikan VSync EGL Android agar tidak terkunci 60/30 Hz -> bebas tembus 60-120 FPS!
		# - Planar Shadow Proxy (1 render pass)
		# - Kunci tinggi render 3D dinamis ke ~648p (~247 PPI tajam di layar HP, UI tetap 100% native!)
		var vp := get_viewport()
		if OS.has_feature("mobile"):
			use_realtime_shadows = false
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			Engine.max_fps = 120
			_apply_mobile_viewport_scale()
			call_deferred("_apply_mobile_viewport_scale")
			if vp != null and not vp.size_changed.is_connected(_apply_mobile_viewport_scale):
				vp.size_changed.connect(_apply_mobile_viewport_scale)
		elif vp != null:
			# Desktop iGPU-friendly: 0.85 3D scale (-28% beban piksel GPU, UI tetap 100% tajam!)
			vp.scaling_3d_scale = 0.85
	_last_hour = time_of_day
	_cache_references()
	if not Engine.is_editor_hint() and OS.has_feature("mobile"):
		if _env != null:
			_env.glow_enabled = false
		var vig := get_node_or_null("../CinemaVignette") as CanvasLayer
		if vig != null:
			vig.visible = false
	_apply_shadow_mode()
	call_deferred("_apply_shadow_mode")
	_apply_time(time_of_day, true)


func _cache_references() -> void:
	var we := get_node_or_null(world_env_path) as WorldEnvironment
	if we != null and we.environment != null:
		_env = we.environment
		if _env.sky != null and _env.sky.sky_material is ShaderMaterial:
			_sky_mat = _env.sky.sky_material as ShaderMaterial

	_lanterns.clear()
	if not Engine.is_editor_hint():
		var lroot := get_node_or_null(lanterns_root_path)
		if lroot != null:
			_collect_lanterns(lroot)


func _make_halo_mesh() -> QuadMesh:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.30, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 0.85, 0.50, 0.85),
		Color(1.0, 0.65, 0.26, 0.32),
		Color(1.0, 0.55, 0.20, 0.0),
	])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_RADIAL
	gtex.fill_from = Vector2(0.5, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	gtex.width = 64
	gtex.height = 64

	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.disable_fog = true
	mat.disable_receive_shadows = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.albedo_texture = gtex
	mat.albedo_color = Color(1.0, 0.82, 0.45, 0.75)

	var q := QuadMesh.new()
	q.size = Vector2(2.1, 2.1)
	q.material = mat
	return q


var _shared_halo_mesh: QuadMesh


func _collect_lanterns(node: Node) -> void:
	if node is OmniLight3D:
		var l := node as OmniLight3D
		var is_forge := l.name.to_lower().contains("forge")
		# Tambah halo pendaran hangat otomatis di sekitar setiap lentera kota (vibes HD-2D Foto 1 & 2!)
		var halo := l.get_node_or_null("WarmHalo") as MeshInstance3D
		if halo == null:
			if _shared_halo_mesh == null:
				_shared_halo_mesh = _make_halo_mesh()
			halo = MeshInstance3D.new()
			halo.name = "WarmHalo"
			halo.mesh = _shared_halo_mesh
			halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			halo.visibility_range_end = 160.0
			l.add_child(halo)
		_lanterns.append({
			"light": l,
			"halo": halo,
			"base_energy": l.light_energy,
			"is_forge": is_forge,
			"phase": float(_lanterns.size()) * 1.73,
		})
	for c in node.get_children():
		_collect_lanterns(c)


func _apply_shadow_mode() -> void:
	# Mode Realistis Teroptimasi (2K PSSM 2-Splits Soft Shadow, 75 m -> tajam & 2x lebih ringan dari 4K 4-splits!)
	# vs Mode Ultra-Cepat (Planar Shadow 1-Draw-Call via tombol [R])
	shadow_enabled = use_realtime_shadows
	if use_realtime_shadows:
		directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		directional_shadow_blend_splits = false
		directional_shadow_max_distance = 75.0
		directional_shadow_fade_start = 0.78
		shadow_bias = 0.08
		shadow_normal_bias = 2.4
		shadow_blur = 1.25

	# Matikan PlanarShadows & PlanarSpriteShadow saat Real-Time Shadow aktif agar 0 bayangan ganda!
	var elder := get_node_or_null(lanterns_root_path)
	if elder != null:
		var ps := elder.get_node_or_null("PlanarShadows") as Node3D
		if ps != null:
			ps.visible = not use_realtime_shadows
	if not Engine.is_editor_hint():
		var cur := get_tree().current_scene
		if cur != null:
			var pl := cur.get_node_or_null("Player")
			if pl != null:
				var sps := pl.get_node_or_null("PlanarSpriteShadow") as Node3D
				if sps != null:
					sps.visible = not use_realtime_shadows
		# Jaga semua OmniLight shadow = false (hemat 6-pass cubemap shadow di gl_compatibility!)
		for item in _lanterns:
			if is_instance_valid(item["light"]):
				(item["light"] as OmniLight3D).shadow_enabled = false


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				time_of_day = 6.08  # Pagi Berkabut Emas
			KEY_2:
				time_of_day = 12.50 # Siang Cerah
			KEY_3:
				time_of_day = 17.45 # Sore Golden Hour (awan oranye-ungu!)
			KEY_4:
				time_of_day = 22.00 # Malam Blue Hour (bintang, bulan, kunang-kunang!)
			KEY_P:
				auto_advance = not auto_advance
			KEY_F:
				extra_fog_boost = not extra_fog_boost
				_apply_time(time_of_day, true)
			KEY_C:
				_cloud_preset_idx = (_cloud_preset_idx + 1) % CLOUD_TYPES.size()
				var ct: Dictionary = CLOUD_TYPES[_cloud_preset_idx]
				_target_cov = float(ct["cov"])
				_target_cum = float(ct["cum"])
				_target_str = float(ct["str"])
				_target_cir = float(ct["cir"])
				cloud_coverage = _target_cov
				_cur_cumulus = _target_cum
				_cur_strato = _target_str
				_cur_cirrus = _target_cir
				_cloud_seed = Vector2(_rng.randf(), _rng.randf())
				_apply_time(time_of_day, true)
			KEY_R:
				use_realtime_shadows = not use_realtime_shadows
			KEY_T:
				day_duration_seconds = 720.0 if day_duration_seconds <= 90.0 else 60.0


func _process(delta: float) -> void:
	_elapsed += delta
	if Engine.is_editor_hint():
		if animate_in_editor and day_duration_seconds > 0.1:
			time_of_day = fposmod(time_of_day + (24.0 / day_duration_seconds) * delta, 24.0)
		return

	if auto_advance and day_duration_seconds > 0.1:
		var prev_h := time_of_day
		var next_h := fposmod(time_of_day + (24.0 / day_duration_seconds) * delta, 24.0)
		# Setiap ganti hari baru (melewati 00:00), acak jenis awan dunia nyata secara halus!
		if randomize_weather_daily and next_h < prev_h:
			_cloud_preset_idx = _rng.randi_range(0, CLOUD_TYPES.size() - 1)
			var ct: Dictionary = CLOUD_TYPES[_cloud_preset_idx]
			_target_cov = float(ct["cov"])
			_target_cum = float(ct["cum"])
			_target_str = float(ct["str"])
			_target_cir = float(ct["cir"])
		var blend := minf(delta * 0.35, 1.0)
		cloud_coverage = lerpf(cloud_coverage, _target_cov, blend)
		_cur_cumulus = lerpf(_cur_cumulus, _target_cum, blend)
		_cur_strato = lerpf(_cur_strato, _target_str, blend)
		_cur_cirrus = lerpf(_cur_cirrus, _target_cir, blend)
		time_of_day = next_h
	else:
		_update_lanterns(_last_lantern_factor if _last_lantern_factor >= 0.0 else 0.0)


func get_phase_name() -> String:
	var h := time_of_day
	if h >= 5.2 and h < 7.2:
		return "Subuh / Pagi Berkabut"
	elif h >= 7.2 and h < 11.0:
		return "Pagi Hangat"
	elif h >= 11.0 and h < 15.2:
		return "Siang Cerah"
	elif h >= 15.2 and h < 18.4:
		return "Sore Golden Hour"
	elif h >= 18.4 and h < 20.0:
		return "Senja Blue Hour"
	return "Malam Bulan"


func get_clock_string() -> String:
	var hh := int(floor(time_of_day)) % 24
	var mm := int(floor((time_of_day - floor(time_of_day)) * 60.0)) % 60
	return "%02d:%02d" % [hh, mm]


func get_cloud_label() -> String:
	return String(CLOUD_TYPES[_cloud_preset_idx]["name"])


func _sample_key(h: float) -> Dictionary:
	var i := 0
	while i < KEYS.size() - 2 and float(KEYS[i + 1]["h"]) < h:
		i += 1
	var a: Dictionary = KEYS[i]
	var b: Dictionary = KEYS[i + 1]
	var span := maxf(float(b["h"]) - float(a["h"]), 0.0001)
	var t := clampf((h - float(a["h"])) / span, 0.0, 1.0)
	var s := t * t * (3.0 - 2.0 * t)
	return {
		"sun_col": (a["sun_col"] as Color).lerp(b["sun_col"] as Color, s),
		"sun_e": lerpf(float(a["sun_e"]), float(b["sun_e"]), s),
		"sky_top": (a["sky_top"] as Color).lerp(b["sky_top"] as Color, s),
		"sky_hor": (a["sky_hor"] as Color).lerp(b["sky_hor"] as Color, s),
		"gnd_bot": (a["gnd_bot"] as Color).lerp(b["gnd_bot"] as Color, s),
		"sun_disc": (a["sun_disc"] as Color).lerp(b["sun_disc"] as Color, s),
		"cl_lit": (a["cl_lit"] as Color).lerp(b["cl_lit"] as Color, s),
		"cl_shd": (a["cl_shd"] as Color).lerp(b["cl_shd"] as Color, s),
		"cl_amb": (a["cl_amb"] as Color).lerp(b["cl_amb"] as Color, s),
		"halo": lerpf(float(a["halo"]), float(b["halo"]), s),
		"night": lerpf(float(a["night"]), float(b["night"]), s),
		"sky_e": lerpf(float(a["sky_e"]), float(b["sky_e"]), s),
		"amb_e": lerpf(float(a["amb_e"]), float(b["amb_e"]), s),
		"exp": lerpf(float(a["exp"]), float(b["exp"]), s),
		"sat": lerpf(float(a["sat"]), float(b["sat"]), s),
		"con": lerpf(float(a["con"]), float(b["con"]), s),
		"fog_col": (a["fog_col"] as Color).lerp(b["fog_col"] as Color, s),
		"fog_dens": lerpf(float(a["fog_dens"]), float(b["fog_dens"]), s),
		"fog_begin": lerpf(float(a["fog_begin"]), float(b["fog_begin"]), s),
		"fog_end": lerpf(float(a["fog_end"]), float(b["fog_end"]), s),
		"fog_scatter": lerpf(float(a["fog_scatter"]), float(b["fog_scatter"]), s),
		"shd_col": (a["shd_col"] as Color).lerp(b["shd_col"] as Color, s),
		"cl_shd_str": lerpf(float(a["cl_shd_str"]), float(b["cl_shd_str"]), s),
		"lantern": lerpf(float(a["lantern"]), float(b["lantern"]), s),
		"mote_col": (a["mote_col"] as Color).lerp(b["mote_col"] as Color, s),
		"mote_i": lerpf(float(a["mote_i"]), float(b["mote_i"]), s),
	}


func _apply_time(h: float, _force: bool) -> void:
	if _env == null:
		_cache_references()

	var k := _sample_key(h)
	var is_night := (h < 5.35 or h >= 19.05)
	var sun_dir: Vector3
	var tilt := deg_to_rad(sun_tilt_deg)
	if not is_night:
		var day_u := clampf((h - 5.35) / (19.05 - 5.35), 0.0, 1.0)
		var ang := day_u * PI
		sun_dir = Vector3(cos(ang), sin(ang) * cos(tilt), -sin(ang) * sin(tilt) - 0.18).normalized()
	else:
		var night_h := (h - 19.05) if h >= 19.05 else (h + 24.0 - 19.05)
		var night_u := clampf(night_h / (24.0 - 19.05 + 5.35), 0.0, 1.0)
		var ang := lerpf(0.28, PI - 0.28, night_u)
		sun_dir = Vector3(cos(ang), sin(ang) * cos(tilt) * 0.85, -sin(ang) * sin(tilt) - 0.22).normalized()

	if sun_dir.length_squared() > 0.001:
		var up_vec := Vector3.UP if absf(sun_dir.y) < 0.98 else Vector3.FORWARD
		basis = Basis.looking_at(-sun_dir, up_vec)

	var trans_fade := 1.0
	if absf(h - 5.35) < 0.32:
		trans_fade = smoothstep(0.0, 0.32, absf(h - 5.35))
	elif absf(h - 19.05) < 0.32:
		trans_fade = smoothstep(0.0, 0.32, absf(h - 19.05))

	light_color = k["sun_col"]
	light_energy = float(k["sun_e"]) * lerpf(0.25, 1.0, trans_fade)

	# 1. Sinkronkan seluruh Shader Global (Awan, Bayangan Tanah, Air Fresnel, & Planar Shadow!)
	var shd: Color = k["shd_col"]
	var elev_vis := clampf((sun_dir.y - 0.06) / 0.20, 0.0, 1.0) * trans_fade
	shd.a *= elev_vis
	RenderingServer.global_shader_parameter_set("valtheria_sun_dir", sun_dir)
	RenderingServer.global_shader_parameter_set("valtheria_sun_color", k["sun_col"])
	RenderingServer.global_shader_parameter_set("valtheria_sky_top", k["sky_top"])
	RenderingServer.global_shader_parameter_set("valtheria_sky_horizon", k["sky_hor"])
	RenderingServer.global_shader_parameter_set("valtheria_cloud_params", Vector4(
		cloud_coverage,
		float(k["cl_shd_str"]) * (0.55 + 0.65 * cloud_coverage),
		0.0052,
		0.0024
	))
	RenderingServer.global_shader_parameter_set("valtheria_shadow_color", shd)

	# 2. Update Langit & Awan Multi-Tipe Dunia Nyata (Cumulus + Altocumulus + Cirrus!)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("sky_top_col", k["sky_top"])
		_sky_mat.set_shader_parameter("sky_horizon_col", k["sky_hor"])
		_sky_mat.set_shader_parameter("ground_col", k["gnd_bot"])
		_sky_mat.set_shader_parameter("sun_disc_col", k["sun_disc"])
		_sky_mat.set_shader_parameter("cloud_lit_col", k["cl_lit"])
		var fire_c := (k["cl_lit"] as Color).lerp(Color(0.98, 0.34, 0.12), 0.72)
		_sky_mat.set_shader_parameter("cloud_fire_col", fire_c)
		_sky_mat.set_shader_parameter("cloud_shadow_col", k["cl_shd"])
		_sky_mat.set_shader_parameter("cloud_ambient_col", k["cl_amb"])
		_sky_mat.set_shader_parameter("cloud_coverage", cloud_coverage)
		_sky_mat.set_shader_parameter("cumulus_weight", _cur_cumulus)
		_sky_mat.set_shader_parameter("strato_weight", _cur_strato)
		_sky_mat.set_shader_parameter("cirrus_weight", _cur_cirrus)
		_sky_mat.set_shader_parameter("cloud_seed", _cloud_seed)
		_sky_mat.set_shader_parameter("sun_halo_strength", float(k["halo"]))
		_sky_mat.set_shader_parameter("night_amount", float(k["night"]))
		_sky_mat.set_shader_parameter("sky_energy", float(k["sky_e"]))

	# 3. Update WorldEnvironment (Filmic ACES + Kontras + Kabut Dinamis!)
	if _env != null:
		_env.ambient_light_energy = float(k["amb_e"])
		_env.tonemap_exposure = float(k["exp"])
		_env.adjustment_saturation = float(k["sat"])
		_env.adjustment_contrast = float(k["con"])
		_env.fog_light_color = k["fog_col"]
		_env.fog_sun_scatter = float(k["fog_scatter"])
		if extra_fog_boost:
			_env.fog_density = minf(float(k["fog_dens"]) + 0.08, 0.96)
			_env.fog_depth_begin = minf(float(k["fog_begin"]) * 0.45, 22.0)
			_env.fog_depth_end = minf(float(k["fog_end"]) * 0.45, 240.0)
		else:
			_env.fog_density = float(k["fog_dens"])
			_env.fog_depth_begin = float(k["fog_begin"])
			_env.fog_depth_end = float(k["fog_end"])

	# 4. Update lentera kota & halo cahaya
	var lf := float(k["lantern"])
	_last_lantern_factor = lf
	_update_lanterns(lf)


func _update_lanterns(lantern_factor: float) -> void:
	if _lanterns.is_empty():
		return
	for item in _lanterns:
		var l: OmniLight3D = item["light"]
		var halo: MeshInstance3D = item["halo"]
		if not is_instance_valid(l):
			continue
		var base_e: float = item["base_energy"]
		var is_forge: bool = item["is_forge"]
		var ph: float = item["phase"]
		var mul := maxf(0.65, lantern_factor) if is_forge else lantern_factor
		if mul <= 0.02:
			if l.visible:
				l.visible = false
			if is_instance_valid(halo) and halo.visible:
				halo.visible = false
		else:
			if not l.visible:
				l.visible = true
			var flick := 1.0 + 0.06 * sin(_elapsed * 5.2 + ph) + 0.03 * sin(_elapsed * 11.7 + ph * 1.9)
			l.light_energy = base_e * mul * flick
			if is_instance_valid(halo):
				halo.visible = mul > 0.25
				var hs := clampf(0.55 + mul * 0.45, 0.5, 1.25) * (0.96 + 0.04 * flick)
				halo.scale = Vector3(hs, hs, hs)
