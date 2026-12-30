// The island curls up into a ball (see planet.gd). planet_k: 0 flat, 1 a ball of radius planet_r. planet_c: the point that
// stays on top. Every distance from it over the ground becomes the same distance over the ball, so nothing on the land
// stretches along the way there. Below 0.0005 everything is left exactly as it was.
global uniform float planet_k;
global uniform vec3 planet_c;
global uniform float planet_r;

// where the point w of the flat world is on the ball
vec3 planet_point(vec3 w) {
	if (planet_k < 0.0005) return w;
	vec2 d = w.xz - planet_c.xz;
	float l = length(d);
	vec2 way = l > 0.00001 ? d / l : vec2(1.0, 0.0);
	float r = planet_r / planet_k;
	float a = min(l / r, PI);
	float h = w.y - planet_c.y;
	float s = sin(a * 0.5);
	vec2 xz = planet_c.xz + way * sin(a) * (r + h);
	// h cos a - 2 r sin^2(a/2) is cos a (r + h) - r without taking two large numbers apart
	return vec3(xz.x, planet_c.y + h * cos(a) - 2.0 * r * s * s, xz.y);
}

// the direction dir at the flat point w, turned the way the ball turns the land there
vec3 planet_turn(vec3 dir, vec3 w) {
	if (planet_k < 0.0005) return dir;
	vec2 d = w.xz - planet_c.xz;
	float l = length(d);
	if (l < 0.00001) return dir;
	vec2 way = d / l;
	float a = min(l * planet_k / planet_r, PI);
	float out_amt = dot(dir.xz, way);
	float turned = out_amt * cos(a) + dir.y * sin(a);
	vec2 xz = dir.xz + way * (turned - out_amt);
	return vec3(xz.x, dir.y * cos(a) - out_amt * sin(a), xz.y);
}

// the flat point that was curled onto w
vec3 planet_flat(vec3 w) {
	if (planet_k < 0.0005) return w;
	float r = planet_r / planet_k;
	vec2 d = w.xz - planet_c.xz;
	float out_len = length(d);
	float up = w.y - planet_c.y + r;
	vec2 way = out_len > 0.00001 ? d / out_len : vec2(1.0, 0.0);
	float a = atan(out_len, up);
	vec2 xz = planet_c.xz + way * a * r;
	return vec3(xz.x, planet_c.y + length(vec2(out_len, up)) - r, xz.y);
}

// call at the end of vertex(): curls VERTEX and NORMAL. The shadow pass runs vertex() too, so shadows follow.
void planet(inout vec3 v, inout vec3 n, mat4 model) {
	if (planet_k < 0.0005) return;
	mat3 m = mat3(model);
	mat3 back = inverse(m);
	vec3 w = m * v + model[3].xyz;
	vec3 wn = planet_turn(normalize(transpose(back) * n), w);
	v = back * (planet_point(w) - model[3].xyz);
	n = normalize(transpose(m) * wn);
}
