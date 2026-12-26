shader_type sky;

// Langit & Awan Multi-Tipe Realistis Valtheria (100% gl_compatibility, hemat GPU).
// Perbaikan fisika nyata:
//   - Proporsi atmosfer tinggi & luas (R_EARTH=600, awan di 3,2..6,2 km) -> awan tinggi jauh di langit,
//     mengecil natural ke cakrawala, TIDAK pernah dekat di depan muka!
//   - Multiple-Scattering Beer-Lambert (2-oktaf): bagian dalam awan TIDAK pernah hitam pekat!
//     Sisi matahari menyala emas-oranye/putih, sisi teduh tetap lembut biru-abu / ungu-senja bercahaya!
//   - Altocumulus berombak berserat halus (FBM terpilin, BUKAN bintik bulat!) + Cumulus kembang kol lembut
//     + Cirrus tipis tinggi, tanpa bintik noise kasar / tanpa lapis tangga!

uniform sampler2D cloud_lut : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;

uniform vec3 sky_top_col : source_color = vec3(0.14, 0.34, 0.68);
uniform vec3 sky_horizon_col : source_color = vec3(0.76, 0.50, 0.34);
uniform vec3 ground_col : source_color = vec3(0.14, 0.18, 0.24);

uniform vec3 sun_disc_col : source_color = vec3(1.0, 0.80, 0.48);
uniform vec3 cloud_lit_col : source_color = vec3(1.0, 0.68, 0.32);
uniform vec3 cloud_fire_col : source_color = vec3(0.98, 0.42, 0.18);
uniform vec3 cloud_shadow_col : source_color = vec3(0.32, 0.28, 0.42);
uniform vec3 cloud_ambient_col : source_color = vec3(0.52, 0.42, 0.54);

uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.56;
uniform float cumulus_weight : hint_range(0.0, 1.0) = 0.78;
uniform float strato_weight : hint_range(0.0, 1.0) = 0.55;
uniform float cirrus_weight : hint_range(0.0, 1.0) = 0.65;
uniform float cloud_density : hint_range(0.2, 4.0) = 1.45;
uniform float cloud_speed : hint_range(0.0, 0.15) = 0.0055;
uniform vec2 cloud_seed = vec2(0.13, 0.47);
uniform float sun_halo_strength : hint_range(0.0, 2.0) = 0.75;
uniform float night_amount : hint_range(0.0, 1.0) = 0.0;
uniform float sky_energy : hint_range(0.2, 2.0) = 0.86;

global uniform vec3 valtheria_sun_dir;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float shell_intersect(float r_earth, float r_shell, float rdy) {
	float b = r_earth * rdy;
	float c = r_shell * r_shell - r_earth * r_earth;
	return -b + sqrt(max(b * b + c, 0.0));
}

// Cumulus 3D lembut & tinggi di langit (Perlin-Worley halus, variasi tinggi lokal, 0 bintik bulat!)
float cumulus_density(vec2 p_xz, float h_frac, float cov, float cum_w) {
	if (cum_w < 0.02) {
		return 0.0;
	}
	vec2 wind_main = vec2(TIME * cloud_speed, TIME * cloud_speed * 0.42);
	vec2 wind_morph = vec2(TIME * cloud_speed * 1.38, -TIME * cloud_speed * 0.28);

	// Skala tinggi langit jauh di atas kepala (perspektif atmosfer tinggi natural)
	vec2 macro_uv = p_xz * 0.0052 + wind_main + cloud_seed;
	vec4 w_tex = texture(noise_lut, macro_uv * 0.55 + vec2(0.27, 0.61));
	vec2 warp = (w_tex.rg - 0.5) * 0.14;

	// Variasi ketinggian lokal acak: ada cumulus rendah lembut (0.45) & congestus menjulang (1.0)!
	float local_top = mix(0.46, 1.00, smoothstep(0.24, 0.78, w_tex.b));
	if (h_frac > local_top) {
		return 0.0;
	}
	float hn = h_frac / max(local_top, 0.1);
	float height_grad = smoothstep(0.0, 0.16, hn) * smoothstep(1.0, 0.42, hn);
	if (height_grad <= 0.001) {
		return 0.0;
	}

	// Gabungan FBM lembut (noise_lut) + kubah kembang kol (cloud_lut) agar natural dan tidak seperti bola!
	vec4 n_soft = texture(noise_lut, macro_uv + warp + vec2(h_frac * 0.012, -h_frac * 0.009));
	vec4 c_puff = texture(cloud_lut, macro_uv * 1.35 + warp * 0.7 + vec2(h_frac * 0.018, -h_frac * 0.012));
	vec4 n_fine = texture(noise_lut, p_xz * 0.036 + wind_morph - warp * 0.4 + cloud_seed * 1.5 + vec2(h_frac * 0.04, 0.0));

	float macro_shape = smoothstep(0.24, 0.76, n_soft.r) * 0.60 + c_puff.r * 0.26 + smoothstep(0.22, 0.78, n_soft.g) * 0.14;
	float taper = mix(0.0, 0.22, smoothstep(0.32, 0.96, hn));
	float eff_cov = cov * (0.48 + 0.52 * cum_w);
	float thresh = mix(0.68, 0.28, eff_cov) + taper;
	float base_m = clamp((macro_shape - thresh) / max(1.0 - thresh, 0.10), 0.0, 1.0);
	base_m *= height_grad;
	if (base_m <= 0.001) {
		return 0.0;
	}

	// Erosi pinggiran lembut & bertekstur awan (bukan tajam kaku!)
	float fine_erode = (1.0 - c_puff.g) * 0.42 + smoothstep(0.20, 0.80, n_fine.b) * 0.58;
	float edge_w = mix(0.48, 0.08, smoothstep(0.15, 0.78, base_m));
	float d = clamp(base_m - fine_erode * edge_w * 0.58, 0.0, 1.0);
	return smoothstep(0.0, 0.36, d);
}

