// The reflection nebula and the young stars share a tilted local frame.
uniform vec4 nursery_center = vec4(0.0);
uniform float nursery_light = 0.0;

mat2 nursery_rotation() {
	float c = cos(nursery_center.w);
	float s = sin(nursery_center.w);
	return mat2(vec2(c, s), vec2(-s, c));
}

// The massive stars that carve the cavity are also the centres of the
// stellar associations. Positive Z points away from the passing camera.
vec3 association_center(int group) {
	if (group == 0) { return vec3(-0.63, -0.36, -0.23); }
	if (group == 1) { return vec3(0.28, 0.42, 0.3); }
	if (group == 2) { return vec3(1.54, -0.16, 0.61); }
	if (group == 3) { return vec3(-1.68, 0.25, 0.47); }
	if (group == 4) { return vec3(-0.29, -0.51, -0.04); }
	return vec3(0.93, 0.16, -0.37);
}

vec3 birth_site(int group) {
	vec3 p = association_center(group);
	vec3 offset = hash_seeds(hash_u(uint(group) + 7753u)).xyz - 0.5;
	return p + giant_heat * offset * vec3(0.88, 0.73, 1.21);
}
