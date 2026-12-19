@tool
extends EditorScript
## texture_script.gd - Crash-safe Procedural PBR Textures + Lighting Setup
## Referensi: Adventurers Guild (Greenhollow / Elderbrook City)
## Output: Albedo, Roughness, Normal map + Material + Shader + Scene Lit
## Godot 4.x

const OUT_DIR := "res://scenes/Valtheria/Greenhollow/Elderbrook City/Guild/"
const TEX_DIR := OUT_DIR + "textures/"
const MAT_DIR := OUT_DIR + "materials/"
const BASE_SCENE := OUT_DIR + "guild_scene.tscn"
const LIT_SCENE := OUT_DIR + "guild_scene_lit.tscn"
const SHADER_PATH := OUT_DIR + "guild_arch_pbr.gdshader"
const FLICKER_PATH := OUT_DIR + "guild_light_flicker.gd"

# 128 cukup untuk triplanar + mipmap, jauh lebih cepat & tidak bikin editor freeze
const TEX_SIZE := 128
const NORMAL_STRENGTH := 2.4


# ============================================================
#  SHADER & FLICKER CODE (disimpan sekaligus dibuat in-memory)
# ============================================================
const SHADER_CODE := """shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D stone_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_rough : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform sampler2D plaster_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_rough : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D plaster_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform sampler2D timber_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D timber_rough : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D timber_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform sampler2D roof_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D roof_rough : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D roof_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform sampler2D wood_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D wood_rough : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D wood_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform sampler2D iron_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D iron_rough : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D iron_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform sampler2D cobble_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_rough : hint_roughness_r, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_normal : hint_normal, filter_linear_mipmap, repeat_enable;

uniform float tex_scale = 0.24;
uniform int mesh_mode = 0; // 0=structure, 1=roof, 2=furniture

vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(5.0));
	return w / max(w.x + w.y + w.z, 0.0001);
}

vec4 tri_sample(sampler2D tex, vec3 p, vec3 w) {
	vec4 cx = texture(tex, p.zy * tex_scale);
	vec4 cy = texture(tex, p.xz * tex_scale);
	vec4 cz = texture(tex, p.xy * tex_scale);
	return cx * w.x + cy * w.y + cz * w.z;
}

vec3 tri_normal_world(sampler2D ntex, vec3 p, vec3 wn, vec3 w) {
	vec3 tx = texture(ntex, p.zy * tex_scale).xyz * 2.0 - 1.0;
	vec3 ty = texture(ntex, p.xz * tex_scale).xyz * 2.0 - 1.0;
	vec3 tz = texture(ntex, p.xy * tex_scale).xyz * 2.0 - 1.0;
	tx = vec3(tx.xy + wn.zy, abs(tx.z) * wn.x);
	ty = vec3(ty.xy + wn.xz, abs(ty.z) * wn.y);
	tz = vec3(tz.xy + wn.xy, abs(tz.z) * wn.z);
	return normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 tw = tri_weights(wn);

	vec3 col = vec3(0.5);
	float rgh = 0.8;
	float met = 0.0;
	vec3 w_norm = wn;
	vec3 emis = vec3(0.0);

	if (mesh_mode == 0) {
		bool is_upper = wp.y >= 4.32;
		if (!is_upper && wn.y > 0.75 && wp.y < 0.42) {
			// Lantai cobblestone bawah (tanpa 'return')
			col = tri_sample(cobble_albedo, wp, tw).rgb;
			rgh = tri_sample(cobble_rough, wp, tw).r;
			w_norm = tri_normal_world(cobble_normal, wp, wn, tw);
			met = 0.0;
		} else {
			bool is_timber = false;
			if (!is_upper) {
				if (abs(wp.z) > 8.48 || abs(wp.x) > 10.48) is_timber = true;
				if (wp.y < 0.58 || (wp.y > 3.88 && wp.y < 4.34)) is_timber = true;
				if (abs(wp.x) < 1.55 && wp.z > 8.0 && wp.y < 3.6) is_timber = true;
				if (abs(abs(wp.x) - 4.9) < 0.45 && wp.y > 3.7) is_timber = true;
			} else {
				if (abs(wp.z) > 8.45 || abs(wp.x) > 10.45) is_timber = true;
				if (abs(wp.y - 4.70) < 0.32 || abs(wp.y - 8.20) < 0.32) is_timber = true;
				if (abs(abs(wp.x) - 4.6) < 0.18 && wp.z < 5.15) is_timber = true;
				if (wp.y < 4.82 && abs(wp.x) > 10.35) is_timber = true;
				if (wp.y > 8.40 && abs(wp.z) < 0.35) is_timber = true;
			}

			if (is_timber) {
				col = tri_sample(timber_albedo, wp, tw).rgb;
				rgh = tri_sample(timber_rough, wp, tw).r;
				w_norm = tri_normal_world(timber_normal, wp, wn, tw);
			} else if (!is_upper) {
				col = tri_sample(stone_albedo, wp, tw).rgb;
				rgh = tri_sample(stone_rough, wp, tw).r;
				w_norm = tri_normal_world(stone_normal, wp, wn, tw);
			} else {
				col = tri_sample(plaster_albedo, wp, tw).rgb;
				rgh = tri_sample(plaster_rough, wp, tw).r;
				w_norm = tri_normal_world(plaster_normal, wp, wn, tw);
			}
		}
	} else if (mesh_mode == 1) {
		bool is_chimney = (abs(wp.x) > 8.6 && abs(wp.x) < 10.3 && wp.z > -5.8 && wp.z < -3.3 && wp.y > 4.0);
		bool is_gable = (abs(abs(wp.x) - 10.15) < 0.45 && wp.y > 8.1 && abs(wn.x) > 0.5);
		if (is_chimney) {
			col = tri_sample(stone_albedo, wp, tw).rgb;
			rgh = tri_sample(stone_rough, wp, tw).r;
			w_norm = tri_normal_world(stone_normal, wp, wn, tw);
		} else if (is_gable) {
			col = tri_sample(plaster_albedo, wp, tw).rgb;
			rgh = tri_sample(plaster_rough, wp, tw).r;
			w_norm = tri_normal_world(plaster_normal, wp, wn, tw);
		} else {
			col = tri_sample(roof_albedo, wp, tw).rgb;
			rgh = tri_sample(roof_rough, wp, tw).r;
			w_norm = tri_normal_world(roof_normal, wp, wn, tw);
		}
	} else {
		bool is_iron = false;
		if (length(wp.xz) < 2.35 && wp.y > 4.6 && wp.y < 7.8) is_iron = true;
		if (wp.x > 4.2 && wp.x < 9.5 && wp.z < -4.2 && wp.y < 3.2) is_iron = true;
		if (abs(abs(wp.x) - 9.3) < 1.2 && wp.z < -3.2 && wp.z > -5.5 && wp.y < 3.2) is_iron = true;

		if (is_iron) {
			col = tri_sample(iron_albedo, wp, tw).rgb;
			rgh = tri_sample(iron_rough, wp, tw).r;
			met = 0.75;
			w_norm = tri_normal_world(iron_normal, wp, wn, tw);
		} else {
			col = tri_sample(wood_albedo, wp, tw).rgb;
			rgh = tri_sample(wood_rough, wp, tw).r;
			w_norm = tri_normal_world(wood_normal, wp, wn, tw);
		}

		float r_ring = length(wp.xz);
		if (wp.y > 4.9 && wp.y < 6.7 && r_ring > 0.9 && r_ring < 2.2) {
			float candle_glow = smoothstep(0.55, 0.95, sin(wp.y * 16.0) * 0.5 + 0.5);
			if (wp.y > 5.35 && wp.y < 6.45) {
				emis += vec3(1.0, 0.58, 0.18) * 1.8 * candle_glow;
			}
		}
		if (abs(abs(wp.x) - 9.3) < 0.9 && wp.z < -3.5 && wp.z > -5.2 && wp.y < 2.4) {
			emis += vec3(1.0, 0.42, 0.08) * 2.2;
		}
	}

	NORMAL = normalize((VIEW_MATRIX * vec4(w_norm, 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = clamp(rgh, 0.15, 1.0);
	METALLIC = met;
	EMISSION = emis;
}
"""

