// The light on the clay of the nest, the egg and the finds: the same wrapped, warm light as prop.gdshader.
void light() {
	float nl = dot(NORMAL, LIGHT);
	float wrap = clamp((nl + 0.5) / 1.5, 0.0, 1.0);
	vec3 warm_side = mix(vec3(1.0, 0.80, 0.66), vec3(1.0), clamp(nl * 1.5, 0.0, 1.0));
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * wrap * warm_side / PI;
	DIFFUSE_LIGHT += LIGHT_COLOR * (1.0 - ATTENUATION) * 0.10 * clamp((nl + 0.3) / 1.3, 0.0, 1.0) * vec3(1.0, 0.78, 0.62) / PI;
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * pow(max(dot(NORMAL, h), 0.0), 8.0) * 0.012 * clamp(nl * 2.0, 0.0, 1.0);
}
