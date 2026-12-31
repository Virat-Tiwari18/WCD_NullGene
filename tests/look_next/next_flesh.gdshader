shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/creature/shaders/clay_surface.gdshaderinc"
#define dent dent_fn
#include "res://src/island/clay.gdshaderinc"
#undef dent
#include "res://tests/look_next/study.gdshaderinc"
// Look study: skin of clay with light in it. Thin parts glow warm from behind, horns and claws shine like toys, fur is combed into the clay.
uniform vec3 pale_colour : source_color = vec3(0.86, 0.80, 0.68);
uniform vec3 paw_colour : source_color = vec3(0.45, 0.45, 0.42);
uniform vec3 gland_colour : source_color = vec3(0.90, 0.16, 0.52);
uniform float gland_glow = 0.0;
uniform float pattern_scale = 0.75;
uniform float tools = 0.5;
uniform float fuzz = 0.0;                  // 1: combed
uniform float sss = 0.35;
instance uniform float hurt = 0.0;
instance uniform float dark = 0.0;
varying vec3 rest;
varying vec3 rest_n;
varying float hard;
varying vec3 wpos;
varying vec3 flow;
varying vec3 kind;                         // x thin, y hard and glossy, z combed

void vertex() {
	rest = CUSTOM0.xyz;
	hard = CUSTOM0.w;
	rest_n = CUSTOM1.xyz * 2.0 - 1.0;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec3 rn = normalize(rest_n);
	// pushed into shape by hand: soft lumps, long strokes of a thumb, and up close the prints of the finger itself
	float far = length(VERTEX);
	float h = vnoise3(rest * 3.6 + 3.0);
	float fine = vnoise3(rest * 9.0 + 11.0);
	float stroke = sin(rest.z * 17.0 + 3.0 * sin(rest.y * 7.0 + rest.x * 5.0)) * sin(rest.y * 11.0 - rest.z * 4.0);
	vec3 tw = pow(abs(rn), vec3(4.0));
	tw /= tw.x + tw.y + tw.z;
	vec3 tp = rest * 1.15;
	float print = texture(tex_clay, tp.zy, -0.4).r * tw.x + texture(tex_clay, tp.xz, -0.4).r * tw.y + texture(tex_clay, tp.xy, -0.4).r * tw.z;
	float close = 1.0 - smoothstep(0.9, 3.2, far);
	float relief = (h * 0.0120 + fine * 0.0036 + stroke * 0.0010 * tools + print * 0.0017 * close) * dent;
	vec3 smooth_n = normalize(NORMAL);
	float fin = 1.0 - smoothstep(0.05, 0.35, abs(hard - 0.5));
	float horn = smoothstep(0.75, 0.95, hard) * (1.0 - step(1.5, hard));
	float gland = step(1.5, hard);
	float ear = smoothstep(0.02, 0.18, COLOR.b) * (1.0 - smoothstep(0.34, 0.50, COLOR.b)) * (1.0 - min(hard * 2.0, 1.0));
	vec3 nn = bumped(VERTEX, smooth_n, relief * mix(1.0, 0.12, min(hard, 1.0)) * (look == 2 ? 0.25 : 1.0));

	float mark = pattern_at(rest * pattern_scale) * (1.0 - COLOR.g) * (1.0 - COLOR.a * 0.8) * (1.0 - min(hard, 1.0));
	vec3 body = base_colour * tint.rgb;
	vec3 c = mix(body, second_colour * tint.rgb, max(COLOR.r, mark));

	// painted light: a warm pool on the back and head, a cool one below, before any real light
	float up = rn.y * 0.5 + 0.5;
	float paint = look == 1 ? 0.45 : 1.0;
	c = mix(c, c * vec3(0.66, 0.66, 0.90), (1.0 - smoothstep(0.10, 0.62, up)) * 0.70 * paint);
	c = mix(c, min(c * vec3(1.26, 1.16, 0.98) + vec3(0.035, 0.022, 0.0), vec3(1.0)), smoothstep(0.60, 0.98, up) * 0.75 * paint);

	// fur combed into the clay
	float furry = 0.0;
	float strand = 0.5;
	vec3 along = normalize(vec3(0.0, -0.40, 1.0));
	if (fuzz > 0.0) {
		furry = smoothstep(0.28, 0.62, up + 0.18 * (vnoise3(rest * 3.0) - 0.5)) * (1.0 - min(hard * 3.0, 1.0)) * (1.0 - COLOR.g) * (1.0 - COLOR.a) * (1.0 - smoothstep(0.0, 0.05, COLOR.b)) * fuzz;
		vec3 q = rest + 0.03 * vec3(vnoise3(rest * 6.0), vnoise3(rest * 6.0 + 7.0), 0.0);
		q -= along * dot(q, along) * 0.88;
		strand = vnoise3(q * 46.0) * 0.62 + vnoise3(q * 97.0 + 3.0) * 0.38;
		nn = bumped(VERTEX, nn, strand * 0.0032 * furry);
		c *= mix(1.0, mix(0.70, 1.22, strand), furry);
	}
	NORMAL = nn;
	vec3 f = normalize(along - rn * dot(along, rn));
	vec3 rx = dFdx(rest);
	vec3 ry = dFdy(rest);
	float ee = dot(rx, rx);
	float ff = dot(rx, ry);
	float gg = dot(ry, ry);
	vec2 ab = vec2(gg * dot(rx, f) - ff * dot(ry, f), ee * dot(ry, f) - ff * dot(rx, f)) / max(ee * gg - ff * ff, 1e-14);
	flow = normalize(ab.x * dFdx(VERTEX) + ab.y * dFdy(VERTEX) + vec3(1e-6));

	c = mix(c, paw_colour, COLOR.a * 0.85 * (1.0 - COLOR.r));
	c = mix(c, pale_colour * mix(vec3(0.84, 0.82, 0.92), vec3(1.05, 1.02, 0.96), up), COLOR.g);
	vec3 gum = mix(vec3(0.80, 0.27, 0.26), vec3(0.19, 0.045, 0.05), smoothstep(0.45, 0.95, COLOR.b));
	gum *= mix(1.0, 0.80 + 0.35 * smoothstep(0.10, 0.30, COLOR.b), ear);
	c = mix(c, gum, smoothstep(0.05, 0.40, COLOR.b));
	c = mix(c, gland_colour, gland);
	c *= mix(0.90, 1.08, h * 0.7 + fine * 0.3) * mix(1.0, mix(0.90, 1.06, print), close);
	c = mix(c, vec3(0.95, 0.35, 0.28), hurt * 0.6);
	ALBEDO = c * (1.0 - 0.45 * dark);
	kind = vec3(max(fin, ear * 0.9), max(horn, gland), furry);
	ROUGHNESS = mix(mix(0.66, 0.30, horn), 0.20, gland);
	SPECULAR = 0.30;
	if (look != 2) SSS_STRENGTH = sss * (1.0 - horn) * (1.0 - furry * 0.6);
	EMISSION = glow.rgb * glow.a + gland_colour * gland * gland_glow;
}

