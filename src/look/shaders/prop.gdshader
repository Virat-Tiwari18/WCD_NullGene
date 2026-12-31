shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
#include "res://src/planet/planet.gdshaderinc"
#include "res://src/look/shaders/look.gdshaderinc"
#include "res://src/look/shaders/solid.gdshaderinc"
// Rocks, plants, berries, stones, sticks, far islands, clouds. With pop on, a prop is blank pale clay until the land under it is seen, and then takes its paint. It always stands.
uniform sampler2D seen : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D biome : filter_linear, repeat_disable, hint_default_black;
uniform sampler2D coast_r : filter_linear, repeat_enable, hint_default_black;
uniform vec2 grid = vec2(45.0, 33.0);
uniform bool pop = true;
uniform vec3 base_c : source_color = vec3(0.6, 0.5, 0.4);
uniform vec3 second_c : source_color = vec3(0.8, 0.7, 0.6);
uniform vec3 tint_wind = vec3(1.0);
uniform vec3 tint_bog = vec3(1.0);
uniform vec3 tint_ash = vec3(1.0);
uniform float bend = 0.0;                  // 0 for rocks, 1 for plants
uniform vec2 wind_dir = vec2(0.0, 1.0);
uniform float gust = 0.0;
uniform float emit = 0.0;
uniform vec3 foot_c : source_color = vec3(0.4, 0.1, 0.16);
uniform float foot_h = 0.0;                // above 0: the foot melts into this colour
uniform float rocky = 0.0;                 // 1: a rock, with cracks and hewn faces
uniform float thin = 0.0;                  // 1: leaves, light comes through
uniform float ducks = 0.0;                 // 1: it bows out of the way when it stands between the camera and the leader
uniform float turns = 0.35;                // how much the season stains it: leaves 1, rock .35, food and eggs 0
varying vec3 rest;
varying vec3 wn;
varying vec3 wpos;
varying vec3 own;
varying vec2 damp;
varying float painted;                     // 0 blank clay .. 1 in its own colours

// 0 upright .. 1 it stands in the line of sight and leans aside. xy: which way
vec3 duck(vec3 o) {
	vec2 way = look_me.xz - look_eye.xz;
	float l = max(length(way), 0.01);
	way /= l;
	float along = dot(o.xz - look_eye.xz, way);
	float side = dot(o.xz - look_eye.xz, vec2(-way.y, way.x));
	float off = abs(side);
	float line = mix(look_eye.y, look_me.y, clamp(along / l, 0.0, 1.0)) - o.y;       // how high the line passes over its foot
	float in_way = (1.0 - smoothstep(0.55, 1.15, line)) * (1.0 - smoothstep(0.35, 0.75, off)) * smoothstep(-0.6, -0.1, along) * (1.0 - smoothstep(l - 0.3, l + 0.05, along));
	return vec3(vec2(-way.y, way.x) * (side < 0.0 ? -1.0 : 1.0), look_me.y < -50.0 ? 0.0 : in_way);
}

