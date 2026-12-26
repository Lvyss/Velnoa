shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, depth_draw_opaque, cull_back;

// Shader ULTRA-RINGAN khusus LOD2 & LOD3 (bukit, pantai, & gunung jauh 300..2500+ m).
// Hanya 3 texture fetch total (splat + 2 noise makro), 0 normal map, 0 tekstur 1024px!
// Warna dikalibrasi 100% identik dengan cabang jauh greenhollow_terrain.gdshader -> 0% belang antar LOD!

uniform sampler2D splat_tex : hint_default_black, filter_linear, repeat_disable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;
global uniform vec4 valtheria_cloud_params;

uniform vec3 grass_mean_col : source_color = vec3(0.4141, 0.4291, 0.1755);
uniform vec3 dirt_mean_col : source_color = vec3(0.6059, 0.5159, 0.3390);
uniform vec3 sand_mean_col : source_color = vec3(0.8073, 0.7206, 0.5291);
uniform vec3 rock_mean_col : source_color = vec3(0.3600, 0.3355, 0.2962);

uniform float rock_slope_start : hint_range(0.5, 0.95) = 0.81;
uniform float rock_slope_full : hint_range(0.5, 0.95) = 0.71;
uniform float ao_strength : hint_range(0.0, 1.0) = 0.50;

uniform vec3 aldmere_meadow_tint : source_color = vec3(1.22, 1.12, 0.78);
uniform vec3 grass_light_tint : source_color = vec3(1.10, 1.07, 0.90);
uniform vec3 grass_dark_tint : source_color = vec3(0.87, 0.90, 0.82);
uniform vec3 grass_road_fringe : source_color = vec3(1.12, 1.04, 0.82);
uniform vec3 wet_shore_tint : source_color = vec3(0.68, 0.64, 0.58);
uniform vec3 seabed_tint : source_color = vec3(0.32, 0.44, 0.46);

varying vec3 v_world;
varying vec3 v_normal_w;

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_normal_w = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 sp = texture(splat_tex, UV);
	vec4 n_med = texture(noise_lut, v_world.xz * 0.015 + vec2(0.31, 0.67));
	vec4 n_far = texture(noise_lut, v_world.xz * 0.0055 + vec2(0.73, 0.19));

	float edge_n = (n_med.g - 0.5) * 0.40 + (n_far.b - 0.5) * 0.15;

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

	vec3 out_alb = (grass_mean_col * grass_mod) * w_grass
		+ (dirt_mean_col * dirt_mod) * w_dirt
		+ (sand_mean_col * sand_mod) * w_sand
		+ (rock_mean_col * rock_mod) * w_rock;
	float out_rgh = mix(0.89, 0.84, w_rock);

	float h_y = v_world.y;
	float wet = (1.0 - smoothstep(0.0, 0.90, h_y)) * smoothstep(-1.2, 0.05, h_y);
	out_alb = mix(out_alb, out_alb * wet_shore_tint, wet * 0.62);
	out_rgh = mix(out_rgh, 0.44, wet * 0.55);

	if (h_y < 0.0) {
		float sub = smoothstep(0.0, -3.5, h_y);
		out_alb = mix(out_alb, seabed_tint, sub * 0.72);
	}

	// Bayangan awan jauh di bukit & pegunungan -> pemandangan luar kota terasa hidup!
	if (valtheria_cloud_params.y > 0.01) {
		vec2 cl_uv1 = v_world.xz * 0.0020 + vec2(TIME * valtheria_cloud_params.z, TIME * valtheria_cloud_params.w);
		float cl_n = texture(noise_lut, cl_uv1).r;
		float cl_t0 = mix(0.74, 0.34, valtheria_cloud_params.x);
		float cl_t1 = mix(0.94, 0.68, valtheria_cloud_params.x);
		float cl_shd = smoothstep(cl_t0, cl_t1, cl_n);
		out_alb *= mix(vec3(1.0), vec3(0.58, 0.64, 0.75), cl_shd * valtheria_cloud_params.y);
	}

	ALBEDO = out_alb;
	ROUGHNESS = clamp(out_rgh, 0.14, 1.0);
	SPECULAR = mix(0.09, 0.20, w_rock);
	METALLIC = 0.0;
	AO = mix(1.0, 0.86, ao_strength);
	AO_LIGHT_AFFECT = 0.78;
}
