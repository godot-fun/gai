shader_type canvas_item;
render_mode unshaded, blend_mix;

uniform vec2 render_size = vec2(1280.0, 720.0);
uniform float travel = 0.0;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float tool_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;
uniform vec3 atmosphere_color : source_color = vec3(0.45, 0.20, 0.24);

const float NOISE_SCALE = 0.105;
const float GRID_SIZE = 20.0;
const float SHADE_COUNT = 8.0;
const float FOG_LEVEL_COUNT = 8.0;
const vec3 LOW_COLOR = vec3(0.102, 0.322, 0.463);
const vec3 HIGH_COLOR = vec3(0.906, 0.298, 0.235);
const vec3 REASONING_COLOR = vec3(0.451, 0.549, 1.0);
const vec3 SUCCESS_COLOR = vec3(0.259, 0.902, 0.608);
const vec3 ERROR_COLOR = vec3(1.0, 0.231, 0.188);

float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453123);
}

float gradient_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	vec2 fade = local * local * local * (local * (local * 6.0 - 15.0) + 10.0);
	float angle00 = hash21(cell) * 6.2831853;
	float angle10 = hash21(cell + vec2(1.0, 0.0)) * 6.2831853;
	float angle01 = hash21(cell + vec2(0.0, 1.0)) * 6.2831853;
	float angle11 = hash21(cell + vec2(1.0, 1.0)) * 6.2831853;
	float sample00 = dot(vec2(cos(angle00), sin(angle00)), local);
	float sample10 = dot(vec2(cos(angle10), sin(angle10)), local - vec2(1.0, 0.0));
	float sample01 = dot(vec2(cos(angle01), sin(angle01)), local - vec2(0.0, 1.0));
	float sample11 = dot(vec2(cos(angle11), sin(angle11)), local - vec2(1.0));
	return mix(mix(sample00, sample10, fade.x), mix(sample01, sample11, fade.x), fade.y);
}

float perlin_fbm(vec2 point) {
	float value = 0.0;
	float weight = 0.5333;
	float total = 0.0;
	for (int octave = 0; octave < 4; octave++) {
		value += gradient_noise(point) * weight;
		total += weight;
		point = point * 2.0 + vec2(17.13, 9.71);
		weight *= 0.5;
	}
	return clamp(value / total * 0.82 + 0.5, 0.0, 1.0);
}

float terrain_height(vec2 world_grid) {
	return perlin_fbm((world_grid + vec2(1000.0, 0.0)) * NOISE_SCALE);
}

void fragment() {
	vec2 pixel = UV * render_size;
	float horizon = render_size.y * 0.34;
	float focal = render_size.y * 1.15;
	float z_near = focal * 0.5;
	float camera_height = (render_size.y - horizon) * (z_near / focal);
	float depth = focal * 5.5;
	float row_count = clamp(round((1500.0 / GRID_SIZE) * sqrt(render_size.y / 800.0)), 24.0, 120.0);
	float spacing = depth / row_count;
	float amplitude = camera_height * (0.55 + reasoning_energy * 0.16 + tool_pulse * 0.08);
	float screen_y = pixel.y - horizon;
	// One continuous bell-shaped haze avoids the visible seam produced by joining separate upper
	// and lower smoothstep ramps. The wider sky falloff keeps the distant glow soft and natural.
	float atmosphere_offset = pixel.y - horizon;
	float atmosphere_width = render_size.y * (atmosphere_offset < 0.0 ? 0.34 : 0.22);
	float atmosphere_distance = atmosphere_offset / max(atmosphere_width, 1.0);
	float atmosphere_profile = exp(-atmosphere_distance * atmosphere_distance * 2.35);
	// Tiny stable alpha dither prevents low-opacity theme gradients from quantising into bands.
	float atmosphere_dither = (hash21(floor(pixel)) - 0.5) / 255.0;
	float atmosphere = clamp(atmosphere_profile * (0.068 + response_energy * 0.016) + atmosphere_dither, 0.0, 1.0);

	// Terrain exists below the horizon; above it only the transparent atmospheric distance cue
	// remains. There is deliberately no opaque full-screen background.
	if (screen_y <= 0.0) {
		COLOR = vec4(atmosphere_color, atmosphere);
	} else {
		// Invert sy = horizon + (camera_height - terrain_y) * focal / z. Height depends
		// on z, so a few fixed-point iterations recover the same projected world grid.
		float z = camera_height * focal / screen_y;
		vec2 world = vec2(0.0);
		float height_value = 0.5;
		for (int iteration = 0; iteration < 6; iteration++) {
			float column = (pixel.x - render_size.x * 0.5) * z / (spacing * focal);
			float row = (z - z_near) / spacing + travel;
			world = vec2(column, row);
			height_value = terrain_height(world);
			float terrain_y = (height_value - 0.5) * 2.0 * amplitude;
			z = max((camera_height - terrain_y) * focal / screen_y, 1.0);
		}

		float in_depth = step(z_near - spacing, z) * step(z, z_near + depth);
		vec2 grid_distance = abs(fract(world + 0.5) - 0.5);
		vec2 grid_width = max(fwidth(world) * 0.62, vec2(0.008));
		vec2 line_mask = 1.0 - smoothstep(grid_width, grid_width * 1.8, grid_distance);
		float grid = max(line_mask.x, line_mask.y) * in_depth;

		float shade_index = clamp(floor(((height_value - 0.25) / 0.5) * SHADE_COUNT), 0.0, SHADE_COUNT - 1.0);
		float shade = (shade_index + 0.5) / SHADE_COUNT;
		vec3 color = mix(LOW_COLOR, HIGH_COLOR, shade);
		color = mix(color, REASONING_COLOR, reasoning_energy * 0.28);
		color = mix(color, SUCCESS_COLOR, success_pulse * 0.35);
		color = mix(color, ERROR_COLOR, failure_pulse * 0.5);
		float fog = clamp((z - z_near) / depth, 0.0, 1.0);
		fog = floor(fog * FOG_LEVEL_COUNT) / FOG_LEVEL_COUNT;
		float fog_visibility = max(0.16, 1.0 - pow(fog, 1.3) * 0.94);
		float line_alpha = grid * 0.92 * fog_visibility;
		float combined_alpha = atmosphere + line_alpha * (1.0 - atmosphere);
		vec3 combined_color = mix(atmosphere_color, color, line_alpha / max(combined_alpha, 0.0001));
		COLOR = vec4(combined_color, combined_alpha);
	}
}
