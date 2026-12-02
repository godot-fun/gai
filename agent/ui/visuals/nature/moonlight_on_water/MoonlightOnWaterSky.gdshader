shader_type canvas_item;
render_mode unshaded, blend_mix;

// Port of amycardoso's MIT-licensed p5 sketch "Sob a Lua":
// https://github.com/amycardoso/creative-coding/tree/main/sketches/brasilidade/sob-a-lua
//
// The source paints sky, moon, stars, hills and the figure into an offscreen `pg` buffer and
// then mirrors that buffer for the still water. This shader is the painted half of that buffer
// (it runs inside a SubViewport so the water can sample the very same pixels); the figure with
// its parasol is CPU drawn on top by MoonlightOnWater.gd.
//
// Everything is evaluated in the source's 800x800 pixel space so the original constants
// (moon radius, star sizes, hill heights) carry over unchanged on any window size.

uniform vec2 render_size = vec2(800.0, 528.0);
// Screen pixels per source pixel; the canvas keeps the source's 800-wide proportions.
uniform float unit_scale = 1.0;
uniform float seed = 8.0;
uniform float elapsed = 0.0;
uniform float moon_x = 0.5;
uniform float moon_y = 0.28;
uniform float moon_radius = 58.0;
uniform float crescent = 0.6;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float tool_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;

const float SOURCE_HEIGHT = 528.0;
const vec3 MOON_COLOR = vec3(0.957, 0.839, 0.541);
const vec3 GOLD_COLOR = vec3(0.914, 0.733, 0.376);
const vec3 STAR_COLOR = vec3(0.882, 0.910, 0.980);
const vec3 CRESCENT_COLOR = vec3(0.035, 0.055, 0.165);
const vec3 HILL_COLOR = vec3(0.024, 0.035, 0.102);

float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453123);
}

float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);
	return mix(
		mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), local.x),
		mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + vec2(1.0, 1.0)), local.x),
		local.y);
}

vec3 sky_gradient(float position) {
	if (position < 0.7) {
		return mix(vec3(7.0, 11.0, 34.0), vec3(20.0, 30.0, 70.0), position / 0.7);
	}
	return mix(vec3(20.0, 30.0, 70.0), vec3(46.0, 62.0, 108.0), (position - 0.7) / 0.3);
}

// One hashed star per cell: the source scatters 150 seeded points, a cell grid reproduces the
// same density, sizes and colour mix (20% gold) in one pass.
vec4 star_field(vec2 source, float seed_value) {
	float cell = 38.0;
	vec2 grid = floor(source / cell);
	vec2 local = fract(source / cell);
	float gate = hash21(grid + vec2(seed_value, seed_value * 0.61));
	vec2 center = vec2(hash21(grid + vec2(seed_value + 13.1, 3.7)), hash21(grid + vec2(seed_value + 29.3, 8.9)));
	float radius = mix(0.3, 1.2, hash21(grid + vec2(seed_value + 41.7, 5.5)));
	float alpha = mix(90.0, 230.0, hash21(grid + vec2(seed_value + 57.3, 2.3))) / 255.0;
	vec3 color = hash21(grid + vec2(seed_value + 71.9, 6.1)) < 0.2 ? GOLD_COLOR : STAR_COLOR;
	float distance_to_star = length((local - center) * cell);
	float body = 1.0 - smoothstep(radius * 0.5, radius * 1.4, distance_to_star);
	float in_band = 1.0 - step(SOURCE_HEIGHT * 0.95, source.y);
	float presence = step(0.50, gate);
	float twinkle = 0.65 + 0.35 * sin(elapsed * (0.6 + 1.8 * hash21(grid + vec2(seed_value + 83.7, 9.9))) + gate * 6.2831853);
	return vec4(color, presence * body * alpha * in_band * twinkle);
}

// Tallest hashed triangular peak near x: the source's random x-steps and peak heights.
float hill_height(float x, float seed_value) {
	float cell = 34.0;
	float base_index = floor(x / cell);
	float tallest = 0.0;
	for (int offset = -1; offset <= 1; offset++) {
		float cell_index = base_index + float(offset);
		float peak_x = (cell_index + hash21(vec2(cell_index, seed_value))) * cell;
		float half_width = cell * (0.55 + 0.95 * hash21(vec2(cell_index, seed_value + 3.1)));
		float peak = 2.0 + 24.0 * hash21(vec2(cell_index, seed_value + 7.7));
		float slope = 1.0 - abs(x - peak_x) / half_width;
		tallest = max(tallest, slope > 0.0 ? peak * slope : 0.0);
	}
	return tallest;
}

void fragment() {
	vec2 source = UV * render_size / max(unit_scale, 0.0001);
	float source_width = render_size.x / max(unit_scale, 0.0001);
	vec3 color = sky_gradient(clamp(source.y / SOURCE_HEIGHT, 0.0, 1.0)) / 255.0;

	// Gold halo: the source's radial gradient (0.5 -> 0.14 -> 0 at 5 radii).
	vec2 moon_position = vec2(moon_x * source_width, moon_y * SOURCE_HEIGHT);
	float moon_distance = length(source - moon_position);
	float halo_position = clamp(moon_distance / (moon_radius * 5.0), 0.0, 1.0);
	float halo = halo_position < 0.25
		? mix(0.5, 0.14, halo_position / 0.25)
		: mix(0.14, 0.0, (halo_position - 0.25) / 0.75);
	halo *= 1.0 + reasoning_energy * 0.30 + tool_pulse * 0.16 + success_pulse * 0.24 - failure_pulse * 0.35;
	color = mix(color, MOON_COLOR, clamp(halo, 0.0, 1.0));

	// Full moon disc, then the crescent shadow disc painted in the source's night navy.
	float disc = 1.0 - smoothstep(moon_radius - 0.6, moon_radius + 0.6, moon_distance);
	color = mix(color, MOON_COLOR, disc);
	vec2 shadow_position = moon_position + vec2(moon_radius * crescent, -moon_radius * 0.18);
	float shadow = 1.0 - smoothstep(moon_radius - 0.6, moon_radius + 0.6, length(source - shadow_position));
	color = mix(color, CRESCENT_COLOR, shadow);

	vec4 stars = star_field(source, seed);
	color = mix(color, stars.rgb, clamp(stars.a, 0.0, 1.0));

	// Distant tree-line: the source walks random vertices of 18..46px with 2..26px peaks, so the
	// shader places one hashed triangular peak per cell and keeps the tallest nearby one.
	float ridge_y = SOURCE_HEIGHT - hill_height(source.x, seed);
	color = mix(color, HILL_COLOR, smoothstep(ridge_y - 0.6, ridge_y + 0.6, source.y));

	COLOR = vec4(color, 1.0);
}
