#include "orbit_plane.gdshaderinc"

// Invert perspective on an inclined circle. The length of the inverse
// gradient converts distance from the orbit into screen pixels, even at
// the foreshortened ends. The moving head uses the same plane in dust.
vec3 orbit_track(vec2 p, float r, bool companion) {
	vec4 plane = flight_plane(companion, orbit_clock);
	vec2 along = vec2(cos(plane.x), sin(plane.x));
	vec2 across = vec2(-along.y, along.x);
	vec2 view = vec2(dot(p, along), dot(p, across) / plane.y);
	float rise = sqrt(1.0 - plane.y * plane.y);
	float zoom = eye / max(0.0001, focal_length() + view.y * rise);
	vec2 q = view * zoom;
	float reach = length(q);
	float delta = reach - plane.z;
	if (abs(delta) > 0.56) {
		return vec3(0.0);
	}
	vec2 circle = q / reach;
	vec2 grad = vec2(circle.x, (circle.y - reach * rise / eye) / plane.y);
	float d = delta * radius_px / (zoom * length(grad));
	float scale = clamp(sqrt(radius_px / 216.0), 0.64, 2.64);
	vec3 point = vec3((along * circle.x + across * (circle.y * plane.y)) * vec2(1.0, -1.0), circle.y * rise) * plane.z;
	float visible = globe_visibility(point, p, radius_px);
	if (visible <= 0.0 || abs(d) > 27.0 * scale) {
		return vec3(0.0);
	}

	float theta = atan(circle.y, circle.x);
	float arc = fract((plane.w - theta) / TAU + 0.25) * TAU - 0.25 * TAU;
	float tail = smoothstep(-0.028, 0.0, arc) * exp(-1.95 * max(arc, 0.0));
	float front = smoothstep(-1.12, 1.18, point.z);
	float rim = smoothstep(0.73, 1.27, r);
	float sun = sun_visibility(point);
	float near = (0.65 + 0.48 * front) * (0.64 + 0.36 * sun);
	float width = scale * (0.78 + 0.48 * front);
	float normal = d / width;
	vec3 hue = companion ? mix(cold, beam, 0.58) : signal_color;
	vec3 white = mix(hue, vec3(1.0), light_theme ? 0.0 : 0.82);
	float edge = bell((r - 1.055) * 12.0);
	float base = (0.13 + 0.50 * rim + 0.21 * edge) * near;
	float core = hair(d, width * (1.05 + 0.72 * tail));
	vec3 light = hue * base * (core + 0.32 * bell(normal / 2.1) + 0.085 * bell(normal / 6.2));

	// A second, broken strand resolves on the outside of each turn.
	// Both strings of beads drift with the pilot, at different speeds.
	float strand = 0.5 + 0.5 * cos(theta * 7.0 - 0.53 * orbit_clock);
	float spacing = 3.1 + 3.2 * strand;
	float dots = fract(theta * 108.0 / TAU - orbit_clock * 0.46) - 0.5;
	float beads = bell(dots * 6.0);
	float foil = (0.28 + 0.40 * beads) * strand * rim * near;
	light += mix(hue, white, 0.32) * foil * hair(d + spacing * width, 0.89 * scale);
	float knot = cos(4.0 * theta - orbit_clock * 0.73);
	float glint = bell((1.0 - knot) * 103.0) * rim * near;
	light += white * glint * (0.64 * core + 0.21 * bell(normal / 3.6));

	// The core narrows and cools down the trail. Two threads fan out
	// into the same rotating plume that carries the individual grains.
	float twist = 4.6 * sin(10.7 * arc + 0.59 * orbit_clock) * smoothstep(0.0, 0.31, arc);
	float wake = bell((normal - twist) * 0.82) + 0.52 * bell((normal + twist) * 1.16);
	light += mix(hue, white, tail * tail) * tail * (0.87 * core + 0.58 * bell(normal / 2.62));
	light += hue * tail * (0.32 * bell(normal / 7.4) + 0.26 * wake);
	float limit = 1.0 - smoothstep(0.29, 0.56, abs(delta));
	return light * (visible * limit * (companion ? 0.82 : 1.0));
}

vec3 orbital_guide(vec2 p, float r) {
	return orbit_track(p, r, false) + orbit_track(p, r, true);
}
