shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

// 97 slice boundaries and one extra spline control at each end.
uniform vec4 columns[99];
uniform float slice_count;
uniform float span;
uniform float type_size;
uniform float direction;
uniform vec2 extent;
uniform vec4 focus_rect;
uniform vec4 warp_color : source_color;
uniform vec4 weft_color : source_color;
uniform vec4 fault_color : source_color;
uniform bool night;

// Catmull-Rom joins each pair of slits with the same position and tangent
// on both sides. The outside knots extend the curve past the screen edges.
vec4 strand(float column) {
	int i = min(int(column), int(slice_count) - 1);
	float t = column - float(i);
	vec4 a = columns[i];
	vec4 b = columns[i + 1];
	vec4 c = columns[i + 2];
	vec4 d = columns[i + 3];
	vec4 v0 = (c - a) * 0.5;
	vec4 v1 = (d - b) * 0.5;
	return mix(b, c, t * t * (3.0 - 2.0 * t)) + t * (1.0 - t) * mix(v0, -v1, t);
}

// Reconstruct the two central cubic taps with one bilinear read. Drop
// only the four far corner products, which have very little weight.
vec3 resolve(vec2 pos, vec2 pixel) {
	vec2 q = pos / pixel - 0.5;
	vec2 t = fract(q);
	vec2 w = 0.58 * t * (1.0 - t);
	vec2 f = t * t * (3.0 - 2.0 * t) + w * (1.0 - t);
	vec2 p = (floor(q) + 0.5 + f / (1.0 + w)) * pixel;
	vec2 a = (floor(q) - 0.5) * pixel;
	vec2 b = (floor(q) + 2.5) * pixel;
	vec3 center = textureLod(ui, p, 0.0).rgb;
	vec3 left = textureLod(ui, vec2(a.x, p.y), 0.0).rgb;
	vec3 right = textureLod(ui, vec2(b.x, p.y), 0.0).rgb;
	vec3 top = textureLod(ui, vec2(p.x, a.y), 0.0).rgb;
	vec3 bottom = textureLod(ui, vec2(p.x, b.y), 0.0).rgb;
	vec3 detail = (center - mix(left, right, t.x)) * w.x + (center - mix(top, bottom, t.y)) * w.y;
	vec3 lo = min(center, min(min(left, right), min(top, bottom)));
	vec3 hi = max(center, max(max(left, right), max(top, bottom)));
	return clamp(center + detail, lo, hi);
}

float density(vec2 p, float lod) {
	return dot(textureLod(ui, p, lod).rgb, vec3(0.25, 0.63, 0.12));
}

// Compare the slopes along each edge. Letters and icons rarely have
// the same slope one character away on both sides.
vec3 slit(vec2 p, vec2 reach, float center) {
	return vec3(density(p - reach, 0.0), center, density(p + 1.37 * reach, 0.0));
}

float shared_slope(vec3 d) {
	return max(0.0, max(min(d.r, min(d.g, d.b)), -max(d.r, max(d.g, d.b))));
}

float support(vec3 delta) {
	float common = shared_slope(delta);
	float variation = visual_peak(abs(delta)) - common;
	float coherent = 1.0 - smoothstep(0.006, 0.021, variation);
	return coherent * smoothstep(0.001, 0.013, common) * common / (0.031 + common);
}

// Compare the local slope to the surrounding paper. Suppress isolated
// hairlines, whose near and far slopes point in opposite directions.
float continuity(vec2 p, vec2 pixel, vec2 taps) {
	float a = density(p - vec2(0.0, pixel.y * 3.25), 1.0);
	float b = density(p - vec2(0.0, pixel.y * 1.55), 0.0);
	float c = density(p + vec2(0.0, pixel.y * 1.55), 0.0);
	float d = density(p + vec2(0.0, pixel.y * 3.25), 1.0);
	float steps = abs(b - a) + abs(taps.x - b) + abs(taps.y - taps.x) + abs(c - taps.y) + abs(d - c);
	return (1.0 - smoothstep(0.003, 0.049, steps - abs(d - a))) * (1.0 - smoothstep(0.105, 0.225, steps));
}

