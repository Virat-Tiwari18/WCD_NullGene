shader_type canvas_item;
// Look study: the last pass. Paper under the paint, grain of film, a slightly darker edge.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;
uniform float paper = 0.0;
uniform float grain = 0.0;
uniform float edge = 0.0;
float h21(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h21(i), h21(i + vec2(1, 0)), f.x), mix(h21(i + vec2(0, 1)), h21(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	vec2 p = SCREEN_UV / SCREEN_PIXEL_SIZE;
	float tooth = vn(p * 0.42) * 0.45 + vn(p * 0.17 + 40.0) * 0.25 + vn(vec2(p.x * 0.05 + p.y * 0.02, p.y * 0.55)) * 0.15 + vn(vec2(p.x * 0.60, p.y * 0.045 - p.x * 0.01)) * 0.15;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c *= 1.0 + (tooth - 0.5) * 2.0 * paper;
	c = mix(c, c * vec3(1.01, 1.0, 0.975) + vec3(0.008, 0.005, 0.0), clamp(paper * 6.0, 0.0, 1.0));
	float g = h21(p + fract(TIME) * 317.0) - 0.5;
	c += g * grain * mix(1.0, 0.35, l);
	vec2 q = SCREEN_UV - 0.5;
	c *= 1.0 - edge * smoothstep(0.30, 0.90, dot(q, q) * 2.2);
	COLOR = vec4(c, 1.0);
}
