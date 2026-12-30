shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/island/clay.gdshaderinc"
// The big fish: painted clay. COLOR is the paint, UV.x above 0 glows (the lamp). Thumbprints stay put on the body.
uniform sampler2D tex_clay : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform float swim_t = 0.0;
uniform float sway = 0.0;        // metres the tail goes to either side
uniform float lamp = 1.0;
varying vec3 rest;
varying vec3 rest_n;

void vertex() {
	rest = VERTEX;
	rest_n = NORMAL;
	float back = smoothstep(0.0, 2.3, VERTEX.z);
	VERTEX.x += sway * back * back * sin(swim_t * 3.2 - VERTEX.z * 1.9);
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec3 n = normalize(rest_n);
	vec3 g = tri_grad(tex_clay, rest, n, 0.55, 2.2);
	vec3 nn = dent(n, g, 0.022);
	// the dent is worked out in the body's own space: only its difference is carried into the view
	vec3 d = nn - n;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * MODEL_MATRIX * vec4(d, 0.0)).xyz);
	float h = tri_height(tex_clay, rest, n, 0.9);
	vec3 c = COLOR.rgb * mix(0.90, 1.08, h);
	ALBEDO = c;
	ROUGHNESS = 0.62;
	SPECULAR = 0.22;
	float fres = pow(1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0), 3.0);
	EMISSION = c * fres * 0.10 + COLOR.rgb * UV.x * lamp * 2.4;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.5) / 1.5, 0.0, 1.0);
	vec3 warm = mix(vec3(1.0, 0.82, 0.70), vec3(1.0), clamp(nl * 1.5, 0.0, 1.0));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * wrap * warm / PI;
	DIFFUSE_LIGHT += LIGHT_COLOR * (1.0 - ATTENUATION) * 0.12 * wrap / PI;
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * pow(max(dot(NORMAL, h), 0.0), 24.0) * 0.05;
}
