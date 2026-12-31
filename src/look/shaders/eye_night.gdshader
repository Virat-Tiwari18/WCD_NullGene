shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// The eyes of the hunters, glass beads that shine a little at night. As eye.gdshader, with a painted iris and a window in them.
uniform vec3 white : source_color = vec3(0.93, 0.90, 0.84);
uniform vec3 iris : source_color = vec3(0.98, 0.83, 0.32);
uniform float iris_edge = 0.58;
uniform float slit = 0.6;
uniform float shine = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 glow : source_color = vec4(0.0);
instance uniform float hurt = 0.0;
instance uniform float dark = 0.0;
instance uniform float wide = 0.0;
varying vec3 dir;
varying float ink;

void vertex() { dir = CUSTOM0.xyz; planet(VERTEX, NORMAL, MODEL_MATRIX); }

void fragment() {
	vec3 d = normalize(dir);
	float edge = mix(0.90, 0.80, clamp(wide, 0.0, 1.0)) + 0.06 * clamp(-wide, 0.0, 1.0);
	vec3 q = normalize(vec3(d.x * mix(1.0, 2.2, slit), d.y * mix(1.0, 0.75, slit), d.z));
	float c = -q.z;
	float aa = fwidth(c) + 0.0005;
	float pupil = smoothstep(edge - aa, edge + aa, c);
	float k = -d.z;
	float ring = smoothstep(iris_edge - fwidth(k) - 0.003, iris_edge + 0.003, k);
	float limb = 1.0 - smoothstep(0.0, 0.055, abs(k - iris_edge));
	float own = smoothstep(0.02, 0.12, distance(iris, white));
	vec3 ic = iris * mix(1.0, mix(1.30, 0.62, smoothstep(-0.45, 0.45, d.y)) * mix(0.86, 1.1, 0.5 + 0.5 * sin(atan(d.y, d.x) * 22.0)), own);
	vec3 col = mix(white * mix(vec3(0.80, 0.78, 0.86), vec3(1.0), smoothstep(-0.7, 0.4, -d.y + 0.4)), ic, ring);
	col *= 1.0 - 0.45 * limb * own;
	ALBEDO = mix(col, vec3(0.018, 0.018, 0.026), pupil) * (1.0 - 0.4 * dark);
	ink = pupil;
	ROUGHNESS = 0.10;
	SPECULAR = 0.5;
	// the window of the studio, always in the eye
	vec3 r = reflect(-normalize(VIEW), normalize(NORMAL));
	float win = smoothstep(0.945, 0.957, dot(r, normalize(vec3(-0.50, 0.62, 0.60)))) + 0.35 * smoothstep(0.985, 0.990, dot(r, normalize(vec3(0.55, -0.35, 0.75))));
	EMISSION = glow.rgb * glow.a * (1.0 - pupil) + vec3(1.0, 0.76, 0.22) * shine * (1.0 - pupil) * (1.0 - dark) + vec3(1.0, 0.97, 0.90) * win * 0.85 * (1.0 - 0.6 * dark);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * mix(0.25, 1.0, ATTENUATION) * clamp((nl + 0.45) / 1.45, 0.0, 1.0) / PI;
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(NORMAL, h), 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (smoothstep(0.985, 0.992, nh) * 0.8 + pow(nh, 30.0) * 0.08);
}
