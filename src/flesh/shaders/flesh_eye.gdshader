shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// The balls of the eyes. CUSTOM0 is the direction on the ball; the pupil is painted at -Z, and the bone turns the ball.
uniform vec3 white : source_color = vec3(0.93, 0.90, 0.84);
uniform vec3 iris : source_color = vec3(0.93, 0.90, 0.84);
uniform float iris_edge = 0.70;            // cosine of its rim
uniform float slit = 0.0;                  // 1 = the narrow pupil of a hunter
// the first four in the same order as in flesh.gdshader: both are worn by one mesh
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 glow : source_color = vec4(0.0);
instance uniform float hurt = 0.0;
instance uniform float dark = 0.0;
instance uniform float wide = 0.0;         // -1 pinhole .. 1 huge
varying vec3 dir;

void vertex() { dir = CUSTOM0.xyz; planet(VERTEX, NORMAL, MODEL_MATRIX); }

void fragment() {
	vec3 d = normalize(dir);
	float edge = mix(0.90, 0.80, clamp(wide, 0.0, 1.0)) + 0.06 * clamp(-wide, 0.0, 1.0);
	vec3 q = normalize(vec3(d.x * mix(1.0, 2.2, slit), d.y * mix(1.0, 0.75, slit), d.z));
	float c = -q.z;
	float aa = fwidth(c) + 0.0005;
	float pupil = smoothstep(edge - aa, edge + aa, c);
	float ring = smoothstep(iris_edge - fwidth(-d.z) - 0.003, iris_edge + 0.003, -d.z);
	vec3 col = mix(white, iris * mix(0.82, 1.08, smoothstep(iris_edge, 1.0, -d.z)), ring);
	ALBEDO = mix(col, vec3(0.022, 0.022, 0.028), pupil) * (1.0 - 0.4 * dark);
	ROUGHNESS = mix(0.34, 0.14, pupil);
	SPECULAR = 0.55;
	EMISSION = glow.rgb * glow.a * (1.0 - pupil);
}
