// Camera at (0, 0, eye) looking along -Z. The apparent radius of a unit
// sphere stays exactly one in screen space as the camera moves in and out.
// Coordinates are Y-up until the last step of projection.
uniform float eye;

float focal_length() {
	return sqrt(eye * eye - 1.0);
}

vec2 project_point(vec3 q) {
	return q.xy * vec2(1.0, -1.0) * (focal_length() / max(0.1, eye - q.z));
}

vec3 viewing_ray(vec2 screen) {
	return normalize(vec3(screen.x, -screen.y, -focal_length()));
}

// The tangent to the unit sphere touches z=1/eye. Beyond that tangent
// plane the horizon, not the equator, clips elevated arcs and particles.
float globe_visibility(vec3 q, vec2 screen, float scale) {
	float limb = length(screen) - 1.0;
	return smoothstep(-1.1, 1.1, max(limb, q.z - 1.0 / eye) * scale);
}

// Occlusion of a distant source by the globe. The width of the penumbra
// grows with the distance of the point behind the planet.
float sun_visibility(vec3 q) {
	float depth = min(0.0, dot(q, key_light));
	float impact = dot(q, q) - depth * depth;
	float blur = 0.055 - 0.091 * depth;
	return smoothstep(1.0 - blur, 1.0 + blur, impact);
}

// Return the first hit on a sphere. The caller has already intersected
// the outer shell and supplies the closest approach for all inner layers.
vec3 shell_hit(vec3 ray, float impact_squared, float radius) {
	float offset = sqrt(max(0.0, radius * radius - impact_squared));
	return vec3(0.0, 0.0, eye) + ray * (-eye * ray.z - offset);
}
