shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// Look study: the land with a beach, grit, cracks, combed strokes, wet sand, light through water, passing clouds.
#include "res://src/island/clay.gdshaderinc"
#include "res://tests/look_next/study.gdshaderinc"

uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D biome : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D tex_clay : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec2 grid = vec2(45.0, 33.0);
uniform float blank_y = 0.8;
uniform float base_y = -2.4;
uniform vec3 blank_c : source_color = vec3(0.93, 0.88, 0.79);
uniform vec3 beach_c : source_color = vec3(0.86, 0.71, 0.51);
uniform vec3 sand_c : source_color = vec3(0.80, 0.70, 0.56);
uniform vec3 wind_c : source_color = vec3(0.36, 0.70, 0.62);
uniform vec3 wind_lo : source_color = vec3(0.16, 0.47, 0.47);
uniform vec3 wind_hi : source_color = vec3(0.62, 0.82, 0.60);
uniform vec3 bog_c : source_color = vec3(0.80, 0.50, 0.12);
uniform vec3 bog_lo : source_color = vec3(0.50, 0.27, 0.08);
uniform vec3 bog_hi : source_color = vec3(0.93, 0.70, 0.27);
uniform vec3 ash_c : source_color = vec3(0.40, 0.12, 0.17);
uniform vec3 ash_lo : source_color = vec3(0.20, 0.06, 0.13);
uniform vec3 ash_hi : source_color = vec3(0.72, 0.30, 0.27);
uniform float ember = 0.0;
varying vec3 wp;
varying vec3 wn;
varying vec2 colxz;
varying float topw;
varying float wet;

vec2 to_uv(vec2 xz) { return (xz + (grid - 1.0) * 0.5 + 0.5) / grid; }

