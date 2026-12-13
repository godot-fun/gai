// A single rounded sleeve across both links. Unit sphere poles cap the ends.
uniform vec3 elbow;
uniform vec3 wrist;

void bend_arm(inout vec3 point, inout vec3 normal) {
	float t = clamp(0.5 - point.y * 0.75, 0.0, 1.0);
	vec3 control = 1.55 * elbow - 0.275 * wrist;
	vec3 tangent = normalize(mix(control, wrist - control, t));
	vec3 right = normalize(cross(vec3(0.0, 0.0, 1.0), tangent));
	vec3 front = cross(tangent, right);
	vec3 radial = right * point.x + front * point.z;
	vec3 center = mix(control * t, mix(control, wrist, t), t);
	float cap = (0.5 - point.y * 0.75 - t) * 0.62;
	// Round the shoulder, taper at the wrist and ease into the cream cuff.
	float radius = mix(0.24, 0.19, smoothstep(0.14, 0.88, t));
	radius += 0.016 * smoothstep(0.84, 1.0, t);
	point = center + radial * radius + tangent * cap;
	normal = normalize(radial + tangent * (cap * 8.0 - normal.y * 0.27));
}
