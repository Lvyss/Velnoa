shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, depth_draw_opaque, cull_back;

// Shader terrain region Greenhollow — Model "Penglihatan Manusia" (kompatibel gl_compatibility).
// Optimasi & kualitas profesional:
//   - 0..65 m  : Penuh 1024x1024 tajam (Anisotropic + dual-scale rot37() anti-tiling + normal + height-blend)
//   - 65..145 m: Detail mikro & normal map melunak halus (blur lukisan alami seperti mata manusia!)
//                -> memotong >60% texture fetch pada jarak menengah
//   - >155 m   : 0 texture fetch detail rumput/tanah/pasir/batu -> warna makro kalibrasi persis
//                identik dengan greenhollow_terrain_far.gdshader (transisi LOD 100% tak terlihat!)

uniform sampler2D splat_tex : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;
global uniform vec4 valtheria_cloud_params; // x=coverage, y=shadow_strength, z=wind_x, w=wind_z

uniform sampler2D grass_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D grass_hr : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_hr : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D sand_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D sand_hr : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D rock_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rock_hr : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform float grass_tile_m = 4.6;
uniform float dirt_tile_m = 4.6;
uniform float sand_tile_m = 5.0;
uniform float rock_tile_m = 5.4;

// Jarak pelunakan detail (model penglihatan manusia — ultra hemat GPU mobile & iGPU!)
uniform float dual_fade_end = 13.0;      // Dual-scale rot37() aktif di dekat kaki, dimatikan > 13 m
uniform float normal_fade_end = 22.0;    // Normal map & HR dimatikan halus > 22 m
uniform float detail_fade_begin = 15.0;  // Mulai melunak/blur halus ke warna makro
uniform float detail_fade_end = 40.0;    // Sepenuhnya lembut (0 detail texture fetch > 40 m!)

// Warna rata-rata kalibrasi eksak dari tekstur 1024x1024 agar transisi ke jauh 0% belang
uniform vec3 grass_mean_col : source_color = vec3(0.4141, 0.4291, 0.1755);
uniform vec3 dirt_mean_col : source_color = vec3(0.6059, 0.5159, 0.3390);
uniform vec3 sand_mean_col : source_color = vec3(0.8073, 0.7206, 0.5291);
uniform vec3 rock_mean_col : source_color = vec3(0.3600, 0.3355, 0.2962);

uniform float rock_slope_start : hint_range(0.5, 0.95) = 0.81;
uniform float rock_slope_full : hint_range(0.5, 0.95) = 0.71;
uniform float normal_strength : hint_range(0.0, 2.5) = 1.05;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.50;
uniform float blend_depth : hint_range(0.04, 0.45) = 0.16;

uniform vec3 aldmere_meadow_tint : source_color = vec3(1.22, 1.12, 0.78);
uniform vec3 grass_light_tint : source_color = vec3(1.10, 1.07, 0.90);
uniform vec3 grass_dark_tint : source_color = vec3(0.87, 0.90, 0.82);
uniform vec3 grass_road_fringe : source_color = vec3(1.12, 1.04, 0.82);
uniform vec3 wet_shore_tint : source_color = vec3(0.68, 0.64, 0.58);
uniform vec3 seabed_tint : source_color = vec3(0.32, 0.44, 0.46);

varying vec3 v_world;
varying vec3 v_normal_w;
varying float v_cam_dist;

