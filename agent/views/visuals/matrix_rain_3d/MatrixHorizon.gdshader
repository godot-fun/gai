shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;
#include "res://agent/views/visuals/matrix_rain_3d/MatrixOptics.gdshaderinc"

// Distance above the lake and height of the view in units of the distant ring radius.
uniform vec2 waterline = vec2(3.6, 6.0);
uniform float error_pulse = 0.0;
uniform vec4 left_impact;
uniform vec4 right_impact;

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	float a = mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x);
	float b = mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0)), f.x);
	return mix(a, b, f.y);
}

// Long trails resolve into individual symbols as they graze the edge of the opening.
vec3 curtain(vec2 p, float radius, float pixel) {
	float cells = 16.0;
	vec2 grid = p * cells;
	vec2 id = floor(grid);
	float lane = hash21(vec2(id.x, 5.2));
	float seed = hash21(id);
	float cycle = elapsed * (5.5 + lane * 7.0) + lane * 81.0;
	float age = mod(id.y + cycle + 0.9, 34.0) - 0.9;
	float head = exp2(-abs(age) * 1.35);
	float tail = (1.0 - smoothstep(0.0, 27.0, age)) * smoothstep(-0.9, 0.0, age);
	float tick = floor(elapsed * (0.45 + 1.1 * lane) + seed * 14.0);
	float index = floor(hash21(id + vec2(mod(tick, 256.0) * 0.21, 0.0)) * atlas_grid * atlas_grid);
	vec2 tile = vec2(mod(index, atlas_grid), floor(index / atlas_grid));
	vec2 offset = fract(grid) - 0.5;
	vec2 uv = (tile + 0.5 + vec2(offset.x, -offset.y)) / atlas_grid;
	float lod = clamp(log2(pixel * cell_pixels * cells), 0.0, 3.9);
	float glyph = textureLod(glyph_atlas, uv, lod).a;
	float ink = smoothstep(0.04, 0.72, glyph);
	float d = length((id + 0.5) / cells) - radius;
	float rim = exp2(-abs(d) * 12.0);
	float density = smoothstep(-0.09, 0.08, d);
	float intensity = (0.17 + 0.24 * seed) * density + (0.84 + head) * rim;
	float rain = ink * (tail + 0.45 * head * tail + rim * 0.7) * intensity;
	float thread = exp2(-abs(offset.x) * 17.0) * tail * density * (0.012 + lane * 0.036 + 0.11 * head);
	return mix(vec3(0.0, 0.66, 0.75), vec3(0.42, 1.0, 0.78), rim) * (rain + thread) * (0.45 + lane);
}

// Characters travel tangentially along two broken arcs. Use whole turns so
// letter identities stay continuous across the polar coordinate seam.
float orbit(float angle, float d, float pixel, float speed, float count, float phase) {
	float a = (angle / TAU + speed * elapsed) * count;
	float slot = mod(floor(a), count);
	float seed = hash21(vec2(slot, phase));
	float pitch = TAU / count;
	vec2 cell = vec2(fract(a) - 0.5, d / pitch + (seed - 0.5) * 0.24);
	float index = floor(seed * atlas_grid * atlas_grid);
	vec2 tile = vec2(mod(index, atlas_grid), floor(index / atlas_grid));
	vec2 uv = (tile + 0.5 + clamp(cell, vec2(-0.45), vec2(0.45))) / atlas_grid;
	float glyph = textureLod(glyph_atlas, uv, clamp(log2(cell_pixels * pixel / pitch), 0.0, 3.6)).a;
	float segment = sin((slot / count * TAU + phase) * 3.0) + seed * 0.6;
	return glyph * (1.0 - smoothstep(0.35, 0.48, abs(cell.y))) * smoothstep(-0.65, 0.67, segment);
}

vec3 aperture(vec2 p, float radius, float pixel) {
	float r = length(p);
	float d = r - radius;
	if (abs(d) > 1.42) {
		return vec3(0.0);
	}
	vec2 direction = p / max(r, 0.001);
	float moving = noise(direction * 5.8 + vec2(elapsed * 0.46, -elapsed * 0.17));
	float arc = smoothstep(0.2, 0.86, moving + direction.y * 0.21 - direction.x * 0.25);
	float angle = atan(p.y, p.x + 0.00001);
	float glyph = 0.0;
	if (abs(d) < 0.2) {
		glyph = orbit(angle, d + 0.079, pixel, 0.012, 69.0, 1.4);
		glyph += orbit(angle, d - 0.14, pixel, -0.008, 96.0, 5.29) * 0.6;
	}
	float edge = max(0.004, pixel);
	float curve = d - (noise(p * 21.0 + elapsed * 0.5) - 0.5) * 0.012;
	float line = 1.0 - smoothstep(0.001, edge * 1.3, abs(curve));
	float hair = 1.0 - smoothstep(0.0, edge, abs(d - 0.028 - 0.043 * moving));
	float filament = sin(angle * 5.0 + elapsed * 1.3) * 0.05 + 0.012 * sin(angle * 17.0 - elapsed);
	float ribbon = 1.0 - smoothstep(0.0, edge * 1.3, abs(d - filament));
	float light = exp2(-abs(d) * 31.0) + exp2(-abs(d) * 5.3) * 0.30;
	vec3 hue = mix(vec3(0.04, 0.75, 1.0), vec3(0.34, 1.0, 0.47), 0.5 + direction.y * 0.41 - direction.x * 0.20);
	light *= smoothstep(0.0, 0.74, r);
	vec3 color = hue * light * (0.3 + arc * 0.68) * mix(1.0, 0.46, light_mode);
	color += mix(hue, vec3(1.0), arc * 0.71) * (line * (0.51 + arc) + hair * arc * 0.62 + ribbon * arc * 0.45);
	color += hue * glyph * (1.2 + answer * 0.4);
	// Carry a result down the corresponding side of the arc into the lake.
	vec4 signal = p.x < 0.0 ? left_impact : right_impact;
	if (signal.a > 0.0) {
		float sweep = mix(0.50, -1.5, 1.0 - signal.a);
		float distance_to_tip = abs(asin(clamp(direction.y, -1.0, 1.0)) - sweep);
		float highlight = exp2(-distance_to_tip * 2.2) * smoothstep(0.0, 0.45, signal.a);
		vec3 lit = signal.rgb * (max(color.g, color.b) + exp2(-abs(d) * 13.0) * 0.66);
		color = mix(color, lit, min(1.0, 1.55 * highlight));
	}
	return color;
}

