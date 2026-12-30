shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// The slab: top, rounded lip and cut sides in one mesh.
// Unseen land is smooth pale clay at one height. As it is seen it rises, floods with colour from the middle
// outwards with a soft uneven edge, and takes its dents. One small texture (seen) drives all of it.
#include "res://src/island/clay.gdshaderinc"

uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D biome : filter_linear, repeat_disable, hint_default_black;   // r wind, g bog, b ash, a bog depth
uniform sampler2D tex_clay : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D tex_wind : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D tex_bog : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D tex_ash : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec2 grid = vec2(45.0, 33.0);
uniform float blank_y = 0.8;
uniform float base_y = -2.4;
uniform vec3 blank_c : source_color = vec3(0.93, 0.88, 0.79);
uniform vec3 sand_c : source_color = vec3(0.80, 0.72, 0.60);
uniform vec3 wind_c : source_color = vec3(0.36, 0.70, 0.65);
uniform vec3 bog_c : source_color = vec3(0.80, 0.50, 0.09);
uniform vec3 ash_c : source_color = vec3(0.37, 0.09, 0.15);
uniform vec3 ash_lo : source_color = vec3(0.24, 0.05, 0.11);
uniform vec3 ash_hi : source_color = vec3(0.58, 0.18, 0.24);
uniform float bog_y = 0.30;
uniform float tint_gain = 1.0;

varying vec3 wp;
varying vec3 wn;
varying float rise;
varying vec2 colxz;
varying float topw;

vec2 to_uv(vec2 xz) {
	return (xz + (grid - 1.0) * 0.5 + 0.5) / grid;
}

