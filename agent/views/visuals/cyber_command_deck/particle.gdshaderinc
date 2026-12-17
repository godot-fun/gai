const float SHUTTER = 0.013;

// Each component is independent of its own coordinate, so this velocity
// field is divergence-free. Two scales curl a filament without vibration.
vec3 eddy(vec3 q, float t) {
	vec3 u = q * 3.81 + vec3(0.73, 0.42, -0.52) * t;
	vec3 v = sin(u.yzx) + cos(u.zxy);
	return v + 0.28 * sin(3.17 * u.zxy + cos(2.24 * u.yzx + t));
}

// Stretch the billboard backwards along its projected velocity. A stationary
// particle has a circular kernel and no preferred screen-space direction.
vec2 swept_quad(vec2 uv, vec2 motion, float width, float limit, out float stretch) {
	float speed = length(motion);
	vec2 axis = speed > 0.001 ? motion / speed : vec2(1.0, 0.0);
	stretch = min(limit, speed);
	vec2 local = (uv - 0.5) * width;
	return axis * (local.x + (uv.x - 1.0) * stretch) + vec2(-axis.y, axis.x) * local.y;
}
