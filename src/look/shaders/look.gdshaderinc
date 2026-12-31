// What every painted-clay shader shares: the lamp, the hour, the weather, the noise. All of it is set by look.gd and by nobody else.
global uniform vec3 look_sun;              // the way the light travels, length 1
global uniform vec3 look_shade;            // colour of the shadow side
global uniform vec3 look_sky;              // the sky near the horizon now: what wet clay and far water shine with
global uniform float look_clouds;          // how dark the shadows of passing clouds are
global uniform float look_ember;           // glow in the cracks of the dark red land
global uniform vec3 look_eye;              // the camera of the game, also while its mirror or the lamp draws
global uniform vec3 look_me;               // the leader; y below -50: nobody to keep in view
global uniform float look_t;               // seconds; the water of the picture and of Sea.level() run on it
global uniform float wet;                  // 0..1 rain
global uniform float frost;                // 0..1
global uniform vec4 season;                // rgb its colour, a how much of it
global uniform sampler2D look_noise : filter_linear_mipmap, repeat_enable;       // r fbm, g value noise (16 to a side), b edge of cells, a their number (8)
global uniform sampler2D look_grit : filter_linear_mipmap, repeat_enable;        // r height of a grain, g its number, b its rank, a free
global uniform sampler2D look_clay : filter_linear_mipmap, repeat_enable;        // rg slope of soft thumbprints, b the print
const float SEA_Y = 0.10;
const uint MIRROR = 524288u;               // the layer only the mirrored camera sees
// true while the mirror draws. The lamp's own pass has no layers of its own, only a flat projection: it must not be taken for the mirror
#define MIRRORED (PROJECTION_MATRIX[3][3] < 0.5 && (CAMERA_VISIBLE_LAYERS & MIRROR) != 0u)

float soft(vec2 p) { return texture(look_noise, p * 0.0625, -0.5).r; }           // was fbm(p)
float lump(vec2 p) { return texture(look_noise, p * 0.0625, -0.5).g; }           // was vnoise(p)
vec2 plates(vec2 p) { return texture(look_noise, p * 0.125, -0.5).ba * vec2(0.5, 1.0); }      // distance from the edge of a cell, its number

// grains pressed into the clay: x height, y number. many: the share of places that have one
vec2 grains(vec2 p, float many) {
	vec3 g = texture(look_grit, p * 0.0625, -0.5).rgb;
	return vec2(g.r * 0.8 * (1.0 - smoothstep(many - 0.02, many + 0.02, g.b)), g.g);
}

// slope of the soft thumbprints in the world, from three sides
vec3 prints(vec3 p, vec3 n, float scale) {
	vec3 w = abs(n);
	w *= w;
	w *= w;
	w /= w.x + w.y + w.z;
	vec2 a = texture(look_clay, p.xz * scale).rg - 0.5;
	vec2 b = texture(look_clay, p.zy * scale).rg - 0.5;
	vec2 c = texture(look_clay, p.xy * scale).rg - 0.5;
	return (w.y * vec3(a.x, 0.0, a.y) + w.x * vec3(0.0, b.y, b.x) + w.z * vec3(c.x, c.y, 0.0)) * (40.0 * scale);
}

vec3 pressed(vec3 n, vec3 g, float amount) { return normalize(n - amount * (g - n * dot(g, n))); }

// bend a normal by a height h (same space and unit as p), from screen derivatives. Needs smooth heights.
vec3 bumped(vec3 p, vec3 n, float h) {
	vec3 dx = dFdx(p);
	vec3 dy = dFdy(p);
	vec3 r1 = cross(dy, n);
	vec3 r2 = cross(n, dx);
	float det = dot(dx, r1);
	vec3 g = sign(det) * (dFdx(h) * r1 + dFdy(h) * r2);
	return normalize(abs(det) * n - g);
}

float grey(vec3 c) { return dot(c, vec3(0.30, 0.59, 0.11)); }

