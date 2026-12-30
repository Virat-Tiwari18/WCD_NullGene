shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
// The bird's face in one mesh: two small eyes that look at the tip of the beak, and two cross clay brows.
// UV.x = 1 on a brow, 0 on an eyeball. UV.y = the side (+1 right, -1 left). The eyeball's normal is its direction.
#include "res://src/creature/shaders/clay_surface.gdshaderinc"
uniform float brow_lift = 0.0;        // 0 cross, 1 startled
uniform float dizzy = 0.0;            // the pupils go round
uniform float spin = 0.0;
varying vec3 dir;
varying vec3 rest;

void vertex() {
	dir = NORMAL;
	rest = VERTEX;
	if (UV.x > 0.5) {
		VERTEX.y += brow_lift * (0.035 + 0.55 * max(0.22 - abs(VERTEX.x), 0.0));    // the inner ends go up most
	}
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	if (UV.x > 0.5) {
		float h = clay_height(rest * 0.8, normalize(dir));
		NORMAL = dented(VERTEX, normalize(NORMAL), h, dent * 0.04);
		ALBEDO = base_colour * mix(0.92, 1.06, h);
		ROUGHNESS = 0.66;
		SPECULAR = 0.3;
	} else {
		float side = sign(UV.y);
		vec3 look = vec3(-side * 0.40, -0.10, -1.0);      // cross: both look inwards
		look.xy += dizzy * 0.55 * vec2(cos(spin * side + side), sin(spin * side + side));
		float c = dot(normalize(dir), normalize(look));
		float aa = fwidth(c) + 0.0005;
		float pupil = smoothstep(0.868 - aa, 0.868 + aa, c);
		float spark = smoothstep(0.985, 0.992, dot(normalize(dir), normalize(look + vec3(0.22, 0.26, 0.0))));
		ALBEDO = mix(vec3(0.93, 0.90, 0.80), vec3(0.03, 0.02, 0.03), pupil);
		ALBEDO = mix(ALBEDO, vec3(1.0), spark);
		EMISSION = vec3(0.12, 0.10, 0.07) * (1.0 - pupil);
		ROUGHNESS = mix(0.34, 0.12, pupil);
		SPECULAR = 0.55;
	}
}
