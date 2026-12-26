shader_type spatial;
// Planar Projected Shadow (1-pass Hardware Stencil -> 0% double-darkening, 100% tajam, ikut Sun dinamis!)
// Memproyeksikan siluet mesh proxy bangunan/tembok ke permukaan tanah rata secara real-time di GPU.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
stencil_mode read, write, compare_not_equal, 1;

global uniform vec3 valtheria_sun_dir;
global uniform vec4 valtheria_shadow_color : source_color;

uniform float ground_offset : hint_range(0.01, 0.25) = 0.055; // Di atas Terrain (0.0) & Roads (0.035)
uniform float min_sun_y : hint_range(0.18, 0.65) = 0.30;      // Batasi panjang bayangan saat matahari rendah
uniform float max_shadow_len : hint_range(5.0, 60.0) = 26.0;
uniform float fade_begin_m = 220.0;
uniform float fade_end_m = 360.0;

varying float v_fade;

void vertex() {
	// Basis Y lantai diambil otomatis dari origin node induk (Elderbrook Y=10 di Valtheria, Y=0 saat standalone!)
	float ground_y = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).y;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = max(wp.y - ground_y, 0.0);

	vec3 sdir = normalize(valtheria_sun_dir);
	float sy = max(sdir.y, min_sun_y);
	vec2 shift = -sdir.xz * (h / sy);
	float slen = length(shift);
	if (slen > max_shadow_len) {
		shift *= max_shadow_len / slen;
	}

	vec3 proj_w = vec3(wp.x + shift.x, ground_y + ground_offset, wp.z + shift.y);
	// Kembalikan ke local space agar frustum, view matrix, dan fog bawaan Godot tetap berfungsi 100%!
	VERTEX = (inverse(MODEL_MATRIX) * vec4(proj_w, 1.0)).xyz;

	float cam_d = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	float sun_vis = smoothstep(0.04, 0.18, sdir.y);
	v_fade = (1.0 - smoothstep(fade_begin_m, fade_end_m, cam_d)) * sun_vis;
}

void fragment() {
	float a = valtheria_shadow_color.a * v_fade;
	if (a < 0.01) {
		discard;
	}
	ALBEDO = valtheria_shadow_color.rgb;
	ALPHA = a;
}
