// The first light follows a small circle on the Earth, starting at the
// solar tangent. Angle is measured in world space, even on a foreshortened
// coastline. Each arriving grain uses this same distance to land on cue.
float dawn_distance(vec3 normal) {
	vec2 bearing = normalize(key_light.xy);
	vec3 origin = vec3(bearing * focal_length(), 1.0) / eye;
	return acos(clamp(dot(normal, origin), -1.0, 1.0));
}

float dawn_angle(float time) {
	return 3.04 * smoothstep(-0.048, 0.804, time);
}
