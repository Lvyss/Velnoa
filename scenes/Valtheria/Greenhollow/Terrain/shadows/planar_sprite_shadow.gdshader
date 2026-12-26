shader_type spatial;
// Planar Projected Sprite Shadow (khusus AnimatedSprite3D Player & NPC — hanya 2 segitiga!)
// Otomatis menyalin siluet animasi sprite, memproyeksikan gepeng mengikuti arah Sun,
// dan menyatu mulus tanpa double-darkening (stencil ref=1 sama dgn bayangan bangunan!).
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
stencil_mode read, write, compare_not_equal, 1;

global uniform vec3 valtheria_sun_dir;
global uniform vec4 valtheria_shadow_color : source_color;

uniform sampler2D sprite_tex : source_color, filter_nearest, repeat_disable;
uniform float alpha_cut : hint_range(0.05, 0.95) = 0.45;
uniform float ground_offset : hint_range(0.01, 0.25) = 0.06;
uniform float min_sun_y : hint_range(0.22, 0.70) = 0.36;
uniform float shadow_width_scale : hint_range(0.5, 1.5) = 0.92;
uniform float shadow_len_scale : hint_range(0.4, 1.5) = 0.85;
uniform vec3 floor_normal = vec3(0.0, 1.0, 0.0);

varying float v_sun_vis;

void vertex() {
	// QuadMesh lokal: VERTEX.x in [-w/2, +w/2], VERTEX.y in [0, h] (kaki karakter = 0!)
	vec3 base_w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 sdir = normalize(valtheria_sun_dir);
	float sy = max(sdir.y, min_sun_y);

	// Orientasikan lebar sprite selalu tegak lurus terhadap arah matahari agar siluet tidak pernah tipis!
	vec2 s_xz = sdir.xz;
	float s_len = length(s_xz);
	vec2 fwd2 = (s_len > 0.001) ? (s_xz / s_len) : vec2(0.0, 1.0);
	vec3 right_w = vec3(-fwd2.y, 0.0, fwd2.x);

	float h = max(VERTEX.y, 0.0);
	vec2 shift = -sdir.xz * (h / sy) * shadow_len_scale;
	vec3 offset_xz = right_w * (VERTEX.x * shadow_width_scale) + vec3(shift.x, 0.0, shift.y);

	// Ikuti kemiringan lereng bukit (floor_normal) agar bayangan tidak tenggelam di tanah miring!
	vec3 fn = normalize(floor_normal);
	float slope_y = -(fn.x * offset_xz.x + fn.z * offset_xz.z) / max(fn.y, 0.35);
	slope_y = clamp(slope_y, -1.5, 1.5);

	vec3 proj_w = vec3(base_w.x + offset_xz.x, base_w.y + slope_y + ground_offset, base_w.z + offset_xz.z);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(proj_w, 1.0)).xyz;
	v_sun_vis = smoothstep(0.04, 0.18, sdir.y);
}

void fragment() {
	float tex_a = texture(sprite_tex, UV).a;
	if (tex_a < alpha_cut) {
		discard;
	}
	float a = valtheria_shadow_color.a * v_sun_vis;
	if (a < 0.01) {
		discard;
	}
	ALBEDO = valtheria_shadow_color.rgb;
	ALPHA = a;
}
