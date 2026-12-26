shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, depth_draw_opaque, cull_back;

// Shader greybox Tahap 2-3 (kompatibel gl_compatibility):
// Memudahkan inspeksi garis pantai, kontur ketinggian, kemiringan lereng, dan batas chunk 256 m.

uniform vec3 col_seabed : source_color = vec3(0.24, 0.30, 0.36);
uniform vec3 col_beach : source_color = vec3(0.76, 0.72, 0.60);
uniform vec3 col_land_low : source_color = vec3(0.62, 0.64, 0.60);
uniform vec3 col_land_high : source_color = vec3(0.78, 0.78, 0.75);
uniform vec3 col_steep : source_color = vec3(0.46, 0.45, 0.44);
uniform float chunk_size = 256.0;
uniform float contour_step = 2.0;
uniform bool show_chunk_grid = true;
uniform bool show_contours = true;

varying vec3 v_local;
varying vec3 v_normal_w;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_local = wp;
	v_normal_w = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float h = v_local.y;
	float slope = 1.0 - clamp(v_normal_w.y, 0.0, 1.0);

	// Gradasi ketinggian greybox yang bersih dan mudah dibaca
	vec3 base_col = col_seabed;
	if (h >= -0.2) {
		float t_beach = smoothstep(-0.2, 3.2, h);
		vec3 land_col = mix(col_land_low, col_land_high, clamp((h - 8.0) / 38.0, 0.0, 1.0));
		base_col = mix(col_beach, land_col, t_beach);
	} else {
		base_col = mix(col_seabed * 0.72, col_seabed, clamp((h + 6.0) / 5.8, 0.0, 1.0));
	}

	// Highlight lereng curam (> 35 derajat -> cos(35) ~ 0.819 -> slope > 0.181)
	float steep_mask = smoothstep(0.14, 0.22, slope);
	base_col = mix(base_col, col_steep, steep_mask * 0.65);

	// Garis kontur halus setiap contour_step meter (di atas permukaan laut)
	if (show_contours && h > 0.05) {
		float c = abs(fract(h / contour_step + 0.5) - 0.5);
		float line_c = 1.0 - smoothstep(0.0, 0.045, c);
		base_col = mix(base_col, base_col * 0.78, line_c * 0.45);
	}

	// Garis tepi pantai tipis di Y = 0
	float shore = 1.0 - smoothstep(0.0, 0.22, abs(h));
	base_col = mix(base_col, vec3(0.95, 0.92, 0.80), shore * 0.5);

	// Garis bantu grid chunk 256 m (opsional, bisa dimatikan di inspector material)
	if (show_chunk_grid) {
		vec2 gp = abs(fract((v_local.xz + vec2(chunk_size * 0.5)) / chunk_size + 0.5) - 0.5) * chunk_size;
		float edge_d = min(gp.x, gp.y);
		float grid_line = 1.0 - smoothstep(0.4, 1.2, edge_d);
		base_col = mix(base_col, vec3(0.20, 0.55, 0.85), grid_line * 0.35);
	}

	ALBEDO = base_col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.08;
	METALLIC = 0.0;
}
