
shader_type spatial;
render_mode blend_mix, diffuse_burley, specular_schlick_ggx, depth_draw_opaque, cull_back;

uniform sampler2D atlas_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D atlas_rough : hint_default_white, filter_linear_mipmap_anisotropic, repeat_disable;

uniform vec4 tile_m = vec4(4.0, 4.0, 1.6, 1.0);
uniform float pad_px = 8.0;
uniform float cell_px = 512.0;
uniform float max_lod_texels = 8.0;

uniform float normal_strength : hint_range(0.0, 2.0) = 1.0;
uniform float rough_mul : hint_range(0.0, 1.5) = 1.0;
uniform float specular_dirt : hint_range(0.0, 1.0) = 0.15;
uniform float specular_cobble : hint_range(0.0, 1.0) = 0.35;
uniform float ao_amount : hint_range(0.0, 1.0) = 0.6;
uniform vec4 tint_dirt : source_color = vec4(1.0);
uniform vec4 tint_cobble : source_color = vec4(1.0);
uniform float variation : hint_range(0.0, 0.5) = 0.18;
uniform float dirt_warp : hint_range(0.0, 1.0) = 0.35;
uniform float edge_contrast = 2.0;
uniform float edge_noise = 0.6;
uniform float dropout_cell = 0.45;

varying flat float v_region;
varying vec2 v_world;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_region = UV2.x;
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	int r = int(v_region + 0.5);
	float tile = tile_m[r];

	// tanah: UV dunia digeser noise pelan supaya pola tile tidak kelihatan berulang
	vec2 uv = UV;
	if (r == 1) {
		uv += (vec2(vnoise(v_world * 0.09), vnoise(v_world * 0.09 + 17.3)) - 0.5) * dirt_warp * tile;
	}

	vec2 local = uv / tile;
	vec2 f = fract(local);
	float pad = pad_px / cell_px;
	float k = 1.0 - 2.0 * pad;
	vec2 cell = vec2(float(r % 2), float(r / 2)) * 0.5;
	vec2 auv = cell + (vec2(pad) + f * k) * 0.5;

	// batasi LOD supaya gutter tidak habis (mencegah bocor antar-sel atlas)
	float g_cap = max_lod_texels / (cell_px * 2.0);
	vec2 gx = dFdx(local) * k * 0.5;
	vec2 gy = dFdy(local) * k * 0.5;
	gx *= min(1.0, g_cap / max(length(gx), 1e-6));
	gy *= min(1.0, g_cap / max(length(gy), 1e-6));

	vec3 base = textureGrad(atlas_albedo, auv, gx, gy).rgb;
	vec3 nrm = textureGrad(atlas_normal, auv, gx, gy).rgb;
	float rgh = textureGrad(atlas_rough, auv, gx, gy).r;

	// variasi warna skala besar
	float vn = vnoise(v_world * 0.045) * 0.6 + vnoise(v_world * 0.17 + 5.0) * 0.4;
	float shade = 1.0 + (vn - 0.5) * 2.0 * variation;
	vec3 tint = (r == 2) ? tint_cobble.rgb : tint_dirt.rgb;
	base *= tint * shade;

	ALBEDO = base;
	NORMAL_MAP = nrm;
	NORMAL_MAP_DEPTH = normal_strength;
	ROUGHNESS = clamp(rgh * rough_mul, 0.0, 1.0);
	SPECULAR = (r == 2) ? specular_cobble : specular_dirt;
	METALLIC = 0.0;

	// AO palsu dari kecerahan albedo: nat dan lekukan lebih gelap
	float lum = dot(base, vec3(0.3333));
	AO = mix(1.0, smoothstep(0.06, 0.32, lum), ao_amount);
	AO_LIGHT_AFFECT = 0.6;

	float a = COLOR.a;
	if (r == 1) {
		// tepi tanah bergerigi (noise), tetap 0 persis di batas mesh
		float n = vnoise(v_world * 1.7) * 0.6 + vnoise(v_world * 5.3 + 3.1) * 0.4;
		a = clamp((a - 0.5) * edge_contrast + 0.5 + (n - 0.5) * edge_noise, 0.0, 1.0) * smoothstep(0.0, 0.12, a);
	} else if (r == 2 && a < 0.999) {
		// ujung jalan bata: batu hilang satu-satu
		a = step(hash21(floor(UV / dropout_cell)), a);
	}
	ALPHA = a;

}
