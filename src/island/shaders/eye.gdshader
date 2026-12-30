shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// The stalker's eye. Looks along local +x. Whites, a dark iris and a pupil that shrinks when it locks on.
uniform float pupil = 0.50;
uniform float lock_amt = 0.0;
varying vec3 lp;
void vertex() {
	lp = VERTEX;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}
void fragment() {
	vec3 d = normalize(lp);
	float c = d.x;                 // 1 at the front
	float ang = acos(clamp(c, -1.0, 1.0));
	float iris = 1.0 - smoothstep(0.92, 0.98, ang);
	float pup = 1.0 - smoothstep(pupil * mix(1.05, 0.62, lock_amt) * 0.9, pupil * mix(1.05, 0.62, lock_amt) * 0.9 + 0.04, ang);
	vec3 white = vec3(0.96, 0.92, 0.84);
	vec3 iris_c = mix(vec3(0.42, 0.52, 0.64), vec3(0.20, 0.27, 0.38), smoothstep(0.25, 0.8, ang));
	vec3 col = mix(white * mix(1.0, 0.80, smoothstep(0.7, 1.4, ang)), iris_c, iris);
	col = mix(col, vec3(0.015), pup);
	ALBEDO = col;
	ROUGHNESS = mix(0.45, 0.08, max(iris, 0.0));
	SPECULAR = 0.35;
	CLEARCOAT = 0.3;
	CLEARCOAT_ROUGHNESS = 0.05;
}
