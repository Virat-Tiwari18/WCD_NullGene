shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Falling rain round the camera: 900 thin threads of clay-pale water. INSTANCE_CUSTOM is where each belongs; the shader lets it fall and
// wraps it round the eye, so it stays where it is in the world while the camera walks through it.
#include "res://src/look/shaders/look.gdshaderinc"
uniform float rain = 0.0;
uniform vec2 slant = vec2(0.10, 0.04);
const vec3 BOX = vec3(13.0, 8.0, 13.0);
varying float show;

void vertex() {
	vec4 id = INSTANCE_CUSTOM;
	vec3 eye = CAMERA_POSITION_WORLD;
	float speed = mix(7.5, 10.0, id.a);
	float fell = look_t * speed + id.b * BOX.y;
	vec3 p = vec3(id.r * BOX.x, -fell, id.g * BOX.z);
	p.xz += slant * fell;
	p = mod(p - eye, BOX) - BOX * 0.5 + eye;
	vec3 way = normalize(vec3(slant.x, -1.0, slant.y));
	vec3 look = p - eye;
	float far = length(look);
	vec3 side = normalize(cross(way, look));
	float on = step(id.a, rain) * ((!MIRRORED) ? 1.0 : 0.0);
	show = on * smoothstep(0.7, 1.6, far) * (1.0 - smoothstep(4.0, 6.4, far)) * step(SEA_Y, p.y);
	float thick = 0.0045 + 0.0011 * far;
	vec3 w = p + side * VERTEX.x * thick * step(0.001, show) - way * VERTEX.y * mix(0.16, 0.30, id.b);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float a = (1.0 - q.x * q.x) * (1.0 - q.y * q.y);
	ALBEDO = mix(look_sky, vec3(1.0), 0.25);
	ALPHA = a * show * 0.42;
}