// Altocumulus / Stratocumulus Menengah (serat berombak pecah-pecah lembut seperti Foto 1 — BUKAN bintik bulat!)
float altocumulus_density(vec2 p_xz, float cov, float str_w) {
	if (str_w < 0.02) {
		return 0.0;
	}
	vec2 wind = vec2(TIME * cloud_speed * 0.72, TIME * cloud_speed * 0.32);
	vec2 uv = p_xz * 0.0068 + wind + cloud_seed * 2.1;
	vec4 w = texture(noise_lut, uv * 0.45 + vec2(0.63, 0.17));
	vec2 warp = (w.rg - 0.5) * 0.26;

	// Pakai FBM noise_lut terpilin memanjang searah angin -> bentuk serpihan awan senja alami!
	vec4 a1 = texture(noise_lut, (uv + warp) * vec2(0.90, 1.65));
	vec4 a2 = texture(noise_lut, (p_xz * 0.044 + wind * 1.25 - warp * 0.6) * vec2(1.15, 1.85));

	float patch_mask = smoothstep(0.24, 0.76, w.a);
	float raw = smoothstep(0.22, 0.78, a1.r) * 0.48
		+ smoothstep(0.22, 0.78, a1.g) * 0.26
		+ smoothstep(0.20, 0.80, a2.b) * 0.16
		+ smoothstep(0.20, 0.80, a2.a) * 0.10;
	float eff = cov * str_w * (0.50 + 0.65 * patch_mask);
	float th = mix(0.70, 0.28, clamp(eff, 0.0, 1.0));
	float d = clamp((raw - th) / max(1.0 - th, 0.10), 0.0, 1.0);
	return smoothstep(0.02, 0.55, d);
}

float hg_phase(float cos_theta, float g) {
	float g2 = g * g;
	return (1.0 - g2) / (4.0 * 3.14159265 * pow(max(1.0 + g2 - 2.0 * g * cos_theta, 0.001), 1.5));
}

