shader_type spatial;
render_mode diffuse_lambert, specular_disabled, ambient_light_disabled;
// The studio table. It shows only the shadow, then melts into the backdrop colour so there is no horizon.
uniform vec3 paper : source_color = vec3(0.906, 0.890, 0.859);
uniform vec3 shade : source_color = vec3(0.56, 0.53, 0.52);
uniform float gain = 1.0;
uniform float fade_from = 30.0;
uniform float fade_to = 70.0;
varying vec3 wp;

void vertex() {
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	ALBEDO = vec3(1.0);
}

void light() {
	float far = smoothstep(fade_from, fade_to, length(wp.xz));
	float lit = mix(ATTENUATION, 1.0, far);
	DIFFUSE_LIGHT += paper * gain * mix(shade / paper, vec3(1.0), lit);
}
