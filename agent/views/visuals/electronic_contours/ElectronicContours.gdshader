shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

// Field RG encodes distance (four steps per cell) and nearest edge contrast.
// B is the remaining life of a change. A is reserved for motion detection.
uniform sampler2D field : repeat_disable, filter_linear;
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

float bell(float x) {
	return exp2(-x * x);
}

float pulse_profile(float x, float width) {
	return bell(x * (x > 0.0 ? 4.0 : 1.0) / width);
}

// Two contours resolve as a single rounded junction when the paths meet.
float junction(float a, float b, float radius) {
	float w = max(radius - abs(a - b), 0.0) / radius;
	return min(a, b) - 0.25 * radius * w * w;
}

float border_distance(vec2 px, vec2 extent) {
	vec2 gap = min(px, extent - px);
	return max(0.0, junction(gap.x, gap.y, clamp(min(gap.x, gap.y) * 1.5, 10.0, 34.0)));
}

// Resolve even one-pixel panel edges from the native screen. Exclude text strokes.
float native_rim(vec3 base, vec2 uv, vec2 texel) {
	vec2 dx = vec2(texel.x, 0.0);
	vec2 dy = vec2(0.0, texel.y);
	vec3 a = abs(textureLod(ui, uv - dx, 0.0).rgb - base);
	vec3 b = abs(textureLod(ui, uv + dx, 0.0).rgb - base);
	vec3 c = abs(textureLod(ui, uv - dy, 0.0).rgb - base);
	vec3 d = abs(textureLod(ui, uv + dy, 0.0).rgb - base);
	float edge = visual_peak(max(max(a, b), max(c, d)));
	return smoothstep(0.008, 0.036, edge) * (1.0 - smoothstep(0.08, 0.28, edge));
}

float coverage(vec4 reading, vec2 uv) {
	float ink = smoothstep(0.111, 0.142, visual_peak(abs(reading.rgb - paper.rgb)));
	float local = visual_peak(abs(textureLod(ui, uv, 2.0).rgb - reading.rgb));
	float available = (1.0 - ink) * (1.0 - smoothstep(0.02, 0.088, local));
	return available * mix(1.0, 0.34, reading.a) * (light_theme ? 0.90 : 1.0);
}

// Each diagonal carries a pulse through two adjoining sides of a closed path.
// Project the tangent onto all four directions, blending the trails at corners.
// Integral frequencies ensure all motion joins continuously at the end of a cycle.
vec3 flow(vec2 point, vec2 normal, float lane) {
	vec2 diagonal = vec2(point.x + point.y, point.x - point.y);
	vec2 tangent = vec2(normal.x - normal.y, -normal.x - normal.y);
	vec4 weights = max(vec4(tangent, -tangent), vec4(0.0));
	weights *= weights * 0.5;
	float offset = 0.093 * lane + 0.073 * sin(lane * 2.12);
	vec4 spans = vec4(diagonal, -diagonal) / 833.0 + vec4(0.02, 0.24, 0.67, 0.45);
	vec4 along = (fract(spans - 9.0 * cycle - offset) - 0.5) * 833.0;
	vec4 asymmetric = abs(along) + 4.0 * max(along, vec4(0.0));
	vec4 trail = exp2(-asymmetric * 0.011);
	vec4 head = exp2(-asymmetric * 0.058);
	vec4 tip = exp2(-0.087 * along * along);
	return vec3(dot(weights, trail), dot(weights, head), dot(weights, tip));
}

