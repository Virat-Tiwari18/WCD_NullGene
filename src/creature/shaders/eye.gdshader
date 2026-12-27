shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Eyeball: plain sphere. The pupil is painted, so looking around costs nothing.
uniform float gloss = 0.32;
instance uniform vec4 look = vec4(0.0, 0.0, -1.0, 0.885);   // direction in eyeball space, w = cosine of the pupil edge
instance uniform vec4 glow : source_color = vec4(0.0);
varying vec3 dir;

void vertex() { dir = normalize(VERTEX); }

void fragment() {
	float c = dot(normalize(dir), normalize(look.xyz));
	float aa = fwidth(c) + 0.0005;
	float pupil = smoothstep(look.w - aa, look.w + aa, c);
	ALBEDO = mix(vec3(0.90, 0.88, 0.84), vec3(0.025, 0.025, 0.03), pupil);
	ROUGHNESS = mix(gloss, 0.12, pupil);
	SPECULAR = 0.6;
	EMISSION = glow.rgb * glow.a * (1.0 - pupil);
}
