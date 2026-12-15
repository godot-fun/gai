shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;

#include "jarvis_field.gdshaderinc"

varying vec3 hue;
varying vec3 point;
varying float brightness;
varying vec3 beam;
varying float hot;

// Wind around the magnetic axis, keeping the first and last points fixed.
// The satellite strands corkscrew in the local cross section of the bundle.
vec3 path(vec3 a, vec3 b, vec3 across, vec3 up, float u, vec3 fiber) {
	float taper = sin(PI * u);
	float phi = motion.y * 1.17 + TAU * fiber.y;
	vec3 axis = normalize(mix(vec3(0.08, 0.19, 1.0), tool_axis, form.z));
	vec3 p = mix(a, b, u);
	float curve = 0.27 + 0.23 * form.x + 0.39 * form.y + 0.19 * form.z;
	float bend = -curve * (0.85 + 0.31 * sin(phi + u * 3.0));
	float corkscrew = u * (5.1 + fiber.z * 3.2) + TAU * fiber.x - phi * 1.4;
	float radius = step(0.01, fiber.x) * (0.012 + 0.065 * fiber.z);
	p += taper * radius * (across * cos(corkscrew) + up * sin(corkscrew));
	return spin_about(p, axis, bend * taper);
}

void vertex() {
	vec3 a = site_position(MODEL_MATRIX[3].xyz);
	vec3 b = site_position(MODEL_MATRIX[3].xyz + MODEL_MATRIX[0].xyz);
	vec3 fiber = INSTANCE_CUSTOM.xyz;
	float routed = routes[int(INSTANCE_CUSTOM.w)];
	float primary_lane = 1.0 - step(0.01, fiber.x);
	float delta = packet_position(fiber.y) - UV.x;
	float pulse = exp2(-62.0 * delta * delta);
	float head = exp2(-860.0 * delta * delta);
	// Transport the strand frame with its hub. Switching between fixed world
	// axes would flip the winding every time the bond crosses a pole.
	vec3 rest = normalize(MODEL_MATRIX[0].xyz);
	vec3 unit = normalize(b - a);
	vec3 swing = cross(rest, unit);
	vec3 across = normalize(MODEL_MATRIX[1].xyz);
	vec3 v = cross(swing, across);
	across += v + cross(swing, v) / max(0.0001, 1.0 + dot(rest, unit));
	vec3 up = cross(unit, across);
	point = path(a, b, across, up, UV.x, fiber);
	vec3 ahead = path(a, b, across, up, UV.x + 0.002, fiber);
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(point, 1.0);
	vec4 tangent = PROJECTION_MATRIX * VIEW_MATRIX * vec4(ahead - point, 0.0);
	vec2 dir = (tangent.xy * clip.w - clip.xy * tangent.w) * VIEWPORT_SIZE;
	vec2 normal = vec2(dir.y, -dir.x) / max(0.00001, length(dir));
	float scale_px = max(0.74, min(VIEWPORT_SIZE.x, VIEWPORT_SIZE.y) / 850.0);
	float width = 0.30 + 0.22 * fiber.z + primary_lane * 0.36 + routed * (0.21 + 0.55 * primary_lane);
	float extent = (2.0 + 6.5 * primary_lane) * scale_px;
	clip.xy += normal * UV.y * extent * 2.0 / VIEWPORT_SIZE * clip.w;
	POSITION = clip;

	float alive = 0.5 + 0.5 * sin(TAU * fiber.y + motion.y * 1.3);
	float light = 0.36 + 0.64 * depth_light(point);
	brightness = (0.14 + 0.55 * sq(alive) + 0.44 * pulse + 0.24 * primary_lane) * light;
	brightness *= (0.47 + 0.53 * primary_lane) * (0.74 + 0.26 * motion.z);
	brightness += (0.48 + primary_lane * 0.61) * routed;
	brightness *= smoothstep(0.37, 0.68, deployment);
	hot = pulse * 0.56 + head;
	beam = vec3(UV.y * extent, width * scale_px * (1.0 + 1.9 * head), primary_lane);
	hue = mix(site_tint(point, fiber.z), signal_color.rgb, max(routed, 0.9 * step(0.82, fiber.y)));
}

void fragment() {
	float y = abs(beam.x);
	float line = 1.0 - smoothstep(max(0.0, beam.y - 0.56), beam.y + 0.56, y);
	float halo = exp2(-1.08 * y / beam.y);
	float glint = min(1.0, hot + beam.z * 0.18);
	vec3 white = light_theme ? hue * 0.46 : vec3(1.0);
	ALBEDO = mix(hue, white, glint * line);
	ALPHA = min(1.0, brightness * (line + (0.38 + hot) * halo)) * clearance(point);
}
