shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

// The field identifies the nearest unclipped path. Resolve the stroke itself
// at native resolution to keep one-pixel highlights sharp on large displays.
uniform sampler2D field : repeat_disable, filter_nearest;
uniform int region_count;
uniform vec4 bounds[32]; // Center and half lengths of the straight sections.
uniform vec4 curves[32]; // Radius, phase offset, brightness and pulse count.
uniform vec2 map_size = vec2(1920.0, 1080.0);
uniform float pitch = 1.0;
uniform float brightness = 0.0;
uniform float cycle = 0.0;
uniform vec2 sweep = vec2(1.0, 0.0);     // Opening and closing fronts.
uniform vec3 tool = vec3(0.0, 1.0, 0.0); // Running, result progress, failure.
uniform vec3 pointer;                    // Local UV and recent movement.
uniform vec4 accent_color : source_color;
uniform vec4 low_color : source_color;
uniform vec4 high_color : source_color;
uniform vec4 signal_color : source_color;
uniform vec4 error_color : source_color;
uniform bool light_theme;

// Keep the noise period integral over ElectronicContours.PHASE_PERIOD.
const float STRIKES = 384.0; // 12 discharges per second.
const float RIM_CYCLES = 14.0;
const float RIM_OFFSET = 0.16;
const float INSET = 4.5;
const float RIM_RANGE = 22.0; // Active corners need room for the glow behind the arc.

struct Arc {
	float core; // Pixel distances to the filament and its diffuse halo.
	float halo;
	float tail;
	float energy;
};

struct Corner {
	float jump;
	float obstruction;
	float offset;
	float slope;
};

float bell(float x) {
	return exp2(-x * x);
}

// Measure arc length around a rounded rectangle. One coordinate
// runs clockwise from the top midpoint through all four corners.
vec2 outline(vec2 p, vec2 straight, float radius, float perimeter) {
	vec2 q = abs(p) - straight;
	float distance_to_frame = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
	float arc;
	if (q.x <= 0.0 && q.y >= q.x) {
		arc = abs(p.x);
	} else if (q.y <= 0.0) {
		arc = straight.x + 0.5 * PI * radius - q.y;
	} else {
		arc = straight.x + radius * atan(q.x, q.y);
	}
	arc = p.y > 0.0 ? perimeter * 0.5 - arc : arc;
	return vec2(distance_to_frame, p.x < 0.0 ? perimeter - arc : arc);
}

// Signed distance along the path from a moving discharge, in UI pixels.
float offset_from_pulse(float travel, float spacing, float cycles) {
	return (fract(travel / spacing - cycle * cycles + 0.70) - 0.70) * spacing;
}

vec3 voltage(vec3 n) {
	n = fract(n * vec3(0.1031, 0.11369, 0.13787));
	n *= n + 33.33;
	return fract(n * (n + n)) * 2.0 - 1.0;
}

// Wrap three scales of linear segments around the path without a seam.
// Return the displacement, its slope, and the broad bend for the halo.
vec3 filament(float travel, float perimeter, float seed) {
	vec3 cells = ceil(perimeter / vec3(23.0, 8.4, 3.4));
	vec3 pos = cells * fract(travel / perimeter);
	vec3 lo = floor(pos);
	vec3 hi = mod(lo + 1.0, cells);
	vec3 noise_key = seed * vec3(5.31, 7.13, 4.43);
	vec3 a = voltage(lo + noise_key);
	vec3 b = voltage(hi + noise_key);
	vec3 weight = vec3(0.61, 0.37, 0.18);
	vec3 values = mix(a, b, fract(pos));
	return vec3(dot(values, weight), dot((b - a) * cells / perimeter, weight), values.x * weight.x);
}

// A discharge holds briefly, then takes another route. Deform the existing
// line instead of drawing a second path alongside it.
Arc current(vec2 path, float perimeter, float along, float strength, float seed, Corner corner, bool screen) {
	float tail = exp2(-abs(along) * (along > 0.0 ? 0.13 : 0.0095));
	float live = smoothstep(-141.0, -55.0, along) * (1.0 - smoothstep(1.0, 28.0, along));
	live = max(live, corner.jump);
	float distance_px = abs(path.x);
	float halo = distance_px;
	if (live > 0.0) {
		float clock = cycle * STRIKES + seed;
		float tick = floor(clock);
		vec3 first = filament(path.y, perimeter, mod(tick, STRIKES));
		vec3 next = filament(path.y, perimeter, mod(tick + 1.0, STRIKES));
		vec3 bolt = mix(first, next, smoothstep(0.58, 1.0, fract(clock)));
		float amplitude = live * strength;
		float shift = amplitude * bolt.x;
		float slope = amplitude * bolt.y;
		float drift = amplitude * bolt.z;
		if (screen) {
			// Keep outward peaks inside the narrow bezel.
			float inward = 0.096 * corner.jump + 0.20 * corner.obstruction;
			float restraint = 1.0 / (1.0 + max(shift * 0.22, -shift * inward));
			shift = shift * restraint + corner.offset;
			slope = slope * restraint * restraint + corner.slope;
			float excess = max(shift - 1.9, 0.0);
			float falloff = 1.0 / (1.0 + 0.63 * excess);
			shift -= excess * (1.0 - falloff);
			slope *= falloff * falloff;
			drift /= 1.0 + max(drift * 0.22, -drift * inward);
		}
		// Only the long bends contribute to the halo. Fine kinks stay sharp.
		halo = abs(path.x - drift);
		distance_px = abs(path.x - shift) * inversesqrt(1.0 + min(1.8, slope * slope));
		live *= 0.87 + 0.13 * abs(bolt.x) + 0.13 * bell(fract(clock) * 4.0);
	}
	return Arc(distance_px, halo, max(tail, live), live);
}