// the season stains what grows and what lies on the ground
vec3 in_season(vec3 c, float how) { return mix(c, (grey(c) * 0.85 + 0.04) * season.rgb, season.a * how); }

// rain and frost. up: world normal y, grain: any noise 0..1. x: how wet it is here, y: how frosted
vec2 weather(inout vec3 c, float up, float grain) {
	float w = wet * mix(0.40, 1.0, smoothstep(-0.2, 0.7, up)) * mix(0.75, 1.0, grain);
	float f = clamp(frost * 1.4 * smoothstep(0.55, 0.95, up + (grain - 0.5) * 1.1), 0.0, 1.0);
	c = mix(c, c * mix(vec3(0.50), min(c * 1.6, vec3(1.0)), 0.55), w * 0.75);
	c = mix(c, vec3(0.84, 0.89, 0.97), f * 0.78);
	return vec2(w * (1.0 - f), f);
}

float ggx(float ndh, float rough) {
	float a = rough * rough;
	float k = ndh * ndh * (a * a - 1.0) + 1.0;
	return a * a / (PI * k * k);
}

// how much of the lamp comes through the clouds
float sun_on(vec3 w) {
	if (look_clouds < 0.001) return 1.0;
	vec2 p = w.xz - look_sun.xz / min(look_sun.y, -0.15) * w.y;
	return 1.0 - look_clouds * smoothstep(0.50, 0.66, soft(p * 0.075 + vec2(look_t * 0.02, look_t * 0.007) + 5.0));
}

// painted clay: a shadow, a middle and a light tone with soft steps. Times LIGHT_COLOR. lit: shadow and clouds together
vec3 clay_tone(float nl, float lit) {
	float x = clamp(nl * 0.5 + 0.5, 0.0, 1.0) * mix(0.36, 1.0, lit);
	float b = 0.5 * smoothstep(0.17, 0.43, x) + 0.5 * smoothstep(0.53, 0.79, x);
	return mix(look_shade, vec3(1.0), b) * (mix(0.13, 0.95, b) / PI);
}

// shine of clay. damp: x wet, y frost (see weather)
float clay_shine(float nh, vec2 damp) {
	return ggx(nh, 0.58) * 0.024 + damp.x * (ggx(nh, 0.24) * 0.030 + ggx(nh, 0.44) * 0.03) + damp.y * ggx(nh, 0.36) * 0.05;
}

// light through moving water: a web of bright lines
float web(vec2 p) {
	float a = texture(look_noise, p * 0.125 + vec2(look_t * 0.010, look_t * 0.006)).b;
	float b = texture(look_noise, p * 0.171 + vec2(0.37 - look_t * 0.008, look_t * 0.009)).b;
	float x = 1.0 - min(min(a, b), 1.0);
	x *= x;
	x *= x;
	return x * x * 1.4 + 0.10 * x;
}

// metres beyond the edge of the land, below 0 on it. coast_r: its reach by angle, 360 values
float beyond(sampler2D coast_r, vec2 p) {
	float th = atan(p.y, p.x) / TAU + 0.5 / 360.0;
	float r = textureLod(coast_r, vec2(th, 0.5), 0.0).r;
	float r2 = textureLod(coast_r, vec2(th + 1.0 / 90.0, 0.5), 0.0).r;
	float s = (r2 - r) / max(TAU / 90.0 * r, 0.001);
	return (length(p) - r) / sqrt(1.0 + s * s);
}

// what is not seen yet: pale clay, low at the shore. The same numbers as IslandView.blank_at()
float blank_at(float sd) { return mix(0.24, 0.80, smoothstep(0.1, 3.2, -sd)); }

// the mirrored camera must not see what lies under water: it is pressed flat onto the surface and drawn in a little
vec3 above_water(vec3 w, bool in_mirror) {
	if (!in_mirror || w.y >= SEA_Y) return w;
	return vec3(w.x, SEA_Y, w.z);
}
