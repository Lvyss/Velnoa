shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Shader air realistis-sinematik untuk Laut & Sungai Greenhollow (kompatibel gl_compatibility).
// Fitur hidup:
//   - Fresnel Sky Reflection real-time (memantulkan langit oranye saat sore, biru kobalt saat malam!)
//   - Riak gelombang normal + kilau pantulan Matahari / Bulan (sun sparkle!)
//   - Busa garis pantai & arus sungai mengalir ke muara

uniform bool is_river = false;
uniform sampler2D depth_tex : hint_default_white, filter_linear, repeat_disable;
uniform sampler2D noise_lut : hint_default_white, filter_linear_mipmap, repeat_enable;

global uniform vec3 valtheria_sun_dir;
global uniform vec4 valtheria_sun_color : source_color;
global uniform vec4 valtheria_sky_top : source_color;
global uniform vec4 valtheria_sky_horizon : source_color;

uniform vec2 region_origin_xz = vec2(-640.0, -512.0);
uniform vec2 region_size_xz = vec2(1280.0, 1024.0);

uniform vec3 shallow_col : source_color = vec3(0.24, 0.58, 0.64);
uniform vec3 deep_col : source_color = vec3(0.08, 0.24, 0.36);
uniform vec3 foam_col : source_color = vec3(0.92, 0.96, 0.97);
uniform float water_alpha : hint_range(0.3, 1.0) = 0.88;
uniform float flow_speed = 0.35;

varying vec3 v_world;
varying vec2 v_local_xz;
varying vec2 v_uv;
varying float v_cam_dist;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world = wp;
	v_local_xz = VERTEX.xz;
	v_uv = UV;
	v_cam_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
}

void fragment() {
	float detail_t = 1.0 - smoothstep(140.0, 280.0, v_cam_dist);
	float depth01 = 1.0;
	float foam = 0.0;
	vec2 rip_n = vec2(0.0);

	if (is_river) {
		float edge_dist = min(v_uv.x, 1.0 - v_uv.x);
		depth01 = smoothstep(0.05, 0.38, edge_dist);
		if (detail_t > 0.01) {
			vec2 flow_uv1 = vec2(v_uv.x * 2.0, v_uv.y * 0.05 + TIME * flow_speed * 0.26);
			vec2 flow_uv2 = vec2(v_uv.x * 3.1 + 0.31, v_uv.y * 0.085 + TIME * flow_speed * 0.42);
			vec4 n1 = texture(noise_lut, flow_uv1);
			vec4 n2 = texture(noise_lut, flow_uv2);
			float bank_foam = (1.0 - smoothstep(0.04, 0.16, edge_dist)) * smoothstep(0.35, 0.72, n1.r);
			float streak = smoothstep(0.66, 0.86, n1.r * 0.55 + n2.g * 0.45) * smoothstep(0.10, 0.35, edge_dist);
			foam = clamp(bank_foam * 0.78 + streak * 0.35, 0.0, 1.0) * detail_t;
			rip_n = ((n1.rg - 0.5) + (n2.gb - 0.5)) * 0.22 * detail_t;
		}
	} else {
		vec2 reg_uv = (v_local_xz - region_origin_xz) / region_size_xz;
		if (reg_uv.x >= 0.0 && reg_uv.x <= 1.0 && reg_uv.y >= 0.0 && reg_uv.y <= 1.0) {
			depth01 = texture(depth_tex, reg_uv).r;
		}
		if (detail_t > 0.01) {
			vec2 flow_uv1 = v_world.xz * 0.022 + vec2(TIME * 0.018, TIME * 0.011);
			vec2 flow_uv2 = v_world.xz * 0.052 - vec2(TIME * 0.014, -TIME * 0.020);
			vec4 n1 = texture(noise_lut, flow_uv1);
			vec4 n2 = texture(noise_lut, flow_uv2);
			float wave = sin(depth01 * 28.0 - TIME * 1.7 + n1.r * 4.5) * 0.5 + 0.5;
			float shore_foam = (1.0 - smoothstep(0.0, 0.10, depth01)) * 0.86;
			float secondary_foam = (1.0 - smoothstep(0.05, 0.24, depth01)) * smoothstep(0.62, 0.88, wave * 0.7 + n2.g * 0.45) * 0.56;
			foam = clamp(shore_foam + secondary_foam, 0.0, 1.0) * detail_t;
			rip_n = ((n1.rg - 0.5) + (n2.gb - 0.5)) * 0.26 * detail_t;
		} else {
			foam = (1.0 - smoothstep(0.0, 0.07, depth01)) * 0.45;
		}
	}

	// Normal riak air di ruang dunia untuk Fresnel & pantulan matahari realistis
	vec3 wn = normalize(vec3(rip_n.x, 1.0, rip_n.y));
	vec3 cam_w = (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 vdir = normalize(cam_w - v_world);
	float ndv = clamp(dot(wn, vdir), 0.0, 1.0);
	float fresnel = pow(1.0 - ndv, 3.2) * (1.0 - foam * 0.85);

	// Warna pantulan langit real-time (memantulkan senja oranye / langit biru / malam kobalt!)
	vec3 refl_dir = reflect(-vdir, wn);
	vec3 sky_refl = mix(valtheria_sky_horizon.rgb, valtheria_sky_top.rgb, clamp(refl_dir.y * 1.6, 0.0, 1.0));

	// Kilau pantulan Matahari / Bulan di permukaan riak air (sparkle!)
	vec3 sdir = normalize(valtheria_sun_dir);
	vec3 hvec = normalize(sdir + vdir);
	float spec_wide = pow(max(dot(wn, hvec), 0.0), 36.0) * 0.42;
	float spec_sharp = pow(max(dot(wn, hvec), 0.0), 220.0) * 1.65;
	float sun_up = smoothstep(0.02, 0.16, sdir.y);
	vec3 sun_sparkle = valtheria_sun_color.rgb * (spec_wide + spec_sharp) * sun_up * (1.0 - foam);

	vec3 base_col = mix(shallow_col, deep_col, smoothstep(0.04, 0.85, depth01));
	vec3 col = mix(base_col, sky_refl, clamp(fresnel * 0.72 + 0.10, 0.0, 0.82));
	col = mix(col, foam_col, foam);

	ALBEDO = col;
	EMISSION = sun_sparkle;
	ROUGHNESS = mix(0.10, 0.62, foam);
	SPECULAR = mix(0.70, 0.15, foam);
	METALLIC = 0.0;
	ALPHA = clamp(mix(water_alpha * 0.86, 0.97, smoothstep(0.0, 0.45, depth01)) + foam * 0.2 + fresnel * 0.12, 0.58, 0.98);
}