// Look for small lettering or toolbar icons where a large leap would land.
// A flat surface leaves room for the full discharge, regardless of its color.
float corner_obstruction(vec2 probe, vec2 texel) {
	float lod = 2.85 + log2(pitch);
	vec2 step_uv = texel * 5.0;
	vec3 a = textureLod(ui, probe + step_uv, lod).rgb;
	vec3 b = textureLod(ui, probe - step_uv, lod).rgb;
	vec3 c = textureLod(ui, probe + vec2(step_uv.x, -step_uv.y), lod).rgb;
	vec3 d = textureLod(ui, probe + vec2(-step_uv.x, step_uv.y), lod).rgb;
	vec3 variation = max(max(a, b), max(c, d)) - min(min(a, b), min(c, d));
	return smoothstep(0.012, 0.048, visual_peak(variation));
}

// Cut across the inside of the corner while the current passes between sides.
// The diagonal coordinate stays monotonic even inside the bend's center.
Corner jump_corner(inout vec2 path, vec2 p, vec2 straight, float r, float spacing, float span, vec2 probe, vec2 texel) {
	vec2 q = abs(p) - straight;
	float at_corner = straight.x + 0.25 * PI * r;
	at_corner = p.y > 0.0 ? 2.0 * spacing - at_corner : at_corner;
	at_corner = p.x < 0.0 ? 4.0 * spacing - at_corner : at_corner;
	float x = offset_from_pulse(at_corner - RIM_OFFSET * spacing, spacing, RIM_CYCLES) / span;
	float jump = smoothstep(-125.0, -62.0, x) * (1.0 - smoothstep(0.0, 43.0, x));
	float u = (q.x - q.y) * (p.x * p.y < 0.0 ? 1.0 : -1.0);
	float along = u - (1.0 - 0.25 * PI) * clamp(u, -r, r);
	float reach_limit = min(72.0, min(straight.x, straight.y));
	float near_corner = 1.0 - smoothstep(0.47 * reach_limit, reach_limit, abs(u));
	if (near_corner <= 0.0 || jump <= 0.0) {
		return Corner(0.0, 0.0, 0.0, 0.0);
	}
	path.y = mix(path.y, at_corner + along, near_corner * smoothstep(0.0, 0.42, jump));
	float clash = corner_obstruction(probe, texel);
	float reach = jump * (1.0 - 0.47 * bell((x + 33.0) / 13.0));
	float cut = (q.x + q.y) * 0.70710678 - r + reach * mix(0.75, 0.24, clash) * r;
	path.x = max(path.x, cut);
	// The leader takes a sharp, short step between two slower bends.
	float z = along + clamp((x + 34.0) * 0.27, -10.0, 10.0);
	float kick = jump * mix(4.7, 3.7, clash);
	float kink = clamp(z / 2.8, -1.0, 1.0) - clamp(z / 14.0, -1.0, 1.0);
	float slope = (abs(z) < 2.8 ? 1.0 / 2.8 : 0.0) - (abs(z) < 14.0 ? 1.0 / 14.0 : 0.0);
	jump *= near_corner;
	return Corner(jump, clash * jump, kick * kink, kick * slope);
}

float coverage(vec2 uv) {
	vec4 reading = protected_ui(uv);
	float contrast = visual_peak(abs(reading.rgb - paper.rgb));
	float local = visual_peak(abs(textureLod(ui, uv, 2.0).rgb - reading.rgb));
	float available = (1.0 - smoothstep(0.105, 0.148, contrast)) * (1.0 - smoothstep(0.032, 0.085, local));
	return available * mix(1.0, 0.70, reading.a);
}

