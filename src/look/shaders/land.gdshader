shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
// The slab of an island: land, beach, cut wall. Unseen land is smooth pale clay; it rises and floods with paint as it is seen.
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D biome : filter_linear, repeat_disable, hint_default_black;    // r wind, g bog, b ash, a depth of the bog
uniform sampler2D coast_r : filter_linear, repeat_enable, hint_default_black;
uniform vec2 grid = vec2(45.0, 33.0);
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
varying vec3 wp;
varying vec3 wn;
varying vec2 colxz;
varying vec2 damp;
varying float sea_wet;

vec2 to_uv(vec2 xz) { return (xz + (grid - 1.0) * 0.5 + 0.5) / grid; }

void vertex() {
	vec4 cu = CUSTOM0;           // x: real height of this column, yz: where the column stands
	float s = textureLod(seen, to_uv(cu.yz), 0.0).r;
	float ss = smoothstep(0.0, 1.0, s);
	float hs = ss + 0.12 * sin(PI * ss);
	float hd = mix(blank_at(beyond(coast_r, cu.yz)), cu.x, hs);
	VERTEX.y = base_y + (VERTEX.y - base_y) * (hd - base_y) / (cu.x - base_y);
	if (MIRRORED && VERTEX.y < SEA_Y) VERTEX = vec3(VERTEX.x * 0.96, SEA_Y, VERTEX.z * 0.96);
	NORMAL = normalize(mix(NORMAL, mix(vec3(0.0, 1.0, 0.0), NORMAL, ss), COLOR.a));
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	colxz = cu.yz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec2 uv = to_uv(colxz);
	float s = texture(seen, uv).r;
	vec3 n = normalize(wn);
	float side = smoothstep(0.70, 0.35, n.y);
	float steep = smoothstep(0.93, 0.74, n.y);
	vec2 p = colxz;
	vec3 bio = smoothstep(vec3(0.0), vec3(0.30), texture(biome, uv).rgb);
	float near = 1.0 - smoothstep(5.0, 16.0, length(VERTEX));
	float shore = beyond(coast_r, wp.xz);

	vec2 wide = texture(look_noise, (p * 0.21 + wp.y * 0.1) * 0.0625).rg;
	float big = wide.r;
	float nz = soft(p * 0.55 + 7.0);
	float mid = soft(p * 1.7 + 13.0);
	float fine = soft(p * 7.0 + 3.0);
	vec3 m = smoothstep(vec3(0.22), vec3(0.60), bio + (nz - 0.5) * 0.5);

	// height of the small relief in metres, bent into the normal at the end
	float h = 0.0;
	vec3 land = sand_c * mix(0.86, 1.12, mid);
	// painted by hand: dark in the hollows, light on the crowns
	float crown = clamp((wp.y - 0.45) * 0.75 + (big - 0.5) * 1.7 + (mid - 0.5) * 0.7, 0.0, 1.0);
	float lo = smoothstep(0.0, 0.42, crown);
	float hi = smoothstep(0.45, 1.0, crown);
	vec3 cw = mix(mix(wind_lo, wind_c, lo), wind_hi, hi);
	vec3 cb = mix(mix(bog_lo, bog_c, lo), bog_hi, hi);
	vec3 ca = mix(mix(ash_lo, ash_c, lo), ash_hi, hi);
	// teal land: strokes of a comb, all leaning one way
	float comb = soft(vec2(p.x * 0.9 + p.y * 0.35 + 0.5 * mid, p.y * 9.0 - p.x * 2.6 + 3.0 * nz) * 1.15);
	h += m.r * (comb - 0.5) * 0.026 * near;
	cw *= mix(0.84, 1.16, comb);
	// dark red land: dry cracks
	vec2 ck = plates(p * 1.25 + 0.35 * vec2(mid, nz));
	float crack = (1.0 - smoothstep(0.022, 0.095, ck.x)) * smoothstep(0.38, 0.55, nz);
	h -= m.b * crack * 0.035 * near;
	ca *= mix(0.92, 1.10, ck.y) * mix(1.0, 0.45, crack);
	// amber land: small lumps
	float knob = smoothstep(0.35, 0.8, lump(p * 3.1 + 2.0 * nz));
	h += m.g * knob * 0.018 * near;
	cb *= mix(0.92, 1.08, knob);
	land = mix(land, cw, m.r);
	land = mix(land, cb, m.g);
	land = mix(land, ca, m.b);
	land = in_season(land, 0.75);

	// grit pressed in, in patches; and where a thumb has pushed: wide shallow dents
	float flat_on = near * (1.0 - steep);
	vec2 g1 = grains(p * 7.0, 0.20 * smoothstep(0.42, 0.66, mid));
	vec2 g2 = grains(p * 15.0 + 7.0, 0.40 * smoothstep(0.30, 0.60, nz));
	vec3 stone = mix(land * 0.70, mix(land * 1.45, vec3(0.86, 0.76, 0.62), 0.25), g1.y);
	land = mix(land, stone, smoothstep(0.02, 0.10, g1.x) * flat_on);
	land = mix(land, land * mix(0.70, 1.35, g2.y), smoothstep(0.02, 0.10, g2.x) * 0.7 * flat_on);
	h += (g1.x * 0.035 + g2.x * 0.010) * flat_on;
	h -= grains(p * 1.15 + 5.0, 0.55).x * 0.075 * flat_on;

	// steep ground shows the layers inside
	float by = wp.y + 0.30 * (big - 0.5) + 0.10 * sin(wp.x * 0.9 + wp.z * 0.7);
	float lay = by * 3.4;
	float lf = fract(lay);
	vec2 hv = texelFetch(look_grit, ivec2(int(mod(floor(lay), 16.0)) * 32 + 16, 16), 0).gb;
	vec3 layer_c = land * (0.72 + 0.42 * hv.x);
	layer_c = mix(layer_c, land * vec3(1.25, 0.95, 0.78), step(0.7, hv.y) * 0.7);
	float seam = smoothstep(0.0, 0.16, lf) * (1.0 - smoothstep(0.84, 1.0, lf));
	layer_c *= mix(0.70, 1.0, seam) * mix(0.86, 1.12, soft(vec2((wp.x + wp.z) * 1.7, wp.y * 4.0)));
	float cut = max(side, steep * 0.32);
	land = mix(land, layer_c, cut);
	h = mix(h, 0.0, side) + cut * seam * 0.025 * near;

	// the beach
	float sandy = smoothstep(-1.55, -0.75, shore + (nz - 0.5) * 1.6 + (mid - 0.5) * 0.4) * (1.0 - side);
	float rip = 0.5 + 0.5 * sin(shore * 15.0 + 3.5 * mid + 2.0 * nz);
	vec3 beach = beach_c * mix(0.88, 1.10, fine) * mix(0.95, 1.04, rip) * mix(0.90, 1.08, big);
	land = mix(land, beach, sandy);
	h = mix(h, rip * 0.010 * near + fine * 0.007 * near + g2.x * 0.012 * flat_on + h * 0.35, sandy);

	// rain and frost lie on what is painted, not on the pale clay
	vec3 raw = blank_c * mix(0.97, 1.03, mid);
	float cm = smoothstep(0.30, 0.50, s * 1.15 + (mid * 0.6 + nz * 0.4 - 0.5) * 0.75 * (1.0 - 0.6 * s));
	damp = weather(land, n.y, mid) * cm;
	// wet where the sea has just been, darker under it
	float reach = SEA_Y + 0.075 + 0.030 * sin(look_t * 0.55 + p.x * 0.6 + p.y * 0.5) + 0.05 * (mid - 0.5);
	float w = (1.0 - smoothstep(reach - 0.03, reach + 0.012, wp.y)) * (1.0 - wet * 0.8);
	land = mix(land, land * vec3(0.66, 0.60, 0.56), w * 0.75);
	vec3 c = mix(raw, land, cm);
	h *= cm;
	sea_wet = w * cm;

	// thumbprints, everywhere a little, stronger in patches
	vec3 nn = pressed(n, prints(wp, n, 0.42), 0.030 * mix(0.35, 1.0, smoothstep(0.45, 0.75, wide.g)) * near * (1.0 - max(w, wet) * 0.6));
	NORMAL = bumped(VERTEX, normalize((VIEW_MATRIX * vec4(planet_turn(nn, wp), 0.0)).xyz), h);

	vec3 shine = vec3(0.0);
	if (wp.y < SEA_Y) {
		float d = SEA_Y - wp.y;
		shine = c * vec3(0.85, 1.0, 0.92) * web(wp.xz + n.xz * wp.y) * exp(-d * 0.9) * smoothstep(0.0, 0.10, d) * 0.9;
	}
	float hot = m.b * crack * crack * smoothstep(0.40, 0.62, big) * cm * (1.0 - sandy) * (1.0 - side);
	shine += vec3(1.0, 0.30, 0.05) * hot * look_ember * (0.75 + 0.25 * sin(look_t * 1.3 + p.x + p.y * 1.7));
	float fr = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 4.0);
	EMISSION = shine + look_sky * fr * (damp.x * 0.30 + sea_wet * 0.12);
	ALBEDO = c;
	ROUGHNESS = 0.9;
	SPECULAR = 0.1;
	AO = 1.0 - 0.4 * crack * m.b * near;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = ATTENUATION * sun_on(wp);
	DIFFUSE_LIGHT += LIGHT_COLOR * clay_tone(nl, lit);
	float nh = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * lit * (clay_shine(nh, damp) + sea_wet * ggx(nh, 0.48) * 0.030) * clamp(nl * 3.0, 0.0, 1.0);
}
