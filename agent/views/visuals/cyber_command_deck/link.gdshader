shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"
#include "orbit_plane.gdshaderinc"

uniform vec3 glass : source_color;
uniform float socket_radius;
uniform vec2 world_offset;
uniform vec4 starts[8];
uniform vec4 ends[8];

varying vec4 ink;
varying vec3 amber;
varying vec3 blue;
varying vec4 motion;
varying vec4 first;
varying vec4 last;
varying vec3 lengths;
varying vec2 pixel;
varying vec2 packet;

void vertex() {
	first = starts[INSTANCE_ID];
	last = ends[INSTANCE_ID];
	ink = COLOR;
	amber = beacon_image(pilot_position(false));
	blue = beacon_image(pilot_position(true));
	// Arc fraction, signed power, wire level, revealed fraction.
	motion = INSTANCE_CUSTOM;
	vec2 a = first.xy;
	vec2 b = first.zw;
	vec2 c = last.xy;
	vec2 d = last.zw;
	float margin = max(23.0, 0.18 * socket_radius);
	vec2 lo = min(min(a, b), min(c, d)) - margin;
	vec2 hi = max(max(a, b), max(c, d)) + margin;
	pixel = mix(lo, hi, UV);
	VERTEX = pixel;

	// Use the cumulative length at each elbow for both the travelling
	// light and its wake. The middle span can vanish on a straight link.
	vec3 leg = vec3(length(b - a), length(c - b), length(d - c));
	lengths = vec3(leg.x, leg.x + leg.y, leg.x + leg.y + leg.z);
	vec3 t = clamp((motion.x * lengths.z - vec3(0.0, lengths.xy)) / max(leg, vec3(0.001)), 0.0, 1.0);
	packet = a + (b - a) * t.x + (c - b) * t.y + (d - c) * t.z;
}

// Squared distance and distance travelled to the closest point on a leg.
vec2 closest(vec2 p, vec2 a, vec2 b, float start, float finish) {
	vec2 axis = b - a;
	float t = clamp(dot(p - a, axis) / max(0.0001, dot(axis, axis)), 0.0, 1.0);
	vec2 delta = p - (a + axis * t);
	return vec2(dot(delta, delta), mix(start, finish, t));
}

void fragment() {
	vec2 a = first.xy;
	vec2 b = first.zw;
	vec2 c = last.xy;
	vec2 d = last.zw;
	vec2 hit = closest(pixel, a, b, 0.0, lengths.x);
	vec2 elbow = closest(pixel, b, c, lengths.x, lengths.y);
	vec2 outer = closest(pixel, c, d, lengths.y, lengths.z);
	hit = elbow.x < hit.x ? elbow : hit;
	hit = outer.x < hit.x ? outer : hit;

	float unit = clamp(socket_radius / 217.0, 0.72, 2.12);
	float side = sqrt(hit.x) / unit;
	float reach = lengths.z / unit;
	float along = hit.y / unit;
	float cover = smoothstep(-1.4, 0.0, reach * motion.w - along);
	float power = abs(motion.y);
	float level = motion.z;
	float lag = (motion.x * reach - along) * sign(motion.y);
	float wake = smoothstep(-1.8, 1.1, lag) * exp(-max(lag, 0.0) / min(33.0, 0.19 * reach + 0.1)) * power;
	float hinge = min(length(pixel - b), length(pixel - c)) / unit;
	float turn = bell(hinge / 7.3);
	vec3 tint = ink.rgb;
	vec3 bright = mix(tint, vec3(1.0), light_theme ? 0.0 : 0.83);
	vec3 wire = mix(cold, tint, light_theme ? 0.88 : 0.68);
	float line = hair(side * unit, max(1.0, 1.12 * unit));
	float rails = hair((side - 2.94) * unit, unit) * (0.15 * turn + 0.36 * wake);
	float joint = hair((hinge - 2.05) * unit, 0.98 * unit);
	float conductor = level * (0.78 * line + 0.15 * bell(side / 2.3) + 0.39 * joint);
	float trail = 0.85 * bell(side / 1.36) + 0.25 * bell(side / 4.8) + 0.31 * turn;
	vec3 light = (wire * conductor + tint * (rails + trail * wake)) * cover;
	float shade = 0.61 * cover * level * (1.0 - smoothstep(1.0, 3.2, side));

	// A recessed socket joins the azimuth ring to the conductor.
	vec2 radial = normalize(a);
	vec2 local = (pixel - a) / unit;
	vec2 socket = vec2(dot(local, radial), dot(local, vec2(-radial.y, radial.x)));
	float r = length(socket);
	float size = clamp(0.036 * socket_radius / unit, 3.8, 9.2);
	float ring = hair((r - size) * unit, 1.18 * unit);
	float disk = 1.0 - smoothstep(size - 0.1, size + 1.2, r);
	float collar = hair((r - size - 2.72) * unit, 1.14 * unit) * smoothstep(0.7, 0.97, abs(socket.y) / size);
	float hub = 1.0 - smoothstep(0.26, 0.54, r / size);
	float stem = smoothstep(-0.116, -0.089, socket.x * unit / socket_radius) * (1.0 - step(0.0, socket.x));
	float arrival = power * bell(motion.x * 8.6);
	light *= 1.0 - disk;
	light += tint * (0.51 * stem * (1.0 - disk) * hair(socket.y * unit, unit) + hub);
	light += wire * (0.24 * collar + ring * (0.36 + level));
	light += tint * (0.28 * level + 0.49 * arrival) * bell(r / (1.47 * size));
	shade = max(shade, disk * 0.94);

	// The kernel crosses a corner continuously even outside the thin wire.
	vec2 lens = (pixel - packet) / unit;
	float dist = length(lens);
	float flash = 0.41 * bell(hinge / 8.0) + arrival + bell((1.0 - motion.x) * 9.3);
	float streak = bell(lens.x / 18.0) * bell(lens.y / 0.76);
	light += power * bright * (1.49 * bell(dist / 2.25) + 0.32 * streak * flash);
	light += power * tint * (0.67 * bell(dist / 4.55) + (0.21 + 0.13 * flash) * bell(dist / 11.2));
	// A pilot flying past the socket lights its sleeve and the two
	// edges of the conductor, leaving the status dot in its own hue.
	vec3 bounce = bounced_light((pixel - world_offset) / radius_px, amber, blue) * smoothstep(0.47, 0.93, elapsed);
	light += bounce * (0.93 * collar + 0.54 * ring + 0.14 * bell((r - size) * 0.23));
	light += bounce * (0.87 * line + 0.56 * joint + 0.13 * bell(side / 4.3)) * cover * (1.0 - disk);
	vec4 glow = expose(light);
	COLOR = (glow + vec4(glass, 1.0) * shade * (1.0 - glow.a)) * ink.a;
}
