uniform vec3 tail_pose; // hook, lowered arc, startled fur
uniform float wave_offset;
uniform float mid_bend = 0.0;
uniform float tip_bend = 0.0;

// Both passes sweep the sphere rings along the same arc with rounded end caps.
float curve_tail(inout vec3 point, inout vec3 normal) {
	float u = asin(clamp(point.y, -1.0, 1.0)) / PI + 0.5;
	float t = clamp((u - 0.1) / 0.8, 0.0, 1.0);
	float cap = (u - 0.1 - 0.8 * t) * PI * 5.0;
	float a = t * 2.04;
	vec3 radial = vec3(sin(a), -cos(a), 0.0);
	vec3 tangent = vec3(cos(a), sin(a), 0.0);
	vec2 ring = point.xz / max(length(point.xz), 0.0001);
	normal = cos(cap) * (radial * ring.x + vec3(0, 0, ring.y)) + tangent * sin(cap);
	float fluff = tail_pose.z * (0.16 + 0.055 * sin(78.0 * t));
	// Let the cream tip fan out in two tufts, then taper into the end cap.
	float lock = smoothstep(0.74, 0.81, t) * (1.0 - smoothstep(0.81, 0.86, t));
	float tip = smoothstep(0.57, 0.94, t);
	fluff += 0.14 * tip + 0.13 * lock * ring.x * ring.x - 0.11 * smoothstep(0.95, 1.0, t);
	point = (radial + vec3(0, 1, 0)) * 1.36 + normal * (0.185 * (1.0 + fluff));
	point.y -= tail_pose.y * smoothstep(0.12, 1.0, t) * 0.61;
	point.x -= tail_pose.x * sin(t * PI) * 0.072;
	float curl = mid_bend * smoothstep(0.22, 0.72, t) + tip_bend * smoothstep(0.56, 1.0, t) + tail_pose.x * smoothstep(0.76, 1.0, t) * 0.41;
	mat2 turn = mat2(vec2(cos(curl), sin(curl)), vec2(-sin(curl), cos(curl)));
	vec2 pivot = vec2(1.26, 0.85);
	point.xy = pivot + turn * (point.xy - pivot);
	point.xy += radial.xy * wave_offset * smoothstep(0.38, 1.0, t) * cos(4.8 * (1.0 - t));
	point.xy += vec2(0.48, 0.21) * tail_pose.x * smoothstep(0.52, 1.0, t);
	normal.xy = turn * normal.xy;
	return t;
}