const FLICKER_CODE := """extends Node3D
## guild_light_flicker.gd - Runtime only (TANPA @tool)

@export var candle_flicker: bool = true

var _lights: Array[OmniLight3D] = []
var _base_energy: PackedFloat32Array = PackedFloat32Array()
var _time: float = 0.0

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_collect_lights(self)
	for l in _lights:
		_base_energy.append(l.light_energy)
	set_process(not _lights.is_empty())

func _collect_lights(node: Node) -> void:
	for c in node.get_children():
		if c is OmniLight3D:
			var nm := String(c.name)
			if nm.begins_with("Lantern") or nm.begins_with("Chandelier") or nm.begins_with("Hearth"):
				_lights.append(c as OmniLight3D)
		_collect_lights(c)

func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _lights.is_empty():
		return
	_time += delta
	for i in _lights.size():
		var l := _lights[i]
		var n := sin(_time * 7.3 + float(i) * 2.17) * 0.5 + sin(_time * 13.1 + float(i) * 1.31) * 0.3
		l.light_energy = _base_energy[i] * (1.0 + n * 0.08)
"""


# ============================================================
#  ENTRY POINT
# ============================================================
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEX_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(MAT_DIR))

	print("=== 1. GENERATE PBR TEXTURES (ALBEDO / ROUGHNESS / NORMAL) ===")
	var mats := generate_all_textures_and_materials()

	print("=== 2. CREATE SHADER & FLICKER SCRIPT IN MEMORY ===")
	var shader := _get_or_create_shader()
	var flicker_script := _get_or_create_flicker_script()

	print("=== 3. APPLY MATERIALS + LIGHTING TO SCENE ===")
	apply_to_scene(mats, shader, flicker_script)

	print("== SELESAI: Tekstur PBR & pencahayaan Guild siap. ==")


# ============================================================
#  1. GENERATOR TEKSTUR & MATERIAL
# ============================================================
func generate_all_textures_and_materials() -> Dictionary:
	var mats := {}
	mats["stone_wall"] = _make_material("stone_wall", _gen_stone_wall(TEX_SIZE, TEX_SIZE), 0.0, 0.92)
	mats["plaster_wall"] = _make_material("plaster_wall", _gen_plaster_wall(TEX_SIZE, TEX_SIZE), 0.0, 0.90)
	mats["timber_beam"] = _make_material("timber_beam", _gen_timber_beam(TEX_SIZE, TEX_SIZE), 0.0, 0.82)
	mats["roof_tiles"] = _make_material("roof_tiles", _gen_roof_tiles(TEX_SIZE, TEX_SIZE), 0.0, 0.78)
	mats["cobble_floor"] = _make_material("cobble_floor", _gen_cobble_floor(TEX_SIZE, TEX_SIZE), 0.0, 0.86)
	mats["wood_plank"] = _make_material("wood_plank", _gen_wood_plank_floor(TEX_SIZE, TEX_SIZE), 0.0, 0.72)
	mats["wrought_iron"] = _make_material("wrought_iron", _gen_wrought_iron(TEX_SIZE, TEX_SIZE), 0.82, 0.58)
	mats["parchment"] = _make_material("parchment", _gen_parchment(TEX_SIZE, TEX_SIZE), 0.0, 0.86)
	return mats


