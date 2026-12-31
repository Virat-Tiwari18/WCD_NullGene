// The one light on everything of painted clay. Needs before it: varying vec3 wpos (where it is in the world); varying vec2 damp (from weather()).
void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = ATTENUATION * sun_on(wpos);
	DIFFUSE_LIGHT += LIGHT_COLOR * clay_tone(nl, lit);
	float nh = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0);
	SPECULAR_LIGHT += LIGHT_COLOR * lit * clay_shine(nh, damp) * clamp(nl * 3.0, 0.0, 1.0);
}
