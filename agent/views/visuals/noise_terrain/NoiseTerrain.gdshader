shader_type canvas_item;
render_mode unshaded;

uniform vec2 render_size = vec2(1280.0, 720.0);
uniform float elapsed = 0.0;
uniform float noise_phase = 0.0;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float tool_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float gradient_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 local = fract(p);
	vec2 fade = local * local * local * (local * (local * 6.0 - 15.0) + 10.0);
	float a = hash21(cell) * 6.2831853;
	float b = hash21(cell + vec2(1.0, 0.0)) * 6.2831853;
	float c = hash21(cell + vec2(0.0, 1.0)) * 6.2831853;
	float d = hash21(cell + vec2(1.0, 1.0)) * 6.2831853;
	float n00 = dot(vec2(cos(a), sin(a)), local);
	float n10 = dot(vec2(cos(b), sin(b)), local - vec2(1.0, 0.0));
	float n01 = dot(vec2(cos(c), sin(c)), local - vec2(0.0, 1.0));
	float n11 = dot(vec2(cos(d), sin(d)), local - vec2(1.0));
	return mix(mix(n00, n10, fade.x), mix(n01, n11, fade.x), fade.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5333;
	for (int octave = 0; octave < 4; octave++) {
		value += gradient_noise(p) * amplitude;
		p = p * 2.03 + vec2(7.13, 3.71);
		amplitude *= 0.5;
	}
	return value;
}

float terrain_height(vec2 world) {
	vec2 flow = vec2(noise_phase, noise_phase * 0.63);
	float base = fbm(world / 15.5 + flow);
	float thought = gradient_noise(world / 27.0 - vec2(elapsed * 0.035, 0.0));
	float detail = gradient_noise(world / 4.2 + flow * 2.4);
	float distance_from_center = length(world - vec2(23.5));
	float tool_wave = sin(distance_from_center * 0.68 - elapsed * 7.0) * exp(-distance_from_center * 0.025);
	float completion_wave = sin(distance_from_center * 0.42 + elapsed * 4.0);
	return base + thought * reasoning_energy * 0.42 + detail * response_energy * 0.25
		+ tool_wave * tool_pulse * 0.24 + completion_wave * success_pulse * 0.06
		- abs(tool_wave) * failure_pulse * 0.18;
}

vec3 palette(float height_value) {
	float value = clamp(height_value * 0.72 + 0.5, 0.0, 1.0);
	vec3 deep = vec3(0.047, 0.149, 0.361);
	vec3 forest = vec3(0.129, 0.455, 0.337);
	vec3 rock = vec3(0.451, 0.322, 0.204);
	vec3 snow = vec3(0.949, 0.961, 0.980);
	if (value < 0.35) {
		return mix(deep, forest, smoothstep(0.0, 0.35, value));
	}
	if (value < 0.62) {
		return mix(forest, rock, smoothstep(0.35, 0.62, value));
	}
	return mix(rock, snow, smoothstep(0.62, 1.0, value));
}

void fragment() {
	vec2 pixel = UV * render_size;
	float iso_x = clamp(render_size.x / 96.0, 8.0, 15.0);
	float iso_y = iso_x * 0.5;
	float height_pixels = 58.0 + reasoning_energy * 24.0 + response_energy * 9.0 + tool_pulse * 18.0;
	float difference = (pixel.x - render_size.x * 0.5) / iso_x;
	float sum = (pixel.y - (render_size.y * 0.22 - 38.0)) / iso_y;
	vec2 world = vec2((sum + difference) * 0.5, (sum - difference) * 0.5);
	float height_value = 0.0;
	for (int iteration = 0; iteration < 5; iteration++) {
		height_value = terrain_height(world);
		sum = (pixel.y - (render_size.y * 0.22 - 38.0) + height_value * height_pixels) / iso_y;
		world = vec2((sum + difference) * 0.5, (sum - difference) * 0.5);
	}
	float bounds = step(0.0, world.x) * step(world.x, 47.0) * step(0.0, world.y) * step(world.y, 47.0);
	if (bounds < 0.5) {
		COLOR = vec4(0.0);
	} else {
		float hx = terrain_height(world + vec2(0.32, 0.0)) - terrain_height(world - vec2(0.32, 0.0));
		float hy = terrain_height(world + vec2(0.0, 0.32)) - terrain_height(world - vec2(0.0, 0.32));
		vec3 normal = normalize(vec3(-hx * 2.5, 1.0, -hy * 2.5));
		float light = clamp(dot(normal, normalize(vec3(-0.45, 0.82, -0.34))) * 0.48 + 0.62, 0.34, 1.18);
		vec2 cell = abs(fract(world) - 0.5);
		float grid = smoothstep(0.485, 0.498, max(cell.x, cell.y));
		vec3 color = palette(height_value) * light;
		color += vec3(0.18, 0.65, 1.0) * reasoning_energy * 0.18;
		color += vec3(0.22, 1.0, 0.56) * success_pulse * 0.22;
		color += vec3(1.0, 0.18, 0.08) * failure_pulse * 0.28;
		color = mix(color, vec3(0.88), grid * 0.10);
		float alpha = 0.68 + grid * 0.08 + tool_pulse * 0.08;
		COLOR = vec4(color, alpha);
	}
}