func _make_material(mat_name: String, maps: Dictionary, metallic: float, rough_mul: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.resource_name = mat_name
	mat.albedo_texture = maps["albedo"]
	mat.roughness_texture = maps["roughness"]
	mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	mat.roughness = clampf(rough_mul, 0.0, 1.0)
	mat.metallic = metallic
	mat.metallic_specular = 0.45
	mat.normal_enabled = true
	mat.normal_texture = maps["normal"]
	mat.normal_scale = 1.15
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(0.24, 0.24, 0.24)
	mat.uv1_triplanar_sharpness = 4.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var path := MAT_DIR + mat_name + ".tres"
	var err := ResourceSaver.save(mat, path)
	if err == OK:
		mat.take_over_path(path)
	else:
		push_warning("Gagal simpan material %s (err %d)" % [path, err])
	return mat


func _save_texture_pair(base_name: String, albedo_img: Image, rough_img: Image, normal_img: Image) -> Dictionary:
	var out := {}
	var imgs := {
		"albedo": albedo_img,
		"roughness": rough_img,
		"normal": normal_img
	}
	for k in imgs.keys():
		var img: Image = imgs[k]
		if img != null and not img.has_mipmaps():
			img.generate_mipmaps()
		var tex := ImageTexture.create_from_image(img)
		var p: String = TEX_DIR + base_name + "_" + String(k) + ".res"
		var err := ResourceSaver.save(tex, p)
		if err != OK:
			push_warning("Gagal simpan texture %s (err %d)" % [p, err])
		else:
			tex.take_over_path(p)
		out[k] = tex
	return out


# ============================================================
#  UTILITAS NOISE, HASH, IMAGE, NORMAL MAP
# ============================================================
func _mk_noise(seed_v: int, freq: float, octaves: int = 4, ntype: int = FastNoiseLite.TYPE_SIMPLEX_SMOOTH) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = ntype
	n.frequency = freq
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.fractal_gain = 0.52
	return n


func _hash(cx: int, cy: int, s: int) -> float:
	var h: int = (cx * 374761393 + cy * 668265263 + s * 1442695040) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0


func _smooth(e0: float, e1: float, x: float) -> float:
	var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _new_rgb_image(w: int, h: int, data: PackedByteArray) -> Image:
	return Image.create_from_data(w, h, false, Image.FORMAT_RGB8, data)


func _write_pixel(buf: PackedByteArray, idx: int, c: Color) -> void:
	buf[idx] = int(clampf(c.r, 0.0, 1.0) * 255.0)
	buf[idx + 1] = int(clampf(c.g, 0.0, 1.0) * 255.0)
	buf[idx + 2] = int(clampf(c.b, 0.0, 1.0) * 255.0)


func _write_gray(buf: PackedByteArray, idx: int, v: float) -> void:
	var b: int = int(clampf(v, 0.0, 1.0) * 255.0)
	buf[idx] = b
	buf[idx + 1] = b
	buf[idx + 2] = b


func _height_to_normal(h_arr: PackedFloat32Array, w: int, h: int, strength: float) -> Image:
	var bytes := PackedByteArray()
	bytes.resize(w * h * 3)
	for y in h:
		var ym: int = (y - 1 + h) % h
		var yp: int = (y + 1) % h
		for x in w:
			var xm: int = (x - 1 + w) % w
			var xp: int = (x + 1) % w
			var tl := h_arr[ym * w + xm]
			var tc := h_arr[ym * w + x]
			var tr := h_arr[ym * w + xp]
			var ml := h_arr[y * w + xm]
			var mr := h_arr[y * w + xp]
			var bl := h_arr[yp * w + xm]
			var bc := h_arr[yp * w + x]
			var br := h_arr[yp * w + xp]
			var gx: float = (tr + 2.0 * mr + br) - (tl + 2.0 * ml + bl)
			var gy: float = (bl + 2.0 * bc + br) - (tl + 2.0 * tc + tr)
			var nrm := Vector3(-gx * strength, gy * strength, 1.0).normalized()
			var idx := (y * w + x) * 3
			bytes[idx] = int((nrm.x * 0.5 + 0.5) * 255.0)
			bytes[idx + 1] = int((nrm.y * 0.5 + 0.5) * 255.0)
			bytes[idx + 2] = int((nrm.z * 0.5 + 0.5) * 255.0)
	return _new_rgb_image(w, h, bytes)


# ============================================================
#  2. GENERATOR TEKSTUR PBR
# ============================================================
func _gen_stone_wall(w: int, h: int) -> Dictionary:
	var alb_b := PackedByteArray()
	var rgh_b := PackedByteArray()
	alb_b.resize(w * h * 3)
	rgh_b.resize(w * h * 3)
	var heights := PackedFloat32Array()
	heights.resize(w * h)

	var n_coarse := _mk_noise(101, 4.5, 4)
	var n_fine := _mk_noise(102, 22.0, 3)
	var rows := 8.0
	var cols := 6.0

	for y in h:
		var v: float = float(y) / float(h)
		for x in w:
			var u: float = float(x) / float(w)
			var rf: float = v * rows
			var ri: int = int(floor(rf))
			var ly: float = rf - float(ri)
			var cf: float = u * cols + (0.5 if (ri % 2 == 1) else 0.0)
			var ci: int = int(floor(cf))
			var lx: float = cf - float(ci)

			var bh := _hash(ci, ri, 17)
			var bh2 := _hash(ci, ri, 53)
			var n1 := n_coarse.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var n2 := n_fine.get_noise_2d(float(x), float(y)) * 0.5 + 0.5

			var edge_x: float = minf(lx, 1.0 - lx)
			var edge_y: float = minf(ly, 1.0 - ly)
			var edge: float = minf(edge_x * 1.25, edge_y)
			var stone_mask: float = _smooth(0.035, 0.13, edge)
			var bevel: float = _smooth(0.04, 0.22, edge)

			var base_c := Color(0.47, 0.44, 0.39).lerp(Color(0.63, 0.59, 0.52), bh)
			if bh2 > 0.65:
				base_c = base_c.lerp(Color(0.42, 0.40, 0.37), 0.5)
			base_c = base_c * (0.88 + 0.24 * n1) * (0.92 + 0.16 * n2)
			var mortar_c := Color(0.25, 0.23, 0.20) * (0.85 + 0.3 * n2)
			var col := mortar_c.lerp(base_c, stone_mask)
			var moss: float = _smooth(0.25, 0.0, v) * (0.4 + 0.6 * n1)
			col = col.lerp(Color(0.24, 0.28, 0.17), moss * 0.45)

			var hv: float = stone_mask * (0.55 + 0.35 * bevel) + n2 * 0.14
			heights[y * w + x] = clampf(hv, 0.0, 1.0)
			var idx := (y * w + x) * 3
			_write_pixel(alb_b, idx, col)
			_write_gray(rgh_b, idx, lerpf(0.96, 0.80 + 0.12 * n2, stone_mask))

	return _save_texture_pair("stone_wall", _new_rgb_image(w, h, alb_b), _new_rgb_image(w, h, rgh_b), _height_to_normal(heights, w, h, NORMAL_STRENGTH))


func _gen_plaster_wall(w: int, h: int) -> Dictionary:
	var alb_b := PackedByteArray()
	var rgh_b := PackedByteArray()
	alb_b.resize(w * h * 3)
	rgh_b.resize(w * h * 3)
	var heights := PackedFloat32Array()
	heights.resize(w * h)

	var n_stain := _mk_noise(201, 3.2, 4)
	var n_trowel := _mk_noise(202, 14.0, 3)
	var n_crack := _mk_noise(203, 9.0, 4, FastNoiseLite.TYPE_CELLULAR)

	for y in h:
		for x in w:
			var ns := n_stain.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var nt := n_trowel.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var nc := n_crack.get_noise_2d(float(x), float(y))

			var base := Color(0.87, 0.81, 0.69).lerp(Color(0.78, 0.71, 0.58), ns)
			base = base * (0.94 + 0.10 * nt)
			var crack: float = _smooth(0.12, 0.02, absf(nc))
			base = base.lerp(Color(0.42, 0.36, 0.28), crack * 0.55)

			var hv: float = 0.5 + (nt - 0.5) * 0.28 - crack * 0.25
			heights[y * w + x] = clampf(hv, 0.0, 1.0)
			var idx := (y * w + x) * 3
			_write_pixel(alb_b, idx, base)
			_write_gray(rgh_b, idx, 0.84 + 0.10 * ns + 0.06 * crack)

	return _save_texture_pair("plaster_wall", _new_rgb_image(w, h, alb_b), _new_rgb_image(w, h, rgh_b), _height_to_normal(heights, w, h, NORMAL_STRENGTH * 0.7))


func _gen_timber_beam(w: int, h: int) -> Dictionary:
	var alb_b := PackedByteArray()
	var rgh_b := PackedByteArray()
	alb_b.resize(w * h * 3)
	rgh_b.resize(w * h * 3)
	var heights := PackedFloat32Array()
	heights.resize(w * h)

	var n_warp := _mk_noise(301, 3.5, 4)
	var n_knot := _mk_noise(302, 6.0, 3, FastNoiseLite.TYPE_CELLULAR)
	var n_fine := _mk_noise(303, 28.0, 2)

	for y in h:
		var v: float = float(y) / float(h)
		for x in w:
			var u: float = float(x) / float(w)
			var warp := n_warp.get_noise_2d(u * 220.0, v * 90.0)
			var grain_wave: float = sin((v * 14.0 + warp * 0.45) * TAU) * 0.5 + 0.5
			var grain: float = pow(grain_wave, 1.6)
			var fine := n_fine.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var knot_d := n_knot.get_noise_2d(float(x) * 1.5, float(y) * 0.7)
			var knot: float = _smooth(0.28, 0.05, knot_d)

			var dark_wood := Color(0.21, 0.12, 0.065)
			var mid_wood := Color(0.39, 0.24, 0.135)
			var col := dark_wood.lerp(mid_wood, grain * 0.75 + fine * 0.25)
			col = col.lerp(Color(0.14, 0.08, 0.045), knot * 0.75)

			var hv: float = grain * 0.55 + fine * 0.25 - knot * 0.30
			heights[y * w + x] = clampf(hv, 0.0, 1.0)
			var idx := (y * w + x) * 3
			_write_pixel(alb_b, idx, col)
			_write_gray(rgh_b, idx, 0.72 + 0.16 * (1.0 - grain) + 0.08 * knot)

	return _save_texture_pair("timber_beam", _new_rgb_image(w, h, alb_b), _new_rgb_image(w, h, rgh_b), _height_to_normal(heights, w, h, NORMAL_STRENGTH * 1.1))


func _gen_roof_tiles(w: int, h: int) -> Dictionary:
	var alb_b := PackedByteArray()
	var rgh_b := PackedByteArray()
	alb_b.resize(w * h * 3)
	rgh_b.resize(w * h * 3)
	var heights := PackedFloat32Array()
	heights.resize(w * h)

	var n_weather := _mk_noise(401, 5.0, 4)
	var n_pit := _mk_noise(402, 20.0, 3)
	var rows := 10.0
	var cols := 8.0

	for y in h:
		var v: float = float(y) / float(h)
		for x in w:
			var u: float = float(x) / float(w)
			var rf: float = v * rows
			var ri: int = int(floor(rf))
			var ly: float = rf - float(ri)
			var cf: float = u * cols + (0.5 if (ri % 2 == 1) else 0.0)
			var ci: int = int(floor(cf))
			var lx: float = cf - float(ci)

			var th := _hash(ci, ri, 71)
			var th2 := _hash(ci, ri, 113)
			var nw := n_weather.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var np := n_pit.get_noise_2d(float(x), float(y)) * 0.5 + 0.5

			var side_gap: float = _smooth(0.0, 0.06, minf(lx, 1.0 - lx))
			var top_shadow: float = _smooth(0.0, 0.14, ly)
			var bottom_lip: float = _smooth(1.0, 0.86, ly)
			var tile_mask: float = side_gap * top_shadow

			var c1 := Color(0.66, 0.29, 0.17)
			var c2 := Color(0.78, 0.41, 0.24)
			var c3 := Color(0.46, 0.19, 0.12)
			var tile_col := c1.lerp(c2, th).lerp(c3, th2 * 0.55)
			tile_col = tile_col * (0.86 + 0.26 * nw) * (0.93 + 0.14 * np)
			tile_col = tile_col.lerp(Color(0.24, 0.22, 0.16), _smooth(0.68, 0.92, nw) * 0.45)
			var gap_col := Color(0.16, 0.08, 0.05)
			var col := gap_col.lerp(tile_col, tile_mask)

			var hv: float = tile_mask * (0.35 + 0.45 * ly + 0.15 * bottom_lip) + np * 0.10
			heights[y * w + x] = clampf(hv, 0.0, 1.0)
			var idx := (y * w + x) * 3
			_write_pixel(alb_b, idx, col)
			_write_gray(rgh_b, idx, lerpf(0.94, 0.70 + 0.16 * nw, tile_mask))

	return _save_texture_pair("roof_tiles", _new_rgb_image(w, h, alb_b), _new_rgb_image(w, h, rgh_b), _height_to_normal(heights, w, h, NORMAL_STRENGTH * 1.2))


func _gen_cobble_floor(w: int, h: int) -> Dictionary:
	var alb_b := PackedByteArray()
	var rgh_b := PackedByteArray()
	alb_b.resize(w * h * 3)
	rgh_b.resize(w * h * 3)
	var heights := PackedFloat32Array()
	heights.resize(w * h)

	var n_grain := _mk_noise(501, 18.0, 3)
	var n_stain := _mk_noise(502, 4.0, 3)
	var cells := 6.0

	for y in h:
		var v: float = float(y) / float(h)
		for x in w:
			var u: float = float(x) / float(w)
			var gu: float = u * cells
			var gv: float = v * cells
			var ci: int = int(floor(gu))
			var cj: int = int(floor(gv))
			var best_d := 99.0
			var second_d := 99.0
			var cell_id := 0
			for oy in [-1, 0, 1]:
				var oy_i: int = int(oy)
				for ox in [-1, 0, 1]:
					var ox_i: int = int(ox)
					var nx: int = ci + ox_i
					var ny: int = cj + oy_i
					var jx: float = (float(nx) + 0.2 + 0.6 * _hash(nx, ny, 19)) / cells
					var jy: float = (float(ny) + 0.2 + 0.6 * _hash(nx, ny, 41)) / cells
					var d: float = Vector2(u - jx, v - jy).length()
					if d < best_d:
						second_d = best_d
						best_d = d
						cell_id = nx * 131 + ny * 977
					elif d < second_d:
						second_d = d

			var edge_dist: float = second_d - best_d
			var stone_mask: float = _smooth(0.025, 0.08, edge_dist)
			var pillow: float = _smooth(0.0, 0.16, edge_dist)
			var bh := _hash(cell_id, cell_id >> 3, 7)
			var ng := n_grain.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var ns := n_stain.get_noise_2d(float(x), float(y)) * 0.5 + 0.5

			var stone_c := Color(0.56, 0.53, 0.46).lerp(Color(0.68, 0.64, 0.55), bh)
			stone_c = stone_c * (0.88 + 0.22 * ng) * (0.92 + 0.14 * ns)
			var grout_c := Color(0.28, 0.26, 0.22)
			var col := grout_c.lerp(stone_c, stone_mask)

			var hv: float = stone_mask * (0.45 + 0.45 * pillow) + ng * 0.10
			heights[y * w + x] = clampf(hv, 0.0, 1.0)
			var idx := (y * w + x) * 3
			_write_pixel(alb_b, idx, col)
			_write_gray(rgh_b, idx, lerpf(0.95, 0.78 + 0.12 * ng, stone_mask))

	return _save_texture_pair("cobble_floor", _new_rgb_image(w, h, alb_b), _new_rgb_image(w, h, rgh_b), _height_to_normal(heights, w, h, NORMAL_STRENGTH * 1.15))


func _gen_wood_plank_floor(w: int, h: int) -> Dictionary:
	var alb_b := PackedByteArray()
	var rgh_b := PackedByteArray()
	alb_b.resize(w * h * 3)
	rgh_b.resize(w * h * 3)
	var heights := PackedFloat32Array()
	heights.resize(w * h)

	var n_grain := _mk_noise(601, 12.0, 4)
	var planks := 8.0

	for y in h:
		var v: float = float(y) / float(h)
		for x in w:
			var u: float = float(x) / float(w)
			var pf: float = v * planks
			var pi: int = int(floor(pf))
			var ly: float = pf - float(pi)
			var stagger: float = _hash(pi, 3, 91) * 0.5
			var uf: float = u * 2.0 + stagger
			var ui: int = int(floor(uf))
			var lx: float = uf - float(ui)

			var bh := _hash(pi, ui, 29)
			var gap_v: float = _smooth(0.0, 0.035, minf(ly, 1.0 - ly))
			var gap_u: float = _smooth(0.0, 0.025, minf(lx, 1.0 - lx))
			var plank_mask: float = gap_v * gap_u

			var ng := n_grain.get_noise_2d(float(x) * 2.2, float(y) * 0.35) * 0.5 + 0.5
			var base := Color(0.48, 0.30, 0.16).lerp(Color(0.66, 0.44, 0.25), bh)
			base = base * (0.86 + 0.28 * ng)
			var gap_col := Color(0.13, 0.08, 0.04)
			var col := gap_col.lerp(base, plank_mask)

			var nail: float = _smooth(0.022, 0.008, Vector2(minf(lx, 1.0 - lx), minf(ly, 1.0 - ly)).length())
			col = col.lerp(Color(0.18, 0.18, 0.19), nail * 0.8)

			var hv: float = plank_mask * (0.55 + 0.25 * ng) - nail * 0.15
			heights[y * w + x] = clampf(hv, 0.0, 1.0)
			var idx := (y * w + x) * 3
			_write_pixel(alb_b, idx, col)
			_write_gray(rgh_b, idx, lerpf(0.94, 0.62 + 0.16 * ng, plank_mask))

	return _save_texture_pair("wood_plank", _new_rgb_image(w, h, alb_b), _new_rgb_image(w, h, rgh_b), _height_to_normal(heights, w, h, NORMAL_STRENGTH * 0.95))


func _gen_wrought_iron(w: int, h: int) -> Dictionary:
	var alb_b := PackedByteArray()
	var rgh_b := PackedByteArray()
	alb_b.resize(w * h * 3)
	rgh_b.resize(w * h * 3)
	var heights := PackedFloat32Array()
	heights.resize(w * h)

	var n_ham := _mk_noise(701, 16.0, 4)
	var n_rust := _mk_noise(702, 5.0, 3)

	for y in h:
		for x in w:
			var nh := n_ham.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var nr := n_rust.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var base := Color(0.15, 0.16, 0.17).lerp(Color(0.24, 0.25, 0.27), nh)
			base = base.lerp(Color(0.30, 0.19, 0.13), _smooth(0.70, 0.95, nr) * 0.45)

			heights[y * w + x] = clampf(nh * 0.8 + nr * 0.2, 0.0, 1.0)
			var idx := (y * w + x) * 3
			_write_pixel(alb_b, idx, base)
			_write_gray(rgh_b, idx, 0.50 + 0.22 * nr)

	return _save_texture_pair("wrought_iron", _new_rgb_image(w, h, alb_b), _new_rgb_image(w, h, rgh_b), _height_to_normal(heights, w, h, NORMAL_STRENGTH * 0.8))


func _gen_parchment(w: int, h: int) -> Dictionary:
	var alb_b := PackedByteArray()
	var rgh_b := PackedByteArray()
	alb_b.resize(w * h * 3)
	rgh_b.resize(w * h * 3)
	var heights := PackedFloat32Array()
	heights.resize(w * h)

	var n_fiber := _mk_noise(801, 18.0, 4)
	var n_spot := _mk_noise(802, 6.0, 3)

	for y in h:
		var v: float = float(y) / float(h)
		for x in w:
			var u: float = float(x) / float(w)
			var nf := n_fiber.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var ns := n_spot.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
			var edge: float = minf(minf(u, 1.0 - u), minf(v, 1.0 - v)) * 6.0
			var vig: float = _smooth(0.0, 0.45, edge)

			var base := Color(0.84, 0.74, 0.54).lerp(Color(0.71, 0.59, 0.40), ns)
			base = base * (0.92 + 0.14 * nf)
			base = base.lerp(Color(0.45, 0.34, 0.20), (1.0 - vig) * 0.65)
			base = base.lerp(Color(0.28, 0.20, 0.12), _smooth(0.82, 0.96, ns) * 0.5)

			heights[y * w + x] = clampf(nf * 0.6 + vig * 0.4, 0.0, 1.0)
			var idx := (y * w + x) * 3
			_write_pixel(alb_b, idx, base)
			_write_gray(rgh_b, idx, 0.80 + 0.12 * nf)

	return _save_texture_pair("parchment", _new_rgb_image(w, h, alb_b), _new_rgb_image(w, h, rgh_b), _height_to_normal(heights, w, h, NORMAL_STRENGTH * 0.5))


# ============================================================
#  3. SHADER & FLICKER (AMAN TANPA SCAN / CACHE_MODE_REPLACE)
# ============================================================
func _get_or_create_shader() -> Shader:
	var s := Shader.new()
	s.code = SHADER_CODE
	var err := ResourceSaver.save(s, SHADER_PATH)
	if err == OK:
		s.take_over_path(SHADER_PATH)
	else:
		push_warning("Gagal simpan shader ke disk (err %d), tetap dipakai in-memory" % err)
	return s


func _get_or_create_flicker_script() -> Script:
	var gs := GDScript.new()
	gs.source_code = FLICKER_CODE
	var err_reload := gs.reload()
	if err_reload != OK:
		push_warning("Reload flicker script warning: %d" % err_reload)
	var err_save := ResourceSaver.save(gs, FLICKER_PATH)
	if err_save == OK:
		gs.take_over_path(FLICKER_PATH)
	else:
		push_warning("Gagal simpan flicker script (err %d), tetap dipakai in-memory" % err_save)
	return gs


# ============================================================
#  4. TERAPKAN KE SCENE (AMAN DARI CRASH SCENE TERBUKA)
# ============================================================
func _scene_is_open_in_editor(path: String) -> bool:
	var cur := EditorInterface.get_edited_scene_root()
	if cur == null:
		return false
	return cur.scene_file_path == path


func _safe_scene_path(preferred: String) -> String:
	if not _scene_is_open_in_editor(preferred):
		return preferred
	var i := 2
	while true:
		var candidate: String = preferred.get_basename() + "_%d.tscn" % i
		if not _scene_is_open_in_editor(candidate):
			return candidate
		i += 1
	return preferred


func apply_to_scene(mats: Dictionary, shader: Shader, flicker_script: Script) -> void:
	var root: Node3D = null
	if ResourceLoader.exists(BASE_SCENE):
		var ps: PackedScene = ResourceLoader.load(BASE_SCENE, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE)
		if ps:
			root = ps.instantiate() as Node3D
	if root == null:
		root = Node3D.new()
		root.name = "AdventurersGuild_Root"
		# Fallback: muat 3 mesh hasil build_guild.gd jika guild_scene.tscn belum ada
		for mn in ["structure", "roof", "furniture"]:
			var mp: String = OUT_DIR + "guild_" + String(mn) + ".res"
			if ResourceLoader.exists(mp):
				var mi := MeshInstance3D.new()
				mi.name = String(mn)
				mi.mesh = ResourceLoader.load(mp, "ArrayMesh", ResourceLoader.CACHE_MODE_IGNORE)
				root.add_child(mi)

	# Hapus lighting lama dengan urutan aman: remove_child -> free()
	var old_light := root.get_node_or_null("GuildLighting")
	if old_light:
		root.remove_child(old_light)
		old_light.free()
	var old_env := root.get_node_or_null("GuildEnvironment")
	if old_env:
		root.remove_child(old_env)
		old_env.free()

	_apply_shader_materials(root, mats, shader)
	_build_environment(root)
	_build_lighting(root, flicker_script)

	var out_scene := _safe_scene_path(LIT_SCENE)
	var packed := PackedScene.new()
	var perr := packed.pack(root)
	if perr != OK:
		push_error("pack() gagal (err %d)" % perr)
		root.free()
		return
	var serr := ResourceSaver.save(packed, out_scene)
	if serr == OK:
		print("  Scene tersimpan: %s" % out_scene)
		if out_scene != BASE_SCENE and ResourceLoader.exists(BASE_SCENE):
			print("  (File asli %s tidak ditimpa agar editor tidak crash)" % BASE_SCENE)
	else:
		push_error("Gagal menyimpan scene (err %d)" % serr)
	root.free()


func _apply_shader_materials(root: Node, mats: Dictionary, shader: Shader) -> void:
	_visit_and_apply_shader(root, shader, mats)


func _visit_and_apply_shader(node: Node, shader: Shader, mats: Dictionary) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var nname := String(mi.name).to_lower()
		var mode := -1
		if nname.contains("structure"):
			mode = 0
		elif nname.contains("roof"):
			mode = 1
		elif nname.contains("furniture"):
			mode = 2
		if mode >= 0:
			var sm := ShaderMaterial.new()
			sm.shader = shader
			sm.set_shader_parameter("mesh_mode", mode)
			sm.set_shader_parameter("tex_scale", 0.24)
			sm.set_shader_parameter("stone_albedo", mats["stone_wall"].albedo_texture)
			sm.set_shader_parameter("stone_rough", mats["stone_wall"].roughness_texture)
			sm.set_shader_parameter("stone_normal", mats["stone_wall"].normal_texture)
			sm.set_shader_parameter("plaster_albedo", mats["plaster_wall"].albedo_texture)
			sm.set_shader_parameter("plaster_rough", mats["plaster_wall"].roughness_texture)
			sm.set_shader_parameter("plaster_normal", mats["plaster_wall"].normal_texture)
			sm.set_shader_parameter("timber_albedo", mats["timber_beam"].albedo_texture)
			sm.set_shader_parameter("timber_rough", mats["timber_beam"].roughness_texture)
			sm.set_shader_parameter("timber_normal", mats["timber_beam"].normal_texture)
			sm.set_shader_parameter("roof_albedo", mats["roof_tiles"].albedo_texture)
			sm.set_shader_parameter("roof_rough", mats["roof_tiles"].roughness_texture)
			sm.set_shader_parameter("roof_normal", mats["roof_tiles"].normal_texture)
			sm.set_shader_parameter("wood_albedo", mats["wood_plank"].albedo_texture)
			sm.set_shader_parameter("wood_rough", mats["wood_plank"].roughness_texture)
			sm.set_shader_parameter("wood_normal", mats["wood_plank"].normal_texture)
			sm.set_shader_parameter("iron_albedo", mats["wrought_iron"].albedo_texture)
			sm.set_shader_parameter("iron_rough", mats["wrought_iron"].roughness_texture)
			sm.set_shader_parameter("iron_normal", mats["wrought_iron"].normal_texture)
			sm.set_shader_parameter("cobble_albedo", mats["cobble_floor"].albedo_texture)
			sm.set_shader_parameter("cobble_rough", mats["cobble_floor"].roughness_texture)
			sm.set_shader_parameter("cobble_normal", mats["cobble_floor"].normal_texture)
			mi.material_override = sm
	for c in node.get_children():
		_visit_and_apply_shader(c, shader, mats)


# ============================================================
#  5. WORLD ENVIRONMENT
# ============================================================
func _build_environment(root: Node3D) -> void:
	var we := WorldEnvironment.new()
	we.name = "GuildEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.22, 0.34)
	sky_mat.sky_horizon_color = Color(0.52, 0.40, 0.32)
	sky_mat.ground_bottom_color = Color(0.10, 0.09, 0.08)
	sky_mat.ground_horizon_color = Color(0.28, 0.22, 0.18)
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.38, 0.34, 0.32)
	env.ambient_light_energy = 0.55

	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.08
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.8
	env.glow_enabled = true
	env.glow_intensity = 0.65
	env.glow_bloom = 0.22
	env.glow_hdr_threshold = 1.05

	we.environment = env
	root.add_child(we)


