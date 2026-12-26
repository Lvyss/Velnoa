shader_type spatial;
// Overlay jalan batu (Plaza & Cobble) dan jalan tanah kota Elderbrook di atas GreenhollowTerrain.
// Berbagi tekstur dirt 1024x1024 + formula anti-tiling + palet warna 100% IDENTIK
// dengan greenhollow_terrain.gdshader agar sambungan di gerbang kota 100% menyatu tanpa belang!
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D mask_tex : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;
global uniform vec4 valtheria_cloud_params;

uniform sampler2D dirt_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D dirt_hr : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D cobble_albedo : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D cobble_hr : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform sampler2D plaza_albedo : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D plaza_normal : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D plaza_hr : hint_default_white, filter_linear_mipmap, repeat_disable;

uniform float dirt_tile_m = 4.6;
uniform float cobble_tile_m = 2.0;

uniform vec2 plaza_center = vec2(0.0, 4.6);
uniform float plaza_radius = 8.6;
uniform float plaza_tex_half = 10.0;

uniform float warp_strength : hint_range(0.0, 1.0) = 0.18;
uniform float macro_variation : hint_range(0.0, 0.4) = 0.12;
uniform float dirt_edge_noise : hint_range(0.0, 1.8) = 0.85;
uniform float cobble_edge_noise : hint_range(0.0, 1.0) = 0.26;
uniform float blend_depth_cobble : hint_range(0.01, 0.25) = 0.055;

uniform float normal_strength : hint_range(0.0, 3.0) = 1.25;
uniform float parallax_depth : hint_range(0.0, 0.18) = 0.065;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.68;
uniform vec4 tint_dirt : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 tint_cobble : source_color = vec4(1.05, 1.02, 0.96, 1.0);

varying vec2 v_local_xz;
varying vec2 v_world;
varying vec3 v_world3;
varying float v_cam_dist;

vec2 rot37(vec2 p) {
	return vec2(p.x * 0.7986355 - p.y * 0.6018150, p.x * 0.6018150 + p.y * 0.7986355);
}