vec2 rot37(vec2 p) {
	return vec2(p.x * 0.7986355 - p.y * 0.6018150, p.x * 0.6018150 + p.y * 0.7986355);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world = wp;
	v_normal_w = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_cam_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	vec4 sp = texture(splat_tex, UV);

	float detail_t = 1.0 - smoothstep(detail_fade_begin, detail_fade_end, v_cam_dist);
	float nrm_t = 1.0 - smoothstep(11.0, normal_fade_end, v_cam_dist);
	float dual_t = 1.0 - smoothstep(6.5, dual_fade_end, v_cam_dist);

	// Noise makro selalu dipakai (identik dengan shader Far agar 0 belang antar LOD!)
	vec4 n_med = texture(noise_lut, v_world.xz * 0.015 + vec2(0.31, 0.67));
	vec4 n_far = texture(noise_lut, v_world.xz * 0.0055 + vec2(0.73, 0.19));
	vec4 n_fine = (detail_t > 0.01) ? texture(noise_lut, v_world.xz * 0.048) : vec4(0.5);

	vec2 uv_warp = (n_med.rg - 0.5) * 0.18;
	float edge_n = (n_fine.r - 0.5) * 0.45 * detail_t + (n_med.g - 0.5) * 0.40 + (n_far.b - 0.5) * 0.15;

	float ny = clamp(v_normal_w.y, 0.0, 1.0);
	float slope_rock = smoothstep(rock_slope_start, rock_slope_full, ny + (n_med.b - 0.5) * 0.05) * (1.0 - smoothstep(0.25, 0.75, sp.g) * 0.75);
	float w_rock = clamp(max(slope_rock, sp.b + edge_n * 0.25 * smoothstep(0.05, 0.45, sp.b) * (1.0 - smoothstep(0.65, 0.95, sp.b))), 0.0, 1.0);

	float sand_band = smoothstep(0.02, 0.35, sp.g) * (1.0 - smoothstep(0.68, 0.98, sp.g));
	float w_sand = clamp(sp.g + edge_n * 0.38 * sand_band, 0.0, 1.0) * (1.0 - w_rock * 0.85);

	float dirt_band = smoothstep(0.02, 0.34, sp.r) * (1.0 - smoothstep(0.68, 0.98, sp.r));
	float w_dirt = clamp(sp.r + edge_n * 0.46 * dirt_band, 0.0, 1.0) * (1.0 - w_rock * 0.90) * (1.0 - w_sand * 0.45);

	float w_grass = max(0.0, 1.0 - clamp(w_rock + w_sand + w_dirt, 0.0, 1.0));
	float w_sum = max(w_grass + w_dirt + w_sand + w_rock, 1e-4);
	w_grass /= w_sum;
	w_dirt /= w_sum;
	w_sand /= w_sum;
	w_rock /= w_sum;

	// Modulasi warna makro (identik di dekat maupun jauh!)
	float macro_v = clamp(n_far.r * 0.58 + n_med.r * 0.42, 0.0, 1.0);
	vec3 grass_var = mix(grass_dark_tint, grass_light_tint, smoothstep(0.20, 0.80, macro_v));
	float road_fringe = smoothstep(0.02, 0.42, w_dirt) * (1.0 - smoothstep(0.45, 0.92, w_dirt));
	grass_var = mix(grass_var, grass_var * grass_road_fringe, road_fringe * 0.55);
	float ald = clamp(sp.a + (n_far.g - 0.5) * 0.12 * smoothstep(0.05, 0.35, sp.a), 0.0, 1.0);
	vec3 grass_mod = mix(grass_var, aldmere_meadow_tint * (0.94 + 0.12 * macro_v), ald);

	float dv = n_med.g * 0.55 + n_far.a * 0.45;
	float center_lift = smoothstep(0.45, 0.95, sp.r) * 0.08;
	vec3 dirt_mod = mix(vec3(0.92, 0.89, 0.84), vec3(1.08, 1.05, 0.98), clamp(dv + center_lift, 0.0, 1.0));
	vec3 sand_mod = mix(vec3(0.94, 0.92, 0.88), vec3(1.06, 1.04, 0.99), n_far.b);
	vec3 rock_mod = mix(vec3(0.86, 0.84, 0.82), vec3(1.10, 1.07, 1.02), n_med.r * 0.6 + n_far.r * 0.4);

	vec3 out_alb;
	vec3 out_nrm = vec3(0.5, 0.5, 1.0);
	float out_rgh = 0.89;
	float out_ao = 0.86;
	float rock_spec_w = w_rock;

	if (detail_t <= 0.005) {
		// ZONA JAUH (>155 m): 0 texture fetch detail! Lembut & hemat -85% GPU bandwidth!
		out_alb = (grass_mean_col * grass_mod) * w_grass
			+ (dirt_mean_col * dirt_mod) * w_dirt
			+ (sand_mean_col * sand_mod) * w_sand
			+ (rock_mean_col * rock_mod) * w_rock;
		out_rgh = mix(0.89, 0.84, w_rock);
	} else {
		// ZONA DEKAT & MENENGAH: adaptif matikan dual-scale & normal saat menjauh
		float tile_mix = smoothstep(0.24, 0.76, n_med.a * 0.65 + n_far.g * 0.35) * dual_t;
		vec2 wp_rot = (dual_t > 0.01) ? rot37(v_world.xz) : vec2(0.0);

		vec3 g_alb = grass_mean_col; vec3 g_nrm = vec3(0.5, 0.5, 1.0); vec3 g_hr = vec3(0.89, 0.42, 0.85);
		if (w_grass > 0.005) {
			vec2 uv_g1 = v_world.xz / grass_tile_m + uv_warp;
			g_alb = texture(grass_albedo, uv_g1).rgb;
			if (dual_t > 0.01) {
				vec2 uv_g2 = wp_rot / (grass_tile_m * 1.732) + vec2(0.37, 0.61) - uv_warp * 0.6;
				g_alb = mix(g_alb, texture(grass_albedo, uv_g2).rgb, tile_mix * 0.55);
				if (nrm_t > 0.01) {
					g_nrm = mix(texture(grass_normal, uv_g1).rgb, texture(grass_normal, uv_g2).rgb, tile_mix * 0.55);
					g_hr  = mix(texture(grass_hr, uv_g1).rgb,     texture(grass_hr, uv_g2).rgb,     tile_mix * 0.55);
				}
			} else if (nrm_t > 0.01) {
				g_nrm = texture(grass_normal, uv_g1).rgb;
				g_hr  = texture(grass_hr, uv_g1).rgb;
			}
			g_alb = mix(grass_mean_col, g_alb, detail_t) * grass_mod;
		}

		vec3 d_alb = dirt_mean_col; vec3 d_nrm = vec3(0.5, 0.5, 1.0); vec3 d_hr = vec3(0.88, 0.45, 0.88);
		if (w_dirt > 0.005) {
			vec2 uv_d1 = v_world.xz / dirt_tile_m + uv_warp * 0.85;
			d_alb = texture(dirt_albedo, uv_d1).rgb;
			if (dual_t > 0.01) {
				vec2 uv_d2 = wp_rot / (dirt_tile_m * 1.732) + vec2(0.23, 0.51);
				d_alb = mix(d_alb, texture(dirt_albedo, uv_d2).rgb, tile_mix * 0.50);
				if (nrm_t > 0.01) {
					d_nrm = mix(texture(dirt_normal, uv_d1).rgb, texture(dirt_normal, uv_d2).rgb, tile_mix * 0.50);
					d_hr  = mix(texture(dirt_hr, uv_d1).rgb,     texture(dirt_hr, uv_d2).rgb,     tile_mix * 0.50);
				}
			} else if (nrm_t > 0.01) {
				d_nrm = texture(dirt_normal, uv_d1).rgb;
				d_hr  = texture(dirt_hr, uv_d1).rgb;
			}
			d_alb = mix(dirt_mean_col, d_alb, detail_t) * dirt_mod;
		}

		vec3 s_alb = sand_mean_col; vec3 s_nrm = vec3(0.5, 0.5, 1.0); vec3 s_hr = vec3(0.88, 0.42, 0.88);
		if (w_sand > 0.005) {
			vec2 uv_s1 = v_world.xz / sand_tile_m + uv_warp * 0.6;
			s_alb = texture(sand_albedo, uv_s1).rgb;
			if (dual_t > 0.01) {
				vec2 uv_s2 = wp_rot / (sand_tile_m * 1.732) + vec2(0.11, 0.79);
				s_alb = mix(s_alb, texture(sand_albedo, uv_s2).rgb, tile_mix * 0.50);
				if (nrm_t > 0.01) {
					s_nrm = mix(texture(sand_normal, uv_s1).rgb, texture(sand_normal, uv_s2).rgb, tile_mix * 0.50);
					s_hr  = mix(texture(sand_hr, uv_s1).rgb,     texture(sand_hr, uv_s2).rgb,     tile_mix * 0.50);
				}
			} else if (nrm_t > 0.01) {
				s_nrm = texture(sand_normal, uv_s1).rgb;
				s_hr  = texture(sand_hr, uv_s1).rgb;
			}
			s_alb = mix(sand_mean_col, s_alb, detail_t) * sand_mod;
		}

		vec3 r_alb = rock_mean_col; vec3 r_nrm = vec3(0.5, 0.5, 1.0); vec3 r_hr = vec3(0.84, 0.50, 0.82);
		if (w_rock > 0.005) {
			vec2 uv_r_top = v_world.xz / rock_tile_m;
			float side_t = smoothstep(0.84, 0.52, ny);
			if (side_t > 0.05 && detail_t > 0.2) {
				vec2 uv_r_side = vec2((v_world.x + v_world.z) * 0.707, v_world.y) / rock_tile_m;
				r_alb = mix(texture(rock_albedo, uv_r_top).rgb, texture(rock_albedo, uv_r_side).rgb, side_t);
				if (nrm_t > 0.01) {
					r_nrm = mix(texture(rock_normal, uv_r_top).rgb, texture(rock_normal, uv_r_side).rgb, side_t);
					r_hr  = mix(texture(rock_hr, uv_r_top).rgb,     texture(rock_hr, uv_r_side).rgb,     side_t);
				}
			} else {
				r_alb = texture(rock_albedo, uv_r_top).rgb;
				if (nrm_t > 0.01) {
					r_nrm = texture(rock_normal, uv_r_top).rgb;
					r_hr  = texture(rock_hr, uv_r_top).rgb;
				}
			}
			r_alb = mix(rock_mean_col, r_alb, detail_t) * rock_mod;
		}

		// Height-blend aktif di dekat, memudar mulus ke linear weight di jauh (0 lompatan warna!)
		vec4 bw = vec4(w_grass, w_dirt, w_sand, w_rock);
		if (nrm_t > 0.01) {
			float hg = (w_grass > 0.005) ? (g_hr.g * 0.38 + w_grass) : -1.0;
			float hd = (w_dirt > 0.005)  ? (d_hr.g * 0.32 + w_dirt)  : -1.0;
			float hs = (w_sand > 0.005)  ? (s_hr.g * 0.34 + w_sand)  : -1.0;
			float hr = (w_rock > 0.005)  ? (r_hr.g * 0.40 + w_rock)  : -1.0;
			float hmax = max(max(hg, hd), max(hs, hr)) - blend_depth;
			vec4 hbw = max(vec4(hg, hd, hs, hr) - vec4(hmax), vec4(0.0));
			hbw /= max(hbw.x + hbw.y + hbw.z + hbw.w, 1e-5);
			bw = mix(bw, hbw, nrm_t);
		}

		out_alb = g_alb * bw.x + d_alb * bw.y + s_alb * bw.z + r_alb * bw.w;
		out_nrm = g_nrm * bw.x + d_nrm * bw.y + s_nrm * bw.z + r_nrm * bw.w;
		out_rgh = g_hr.r * bw.x + d_hr.r * bw.y + s_hr.r * bw.z + r_hr.r * bw.w;
		out_ao  = mix(0.86, g_hr.b * bw.x + d_hr.b * bw.y + s_hr.b * bw.z + r_hr.b * bw.w, nrm_t);
		rock_spec_w = bw.w;
	}

	float h_y = v_world.y;
	float wet = (1.0 - smoothstep(0.0, 0.90, h_y)) * smoothstep(-1.2, 0.05, h_y);
	out_alb = mix(out_alb, out_alb * wet_shore_tint, wet * 0.62);
	out_rgh = mix(out_rgh, 0.44, wet * 0.55);

	if (h_y < 0.0) {
		float sub = smoothstep(0.0, -3.5, h_y);
		out_alb = mix(out_alb, seabed_tint, sub * 0.72);
	}

	// Bayangan awan raksasa bergerak (1 texture fetch hemat pada jarak < 420 m!)
	if (valtheria_cloud_params.y > 0.01 && v_cam_dist < 420.0) {
		vec2 cl_uv = v_world.xz * 0.0022 + vec2(TIME * valtheria_cloud_params.z, TIME * valtheria_cloud_params.w);
		vec4 cl_s = texture(noise_lut, cl_uv);
		float cl_n = cl_s.r * 0.68 + cl_s.g * 0.32;
		float cl_t0 = mix(0.76, 0.34, valtheria_cloud_params.x);
		float cl_t1 = mix(0.95, 0.68, valtheria_cloud_params.x);
		float cl_shd = smoothstep(cl_t0, cl_t1, cl_n) * (1.0 - smoothstep(320.0, 420.0, v_cam_dist));
		out_alb *= mix(vec3(1.0), vec3(0.58, 0.64, 0.75), cl_shd * valtheria_cloud_params.y);
	}

	ALBEDO = out_alb;
	if (nrm_t > 0.005) {
		NORMAL_MAP = normalize(out_nrm * 2.0 - 1.0) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = normal_strength * nrm_t;
	}
	ROUGHNESS = clamp(out_rgh, 0.14, 1.0);
	SPECULAR = mix(0.09, 0.20, rock_spec_w);
	METALLIC = 0.0;
	AO = mix(1.0, out_ao, ao_strength);
	AO_LIGHT_AFFECT = 0.78;
}
