shader_type canvas_item;
render_mode unshaded;

// Just the prompt ink and the wordmark are composited over the chat. A small cross
// estimates nearby text coverage so the brightest strokes leave room for the transcript.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D wall_texture : filter_linear, repeat_disable;
uniform sampler2D logo_mask : filter_nearest, repeat_disable;
uniform vec2 screen_px = vec2(1920.0, 1080.0);
uniform float elapsed_ms = 0.0;
uniform float logo_fade = 0.0;
uniform float swap_seconds = 0.3;
uniform vec4 ink_color : source_color;
uniform vec4 body_color : source_color;
uniform vec4 logo_color : source_color;
uniform vec4 peak_color : source_color;
uniform bool light_theme;

// One wide lead and four narrower lines per group. The final strip is the outgoing line.
const int GROUPS = 13;
const int LANES = 5;
const int ROWS = GROUPS * LANES;
const float LEAD_WIDTH = 1.65;
const float PITCH = 2.30;
const float STRETCH = 1.0 + PITCH * PITCH;
const float EYE = 0.121;
const float RIM = 0.86;
uniform vec2 row_info[ROWS + 1];

float variation(float id) {
	return fract(sin(id * 31.41 + 1.7) * 4137.269);
}

// A pixel can span several source texels near the eye. Move from four taps to a 3x3
// footprint only on the narrowest rows. Clamp each sample to its own strip.
float read_strip(int row, vec2 point, float time, float speed, float seed, float line_px) {
	vec2 info = row_info[row];
	vec2 atlas = vec2(textureSize(wall_texture, 0));
	float height = atlas.y / float(ROWS + 1);
	float offset = info.y < 0.0 ? seed * info.x - time * speed : (info.y - time) * speed;
	float x = mod(point.x * height + offset, max(info.x, 1.0));
	float y = point.y * height;
	float fine = 1.0 - smoothstep(4.0, 6.0, line_px);
	float tap = min(0.3, mix(0.25, 1.0 / 3.0, fine) / line_px) * height;
	vec3 u = (vec3(x) + vec3(-tap, 0.0, tap)) / atlas.x;
	vec3 v = clamp(vec3(y) + vec3(-tap, 0.0, tap), 0.5, height - 0.5);
	v = (v + float(row) * height) / atlas.y;
	float corners = texture(wall_texture, vec2(u.x, v.x)).a + texture(wall_texture, vec2(u.z, v.x)).a
			+ texture(wall_texture, vec2(u.x, v.z)).a + texture(wall_texture, vec2(u.z, v.z)).a;
	if (fine > 0.0) {
		float center = texture(wall_texture, vec2(u.y, v.y)).a
				+ texture(wall_texture, vec2(u.x, v.y)).a + texture(wall_texture, vec2(u.z, v.y)).a
				+ texture(wall_texture, vec2(u.y, v.x)).a + texture(wall_texture, vec2(u.y, v.z)).a;
		return mix(corners * 0.25, (corners + center) / 9.0, fine);
	}
	return corners * 0.25;
}