void vertex() {
	vec4 cu = CUSTOM0;
	float s = textureLod(seen, to_uv(cu.yz), 0.0).r;
	float ss = smoothstep(0.0, 1.0, s);
	float hs = ss + 0.12 * sin(PI * ss);
	float inland = smoothstep(0.1, 3.2, -shore_at(cu.yz));
	float hd = mix(mix(0.24, blank_y, inland), cu.x, hs);
	float k = (hd - base_y) / (cu.x - base_y);
	VERTEX.y = base_y + (VERTEX.y - base_y) * k;
	NORMAL = normalize(mix(NORMAL, mix(vec3(0.0, 1.0, 0.0), NORMAL, ss), COLOR.a));
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	colxz = cu.yz;
	topw = COLOR.a;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	if ((CAMERA_VISIBLE_LAYERS & MIRROR) != 0u && wp.y < SEA_Y - 0.02) discard;
	vec2 uv = to_uv(colxz);
	float s = texture(seen, uv).r;
	vec3 n = normalize(wn);
	float side = smoothstep(0.70, 0.35, n.y);
	vec2 p = colxz;
	float steep = smoothstep(0.93, 0.74, n.y);
	vec3 bio = smoothstep(vec3(0.0), vec3(0.30), texture(biome, uv).rgb);
	float far = length(VERTEX);
	float near = 1.0 - smoothstep(5.0, 16.0, far);
	float shore = shore_at(wp.xz);

	float big = fbm(p * 0.21 + wp.y * 0.1);
	float nz = fbm(p * 0.55 + 7.0);
	float mid = fbm(p * 1.7 + 13.0);
	float fine = fbm(p * 7.0 + 3.0);
	float mw = smoothstep(0.22, 0.60, bio.r + (nz - 0.5) * 0.5);
	float mb = smoothstep(0.22, 0.60, bio.g + (nz - 0.5) * 0.5);
	float ma = smoothstep(0.22, 0.60, bio.b + (nz - 0.5) * 0.5);

	// height of the small relief in metres, bent into the normal at the end
	float h = 0.0;
	vec3 land = sand_c * mix(0.86, 1.12, mid);

	// painted by hand: dark in the hollows, light on the crowns
	float crown = clamp((wp.y - 0.45) * 0.75 + (big - 0.5) * 1.7 + (mid - 0.5) * 0.7, 0.0, 1.0);
	vec3 cw = mix(mix(wind_lo, wind_c, smoothstep(0.0, 0.42, crown)), wind_hi, smoothstep(0.45, 1.0, crown));
	vec3 cb = mix(mix(bog_lo, bog_c, smoothstep(0.0, 0.42, crown)), bog_hi, smoothstep(0.45, 1.0, crown));
	vec3 ca = mix(mix(ash_lo, ash_c, smoothstep(0.0, 0.42, crown)), ash_hi, smoothstep(0.45, 1.0, crown));

	// teal land: strokes of a comb, all leaning one way
	vec2 st = vec2(p.x * 0.9 + p.y * 0.35 + 0.5 * mid, p.y * 9.0 - p.x * 2.6 + 3.0 * nz);
	float comb = vnoise(st) * 0.6 + vnoise(st * vec2(2.3, 2.1) + 5.0) * 0.4;
	h += mw * (comb - 0.5) * 0.020 * near;
	cw *= mix(1.0, mix(0.86, 1.14, comb), look == 2 ? 0.5 : 1.0);
	// dark red land: dry cracks
	vec3 ck = cells2(p * 1.25 + 0.35 * vec2(mid, nz));
	float crack = 1.0 - smoothstep(0.0, 0.075, ck.y - ck.x);
	crack *= smoothstep(0.38, 0.55, nz);
	h -= ma * crack * 0.035 * near;
	ca *= mix(1.0, mix(0.90, 1.12, ck.z), 0.8) * mix(1.0, 0.45, crack);
	// amber land: small lumps
	float lump = smoothstep(0.35, 0.8, vnoise(p * 3.1 + 2.0 * nz));
	h += mb * lump * 0.018 * near;
	cb *= mix(0.92, 1.08, lump);

	land = mix(land, cw, mw);
	land = mix(land, cb, mb);
	land = mix(land, ca, ma);

	// grit pressed in, in patches
	vec2 g1 = grit(p * 7.0, 0.20 * smoothstep(0.42, 0.66, mid));
	vec2 g2 = grit(p * 15.0 + 7.0, 0.40 * smoothstep(0.30, 0.60, nz));
	float gr = smoothstep(0.02, 0.10, g1.x);
	vec3 stone = mix(land * 0.70, mix(land * 1.45, vec3(0.86, 0.76, 0.62), 0.25), g1.y);
	land = mix(land, stone, gr * near);
	land = mix(land, land * mix(0.70, 1.35, g2.y), smoothstep(0.02, 0.10, g2.x) * 0.7 * near);
	h += (g1.x * 0.035 + g2.x * 0.010) * near;
	// where a thumb has pushed: wide shallow dents
	h -= grit(p * 1.15 + 5.0, 0.55).x * 0.075 * near;

	// steep ground shows the layers inside
	float by = wp.y + 0.30 * (big - 0.5) + 0.10 * sin(wp.x * 0.9 + wp.z * 0.7);
	float lay = by * 3.4;
	float lf = fract(lay);
	float hv = hash12(vec2(floor(lay), 3.0));
	vec3 layer_c = land * (0.72 + 0.42 * hv);
	layer_c = mix(layer_c, land * vec3(1.25, 0.95, 0.78), step(0.7, hash12(vec2(floor(lay), 9.0))) * 0.7);
	float seam = smoothstep(0.0, 0.16, lf) * (1.0 - smoothstep(0.84, 1.0, lf));
	layer_c *= mix(0.70, 1.0, seam);
	layer_c *= mix(0.86, 1.12, fbm(vec2((wp.x + wp.z) * 1.7, wp.y * 4.0)));
	land = mix(land, layer_c, max(side, steep * 0.55));
	h = mix(h, 0.0, side) + max(side, steep * 0.55) * seam * 0.025 * near;

	// the beach
	float sandy = smoothstep(-1.55, -0.75, shore + (nz - 0.5) * 1.6 + (mid - 0.5) * 0.4) * (1.0 - side);
	float rip = 0.5 + 0.5 * sin(shore * 15.0 + 3.5 * mid + 2.0 * nz);
	vec3 beach = beach_c * mix(0.88, 1.10, fine) * mix(0.95, 1.04, rip) * mix(0.90, 1.08, big);
	land = mix(land, beach, sandy);
	h = mix(h, rip * 0.010 * near + fine * 0.007 * near + g2.x * 0.012 * near + h * 0.35, sandy);
	// wet where the sea has just been, darker under it
	float reach = SEA_Y + 0.075 + 0.030 * sin(TIME * 0.55 + p.x * 0.6 + p.y * 0.5) + 0.05 * (mid - 0.5);
	float w = 1.0 - smoothstep(reach - 0.03, reach + 0.012, wp.y);
	land = mix(land, land * vec3(0.66, 0.60, 0.56), w * 0.75);

	vec3 raw = blank_c * mix(0.97, 1.03, mid);
	float edge_n = fbm(p * 0.9 + 31.0) * 0.6 + nz * 0.4;
	float cm = smoothstep(0.30, 0.50, s * 1.15 + (edge_n - 0.5) * 0.75 * (1.0 - 0.6 * s));
	vec3 c = mix(raw, land, cm);
	h *= cm;

	// thumbprints, everywhere a little, stronger in patches
	float patch = mix(0.35, 1.0, smoothstep(0.45, 0.75, fbm(wp.xz * 0.10 + wp.y * 0.2 + 11.0)));
	vec3 g = tri_grad(tex_clay, wp, n, 0.42, 2.0);
	vec3 nn = dent(n, g, (look == 2 ? 0.0 : 0.030) * patch * near * (1.0 - w * 0.7));
	vec3 nv = normalize((VIEW_MATRIX * vec4(planet_turn(nn, wp), 0.0)).xyz);
	NORMAL = bumped(VERTEX, nv, h * (look == 2 ? 0.55 : 1.0));

	vec3 glow_c = vec3(0.0);
	if (wp.y < SEA_Y) {
		float d = SEA_Y - wp.y;
		vec2 q = wp.xz + n.xz * wp.y;
		float ca2 = caustic(q * 0.42, TIME * 0.55 + 20.0) * 0.6 + caustic(q * 0.27 + 0.4, TIME * 0.4) * 0.5;
		glow_c = c * vec3(0.85, 1.0, 0.92) * ca2 * exp(-d * 0.9) * smoothstep(0.0, 0.10, d) * (look == 2 ? 0.5 : 0.9);
	}
	if (ember > 0.0) {
		float hot = ma * pow(crack, 2.5) * smoothstep(0.40, 0.62, fbm(p * 0.35 + 3.0)) * cm * (1.0 - sandy);
		glow_c += vec3(1.0, 0.30, 0.05) * hot * ember * (0.75 + 0.25 * sin(TIME * 1.3 + p.x + p.y * 1.7));
	}
	wet = w * cm;
	EMISSION = glow_c;
	ALBEDO = c;
	ROUGHNESS = mix(0.92, 0.55, wet);
	SPECULAR = mix(0.10, 0.30, wet);
	AO = mix(1.0, 0.6, crack * ma * near);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = ATTENUATION * gobo(wp, TIME);
	DIFFUSE_LIGHT += clay_light(nl, lit, LIGHT_COLOR, look);
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(NORMAL, h), 0.0);
	float sp = ggx(nh, mix(0.62, 0.48, wet)) * mix(0.02, 0.030, wet);
	if (look == 2) sp = 0.0;
	SPECULAR_LIGHT += LIGHT_COLOR * lit * sp * clamp(nl * 3.0, 0.0, 1.0);
}
