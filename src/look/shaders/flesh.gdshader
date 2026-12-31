shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
#include "res://src/look/shaders/solid.gdshaderinc"
#include "res://src/look/shaders/skin.gdshaderinc"
// The skin of a body (see flesh_baker.gd). COLOR: r second colour, g pale clay, b inside of mouth or ear, a paws.
// CUSTOM0: where the skin rests; w 0 soft, .5 fins and wings, 1 hard, 2 glands. CUSTOM1: which way it faces at rest.
uniform vec3 pale_colour : source_color = vec3(0.86, 0.80, 0.68);
uniform vec3 paw_colour : source_color = vec3(0.45, 0.45, 0.42);
uniform vec3 gland_colour : source_color = vec3(0.90, 0.16, 0.52);
uniform float gland_glow = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 glow : source_color = vec4(0.0);
instance uniform float hurt = 0.0;
instance uniform float dark = 0.0;         // hidden or asleep
varying vec3 rest;
varying vec3 rest_n;
varying float hard;
varying vec3 wpos;
varying float up_w;
varying vec3 comb_v;                       // which way the hair lies, seen from the camera; short where it has no way to lie
varying vec3 kind;                         // x thin, y hard and glossy, z combed
varying vec2 damp;

void vertex() {
	rest = CUSTOM0.xyz;
	hard = CUSTOM0.w;
	rest_n = CUSTOM1.xyz * 2.0 - 1.0;
	wpos = above_water((MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz, MIRRORED);
	up_w = normalize(mat3(MODEL_MATRIX) * NORMAL).y;
	if (wpos.y == SEA_Y) VERTEX = (inverse(MODEL_MATRIX) * vec4(wpos, 1.0)).xyz;
	comb_v = vec3(0.0);
	if (fuzz > 0.0) {                         // combed at rest, then turned as the skin has been bent
		vec3 n = normalize(NORMAL);
		vec3 q = normalize(rest_n);
		vec3 f = COMB - q * dot(COMB, q);
		vec3 ax = cross(q, n);
		float co = clamp(dot(q, n), -0.999, 1.0);
		f = f * co + cross(ax, f) + ax * dot(ax, f) / (1.0 + co);
		comb_v = mat3(VIEW_MATRIX) * (mat3(MODEL_MATRIX) * f) / length(MODEL_MATRIX[0].xyz);
	}
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec3 rn = normalize(rest_n);
	float soft_part = 1.0 - min(hard, 1.0);
	float big = length(MODEL_MATRIX[0].xyz) / 0.4;           // 1 on the land, 2.5 on the studio table: the same thumb worked both
	float far = length(VERTEX) / big;
	// pushed into shape by hand: soft lumps, long strokes of a thumb, and up close the prints of the finger itself
	float h = lump3(rest * 3.6 + 3.0);
	float fine = lump3(rest * 9.0 + 11.0);
	float stroke = sin(rest.z * 17.0 + 3.0 * sin(rest.y * 7.0 + rest.x * 5.0)) * sin(rest.y * 11.0 - rest.z * 4.0);
	float close = 1.0 - smoothstep(0.9, 3.2, far);
	float print = 0.5;
	vec3 foot = fwidth(rest) * (1.15 * 512.0);
	float lod = log2(max(max(foot.x, foot.y), max(foot.z, 1e-3))) + 0.8;       // never finer than the picture: it would glitter
	if (close > 0.01) {
		vec3 tw = rn * rn;
		tw *= tw;
		tw /= tw.x + tw.y + tw.z;
		vec3 tp = rest * 1.15;
		print = textureLod(look_clay, tp.zy, lod).b * tw.x + textureLod(look_clay, tp.xz, lod).b * tw.y + textureLod(look_clay, tp.xy, lod).b * tw.z;
	}
	float relief = (h * 0.0120 + fine * 0.0036 + stroke * 0.0005 + print * 0.0017 * close) * 0.9 * mix(0.12, 1.0, soft_part) * big;
	float fin = 1.0 - smoothstep(0.05, 0.35, abs(hard - 0.5));
	float horn = smoothstep(0.75, 0.95, hard) * (1.0 - step(1.5, hard));
	float gland = step(1.5, hard);
	float ear = smoothstep(0.02, 0.18, COLOR.b) * (1.0 - smoothstep(0.34, 0.50, COLOR.b)) * (1.0 - min(hard * 2.0, 1.0));

	float mark = marks(rest * 0.75) * (1.0 - COLOR.g) * (1.0 - COLOR.a * 0.8) * soft_part;
	vec3 c = mix(base_colour, second_colour, max(COLOR.r, mark)) * tint.rgb;
	// painted light: a warm pool on the back and head, a cool one below, before any real light
	float up = rn.y * 0.5 + 0.5;
	c = mix(c, c * vec3(0.66, 0.66, 0.90), (1.0 - smoothstep(0.10, 0.62, up)) * 0.70);
	c = mix(c, min(c * vec3(1.26, 1.16, 0.98) + vec3(0.035, 0.022, 0.0), vec3(1.0)), smoothstep(0.60, 0.98, up) * 0.75);

	// fur combed into the clay
	float furry = 0.0;
	if (fuzz > 0.0) {
		furry = fuzz * smoothstep(0.24, 0.58, up + 0.18 * (h - 0.5)) * (1.0 - min(hard * 3.0, 1.0)) * (1.0 - COLOR.g) * (1.0 - COLOR.a) * (1.0 - smoothstep(0.0, 0.05, COLOR.b));
		float seen_it = 1.0 - smoothstep(3.0, 9.0, far);
		vec3 q = rest + 0.03 * vec3(quick3(rest * 6.0), quick3(rest * 6.0 + 7.0), 0.0) * 1.0;
		q -= COMB * dot(q, COMB) * 0.88;
		float strand = mix(0.5, lump3(q * 46.0) * 0.62 + lump3(q * 97.0 + 3.0) * 0.38, seen_it);
		relief += strand * 0.0032 * furry * big;
		c *= mix(1.0, mix(0.70, 1.22, strand), furry);
	}
	NORMAL = bumped(VERTEX, normalize(NORMAL), relief);
	c = mix(c, paw_colour, COLOR.a * 0.85 * (1.0 - COLOR.r));
	c = mix(c, pale_colour * mix(vec3(0.84, 0.82, 0.92), vec3(1.05, 1.02, 0.96), up), COLOR.g);
	vec3 gum = mix(vec3(0.80, 0.27, 0.26), vec3(0.19, 0.045, 0.05), smoothstep(0.45, 0.95, COLOR.b));
	gum *= mix(1.0, 0.80 + 0.35 * smoothstep(0.10, 0.30, COLOR.b), ear);
	c = mix(c, gum, smoothstep(0.05, 0.40, COLOR.b));
	c = mix(c, gland_colour, gland);
	c *= mix(0.90, 1.08, h * 0.7 + fine * 0.3) * mix(1.0, mix(0.90, 1.06, print), close);
	damp = weather(c, up_w * 0.92, h) * vec2(1.0, 0.45);
	if (wpos.y < SEA_Y + 0.05 && big < 1.5) { // wet to where the sea has been; the studio table stands lower than the sea and is dry
		float w = 1.0 - smoothstep(SEA_Y - 0.02, SEA_Y + 0.05, wpos.y + 0.03 * (h - 0.5));
		c = mix(c, c * vec3(0.62, 0.64, 0.70), w * 0.8);
		damp.x = max(damp.x, w);
	}
	c = mix(c, vec3(0.95, 0.35, 0.28), hurt * 0.6);
	ALBEDO = c * (1.0 - 0.45 * dark);
	kind = vec3(max(fin, ear * 0.9), max(horn, gland), furry);
	ROUGHNESS = 0.6;
	SPECULAR = 0.2;
	float fr = 1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	EMISSION = glow.rgb * glow.a + gland_colour * gland * gland_glow + look_sky * fr * fr * fr * fr * damp.x * 0.25;
}

void light() {
	vec3 n = NORMAL;
	float nl = dot(n, LIGHT);
	float g = sun_on(wpos);
	float lit = ATTENUATION * g;
	DIFFUSE_LIGHT += LIGHT_COLOR * clay_tone(nl, lit);
	// light from behind through ears, fins and wings: warm, and not stopped by the part's own shadow
	DIFFUSE_LIGHT += LIGHT_COLOR * kind.x * clamp(-nl + 0.15, 0.0, 1.0) * mix(lit, g, 0.65) * vec3(1.35, 0.56, 0.32) * 0.62 / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(n, h), 0.0);
	float face = clamp(nl * 4.0, 0.0, 1.0);
	float rim = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	rim = rim * rim * rim * sqrt(rim);
	float sp = (ggx(nh, 0.60) * 0.018 + ggx(nh, 0.38) * 0.005) * (1.0 - kind.z);
	sp += max(kind.y, damp.x * 0.8) * (ggx(nh, 0.16) * 0.055 + ggx(nh, 0.34) * 0.03);
	// along combed fur the highlight stretches into a band
	float lies = length(comb_v);
	float th = dot(comb_v / max(lies, 1e-3), h);
	sp += kind.z * smoothstep(0.15, 0.55, lies) * pow(sqrt(max(1.0 - th * th, 0.0)), 42.0) * 0.050 * mix(0.55, 1.0, face);
	SPECULAR_LIGHT += LIGHT_COLOR * lit * sp * face;
	// a warm edge where the lamp grazes
	DIFFUSE_LIGHT += LIGHT_COLOR * rim * mix(lit, g, 0.35) * smoothstep(-0.55, 0.35, nl) * vec3(1.0, 0.86, 0.66) * (0.55 + 0.35 * kind.z) / PI;
}