void vertex() {
	vec3 o = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	painted = pop ? smoothstep(0.35, 0.80, textureLod(seen, (o.xz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).r) : 1.0;
	float id = INSTANCE_CUSTOM.x;
	rest = VERTEX;
	if (rocky > 0.0) {                       // every rock shows another side of the one skin
		float a = id * 25.13;
		rest = vec3(rest.x * cos(a) - rest.z * sin(a), rest.y, rest.x * sin(a) + rest.z * cos(a));
		if (fract(id * 5.0) > 0.5) rest = rest.yzx;
	}
	vec3 v = VERTEX;
	vec3 w = (MODEL_MATRIX * vec4(v, 1.0)).xyz;
	float up = max(v.y, 0.0);
	float ph = id * 6.283;
	float lean = INSTANCE_CUSTOM.z;
	float sway = bend * up * up * (0.07 * sin(TIME * 1.6 + ph + o.x * 0.7) + lean * (0.28 + gust * 1.1 + 0.18 * gust * sin(TIME * 9.0 + ph + o.x * 2.0)));
	w.xz += wind_dir * sway;
	w.y -= bend * sway * sway * 0.5;
	if (ducks > 0.0) {                       // it leans, it never shrinks: nothing goes in and out of the ground
		vec3 aside = duck(o);
		float high = max(w.y - o.y, 0.0);
		w.xz += aside.xy * high * 0.75 * aside.z;
		w.y -= high * 0.35 * aside.z;
	}
	w = above_water(w, MIRRORED);
	wpos = w;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec3 bio = textureLod(biome, (o.xz + (grid - 1.0) * 0.5 + 0.5) / grid, 0.0).rgb;
	own = mix(mix(mix(vec3(1.0), tint_wind, bio.r), tint_bog, bio.g), tint_ash, bio.b) * mix(vec3(0.88), vec3(1.12), vec3(id, fract(id * 7.0), fract(id * 13.0)));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
	planet(VERTEX, NORMAL, MODEL_MATRIX);
}

void fragment() {
	vec3 n = normalize(wn);
	float near = 1.0 - smoothstep(5.0, 18.0, length(VERTEX));
	vec3 nn = near > 0.01 ? pressed(n, prints(wpos, n, 0.42), 0.03 * near) : n;
	vec3 nv = normalize((VIEW_MATRIX * vec4(planet_turn(nn, wpos), 0.0)).xyz);
	vec3 c = mix(base_c * own, second_c, clamp(COLOR.r, 0.0, 1.0));
	float ao = 1.0;
	float grain = 0.5;
	if (rocky > 0.0) {
		vec4 r = rock_at(rest);
		grain = r.b;
		nv = bumped(VERTEX, nv, r.r * 0.15 * near);
		c = mix(c * vec3(0.72, 0.68, 0.78), c * vec3(1.16, 1.12, 1.02), smoothstep(-0.2, 0.9, n.y));      // painted: light crown, cool foot
		c *= (0.7 + 0.6 * r.b) * (1.0 - 0.62 * r.g);
		ao = 1.0 - 0.6 * r.a;
	} else if (thin > 0.0) {
		c = mix(c * vec3(0.62, 0.70, 0.78), c * 1.12, smoothstep(0.0, 0.55, rest.y));
	}
	if (foot_h > 0.0) c = mix(foot_c, c, smoothstep(0.0, foot_h, rest.y));
	c = mix(vec3(0.86, 0.79, 0.68) * mix(0.82, 1.06, clamp(n.y * 0.5 + 0.5, 0.0, 1.0)), in_season(c, turns), painted);
	damp = weather(c, n.y, grain);
	if (wpos.y < SEA_Y + 0.14) {             // wet to where the sea has just been
		float w = 1.0 - smoothstep(SEA_Y + 0.02, SEA_Y + 0.10, wpos.y + (grain - 0.5) * 0.08 + 0.02 * sin(look_t * 0.55 + wpos.x));
		c = mix(c, c * vec3(0.58, 0.56, 0.60), w * 0.8);
		damp.x = max(damp.x, w);
	}
	NORMAL = nv;
	vec3 e = c * emit * painted;
	if (wpos.y < SEA_Y) {
		float d = SEA_Y - wpos.y;
		c *= vec3(0.82, 0.86, 0.84);
		e += c * vec3(0.85, 1.0, 0.92) * web(wpos.xz + n.xz * wpos.y * 0.6) * exp(-d * 0.8) * (0.4 + 0.6 * max(n.y, 0.0));
	}
	float fr = 1.0 - clamp(dot(nv, normalize(VIEW)), 0.0, 1.0);
	e += c * fr * fr * fr * 0.16 + look_sky * fr * fr * fr * fr * damp.x * 0.30;
	EMISSION = e;
	ALBEDO = c;
	AO = ao;
	ROUGHNESS = 0.8;
	SPECULAR = 0.1;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = ATTENUATION * sun_on(wpos);
	DIFFUSE_LIGHT += LIGHT_COLOR * clay_tone(nl, lit);
	if (thin > 0.0) DIFFUSE_LIGHT += LIGHT_COLOR * mix(lit, 1.0, 0.4) * vec3(1.0, 0.86, 0.40) * clamp(-nl, 0.0, 1.0) * thin * 0.65 / PI;
	float nh = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * lit * clay_shine(nh, damp) * clamp(nl * 3.0, 0.0, 1.0);
}