void fragment() {
	vec2 extent = map_size / pitch;
	vec2 px = UV * extent;
	vec2 texel = 1.0 / vec2(textureSize(field, 0));
	// Seeds are at cell corners. Convert the interpolated distance to UI units.
	vec2 uv = UV - 0.5 * texel;
	float scale = (255.0 / 4.0) * extent.y * texel.y;
	vec3 sample_field = texture(field, uv).rgb;
	float contact = sample_field.r * scale;
	float wall = border_distance(px, extent);
	float d = junction(wall, contact, clamp(0.58 * min(contact, wall), 0.25, 20.0));
	vec2 gradient = vec2(dFdx(d), dFdy(d)) * pitch;
	float position = dot(UV, vec2(0.76, 0.24));
	float opening = sweep.x * 1.45 - 0.22 - position;
	float closing = sweep.y * 1.45 - 0.22 - (1.0 - position);
	float reveal = smoothstep(-0.11, 0.018, opening) * (1.0 - smoothstep(0.02, 0.16, closing));
	if (d >= 118.0 || reveal == 0.0) {
		discard;
	}

	// The first trace hugs the silhouette. Successive traces spread farther apart.
	float level = (sqrt(1.0 + max(0.0, d - 1.3) * 0.048) - 1.0) * 7.45;
	float lane = floor(level + 0.5);
	float outer = step(0.5, lane);
	float across = (level - lane) * (5.6 + 0.75 * lane);
	float slope = length(gradient);
	float turn = smoothstep(0.14, 0.83, slope);
	vec2 normal = gradient / max(0.47, slope);
	vec2 centerline = px - normal * mix(d - 1.3, across, outer);

	// Suppress short spans trapped between letters or tightly packed controls.
	float bezel = 1.0 - smoothstep(-3.0, 4.0, wall - contact);
	float detail = smoothstep(0.29, 0.86, sample_field.g) * (1.0 - smoothstep(4.0, 20.0, contact));
	float room = textureLod(field, uv + normal * 11.0 / extent, 0.0).r * scale;
	float space = max((1.0 - outer) * 0.81, smoothstep(9.0, 18.0, room));
	float allowance = mix(1.0 - 0.80 * detail, 1.0, bezel) * mix(0.057, 1.0, space);
	vec4 reading = protected_ui(SCREEN_UV);
	float rim = native_rim(reading.rgb, SCREEN_UV, SCREEN_PIXEL_SIZE);

	vec3 transit = flow(centerline, normal, lane);
	float trail = transit.x;
	float head = transit.y;
	float tip = transit.z;
	float axis = dot(px, vec2(0.94, 0.76));
	float wave = 0.5 + 0.5 * sin(TAU * (axis / 1180.0 - 5.0 * cycle - 0.078 * level));
	float spread = pulse_profile(fract(level / 10.0 - 8.0 * cycle + axis / 5100.0) - 0.50, 0.15);
	float power = 0.093 + 0.33 * wave + 0.40 * spread + 1.23 * trail + 1.15 * head + 1.9 * tip;
	float dots = smoothstep(-0.52, 0.85, sin(dot(centerline, vec2(0.72, 0.51)) - 32.0 * cycle * TAU));
	float dash = mod(lane, 5.0) == 3.0 ? 0.14 + 0.86 * dots : 1.0;

	// All impulses illuminate the current geometry, including newly typed text.
	float front = pulse_profile(-opening, 0.10) + pulse_profile(-closing, 0.10);
	float focus = pointer.z * bell(length((UV - pointer.xy) * extent) * 0.009);
	float result = bell((0.46 * position + 0.0048 * d - (1.34 * tool.y - 0.15)) * 13.5);
	float redraw = bell((d - 108.0 * (1.0 - sample_field.b)) * 0.066);
	redraw *= smoothstep(0.0, 0.29, sample_field.b) * (1.0 - bezel);
	float flash = 0.82 * front + 0.91 * result + 0.71 * focus + 0.85 * redraw;
	float activity = smoothstep(0.05, 0.94, tool.x);
	float hot = max(activity * smoothstep(0.17, 0.72, trail + head + 0.34 * spread), result);

	float wire = 1.0 - smoothstep(0.081, 1.09 + 0.82 * tip, abs(across));
	wire = mix(0.60 * bell((d - 1.72) * 1.35) + 0.78 * rim, wire, outer);
	float glow = bell(across * 0.46) * (1.0 - smoothstep(0.28, 0.50, abs(level - lane)));
	glow = mix(bell(d * 0.46), glow, outer);
	float voltage = (power + flash + 0.08 * activity) * (0.62 + 0.38 * turn);
	float core = voltage * mix(1.18, 0.95, outer) * wire * dash;
	float halo = (voltage * 0.14 + 0.09 * head + 0.40 * tip + flash * 0.16) * glow;
	float atmosphere = exp2(-d / 27.0) * (0.014 + 0.069 * wave + 0.042 * spread + 0.11 * flash);
	atmosphere += 0.098 * trail * glow + 0.061 * spread;
	float amount = (core + halo + atmosphere) * mix(0.68, 1.0, turn) * allowance + rim * (0.05 + 0.3 * voltage);

	vec3 tint = mix(accent_color.rgb, high_color.rgb, smoothstep(4.0, 32.0, d) * (0.89 - 0.41 * trail));
	tint = mix(tint, low_color.rgb, smoothstep(11.0, 71.0, d) * (0.90 - 0.27 * trail));
	float failure = smoothstep(0.0, 0.49, tool.z);
	vec3 event_color = mix(signal_color.rgb, error_color.rgb, failure);
	float event_mix = max(hot, failure * (0.22 + 0.60 * smoothstep(0.22, 0.67, trail + head + 0.45 * wave)));
	tint = mix(tint, event_color, event_mix);
	float spark = min(1.0, 0.55 * head + 1.7 * tip + 0.52 * flash);
	vec3 peak = light_theme ? tint * 0.72 : mix(tint, vec3(1.0), 0.97);
	vec3 color = mix(tint, peak, spark * (0.18 + 0.82 * wire));
	float fade = (1.0 - smoothstep(68.0, 118.0, d)) * reveal * brightness;
	COLOR = vec4(color, COLOR.a * min(amount, 1.0) * fade * coverage(reading, SCREEN_UV));
}
