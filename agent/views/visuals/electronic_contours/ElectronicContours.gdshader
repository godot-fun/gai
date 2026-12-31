shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform vec2 map_size = vec2(1920.0, 1080.0);
uniform float line_count = 127.0;
uniform float relief_amount : hint_range(0.0, 1.0) = 0.0;
uniform float raster_phase = 0.0;
uniform vec4 wave;
uniform vec4 echo;
uniform vec4 accent_color : source_color;
uniform vec4 low_color : source_color;
uniform vec4 high_color : source_color;
uniform vec4 signal_color : source_color;
uniform vec4 error_color : source_color;
uniform bool light_theme;

float bell(float x) {
	return exp2(-x * x);
}

// A tilted raster folded into ridges and enclosed basins. Every oscillator completes
// an integer number of cycles before raster_phase wraps, including the moving lights.
vec2 terrain(vec2 p, float t) {
	vec2 q = p;
	q.x += 0.068 * sin(6.3 * p.y + 2.5 * p.x - t) + 0.027 * sin(10.0 * p.y - 6.0 * p.x + 2.0 * t);
	q.y += 0.080 * sin(5.8 * p.x - 3.3 * p.y + 2.0 * t) + 0.046 * cos(8.4 * p.x + 4.5 * p.y - t);
	float height = 0.097 * sin(6.8 * q.y + 4.5 * q.x + 0.2 + t)
		+ 0.063 * cos(6.5 * q.x - 4.1 * q.y - 1.0 - 2.0 * t)
		+ 0.027 * cos(12.9 * q.x + 9.8 * q.y - t) + 0.016 * sin(17.0 * q.y - 12.0 * q.x + 2.0 * t)
		+ 0.005 * sin(26.0 * q.x - 18.0 * q.y + 3.0 * sin(14.5 * p.y - 3.0 * t) + t)
		+ 0.002 * cos(44.0 * q.y + 15.0 * q.x + 2.0 * t);
	return vec2(q.y * 0.29 + height, height);
}

// Read the footprint of whole text runs and panels, never the displaced glyphs.
// The first sample is shared with the text protection pass.
float ui_height(vec2 uv) {
	float local = visual_peak(abs(textureLod(ui, uv, 4.6).rgb - paper.rgb));
	float region = visual_peak(abs(textureLod(ui, uv, 5.8).rgb - paper.rgb));
	return smoothstep(0.0, 0.135, region) * 0.033 + smoothstep(0.0, 0.16, local) * 0.012;
}

float beacon(vec2 px) {
	float r = length(px);
	float a = max(abs(px.x), abs(px.y));
	float b = min(abs(px.x), abs(px.y));
	float arc = bell((r - 8.0) * 1.08) * smoothstep(1.4, 2.4, b);
	float tick = bell((a - 12.0) / 4.0) * (1.0 - smoothstep(0.0, 1.0, b));
	return 0.36 * bell(r * 0.072) + 1.9 * bell(r / 2.3) + arc + tick;
}

// Return displacement, illumination, crest and marker. Measure time of arrival relative
// to the farthest corner. The same band then takes the same time to pass at any resolution.
vec4 seismic_front(vec4 source, vec2 uv, float height, float span, float pitch) {
	if (source.w == 0.0) {
		return vec4(0.0);
	}
	vec2 delta = (uv - source.xy) * map_size;
	float reach = length(max(source.xy, 1.0 - source.xy) * map_size);
	float radius = length(delta);
	float d = (radius + min(radius, span * 0.56) * height * 0.38) / reach - source.z;
	float marker = radius < 40.0 * pitch ? beacon(delta / pitch) : 0.0;
	float strength = abs(source.w);
	if (abs(d) > 0.17) {
		return vec4(0.0, 0.0, 0.0, marker * strength);
	}
	float surge = bell(d * 23.0);
	float wake = bell((d + 0.061) * 31.0);
	float crest = bell(d * 61.0) + 0.20 * bell(d * 133.0);
	return vec4(surge - 0.62 * wake, surge + 0.48 * wake, crest, marker) * strength;
}

// A faint survey grid shows through the flat, open spaces between contour groups.
float registration(vec2 px) {
	vec2 cell = abs(fract(px / 14.0 + 0.5) - 0.5) * 14.0;
	vec2 crosshair = abs(fract(px / 98.0 + 0.5) - 0.5) * 98.0;
	float tick = (1.0 - smoothstep(0.0, 1.1, min(crosshair.x, crosshair.y)))
		* (1.0 - smoothstep(2.6, 4.4, max(crosshair.x, crosshair.y)));
	return exp2(-dot(cell, cell) * 1.64) * 0.16 + tick * 0.38;
}