void vertex() {
	vec3 wp3 = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world = wp3.xz;
	v_world3 = wp3;
	v_local_xz = (UV - vec2(0.5)) * 128.0;
	v_cam_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	// 0. Early-out lubang rumput tengah plaza & piksel kosong SEBELUM fetch noise apa pun!
	float dist_plaza_center = length(v_local_xz - plaza_center);
	if (dist_plaza_center < 2.02) {
		discard;
	}
	vec4 mask = texture(mask_tex, UV);
	if (max(mask.r, mask.g) < 0.015) {
		discard;
	}

	float detail_t = 1.0 - smoothstep(15.0, 40.0, v_cam_dist);
	float nrm_t = 1.0 - smoothstep(11.0, 22.0, v_cam_dist);
	float para_t = 1.0 - smoothstep(10.0, 19.0, v_cam_dist);

	// Skala noise identik dengan greenhollow_terrain.gdshader (hemat fetch n_fine saat jauh!)
	vec4 n_med  = texture(noise_lut, v_world * 0.015 + vec2(0.31, 0.67));
	vec4 n_far  = texture(noise_lut, v_world * 0.0055 + vec2(0.73, 0.19));
	vec4 n_fine = (detail_t > 0.01 || mask.g > 0.015) ? texture(noise_lut, v_world * 0.048) : vec4(0.5);

	vec2 uv_warp = (n_med.rg - 0.5) * warp_strength;
	float edge_n = (n_fine.r - 0.5) * 0.45 * detail_t + (n_med.g - 0.5) * 0.40 + (n_far.b - 0.5) * 0.15;

	float dirt_band = smoothstep(0.01, 0.24, mask.r) * (1.0 - smoothstep(0.84, 0.99, mask.r));
	float w_d = clamp(mask.r + edge_n * dirt_edge_noise * dirt_band, 0.0, 1.0);

	float cob_band = smoothstep(0.02, 0.25, mask.g) * (1.0 - smoothstep(0.82, 0.99, mask.g));
	float c_n = (n_med.b - 0.5) * 0.55 + (n_fine.g - 0.5) * 0.45;
	float w_c = clamp(mask.g + c_n * cobble_edge_noise * cob_band, 0.0, 1.0);

	float road_cov = max(w_d, w_c);
	if (road_cov < 0.02) {
		discard;
	}

	// --- Layer 1: Jalan Tanah (LEWATI 100% jika tertutup batu, & melunak ke warna makro saat jauh!) ---
	const vec3 DIRT_MEAN_COL = vec3(0.6059, 0.5159, 0.3390);
	vec3 d_alb = DIRT_MEAN_COL;
	vec3 d_nrm = vec3(0.5, 0.5, 1.0);
	vec3 d_hr = vec3(0.88, 0.45, 0.88);
	if (w_c < 0.995) {
		if (detail_t > 0.005) {
			vec2 uv_d1 = v_world / dirt_tile_m + uv_warp * 0.85;
			d_alb = mix(DIRT_MEAN_COL, texture(dirt_albedo, uv_d1).rgb, detail_t) * tint_dirt.rgb;
			if (nrm_t > 0.01 || w_c > 0.005) {
				d_nrm = texture(dirt_normal, uv_d1).rgb;
				d_hr  = texture(dirt_hr, uv_d1).rgb;
			}
		} else {
			d_alb = DIRT_MEAN_COL * tint_dirt.rgb;
		}
		float dv = n_med.g * 0.55 + n_far.a * 0.45;
		float center_lift = smoothstep(0.45, 0.95, mask.r) * 0.08;
		d_alb *= mix(vec3(0.92, 0.89, 0.84), vec3(1.08, 1.05, 0.98), clamp(dv + center_lift, 0.0, 1.0));
	}

	vec3 out_alb = d_alb;
	vec3 out_nrm = d_nrm;
	float out_rgh = d_hr.r;
	float out_ao = d_hr.b;
	float out_spec = 0.09;
	float cob_w_final = 0.0;

	// --- Layer 2: Jalan Batu (Plaza Polar-UV & Cobble — 100% 1 Tekstur HD 512px/m, 0 patah-patah!) ---
	if (w_c > 0.005) {
		vec2 dp0 = v_local_xz - plaza_center;
		float r_p0 = length(dp0);
		float is_plaza = 1.0 - smoothstep(plaza_radius - 0.04, plaza_radius + 0.04, r_p0);

		// Polar UV untuk Plaza: memetakan lingkaran langsung ke tekstur cobble HD (512 px/m)!
		// Jumlah batu per cincin dibulatkan ke kelipatan 4 (1 tile cobble = 4 batu) agar 100% seamless 360 derajat!
		float ring_w = cobble_tile_m * 0.25; // 0.50 m per cincin (identik ukuran batu cobble!)
		float ring_idx = floor(r_p0 / ring_w);
		float r_mid = (ring_idx + 0.5) * ring_w;
		float tiles_around = max(2.0, round((6.2831853 * r_mid) / cobble_tile_m));
		float ang01 = (atan(dp0.y, dp0.x) + 3.14159265) / 6.2831853;
		vec2 uv_p0 = vec2(ang01 * tiles_around + fract(ring_idx * 0.37), r_p0 / cobble_tile_m);
		vec2 uv_c0 = v_world / cobble_tile_m;

		vec2 uv_use = (is_plaza >= 0.5) ? uv_p0 : uv_c0;
		if (para_t > 0.01) {
			vec3 cam_w = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
			vec3 vdir = normalize(cam_w - v_world3);
			vec2 p_ray = vdir.xz / max(abs(vdir.y), 0.45) * parallax_depth * para_t;
			float h0 = texture(cobble_hr, uv_use).g;
			vec2 shift = p_ray * (1.0 - h0);
			if (is_plaza >= 0.5) {
				vec2 dp_s = dp0 - shift;
				float r_s = length(dp_s);
				float ang_s = (atan(dp_s.y, dp_s.x) + 3.14159265) / 6.2831853;
				uv_use = vec2(ang_s * tiles_around + fract(ring_idx * 0.37), r_s / cobble_tile_m);
			} else {
				uv_use = (v_world - shift) / cobble_tile_m;
			}
		}

		vec3 c_alb = texture(cobble_albedo, uv_use).rgb;
		vec3 c_nrm = vec3(0.5, 0.5, 1.0);
		vec3 c_hr = vec3(0.76, 0.55, 0.85);
		bool need_stone_nh = (nrm_t > 0.01) || (w_c < 0.995);
		if (need_stone_nh) {
			c_nrm = texture(cobble_normal, uv_use).rgb;
			c_hr = texture(cobble_hr, uv_use).rgb;
		}
		// Garis celah semen tipis alami tepat di cincin terluar plaza (radius 8.6 m) agar tidak ada ghosting!
		float border_seam = 1.0 - smoothstep(0.0, 0.045, abs(r_p0 - plaza_radius));
		c_alb *= mix(1.0, 0.52, border_seam);
		c_hr.g *= mix(1.0, 0.25, border_seam);
		c_hr.b *= mix(1.0, 0.55, border_seam);

		float c_shade = 1.0 + (n_fine.a - 0.5) * 2.0 * (macro_variation * 0.45);
		c_alb *= tint_cobble.rgb * c_shade;

		if (w_c >= 0.995) {
			out_alb = c_alb;
			out_nrm = c_nrm;
			out_rgh = c_hr.r;
			out_ao = c_hr.b;
			out_spec = 0.25;
			cob_w_final = 1.0;
		} else {
			// Angkat kekuatan inti jalur cobble agar chamfer & celah gelapnya tampil utuh, lalu contact-AO di tanah sekitar batu agar tidak ngambang!
			float wc_core = smoothstep(0.06, 0.56, w_c);
			float hc = c_hr.g + wc_core * 1.15;
			float h_under = d_hr.g * 0.65 + (1.0 - wc_core);
			float hmax_c = max(hc, h_under) - blend_depth_cobble;
			vec2 b_c = max(vec2(hc, h_under) - vec2(hmax_c), vec2(0.0));
			b_c /= (b_c.x + b_c.y + 1e-5);

			// Contact shadow di tanah tepat di celah & pinggir batu (membuat batu tertanam kokoh, tidak melayang)
			float stone_rim = smoothstep(0.05, 0.55, c_hr.g) * (1.0 - b_c.x) * wc_core;
			float groove_ao = mix(1.0, 0.46, clamp(stone_rim + (1.0 - c_hr.b) * wc_core * (1.0 - b_c.x), 0.0, 1.0));
			vec3 d_grounded = d_alb * groove_ao;

			out_alb = c_alb * b_c.x + d_grounded * b_c.y;
			out_nrm = c_nrm * b_c.x + d_nrm * b_c.y;
			out_rgh = c_hr.r * b_c.x + d_hr.r * b_c.y;
			out_ao = c_hr.b * b_c.x + (d_hr.b * groove_ao) * b_c.y;
			out_spec = mix(out_spec, 0.35, b_c.x);
			cob_w_final = b_c.x;
		}
	}

	// Tepian tanah membaur organik lembut (feathered painterly) ke rumput GreenhollowTerrain di bawahnya
	float dirt_alpha = smoothstep(0.12, 0.86, w_d * (0.56 + d_hr.g * 0.42 + n_fine.r * 0.32));
	float cob_alpha = smoothstep(0.02, 0.25, w_c);
	float final_alpha = clamp(max(dirt_alpha, cob_alpha), 0.0, 1.0);
	if (final_alpha < 0.015) {
		discard;
	}

	// Bayangan awan melintasi jalan kota & plaza (1 texture fetch hemat, 100% menyatu dgn terrain!)
	if (valtheria_cloud_params.y > 0.01) {
		vec2 cl_uv = v_world * 0.0022 + vec2(TIME * valtheria_cloud_params.z, TIME * valtheria_cloud_params.w);
		vec4 cl_s = texture(noise_lut, cl_uv);
		float cl_n = cl_s.r * 0.68 + cl_s.g * 0.32;
		float cl_t0 = mix(0.76, 0.34, valtheria_cloud_params.x);
		float cl_t1 = mix(0.95, 0.68, valtheria_cloud_params.x);
		float cl_shd = smoothstep(cl_t0, cl_t1, cl_n);
		out_alb *= mix(vec3(1.0), vec3(0.58, 0.64, 0.75), cl_shd * valtheria_cloud_params.y);
	}

	// Identik 100% dgn greenhollow_terrain.gdshader untuk area tanah (1.05 / 0.50 / 0.09 / 0.78),
	// dan tetap tajam penuh untuk jalan batu/plaza!
	ALBEDO = out_alb;
	if (nrm_t > 0.005) {
		NORMAL_MAP = normalize(out_nrm * 2.0 - 1.0) * 0.5 + 0.5;
		NORMAL_MAP_DEPTH = mix(1.05, normal_strength, cob_w_final) * nrm_t;
	}
	ROUGHNESS = clamp(out_rgh, 0.08, 1.0);
	SPECULAR = out_spec;
	METALLIC = 0.0;
	AO = mix(1.0, out_ao, mix(0.50, ao_strength, cob_w_final));
	AO_LIGHT_AFFECT = mix(0.78, 0.80, cob_w_final);
	ALPHA = final_alpha;
}
