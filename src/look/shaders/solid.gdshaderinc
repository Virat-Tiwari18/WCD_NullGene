// Noise in three directions, for bodies and rocks: read, not worked out. Include after look.gdshaderinc.
global uniform sampler3D look_solid : filter_linear, repeat_enable;              // r value noise, 16 to a side; g the same, 8; b fbm
global uniform sampler2D look_rock : filter_linear_mipmap, repeat_enable;        // the whole skin of a rock on a folded sphere: r height, g dark, b tone, a crack

// softens the steps between the 64 texels, so that a normal bent by it has no facets
vec3 rounded(vec3 p) {
	p = p * 64.0 + 0.5;
	vec3 i = floor(p);
	vec3 f = p - i;
	return (i + f * f * (3.0 - 2.0 * f) - 0.5) / 64.0;
}

float lump3(vec3 p) { return textureLod(look_solid, rounded(p * 0.0625), 0.0).r; }      // was vnoise3(p)
float quick3(vec3 p) { return textureLod(look_solid, p * 0.0625, 0.0).r; }              // the same, for colour only

vec4 rock_at(vec3 d) {
	float l = log2(max(max(length(dFdx(d)), length(dFdy(d))) * 512.0 / max(length(d), 0.001), 1.0));
	d /= abs(d.x) + abs(d.y) + abs(d.z);
	vec2 uv = d.y >= 0.0 ? d.xz : (1.0 - abs(d.zx)) * vec2(d.x >= 0.0 ? 1.0 : -1.0, d.z >= 0.0 ? 1.0 : -1.0);
	return textureLod(look_rock, uv * 0.5 + 0.5, l);
}