void light() {
	vec3 n = NORMAL;
	float nl = dot(n, LIGHT);
	float nv = clamp(dot(n, VIEW), 0.0, 1.0);
	float g = gobo(wpos, TIME);
	float lit = ATTENUATION * g;
	DIFFUSE_LIGHT += clay_light(nl, lit, LIGHT_COLOR, look);
	// light from behind through ears, fins and wings: warm, and not stopped by the part's own shadow
	float back = clamp(-nl + 0.15, 0.0, 1.0);
	float through = kind.x * back * mix(lit, g, 0.65);
	if (look == 2) through = kind.x * step(0.25, back) * 0.6 * mix(lit, g, 0.65);
	DIFFUSE_LIGHT += LIGHT_COLOR * through * vec3(1.35, 0.56, 0.32) * 0.62 / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(n, h), 0.0);
	float face = clamp(nl * 4.0, 0.0, 1.0);
	float rim = pow(1.0 - nv, 3.5);
	if (look == 2) {
		SPECULAR_LIGHT += LIGHT_COLOR * lit * face * (step(0.93, nh) * 0.05 * (1.0 - kind.z) + step(0.955, nh) * 0.75 * kind.y);
		DIFFUSE_LIGHT += LIGHT_COLOR * step(0.55, rim) * lit * step(0.0, nl + 0.2) * 0.20 / PI;
	} else {
		float sp = (ggx(nh, 0.60) * 0.022 + ggx(nh, 0.38) * 0.007) * (1.0 - kind.z);
		sp += kind.y * (ggx(nh, 0.16) * 0.055 + ggx(nh, 0.34) * 0.03);
		// along combed fur the highlight stretches into a band
		float th = dot(flow, h);
		float band = pow(sqrt(max(1.0 - th * th, 0.0)), 42.0);
		sp += kind.z * band * 0.050 * mix(0.55, 1.0, face);
		SPECULAR_LIGHT += LIGHT_COLOR * lit * sp * face;
		// a warm edge where the lamp grazes
		DIFFUSE_LIGHT += LIGHT_COLOR * rim * mix(lit, g, 0.35) * smoothstep(-0.55, 0.35, nl) * vec3(1.0, 0.86, 0.66) * (0.55 + 0.35 * kind.z) / PI;
	}
}