void fragment() {
	vec2 extent = map_size / pitch;
	vec2 px = UV * extent;
	vec3 state = texture(field, UV).rgb;
	int index = int(round(state.g * 255.0)) - 1;
	float radius = min(15.0, min(extent.x, extent.y) * 0.12);
	vec2 straight = max(vec2(1.0), extent * 0.5 - INSET - radius);
	float perimeter = 4.0 * (straight.x + straight.y) + TAU * radius;
	vec2 frame = outline(px - extent * 0.5, straight, radius, perimeter);
	float wall = abs(frame.x);
	float s = dot(UV, vec2(0.76, 0.24));
	float opening = sweep.x * 1.45 - 0.22 - s;
	float closing = sweep.y * 1.45 - 0.22 - (1.0 - s);
	float reveal = smoothstep(-0.11, 0.018, opening) * (1.0 - smoothstep(0.02, 0.16, closing));
	if ((wall > RIM_RANGE && state.r > 0.39) || reveal == 0.0) {
		discard;
	}

	float spacing = perimeter * 0.25;
	float span = clamp(spacing / 1150.0, 0.24, 1.65);
	Arc rim = Arc(64.0, 64.0, 0.0, 0.0);
	Corner corner = Corner(0.0, 0.0, 0.0, 0.0);
	if (wall <= RIM_RANGE) {
		vec2 p = px - extent * 0.5;
		vec2 probe = SCREEN_UV + sign(p) * (extent * 0.5 - abs(p) - 21.0) * pitch * SCREEN_PIXEL_SIZE;
		corner = jump_corner(frame, p, straight, radius, spacing, span, probe, pitch * SCREEN_PIXEL_SIZE);
		float x = offset_from_pulse(frame.y - spacing * RIM_OFFSET, spacing, RIM_CYCLES);
		rim = current(frame, perimeter, x / span, 9.0 + corner.jump * 3.5, 0.0, corner, true);
	}

	float d = 64.0;
	float confidence = 0.0;
	Arc trace = Arc(64.0, 64.0, 0.0, 0.0);
	if (index >= 0 && index < region_count) {
		vec4 box = bounds[index];
		vec4 curve = curves[index];
		float length_px = 4.0 * (box.z + box.w) + TAU * curve.x;
		vec2 path = outline(px - box.xy, box.zw, curve.x, length_px);
		float gap = length_px / curve.w;
		float x = offset_from_pulse(path.y + gap * curve.y, gap, 10.0 + floor(curve.y * 3.0));
		float scale = min(gap / 1080.0, 0.91);
		trace = current(path, length_px, x / scale, 4.5 * curve.z, curve.y * 37.0, Corner(0.0, 0.0, 0.0, 0.0), false);
		d = abs(path.x);
		confidence = curve.z;
	}
	float focus = pointer.z * bell(length((UV - pointer.xy) * extent) / 118.0);
	float moving = smoothstep(0.05, 0.94, tool.x);
	float result = bell((s - (1.34 * tool.y - 0.15)) / 0.076);
	float front = bell(opening / 0.065) + bell(closing / 0.065);
	float flash = front * 0.82 + result * 0.86 + focus * 0.52;
	float signal = flash + 0.56 * state.b;

	float edge = bell(rim.core / (0.94 - 0.19 * rim.energy)) * (0.55 + 0.68 * rim.tail + 1.04 * rim.energy + flash);
	edge += bell(rim.core / 1.9) * 0.25 * rim.energy;
	edge += bell(rim.halo / 4.4) * (0.095 + 0.17 * rim.tail + 0.18 * rim.energy + 0.31 * flash);
	edge += bell(mix(abs(frame.x), rim.halo, 0.55) / 10.0) * (0.036 + 0.12 * rim.tail + 0.07 * rim.energy + 0.15 * flash);
	edge += bell((frame.x + 6.5) / 0.83) * 0.125 * max(0.0, 1.0 - rim.energy);
	// Feather from the displaced corner so the halo follows the diagonal.
	float halo_limit = 20.0 - 7.0 * corner.jump;
	edge *= (1.0 + 0.32 * corner.jump) * (1.0 - smoothstep(4.0, halo_limit, abs(frame.x)));

	float panel = bell(trace.core / (0.92 - 0.15 * trace.energy)) * (0.36 + 0.62 * trace.tail + 1.12 * trace.energy + 0.82 * signal);
	panel += bell(trace.halo / 3.4) * (0.035 + 0.14 * trace.tail + 0.32 * trace.energy + 0.23 * signal);
	panel += bell(d / 7.0) * (0.11 * trace.tail + 0.12 * signal);
	// Hide square panel edges outside the rounded frame, even as the arc lifts.
	panel *= confidence * smoothstep(3.0, 9.0, -frame.x) * (1.0 - smoothstep(4.5, 10.0, d));

	Arc flow = edge >= panel ? rim : trace;
	float wave = 0.5 + 0.5 * sin(TAU * (UV.x + UV.y * 0.42 - cycle * 4.0));
	vec3 tint = mix(accent_color.rgb, low_color.rgb, 0.12 + 0.62 * wave);
	tint = mix(tint, high_color.rgb, smoothstep(0.04, 0.98, flow.tail));
	float failure = smoothstep(0.0, 0.49, tool.z);
	vec3 event_color = mix(signal_color.rgb, error_color.rgb, failure);
	float hot = max(result, smoothstep(0.08, 0.61, flow.tail) * moving);
	tint = mix(tint, event_color, max(hot, failure * (0.4 + 0.6 * flow.tail)));
	float spark = min(1.0, 1.22 * flow.energy + 0.18 * flash) * bell(flow.core / 1.14);
	vec3 peak = light_theme ? tint * 0.51 : mix(tint, vec3(1.0), 0.97);
	vec3 color = mix(tint, peak, spark);
	float opacity = min(1.0, max(panel, edge)) * coverage(SCREEN_UV) * reveal * sqrt(brightness);
	COLOR = vec4(color, COLOR.a * opacity);
}
