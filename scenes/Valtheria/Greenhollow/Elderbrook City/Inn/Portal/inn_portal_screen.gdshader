shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

uniform sampler2D portal_tex : source_color, filter_linear;

void fragment() {
	// Off-axis frustum projection pada Camera3D memetakan seluruh bidang pintu tepat ke UV 0..1
	ALBEDO = texture(portal_tex, UV).rgb;
}