# ============================================================
#  6. PENCAHAYAAN (LENTERA, CHANDELIER 2 TINGKAT, HEARTH, INTERIOR)
# ============================================================
func _build_lighting(root: Node3D, flicker_script: Script) -> Node3D:
	var lighting := Node3D.new()
	lighting.name = "GuildLighting"
	if flicker_script:
		lighting.set_script(flicker_script)
	root.add_child(lighting)

	var warm_candle := Color(1.0, 0.68, 0.30)
	var warm_lantern := Color(1.0, 0.64, 0.26)
	var hearth_fire := Color(1.0, 0.45, 0.14)

	# --- A. LENTERA EKSTERIOR ---
	_add_omni(lighting, "Lantern_FrontDoor_L", Vector3(-1.75, 2.45, 8.85), warm_lantern, 3.2, 7.5, true)
	_add_omni(lighting, "Lantern_FrontDoor_R", Vector3(1.75, 2.45, 8.85), warm_lantern, 3.2, 7.5, true)
	_add_omni(lighting, "Lantern_Terrace_L", Vector3(-3.55, 2.95, 9.65), warm_lantern, 2.2, 6.0, false)
	_add_omni(lighting, "Lantern_Terrace_R", Vector3(3.55, 2.95, 9.65), warm_lantern, 2.2, 6.0, false)

	_add_omni(lighting, "Lantern_LeftPorch_Lower", Vector3(-11.1, 2.75, 8.35), warm_lantern, 2.4, 6.5, false)
	_add_omni(lighting, "Lantern_RightPorch_Lower", Vector3(11.1, 2.75, 8.35), warm_lantern, 2.4, 6.5, false)
	_add_omni(lighting, "Lantern_LeftBalcony_Edge", Vector3(-13.1, 3.2, 4.6), warm_lantern, 2.0, 6.0, false)
	_add_omni(lighting, "Lantern_RightBalcony_Edge", Vector3(13.1, 3.2, 4.6), warm_lantern, 2.0, 6.0, false)
	_add_omni(lighting, "Lantern_Exterior_QuestBoard", Vector3(-8.6, 2.5, 9.8), warm_lantern, 2.0, 5.5, false)

	_add_omni(lighting, "Lantern_UpperCorner_L", Vector3(-11.1, 6.1, 8.55), warm_lantern, 2.0, 6.0, false)
	_add_omni(lighting, "Lantern_UpperCorner_R", Vector3(11.1, 6.1, 8.55), warm_lantern, 2.0, 6.0, false)
	_add_omni(lighting, "Lantern_BackDoor", Vector3(0.0, 2.45, -8.75), warm_lantern, 2.4, 6.5, false)

	# --- B. CHANDELIER 2 TINGKAT DI VOID TENGAH ---
	var ch_y := 5.85
	_add_omni(lighting, "Chandelier_Core", Vector3(0.0, ch_y + 0.15, 0.0), warm_candle, 3.0, 9.5, true)
	for i in 5:
		var ang: float = TAU * float(i) / 5.0
		var pos := Vector3(cos(ang) * 1.88, ch_y + 0.25, sin(ang) * 1.88)
		_add_omni(lighting, "Chandelier_Top_%d" % i, pos, warm_candle, 1.15, 5.0, false)
	for i in 3:
		var ang: float = TAU * (float(i) + 0.5) / 3.0
		var pos := Vector3(cos(ang) * 1.20, ch_y - 0.28, sin(ang) * 1.20)
		_add_omni(lighting, "Chandelier_Low_%d" % i, pos, warm_candle, 0.95, 4.5, false)

	# --- C. HEARTH / FIREPLACE ---
	_add_omni(lighting, "Hearth_Fire_L", Vector3(-9.2, 1.55, -4.5), hearth_fire, 4.2, 8.5, true)
	_add_omni(lighting, "Hearth_Fire_R", Vector3(9.2, 1.55, -4.5), hearth_fire, 4.2, 8.5, true)

	# --- D. INTERIOR LANTAI 1 ---
	_add_omni(lighting, "Lantern_Reception", Vector3(0.0, 3.15, 1.8), warm_lantern, 2.4, 7.5, true)
	_add_omni(lighting, "Lantern_QuestBoard_1", Vector3(-6.2, 2.75, 3.2), warm_lantern, 2.2, 6.5, false)
	_add_omni(lighting, "Lantern_QuestBoard_2", Vector3(-6.2, 2.75, -3.2), warm_lantern, 2.0, 6.5, false)
	_add_omni(lighting, "Lantern_Tavern_1", Vector3(5.6, 2.95, 4.6), warm_lantern, 2.3, 7.0, true)
	_add_omni(lighting, "Lantern_Tavern_2", Vector3(6.2, 2.85, 0.5), warm_lantern, 2.0, 6.5, false)
	_add_omni(lighting, "Lantern_Armory_1", Vector3(6.2, 2.85, -4.2), warm_lantern, 2.2, 6.5, false)
	_add_omni(lighting, "Lantern_Stairs_L", Vector3(-3.6, 2.45, -3.5), warm_lantern, 1.8, 5.5, false)
	_add_omni(lighting, "Lantern_Stairs_R", Vector3(3.6, 2.45, -3.5), warm_lantern, 1.8, 5.5, false)

	# --- E. INTERIOR LANTAI 2 ---
	_add_omni(lighting, "Lantern_Office_GM", Vector3(-7.4, 7.15, -4.4), warm_lantern, 2.4, 6.8, true)
	_add_omni(lighting, "Lantern_Council", Vector3(-7.4, 7.15, 2.2), warm_lantern, 2.2, 6.5, false)
	_add_omni(lighting, "Lantern_Dormitory", Vector3(7.4, 7.15, -3.8), warm_lantern, 2.2, 6.5, false)
	_add_omni(lighting, "Lantern_Infirmary", Vector3(7.4, 7.15, 2.4), warm_lantern, 2.2, 6.5, false)
	_add_omni(lighting, "Lantern_Gallery_L", Vector3(-4.4, 7.2, -2.0), warm_lantern, 1.6, 5.0, false)
	_add_omni(lighting, "Lantern_Gallery_R", Vector3(4.4, 7.2, 1.0), warm_lantern, 1.6, 5.0, false)

	return lighting


func _add_omni(parent: Node3D, nname: String, pos: Vector3, col: Color, energy: float, rng: float, shadow: bool) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.name = nname
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	l.omni_attenuation = 1.35
	l.shadow_enabled = shadow
	l.shadow_bias = 0.08
	l.light_specular = 0.65
	parent.add_child(l)
	return l