void fragment() {
	vec4 reading = protected_ui(SCREEN_UV);
	float span = min(map_size.y, map_size.x * 1.25);
	float pitch = clamp(span / 1070.0, 1.0, 1.48);
	vec2 px = (UV - 0.5) * map_size;
	vec2 p = px / span;
	float t = raster_phase / 16.0;
	vec2 field = terrain(p, t * 0.5);
	float lift = ui_height(SCREEN_UV);
	vec4 primary = seismic_front(wave, UV, field.y - lift, span, pitch);
	vec4 secondary = seismic_front(echo, UV, field.y - lift, span, pitch);
	vec4 impact = primary + secondary;

	// Limit deflection in units of contour spacing. Otherwise a single crest can
	// sweep several lines past one pixel in a frame on a high-DPI screen.
	float density = min(line_count / map_size.y, 0.13) * span;
	float level = field.x * density - lift * min(density, 136.0) + 0.40 * impact.x;

	// Derive the width from the continuous field, before wrapping the contour phase.
	vec2 gradient = vec2(dFdx(level), dFdy(level));
	float slope = max(length(gradient), 0.00001);
	vec2 normal = gradient * inversesqrt(dot(gradient, gradient) + 0.00056);
	float steep = smoothstep(0.0, 0.126, slope);
	float lit = 0.5 + 0.5 * dot(normal, vec2(0.53, 0.848));
	float ridge = smoothstep(-0.12, 0.12, field.y);
	float index = floor(level + 0.5);
	// Every fifth contour is a double ruling. A dashed one falls between them.
	float rank = mod(index, 5.0);
	float major = 1.0 - step(0.5, rank);
	float minor = 1.0 - step(0.5, abs(rank - 3.0));
	float cell = abs(level - index);
	// Broaden a moving line on either side of the crest while conserving its
	// integrated intensity. At the crest itself the line is nearly stationary.
	float radius = slope * pitch;
	float footprint = length(vec2(radius, 0.014 + 0.112 * max(0.0, impact.y - 0.62 * impact.z)));
	float dist = cell / radius;
	float line = (1.0 - smoothstep(0.05, 1.06 + 0.44 * major, cell / footprint)) * radius / footprint;
	float halo = bell(dist * 0.46) * (1.0 - smoothstep(0.28, 0.5, cell));
	float resolved = 1.0 - smoothstep(0.23, 0.47, radius);

	// Each isoline carries a moving light. Reduce the sharp core where the contour
	// turns parallel to the wavefront so it never stretches into a long flash.
	float transit = dot(p, vec2(1.16, -0.75)) + 0.32 * sin(index * 2.35) + 0.12 * cos(index * 0.89) - 11.0 * t / TAU;
	float trail = fract(transit) - 0.5;
	float along = smoothstep(0.12, 0.88, abs(dot(normal, vec2(0.55, 0.84))));
	float beam = bell(trail * (trail < 0.0 ? 7.0 : 24.0));
	float packet = bell(trail * (trail < 0.0 ? 26.0 : 75.0)) * (0.26 + 0.74 * along);
	float bead = bell(trail * 260.0) * along;
	float spark = beam * 0.26 + packet * 0.56 + bead * 1.08;
	float dash = smoothstep(-0.3, 0.65, sin(dot(px / pitch, vec2(0.54, 0.32)) + index * 3.0 - 8.0 * raster_phase));
	float stroke = 1.0 - minor * 0.85 * (1.0 - dash);
	float pulse = smoothstep(0.45, 0.99, sin(index * 7.2 + 3.0 * t));
	float light = (0.20 + 0.93 * lit) * mix(0.56, 1.0, steep) + 0.34 * pulse;
	float gain = (0.45 + 0.22 * ridge + 0.64 * major) * light * stroke;
	float energy = impact.y + impact.z;
	float lines = line * (0.54 * gain + 0.58 * energy + 0.75 * spark)
		+ halo * (0.087 * gain + 0.18 * energy + 0.10 * beam + 0.56 * bead);
	float split = bell((dist - 2.55) * 1.64) * major * smoothstep(0.07, 0.29, level - index);
	lines += split * (0.38 + 0.38 * beam) * (1.0 - smoothstep(0.35, 0.49, cell)) * lit;

	float marks = registration(px / pitch) * (1.0 - 0.74 * steep + 1.65 * impact.y + 1.45 * impact.z);
	float plane = ridge * (0.083 + 0.16 * lit) * mix(0.49, 1.1, fract(level * 0.2)) + steep * lit * 0.079;
	float coverage = plane + marks + resolved * lines + 0.131 * impact.y + 0.21 * impact.z + impact.w;

	vec3 dye = mix(low_color.rgb, accent_color.rgb, 0.085 + 0.84 * smoothstep(-0.124, 0.11, field.y));
	dye = mix(dye, high_color.rgb, 0.26 * ridge * lit);
	vec3 peak = light_theme ? dye * 0.55 : mix(vec3(1.0), dye, 0.23);
	float shine = (0.43 * major * beam + 0.24 * impact.y + 0.64 * packet + 0.48 * bead) * line + 0.6 * bead * halo;
	vec3 color = mix(dye, peak, min(1.0, shine * resolved + 1.5 * marks));

	// Color only the active wavefronts. A failed tool leaves a local red return.
	vec3 sensitivity = vec3(0.34 * halo + 0.62 * marks, 0.34 + 1.24 * line, 1.0);
	float hot = dot(primary.yzw, sensitivity);
	float tail = dot(secondary.yzw, sensitivity);
	color = mix(color, echo.w < 0.0 ? error_color.rgb : signal_color.rgb, min(tail, 1.0));
	color = mix(color, wave.w < 0.0 ? error_color.rgb : signal_color.rgb, min(hot, 1.0));
	if (!light_theme) {
		color += 0.42 * min(1.0, line * impact.z + impact.w);
	}

	float panel = smoothstep(0.004, 0.022, visual_peak(abs(reading.rgb - paper.rgb)));
	float opacity = (1.0 - reading.a) * (1.0 - 0.58 * panel);
	COLOR = vec4(color, COLOR.a * opacity * min(coverage, 1.0) * relief_amount);
}