// Drifting points of light turn into short streaks close to the rim.
vec3 sparks(vec2 p, float radius, float pixel) {
	vec2 space = p * 8.0 + vec2(elapsed * 0.17, -elapsed * 0.54);
	vec2 id = floor(space);
	float star = hash21(id);
	vec2 center = vec2(star, hash21(id + 17.0));
	vec2 offset = fract(space) - mix(vec2(0.18), vec2(0.82), center);
	float d = abs(length(p) - radius);
	float size = max(pixel * 4.8, 0.05);
	offset.y *= 0.72 + 0.28 * smoothstep(0.0, 0.3, d);
	float sparkle = exp2(-dot(offset, offset) / (size * size));
	float twinkle = pow(0.5 + 0.5 * sin(elapsed * 2.4 + star * 91.0), 3.0);
	float energy = exp2(-d * 3.8) * (0.04 + twinkle * 1.85) * smoothstep(0.13, 0.78, star);
	vec3 color = vec3(0.5, 0.97, 1.0) * sparkle * energy;
	return color;
}

// The arc settles onto the water as the last run closes. The final wave
// continues to propagate during VisualControl's fade.
float wavefront(vec2 p, float progress, float pixel, float rough) {
	float radius = progress * 3.0;
	float d = length(vec2(p.x, p.y * 5.2 + radius * 0.95)) - radius;
	float arc = 1.0 - smoothstep(0.0, pixel * 5.0 + 0.024, abs(d));
	float echo = exp2(-abs(d + 0.23 * radius) * 24.0);
	float light = 0.32 * exp2(-abs(d) * 6.0);
	float fade = smoothstep(0.0, 0.07, progress) * (1.0 - smoothstep(0.3, 1.0, progress));
	return (arc + 0.52 * echo + light) * (0.25 + 0.75 * rough) * fade;
}

void fragment() {
	vec2 p = vec2((UV.x - 0.5) * 6.0, waterline.x - UV.y * waterline.y);
	float pixel = fwidth(p.x);
	float y = abs(p.y);
	float rough = noise(vec2(y * 129.0 + elapsed * 0.49, p.x * 4.4 - elapsed * 0.4));
	float distance_x = abs(p.x);
	vec2 lake = p;
	float reflection = 1.0;
	if (p.y < 0.0) {
		float wave = noise(vec2(p.x * 4.0 + elapsed * 0.27, y * 64.0 - elapsed * 2.0));
		float distortion = (rough - 0.5) * 0.48 + (wave - 0.5) * 0.32;
		p.x += distortion * (0.35 + y * 0.77);
		y += distortion * 0.55;
		reflection = (0.16 + rough * 0.44) * exp2(-y * 0.56);
	}
	float open = smoothstep(0.05, 1.2, elapsed);
	float release = smoothstep(0.07, 0.8, exit_phase);
	float radius = (0.86 + 0.14 * open + 0.026 * sin(elapsed * 1.48) + 0.08 * reasoning) * (1.0 - release);
	vec2 position = vec2(p.x, y - 1.27 + 1.27 * release);
	vec3 color = curtain(position, radius, pixel);
	color += sparks(position, radius, pixel);
	color += aperture(position, radius, pixel) * open * (0.88 + 0.32 * answer + 0.4 * reply_pulse);
	color *= reflection * (1.0 - release * release) * (1.0 - smoothstep(1.4, 2.96, distance_x));
	float streak = exp2(-abs(p.y) * 14.0) * exp2(-distance_x * 1.65);
	float mist = exp2(-abs(p.y) * 3.5 - distance_x * 1.5);
	float wake = step(p.y, 0.0) * exp2(-y * 1.45 - abs(p.x) * 2.5);
	float flare = exp2(-abs(p.y) * 110.0 - distance_x * 1.4);
	color += vec3(0.12, 0.78, 0.89) * (0.18 * mist + (0.13 + 0.63 * rough) * streak + 0.68 * wake * rough * rough);
	color += vec3(0.7, 1.0, 0.94) * flare * 0.7;
	float output_wave = wavefront(lake, 1.0 - reply_pulse, pixel, rough);
	float last_wave = wavefront(lake, (exit_phase - 0.6) * 1.22, pixel, rough);
	float burst = exp2(-abs(exit_phase - 0.73) * 15.0);
	color += vec3(0.46, 1.0, 0.86) * (0.6 * output_wave + 1.34 * last_wave + burst * (0.92 * streak + 1.7 * flare));
	color = mix(color, vec3(1.0, 0.19, 0.12) * max(color.g, color.b), error_pulse * 0.86);
	color *= 1.0 - smoothstep(2.35, 2.96, distance_x);
	COLOR = composite(color, COLOR.a, SCREEN_UV, SCREEN_PIXEL_SIZE);
}
