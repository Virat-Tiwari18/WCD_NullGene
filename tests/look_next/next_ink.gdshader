shader_type spatial;
render_mode unshaded, depth_test_disabled, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
// Look study: lines wherever depth or direction breaks, over the whole picture.
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D norm_tex : hint_normal_roughness_texture, repeat_disable, filter_nearest;
uniform vec3 ink : source_color = vec3(0.17, 0.11, 0.17);
uniform float px = 1.5;
void vertex() { POSITION = vec4(VERTEX.xy, 1.0, 1.0); }
float lin(vec2 uv, mat4 inv_p) { vec4 q = inv_p * vec4(uv * 2.0 - 1.0, textureLod(depth_tex, uv, 0.0).r, 1.0); return -q.z / q.w; }
vec3 nor(vec2 uv) { return textureLod(norm_tex, uv, 0.0).xyz * 2.0 - 1.0; }
void fragment() {
	vec2 s = px / VIEWPORT_SIZE;
	float d = lin(SCREEN_UV, INV_PROJECTION_MATRIX);
	float a = lin(SCREEN_UV + vec2(s.x, 0.0), INV_PROJECTION_MATRIX);
	float b = lin(SCREEN_UV - vec2(s.x, 0.0), INV_PROJECTION_MATRIX);
	float c = lin(SCREEN_UV + vec2(0.0, s.y), INV_PROJECTION_MATRIX);
	float e = lin(SCREEN_UV - vec2(0.0, s.y), INV_PROJECTION_MATRIX);
	float curve = abs(a + b - 2.0 * d) + abs(c + e - 2.0 * d);
	float line = smoothstep(0.035, 0.075, curve / d);
	vec3 n = nor(SCREEN_UV);
	float nn = 4.0 - dot(n, nor(SCREEN_UV + vec2(s.x, 0.0))) - dot(n, nor(SCREEN_UV - vec2(s.x, 0.0))) - dot(n, nor(SCREEN_UV + vec2(0.0, s.y))) - dot(n, nor(SCREEN_UV - vec2(0.0, s.y)));
	line = max(line, smoothstep(0.9, 1.6, nn) * 0.8 * (1.0 - smoothstep(4.0, 12.0, d)));
	line *= 1.0 - smoothstep(14.0, 60.0, d);
	ALBEDO = ink;
	ALPHA = line * 0.88;
}
