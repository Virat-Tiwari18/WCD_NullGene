shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// The eyes of the hunters, the same ball as src/flesh/shaders/flesh_eye but they shine a little at night. CUSTOM0 is the direction on the ball.
uniform vec3 white : source_color = vec3(0.93, 0.90, 0.84);
uniform float shine = 0.0;
// the first four in the order of flesh.gdshader: both are worn by one mesh
instance uniform vec4 tint : source_color = vec4(1.0);
instance uniform vec4 glow : source_color = vec4(0.0);
instance uniform float hurt = 0.0;
instance uniform float dark = 0.0;
instance uniform float wide = 0.0;
varying vec3 dir;

void vertex() {
	dir = CUSTOM0.xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec3 d = normalize(dir);
	float edge = mix(0.90, 0.80, clamp(wide, 0.0, 1.0));
	vec3 q = normalize(vec3(d.x * 1.6, d.y * 0.85, d.z));
	float c = -q.z;
	float aa = fwidth(c) + 0.0005;
	float pupil = smoothstep(edge - aa, edge + aa, c);
	vec3 col = mix(white, vec3(0.98, 0.83, 0.32), smoothstep(0.55, 0.62, -d.z));
	ALBEDO = mix(col, vec3(0.022, 0.022, 0.028), pupil) * (1.0 - 0.4 * dark);
	ROUGHNESS = mix(0.34, 0.14, pupil);
	SPECULAR = 0.55;
	EMISSION = glow.rgb * glow.a + vec3(1.0, 0.76, 0.22) * shine * (1.0 - pupil) * (1.0 - dark);
}