// Unroll a logarithmic spiral. Phase is constant along each baseline. The pitch correction
// across the line makes the two local axes orthogonal, keeping the letters upright on the curve.
vec4 spiral_ink(vec2 point, float span, float time) {
	vec2 projected = vec2(point.x * 0.73, point.y + point.x * 0.128);
	float radius = length(projected);
	if (radius <= EYE || radius >= RIM) {
		return vec4(0.0);
	}
	float depth = log(radius / 0.43);
	float phase = atan(projected.y, projected.x) + PITCH * depth - time * 0.061;
	float turn = fract(phase / TAU) * float(GROUPS);
	int group = int(turn);
	float slice = fract(turn) * float(LANES);
	bool lead = slice < LEAD_WIDTH;
	float width = lead ? LEAD_WIDTH : (float(LANES) - LEAD_WIDTH) / float(LANES - 1);
	float lane = lead ? slice / width : 1.0 + (slice - LEAD_WIDTH) / width;

	// Successive answers land on separate arms. Wrapping by a whole turn preserves both
	// the row index and the along-row coordinate at the atan branch cut.
	int row = (3 * group) % GROUPS + min(int(lane), LANES - 1) * GROUPS;
	float across = fract(lane);
	float scale = float(ROWS) / (TAU * width);
	float along = PITCH * (across - 0.5) - STRETCH * depth * scale;
	vec2 strip = vec2(along, 1.0 - across);
	float height = float(textureSize(wall_texture, 0).y) / float(ROWS + 1);
	float line_px = (radius * span) / (sqrt(STRETCH) * scale);
	float seed = variation(float(row));
	float speed = (1.2 + 1.4 * variation(float(row) + 128.0)) * height;
	float coverage = read_strip(row, strip, time, speed, seed, line_px);
	float started = row_info[row].y;
	float age = time - started;
	float fresh = 0.0;
	if (started >= 0.0) {
		float blend = smoothstep(0.0, swap_seconds, age);
		if (age < swap_seconds) {
			float old = read_strip(ROWS, strip, time, speed, seed, line_px);
			coverage = mix(old, coverage, blend);
		}
		fresh = blend * (1.0 - smoothstep(0.45, 2.4, age));
	}

	// Wide crests and a thin secondary strand give each of the three arms a different edge.
	float wave = phase * 3.0 + 0.46 * sin(phase + time * 0.18) + 0.86;
	float band = 0.5 + 0.5 * cos(wave);
	float crest = pow(band, 6.0);
	float strand = pow(0.5 + 0.5 * cos(wave - 1.2), 31.0);
	float pulse = 0.5 + 0.5 * sin(9.0 * depth + time * 1.36 + float(row) * 3.21);
	float glint = pow(pulse, 5.0);
	float core = 1.0 - smoothstep(0.184, 0.373, radius);
	float intensity = (0.115 * band + 0.94 * crest + 0.46 * strand) * (0.38 + 0.62 * seed);
	intensity += 0.045 + 0.2 * glint + 0.39 * core;
	intensity *= (lead ? 0.95 : 0.72) + 0.4 * seed;
	vec3 tint = mix(ink_color.rgb, body_color.rgb, clamp(0.82 * crest + 0.45 * pulse + core, 0.0, 1.0));
	tint = mix(tint, logo_color.rgb, clamp(0.52 * crest + 0.62 * core + fresh, 0.0, 1.0));
	float highlight = (0.15 + 0.73 * glint) * (crest + strand * 0.5) + 0.22 * fresh;
	tint = mix(tint, peak_color.rgb, min(1.0, highlight));
	float alpha = coverage * max(intensity, fresh * 0.94) * (light_theme ? 0.87 : 1.12);

	// A short hairline travels in the gap behind each lead, always on the same spiral.
	float distance_px = abs(slice - LEAD_WIDTH) * line_px / width;
	float trail = fract(depth * 0.9 + time * 0.184 + float(group) * (5.0 / float(GROUPS)));
	float dash = smoothstep(0.92, 1.0, trail) * (1.0 - smoothstep(0.996, 1.0, trail));
	float strength = pow(0.5 + 0.5 * cos(wave - 0.55), 3.0) * 0.52 + 0.18;
	float thread = (1.0 - smoothstep(0.0, 1.24, distance_px)) * (strength * (0.34 + 0.65 * sin(trail * TAU)) + 0.6 * dash);
	if (thread > alpha) {
		alpha = thread;
		tint = mix(tint, peak_color.rgb, 0.35 + 0.55 * dash);
	}
	float falloff = smoothstep(EYE, 0.194, radius) * (1.0 - smoothstep(0.43, RIM, radius));
	// Let the outer strokes arrive first and follow them into the eye.
	float reveal = smoothstep(0.0, 0.74, time - 0.48 * (1.0 - smoothstep(EYE, 0.6, radius)));
	return vec4(tint, min(0.84, alpha * falloff) * reveal);
}

vec4 wordmark(vec2 point, float span) {
	vec2 grid = vec2(textureSize(logo_mask, 0));
	float pitch = 0.23 * span / grid.x;
	vec2 cell = point * span / pitch + grid * 0.5;
	if (any(lessThan(cell, vec2(0.0))) || any(greaterThanEqual(cell, grid))) {
		return vec4(0.0);
	}
	float mask = texture(logo_mask, cell / grid).r;
	vec2 edge = abs(fract(cell) - 0.5);
	float tile = 1.0 - smoothstep(0.42 - 0.5 / pitch, 0.42 + 0.5 / pitch, max(edge.x, edge.y));
	float logo_shimmer = 0.5 + 0.5 * sin(elapsed_ms * 0.0017 - cell.x * 0.22 - cell.y * 0.26);
	vec3 tint = mix(ink_color.rgb, logo_color.rgb, logo_fade);
	tint = mix(tint, peak_color.rgb, 0.10 + 0.64 * logo_shimmer);
	return vec4(tint, mask * mix(0.84, tile, smoothstep(2.0, 4.5, pitch)) * logo_fade);
}

void fragment() {
	float span = min(screen_px.x, screen_px.y);
	vec2 point = (UV - 0.5) * screen_px / span;
	vec4 vortex = spiral_ink(point, span, elapsed_ms * 0.001);
	vec4 logo = wordmark(point, span);
	if (logo.a > vortex.a) {
		vortex = logo;
	}
	vec4 here = texture(screen_texture, SCREEN_UV);
	vec2 step_px = SCREEN_PIXEL_SIZE * 1.5;
	vec4 nearby = 0.25 * (
		texture(screen_texture, SCREEN_UV + step_px) + texture(screen_texture, SCREEN_UV - step_px) +
		texture(screen_texture, SCREEN_UV + vec2(step_px.x, -step_px.y)) +
		texture(screen_texture, SCREEN_UV + vec2(-step_px.x, step_px.y))
	);
	vec3 foreground = light_theme ? 1.0 - min(nearby.rgb, here.rgb) : max(nearby.rgb, here.rgb);
	float contrast = dot(foreground, vec3(0.25, 0.62, 0.13));
	float room = 1.0 - 0.96 * smoothstep(0.135, 0.257, contrast) * here.a;
	COLOR = vec4(vortex.rgb, vortex.a * room * COLOR.a);
}