void vertex() {
	vec4 cu = CUSTOM0;           // x: real height of this column, yz: where the column stands
	float s = textureLod(seen, to_uv(cu.yz), 0.0).r;
	float ss = smoothstep(0.0, 1.0, s);
	float hs = ss + 0.12 * sin(PI * ss);
	float hd = mix(blank_y, cu.x, hs);
	float k = (hd - base_y) / (cu.x - base_y);
	VERTEX.y = base_y + (VERTEX.y - base_y) * k;
	NORMAL = normalize(mix(NORMAL, mix(vec3(0.0, 1.0, 0.0), NORMAL, ss), COLOR.a));
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	rise = ss;
	colxz = cu.yz;
	topw = COLOR.a;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

float lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 biome_colour(vec3 bio, vec2 p, float hh, float nz, float big, float tex_amt) {
	vec3 land = sand_c * mix(0.88, 1.10, hh) * mix(0.93, 1.07, big);
	float mw = smoothstep(0.22, 0.60, bio.r + (nz - 0.5) * 0.34);
	float mb = smoothstep(0.22, 0.60, bio.g + (nz - 0.5) * 0.34);
	float ma = smoothstep(0.22, 0.60, bio.b + (nz - 0.5) * 0.34);
	float tw = lum(texture(tex_wind, p * 0.11).rgb * 0.5 + texture(tex_wind, p.yx * 0.047 + 0.3).rgb * 0.5) / 0.674;
	float tb = lum(texture(tex_bog, p * 0.11).rgb * 0.5 + texture(tex_bog, p.yx * 0.047 + 0.3).rgb * 0.5) / 0.164;
	float ta = lum(texture(tex_ash, p * 0.11).rgb * 0.5 + texture(tex_ash, p.yx * 0.047 + 0.3).rgb * 0.5) / 0.0166;
	vec3 cw = wind_c * mix(1.0, tw, tex_amt * 0.9) * mix(0.90, 1.10, big);
	vec3 cb = bog_c * mix(1.0, tb, tex_amt) * mix(0.88, 1.10, big);
	float av = fbm(p * 0.16 + 3.0);
	vec3 ca = mix(ash_lo, ash_hi, smoothstep(0.25, 0.8, av * 0.7 + big * 0.5)) * mix(1.0, clamp(ta, 0.7, 1.4), tex_amt * 0.2);
	ca = mix(ca, ash_c, 0.25);
	land = mix(land, cw, mw);
	land = mix(land, cb, mb);
	land = mix(land, ca, ma);
	return land;
}

void fragment() {
	vec2 uv = to_uv(colxz);
	float s = texture(seen, uv).r;
	vec3 n = normalize(wn);
	float side = smoothstep(0.70, 0.35, n.y);
	// the biomes spread wide: a smooth remap of the weights
	vec3 bio = smoothstep(vec3(0.0), vec3(0.30), texture(biome, uv).rgb);

	float big = fbm(colxz * 0.21 + wp.y * 0.1);
	float nz = fbm(colxz * 0.55 + 7.0);
	float hh = 0.5 + 0.5 * (fbm(wp.xz * 0.4 + wp.y) - 0.5);

	vec3 land = biome_colour(bio, mix(colxz, vec2(colxz.x + colxz.y, wp.y * 1.6), side), hh, nz, big, 0.45);
	// the cut sides take the colour of the land above them, in soft hand-laid layers
	float by = wp.y + 0.35 * (big - 0.5) + 0.10 * sin(wp.x * 0.9 + wp.z * 0.7) + 0.06 * sin(wp.x * 2.3 - wp.z * 1.7);
	float lay = by * 1.9;
	float li = floor(lay);
	float lf = fract(lay);
	float hv = hash12(vec2(li, 3.0));
	vec3 layer_c = land * (0.80 + 0.40 * hv);
	layer_c = mix(layer_c, land * vec3(1.15, 0.92, 0.80), step(0.75, hash12(vec2(li, 9.0))) * 0.7);
	float seam = smoothstep(0.0, 0.14, lf) * (1.0 - smoothstep(0.86, 1.0, lf));
	layer_c *= mix(0.72, 1.0, seam);
	float wall = side * (1.0 - smoothstep(0.2, 0.8, topw));
	land = mix(land, layer_c, wall * 0.85);

	vec3 raw = blank_c * mix(0.97, 1.03, hh);
	raw = mix(raw, raw * mix(vec3(0.94, 0.90, 0.85), vec3(1.0), seam), wall);

	float edge_n = fbm(colxz * 0.9 + 31.0) * 0.6 + nz * 0.4;
	float cm = smoothstep(0.30, 0.50, s * 1.15 + (edge_n - 0.5) * 0.75 * (1.0 - 0.6 * s));
	vec3 c = mix(raw, land, cm);
	c *= mix(0.66, 1.0, smoothstep(base_y, base_y + 1.3, wp.y));

	// satin smooth: only a few large, soft prints, in patches
	float patch = smoothstep(0.52, 0.78, fbm(wp.xz * 0.07 + wp.y * 0.2 + 11.0));
	vec3 g = tri_grad(tex_clay, wp * 0.5, n, 0.075, 3.0);
	vec3 nn = dent(n, g, 0.014 * patch);
	NORMAL = normalize((VIEW_MATRIX * vec4(planet_turn(nn, wp), 0.0)).xyz);

	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = c * fres * 0.06;
	ALBEDO = c * tint_gain;
	ROUGHNESS = 0.9;
	SPECULAR = 0.12;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.5) / 1.5, 0.0, 1.0);
	vec3 warm = mix(vec3(1.0, 0.80, 0.66), vec3(1.0), clamp(nl * 1.5, 0.0, 1.0));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * wrap * warm / PI;
	DIFFUSE_LIGHT += LIGHT_COLOR * (1.0 - ATTENUATION) * 0.10 * clamp((nl + 0.3) / 1.3, 0.0, 1.0) * vec3(1.0, 0.78, 0.62) / PI;
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * pow(max(dot(NORMAL, h), 0.0), 8.0) * 0.012 * clamp(nl * 2.0, 0.0, 1.0);
}
