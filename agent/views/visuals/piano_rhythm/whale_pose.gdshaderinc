// World-space flukes. The staff's wake follows the same articulated
// tips as the 3D surface, including the roll and delayed tail stroke.
float stroke_at(float t) {
	return 1.63 * t + 0.35;
}

vec2 rotate_pair(vec2 p, float angle) {
	float s = sin(angle);
	float c = cos(angle);
	return vec2(p.x * c - p.y * s, p.x * s + p.y * c);
}

vec3 fluke(float u, vec2 circle, float side, float beat) {
	float curl = sin(beat - 4.5 - 1.32 * u);
	float arc = sin(PI * u);
	// A notch at the midline, wide leading shoulders, swept tips.
	float front = -0.291 - 0.228 * pow(u, 1.85);
	float rear = -0.414 - 0.105 * u - 0.031 * sin(PI * pow(u, 0.54));
	rear += 0.002 * sin(u * 59.0) * arc;
	float x = mix(rear, front, 0.5 + 0.5 * circle.y);
	float y = 0.010 * circle.x * (1.0 - u * u) + 0.043 * u * curl + 0.015 * arc;
	return vec3(x, y, side * (0.196 * u - 0.002));
}

vec3 swim(vec3 p, float beat) {
	float along = 0.49 - p.x;
	float tail = smoothstep(0.31, 1.05, along);
	float roll = -0.31 + 0.145 * sin(beat * 0.51) - tail * (0.38 + 0.115 * sin(beat - 4.6));
	p.yz = rotate_pair(p.yz, roll);
	// The travelling wave is delayed at the narrow peduncle. Pitch and
	// yaw act on the articulated body after this flexion, not on the view.
	p.y += (0.007 + 0.089 * tail) * sin(beat - 5.24 * along);
	p.z += 0.041 * tail * cos(beat * 0.58 - 4.71 * along);
	p.xz = rotate_pair(p.xz, 0.145 + 0.18 * sin(beat * 0.31 - 1.0));
	p.xy = rotate_pair(p.xy, 0.125 + 0.094 * sin(beat * 0.50 - 0.98) + 0.11 * resolve);
	return p;
}
