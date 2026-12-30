shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, blend_mix, depth_draw_always, cull_back;
// The blank clay of the planet: paper-warm grey-green, pressed all over by thumbs. Used by the model of the whole planet and
// by the ball under a curled island. There (`under` = 1) the prints are laid in the flat world's metres, so they stay with
// the land while the leader walks over it.
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/island/clay.gdshaderinc"

uniform sampler2D tex_clay : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform vec3 clay : source_color = vec3(0.76, 0.765, 0.65);
uniform vec3 clay_deep : source_color = vec3(0.66, 0.68, 0.58);
uniform float under = 0.0;
uniform float print_scale = 1.0;       // prints per unit of the coordinates they are laid in
varying vec3 at;
varying vec3 at_n;

void vertex() {
	if (under < 0.5) {
		VERTEX *= 1.0 - 0.02 * fbm(VERTEX.xz * 3.2 + VERTEX.y * 2.3);      // rolled by hand, not turned on a lathe
	}
	at = VERTEX;
	at_n = NORMAL;
}

void fragment() {
	vec3 p = at;
	vec3 n = normalize(at_n);
	vec3 flat_w = vec3(0.0);
	if (under > 0.5) {
		flat_w = planet_flat((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
		p = vec3(flat_w.x, 0.0, flat_w.z);
		n = vec3(0.0, 1.0, 0.0);
	}
	float big = fbm(p.xz * print_scale * 2.3 + p.y * 1.7);
	float patchy = smoothstep(0.35, 0.65, fbm(p.zy * print_scale * 1.3 + p.x * 2.1 + 9.0));
	vec3 g = tri_grad(tex_clay, p, n, print_scale, 2.0);
	vec3 nn = dent(n, g, (0.035 + 0.05 * patchy) / print_scale);
	if (under > 0.5) {
		NORMAL = normalize((VIEW_MATRIX * vec4(planet_turn(nn, flat_w), 0.0)).xyz);
	} else {
		NORMAL = normalize((VIEW_MATRIX * (MODEL_MATRIX * vec4(nn, 0.0))).xyz);
	}
	float h = tri_height(tex_clay, p, n, print_scale);
	vec3 c = mix(clay_deep, clay, smoothstep(0.3, 0.7, big)) * mix(0.93, 1.05, h);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = c * fres * 0.06;
	ALBEDO = c;
	ROUGHNESS = 0.88;
	SPECULAR = 0.14;
	if (under > 0.5) {
		ALPHA = smoothstep(0.03, 0.30, planet_k);
	}
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.5) / 1.5, 0.0, 1.0);
	vec3 warm = mix(vec3(1.0, 0.80, 0.66), vec3(1.0), clamp(nl * 1.5, 0.0, 1.0));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * wrap * warm / PI;
	DIFFUSE_LIGHT += LIGHT_COLOR * (1.0 - ATTENUATION) * 0.10 * clamp((nl + 0.3) / 1.3, 0.0, 1.0) * vec3(1.0, 0.78, 0.62) / PI;
}
