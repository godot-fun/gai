#include "orbit_plane.gdshaderinc"

// Undo perspective on the projected circle. Its tangent gradient (rather
// than a fixed scale) keeps the front and rear rim widths in screen pixels.
vec3 orbital_guide(vec2 p, float r) {
	float tilt = guide_tilt();
	float pitch = guide_pitch();
	vec2 along = vec2(cos(tilt), sin(tilt));
	vec2 across = vec2(-along.y, along.x);
	vec2 view = vec2(dot(p, along), dot(p, across) / pitch);
	float rise = sqrt(1.0 - pitch * pitch);
	float zoom = eye / max(0.0001, focal_length() + view.y * rise);
	vec2 q = view * zoom;
	float axis = GUIDE_RADIUS;
	float reach = length(q);
	float front = smoothstep(-0.03, 0.03, q.y * rise - 1.0 / eye);
	float behind = smoothstep(-1.0, 1.0, (r - 1.0) * radius_px);
	float visible_arc = max(front, behind);
	float theta = pilot_angle();
	vec3 gold = signal_color;
	vec3 white = mix(signal_color, vec3(1.0), 0.79);
	vec3 light = vec3(0.0);
	if (reach > 1.15 && reach < 1.84 && visible_arc > 0.0) {
		float a = atan(q.y, q.x);
		vec2 gradient = vec2(cos(a), (sin(a) - reach * rise / eye) / pitch);
		float dist = (reach - axis) * radius_px / max(0.01, zoom * length(gradient));
		float offset = fract((theta - a) / TAU) * TAU;
		float tail = exp(-offset * 1.68);
		float near = 0.58 + 0.42 * front;
		float rim = smoothstep(0.78, 1.34, r);
		float ticks = abs(fract(a * 144.0 / TAU + orbit_clock * 0.22) - 0.5);
		float chain = 1.0 - smoothstep(0.074, 0.165, ticks);
		float band = 0.06 + 0.49 * rim;
		light += mix(cold, beam, 0.62) * near * band * (hair(dist, 0.85) + 0.19 * bell(dist / 3.15));
		light += beam * chain * rim * hair(dist + 3.8, 1.12) * 0.58;
		light += gold * (0.18 + 0.18 * rim + 0.84 * tail) * hair(dist, 1.03) * near;
		light += mix(gold, white, tail * tail) * tail * (0.72 * hair(dist, 2.0) + 0.68 * bell(dist / 3.4) + 0.24 * bell(dist / 9.0));
		float wake = sin(offset * 7.1 + 0.3) * 4.0;
		light += gold * bell((dist - wake) * 0.53) * exp(-offset * 2.8) * 0.44;
		light *= visible_arc;
	}
	return light;
}