vec3 refract_ui(vec2 pos, vec2 pixel, vec2 split, float strain, float depth, float failure) {
	vec4 surface = protected_ui(pos);
	vec3 base = resolve(pos, pixel);
	float side = smoothstep(-0.36, 0.36, depth);
	vec2 aperture = pixel * vec2(1.8, 7.9);
	float diffuse = abs(density(pos - aperture, 3.2) - density(pos + aperture, 3.2));
	float wash = smoothstep(0.005, 0.077, diffuse) * (1.0 - 0.84 * surface.a);
	vec3 shade = mix(warp_color.rgb, weft_color.rgb, side);
	base = mix(base, shade, wash * strain * (night ? 0.047 : 0.030));

	vec2 dy = vec2(0.0, 0.56 * pixel.y);
	vec2 d = split * pixel;
	vec4 taps = vec4(density(pos - dy, 0.0), density(pos + dy, 0.0),
		density(pos + d - dy, 0.0), density(pos + d + dy, 0.0));
	float contrast = max(max(taps.x, taps.y), max(taps.z, taps.w)) - min(min(taps.x, taps.y), min(taps.z, taps.w));
	float ink = smoothstep(0.14, 0.34, visual_peak(abs(surface.rgb - paper.rgb)));
	if (contrast < 0.001 || ink == 1.0) {
		return base;
	}

	vec2 reach = vec2(max(10.0, type_size * 0.84) * pixel.x, 0.0);
	vec3 a = slit(pos - dy, reach, taps.x);
	vec3 b = slit(pos + dy, reach, taps.y);
	vec3 c = slit(pos + d - dy, reach, taps.z);
	vec3 e = slit(pos + d + dy, reach, taps.w);
	float near_weight = continuity(pos, pixel, taps.xy);
	float far_weight = continuity(pos + d, pixel, taps.zw);
	// Tint a thin rule in place. Only a sustained step can refract it.
	float edge = support(b - a) * mix(0.46, 1.0, near_weight);
	float outer = support(e - c) * far_weight;
	float step_edge = support((e + c - a - b) * 0.5) * min(near_weight, far_weight);

	// The two projections trade places in depth at successive crossings.
	// Ease the far edge into shadow and light the one passing over it.
	float crossing = (1.0 - smoothstep(0.25, 3.1, abs(split.y))) * smoothstep(0.14, 0.57, abs(depth));
	float front = edge * mix(1.10, 0.45 - 0.28 * crossing, side);
	float back = outer * mix(0.45 - 0.28 * crossing, 1.10, side);
	float ratio = back / max(front + back, 0.05);
	float tint = mix(side, ratio, 0.70);
	vec3 silk = mix(warp_color.rgb, weft_color.rgb, tint);
	silk = mix(silk, fault_color.rgb, failure);

	float fibre = 0.92 * max(front, back) + 0.22 * min(front, back);
	float glint = strain * smoothstep(0.11, 0.61, fibre) * (0.48 + 0.64 * crossing);
	vec3 polished = night ? mix(silk, vec3(0.84, 0.99, 1.0), glint * 0.72) : silk;
	float edge_light = (fibre * (1.0 + 0.30 * crossing) + 0.32 * step_edge) * (1.0 - 0.56 * surface.a) * (1.0 - ink);
	return mix(base, polished, clamp(edge_light * strain * (night ? 1.69 : 0.68), 0.0, 1.0));
}

// Leave a button-sized area under the pointer pixel-exact. Fade the
// displacement over several slits so the rest of the wave passes through.
float freedom(vec2 point, float pitch) {
	if (focus_rect.z == 0.0) {
		return 1.0;
	}
	vec2 distance_to_target = max(max(focus_rect.xy - point, point - focus_rect.zw), vec2(0.0));
	return smoothstep(0.0, 1.0, length(distance_to_target / (pitch * vec2(3.6, 2.7))));
}

void fragment() {
	float sweep = direction > 0.0 ? UV.x : 1.0 - UV.x;
	float pitch = min(46.0, min(extent.x / span, extent.y * 0.095));
	float gain = freedom(UV * extent, pitch) * smoothstep(0.0, 1.0, COLOR.a);
	vec4 thread = strand(sweep * slice_count) * gain;
	float energy = length(thread.xy);
	float bend = (UV.y - 0.5) * 3.9;
	vec2 twist = vec2(cos(bend), sin(bend));
	vec2 spindle = vec2(dot(thread.xy, twist), dot(thread.xy, vec2(-twist.y, twist.x)));
	vec2 arc = mix(thread.xy, spindle, 0.54);
	// The same phase drives a tighter twist. Its projection changes down
	// the column so consecutive rows tuck under one another at different x.
	float angle = (span * 1.507 - 3.0) * sweep - 0.66 * thread.x - 1.75 * bend;
	vec2 axis = vec2(cos(angle), sin(angle));
	float lift = dot(thread.xy, vec2(-axis.y, axis.x)) * (0.78 + 0.42 * thread.z);
	float depth = dot(thread.xy, axis);
	vec2 pull = vec2(0.49 * arc.x + 0.015 * lift, 0.244 * arc.y + 0.098 * lift);
	pull.x *= direction;

	// Ease the two displacement axes independently into their own bounds.
	vec2 edge = min(UV, 1.0 - UV) * extent;
	vec2 pin = smoothstep(vec2(0.0), vec2(2.7, 2.0) * pitch, edge);
	vec2 offset = pull * pin * pitch;
	float slope = length(dFdx(offset));
	if (energy < 0.001) {
		discard;
	}
	float strain = clamp(1.04 * energy + slope * 1.78, 0.0, 1.0);
	vec2 split = vec2(thread.y * 0.044 * direction, 0.070 * arc.x - 0.225 * lift);
	vec2 pos = SCREEN_UV + offset * SCREEN_PIXEL_SIZE;
	vec3 color = refract_ui(pos, SCREEN_PIXEL_SIZE, split * pin * pitch, strain, depth, clamp(thread.w, 0.0, 1.0));
	COLOR = vec4(color, COLOR.a);
}
