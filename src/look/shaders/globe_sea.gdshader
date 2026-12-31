shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;
#include "res://src/look/shaders/look.gdshaderinc"
#include "res://src/look/shaders/solid.gdshaderinc"
// The ball of the planet: one sea, with the islands standing in it. Colours and foam as in water.gdshader. See PlanetModel.
uniform sampler2D coasts : filter_linear, repeat_enable, hint_default_black;     // one row an island: how far its land reaches by angle, metres
uniform vec3 ups[5];                       // each island's own frame on the ball: up and east
uniform vec3 easts[5];
uniform float grown[5];                    // 0 not there yet .. 1
uniform vec3 shallow_c : source_color = vec3(0.38, 0.80, 0.72);
uniform vec3 mid_c : source_color = vec3(0.06, 0.52, 0.62);
uniform vec3 deep_c : source_color = vec3(0.02, 0.26, 0.48);
uniform vec3 foam_c : source_color = vec3(0.98, 0.95, 0.89);
varying vec3 at;
varying vec3 wpos;
varying float froth;

void vertex() {
	at = VERTEX;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = normalize(at);
	float sd = 40.0;                         // metres from the nearest coast
	for (int i = 0; i < 5; i++) {
		float c = dot(d, ups[i]);
		if (c < 0.2 || grown[i] <= 0.0) continue;
		vec2 t = vec2(dot(d, easts[i]), dot(d, cross(easts[i], ups[i])));
		float r = textureLod(coasts, vec2(atan(t.y, t.x) / TAU + 0.5 / 144.0, (float(i) + 0.5) / 5.0), 0.0).r;
		sd = min(sd, acos(min(c, 1.0)) * 38.0 - r + (1.0 - grown[i]) * 9.0);
	}
	float wob = lump3(d * 9.0) - 0.5;
	float fine = lump3(d * 34.0 + vec3(look_t * 0.10, 0.0, look_t * 0.07));
	float lace = lump3(d * 78.0 - vec3(0.0, look_t * 0.12, 0.0)) * 0.6 + fine * 0.4;
	vec3 c = mix(shallow_c, mid_c, smoothstep(0.2, 3.6, sd + wob * 1.5));
	c = mix(c, deep_c, smoothstep(3.0, 15.0, sd + wob * 7.0));
	c *= mix(0.92, 1.08, fine);
	// foam: a line along the shore, and two that roll in and break up
	float ph = sd * 0.42 + look_t * 0.10 + wob * 0.8;
	float width = 0.17 * smoothstep(5.5, 0.6, sd) * step(0.0, sd);
	float foam = smoothstep(width, width * 0.5, abs(fract(ph) - 0.5)) * step(0.004, width) * smoothstep(0.42, 0.54, lace);
	foam = max(foam, 1.0 - smoothstep(0.30, 0.75, sd + (lace - 0.5) * 0.9));
	froth = foam;
	float h = fine * 0.0035 + lump3(d * 17.0 - vec3(look_t * 0.06)) * 0.006 + foam * 0.002;
	NORMAL = bumped(VERTEX, normalize(NORMAL), h * length(MODEL_MATRIX[0].xyz));
	float fr = 1.0 - clamp(dot(NORMAL, normalize(VIEW)), 0.0, 1.0);
	ALBEDO = mix(c, foam_c, foam);
	EMISSION = look_sky * min(fr * fr * fr * fr, 0.5) * 0.55 * (1.0 - foam);
	ROUGHNESS = 0.5;
	SPECULAR = 0.0;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	DIFFUSE_LIGHT += LIGHT_COLOR * clay_tone(nl, ATTENUATION);
	float nh = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * (ggx(nh, 0.24) * 0.05 + ggx(nh, 0.42) * 0.03) * (1.0 - froth) * clamp(nl * 3.0, 0.0, 1.0);
}