void sky() {
	vec3 rd = normalize(EYEDIR);
	vec3 sdir = normalize(valtheria_sun_dir);
	float sun_dot = max(dot(rd, sdir), 0.0);
	float low_sun = smoothstep(0.45, 0.05, sdir.y) * (1.0 - night_amount);

	// 1. Gradien langit Rayleigh natural
	float up = clamp(rd.y, 0.0, 1.0);
	float hor_t = pow(1.0 - up, 2.2);
	vec3 sky_col = mix(sky_top_col, sky_horizon_col, hor_t);

	float sun_glow_wide = pow(sun_dot, 8.0) * 0.14 * sun_halo_strength;
	float sun_glow_tight = pow(sun_dot, 84.0) * 0.32 * sun_halo_strength;
	float hor_warmth = pow(1.0 - up, 4.0) * pow(sun_dot, 3.0) * 0.16 * sun_halo_strength;
	sky_col += sun_disc_col * (sun_glow_wide + sun_glow_tight + hor_warmth) * (1.0 - night_amount * 0.78);

	if (rd.y < 0.0) {
		float g_t = clamp(-rd.y * 5.0, 0.0, 1.0);
		sky_col = mix(sky_horizon_col * 0.78, ground_col, smoothstep(0.0, 1.0, g_t));
	}

	if (AT_CUBEMAP_PASS) {
		COLOR = sky_col * sky_energy;
	} else {
		// 2. Bintang kelap-kelip & Bulan berkawah saat malam
		if (night_amount > 0.02 && rd.y > 0.02) {
			vec2 star_uv = rd.xz / (rd.y + 0.35) * 160.0;
			vec2 sid = floor(star_uv);
			vec2 sf = fract(star_uv) - 0.5;
			float sr = hash21(sid);
			if (sr > 0.968) {
				float sd = length(sf);
				float twinkle = 0.65 + 0.35 * sin(TIME * (2.2 + sr * 4.5) + sr * 50.0);
				float star_b = smoothstep(0.24, 0.02, sd) * twinkle * smoothstep(0.04, 0.32, rd.y);
				vec3 star_tint = mix(vec3(0.75, 0.86, 1.0), vec3(1.0, 0.92, 0.78), fract(sr * 37.0));
				sky_col += star_tint * star_b * night_amount * 1.25;
			}
		}

		// Cakram Matahari / Bulan
		if (rd.y > -0.05) {
			if (night_amount < 0.55) {
				float sun_disc = smoothstep(0.9990, 0.99955, dot(rd, sdir)) * (1.0 - night_amount * 1.8);
				sky_col = mix(sky_col, sun_disc_col * 1.65, sun_disc);
			} else {
				float moon_d = dot(rd, sdir);
				float moon_disc = smoothstep(0.9990, 0.99945, moon_d);
				if (moon_disc > 0.001) {
					vec3 m_r = normalize(cross(vec3(0.0, 1.0, 0.0), sdir));
					vec3 m_u = cross(sdir, m_r);
					vec2 m_uv = vec2(dot(rd - sdir, m_r), dot(rd - sdir, m_u)) * 18.0;
					float crater = 0.76 + 0.24 * texture(noise_lut, m_uv * 0.22 + vec2(0.31, 0.17)).g;
					sky_col = mix(sky_col, vec3(0.88, 0.93, 1.0) * crater * 1.45, moon_disc * smoothstep(0.45, 0.85, night_amount));
				}
				sky_col += vec3(0.36, 0.54, 0.88) * pow(sun_dot, 48.0) * 0.28 * night_amount;
			}
		}

		// 3. LAPISAN 1: AWAN CIRRUS TINGGI (serat halus tinggi di 16 km)
		if (rd.y > 0.035 && cirrus_weight > 0.02) {
			float t_cir = shell_intersect(600.0, 616.0, rd.y);
			vec2 c_uv = (rd.xz * t_cir) * 0.0065 + vec2(TIME * cloud_speed * 0.42, TIME * cloud_speed * 0.18) + cloud_seed * 0.7;
			vec4 cw = texture(noise_lut, c_uv * 0.5);
			vec4 cn = texture(noise_lut, (c_uv + (cw.rg - 0.5) * 0.20) * vec2(0.80, 2.7));
			float cir = smoothstep(0.52, 0.82, cn.r * 0.62 + cn.b * 0.38) * smoothstep(0.035, 0.20, rd.y) * 0.34 * cirrus_weight;
			vec3 cir_col = mix(cloud_ambient_col, mix(cloud_lit_col, cloud_fire_col, low_sun * 0.45), 0.65 + 0.35 * pow(sun_dot, 2.0));
			sky_col = mix(sky_col, cir_col, cir);
		}

		// 4. LAPISAN 2: ALTOCUMULUS / STRATOCUMULUS MENENGAH (tinggi 12,5 km agar terasa jauh!)
		if (rd.y > 0.025 && strato_weight > 0.02 && cloud_coverage > 0.04) {
			float t_alto = shell_intersect(600.0, 612.5, rd.y);
			vec2 a_xz = rd.xz * t_alto;
			float ad = altocumulus_density(a_xz, cloud_coverage, strato_weight);
			if (ad > 0.008) {
				float ad_s1 = altocumulus_density(a_xz + sdir.xz * 3.2, cloud_coverage, strato_weight);
				float a_occ = ad_s1;
				// Multiple scattering -> tidak pernah hitam mati!
				float a_lit = clamp(max(exp(-a_occ * 1.55), exp(-a_occ * 0.40) * 0.45) * (0.65 + 0.50 * pow(sun_dot, 1.4)), 0.0, 1.18);

				float thin_edge = (1.0 - smoothstep(0.22, 0.82, ad)) * 0.62 + 0.38;
				float fire_w = low_sun * thin_edge * clamp(0.35 + 0.78 * pow(sun_dot, 1.2), 0.0, 1.15);
				vec3 lit_tone = mix(cloud_lit_col, cloud_fire_col, clamp(low_sun * 0.68, 0.0, 0.82));

				vec3 a_dark = mix(cloud_shadow_col, cloud_ambient_col, 0.48);
				vec3 a_col = mix(a_dark, lit_tone, smoothstep(0.08, 0.85, a_lit));
				a_col = mix(a_col, cloud_fire_col * 1.08, clamp(fire_w * (1.0 - a_occ * 0.52) * 0.65, 0.0, 0.75));

				float a_alpha = clamp(ad * 0.85, 0.0, 0.88) * smoothstep(0.025, 0.16, rd.y);
				vec3 a_blend = mix(sky_horizon_col * 0.94, a_col, smoothstep(0.025, 0.22, rd.y));
				sky_col = mix(sky_col, a_blend, a_alpha);
			}
		}

		// 5. LAPISAN 3: CUMULUS 3D TINGGI DI LANGIT (R_BASE=603.2..606.4 -> skala real-world jauh & megah!)
		if (rd.y > 0.025 && cumulus_weight > 0.02 && cloud_coverage > 0.02) {
			const float R_EARTH = 600.0;
			const float R_BASE = 609.0;
			const float R_TOP = 613.5;
			const float THICK = R_TOP - R_BASE;

			float t_start = shell_intersect(R_EARTH, R_BASE, rd.y);
			float t_end = shell_intersect(R_EARTH, R_TOP, rd.y);
			float march_len = min(t_end - t_start, 24.0);

			const int STEPS = 6;
			float dt = march_len / float(STEPS);

			float phase = mix(hg_phase(dot(rd, sdir), 0.60) * 0.90, hg_phase(dot(rd, sdir), -0.20), 0.40);
			phase = clamp(phase, 0.34, 1.32);

			vec3 accum_light = vec3(0.0);
			float transmittance = 1.0;

			for (int i = 0; i < STEPS; i++) {
				float t = t_start + (float(i) + 0.5) * dt;
				vec3 wp = vec3(0.0, R_EARTH, 0.0) + rd * t;
				float h_frac = (length(wp) - R_BASE) / THICK;

				float dens = cumulus_density(wp.xz, h_frac, cloud_coverage, cumulus_weight) * cloud_density;
				if (dens > 0.01) {
					// Light-march 1 langkah terkalibrasi (setara 3 langkah, 3x lebih cepat di GPU!)
					float light_opt = 0.0;
					float step_d = 2.25;
					vec2 l_xz = wp.xz + sdir.xz * step_d;
					float l_h = h_frac + (sdir.y * step_d) / THICK;
					if (l_h >= 0.0 && l_h <= 1.0) {
						light_opt = cumulus_density(l_xz, l_h, cloud_coverage, cumulus_weight) * 2.45;
					}

					// Multiple Scattering (kunci awan foto nyata: bahkan sisi belakang tetap memantulkan cahaya langit!)
					float direct_b = exp(-light_opt * 1.55);
					float multi_b = exp(-light_opt * 0.34) * 0.46;
					float ms_beer = max(direct_b, multi_b);
					float powder = 1.0 - exp(-dens * 1.8);
					float sun_lit = clamp(ms_beer * mix(0.82, 1.24, powder) * phase, 0.0, 1.20);

					float h_shade = smoothstep(0.04, 0.82, h_frac);
					vec3 dark_side = mix(cloud_shadow_col, cloud_ambient_col, 0.35 + h_shade * 0.55);
					vec3 lit_side = mix(cloud_lit_col, cloud_fire_col, low_sun * (1.0 - h_shade) * 0.38);
					vec3 sample_col = mix(dark_side, lit_side, smoothstep(0.12, 0.84, sun_lit));
					sample_col += lit_side * max(sun_lit - 0.78, 0.0) * 0.28;

					float step_alpha = 1.0 - exp(-dens * dt * 0.62);
					accum_light += transmittance * sample_col * step_alpha;
					transmittance *= (1.0 - step_alpha);

					if (transmittance < 0.04) {
						break;
					}
				}
			}

			// Awan jauh di cakrawala melunak ke kabut horizon secara perspektif natural (tidak menyentuh tanah!)
			float hor_fade = smoothstep(0.025, 0.16, rd.y);
			float cloud_alpha = (1.0 - transmittance) * hor_fade;
			if (cloud_alpha > 0.001) {
				vec3 cloud_col = accum_light / max(1.0 - transmittance, 0.0001);
				vec3 horizon_blend = mix(sky_horizon_col * 0.95, cloud_col, smoothstep(0.03, 0.24, rd.y));
				sky_col = mix(sky_col, horizon_blend, cloud_alpha);
			}
		}

		COLOR = sky_col * sky_energy;
	}
}
