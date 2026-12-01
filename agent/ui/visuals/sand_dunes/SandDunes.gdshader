shader_type canvas_item;
render_mode unshaded, blend_mix;

// Adapted for Godot from cool-web-fx's Unlicense-licensed Sand Dunes WebGL shader.
uniform vec2 pointer = vec2(0.0);
uniform vec2 render_size = vec2(1280.0, 720.0);
uniform float elapsed = 8.0;
uniform float overlay_opacity : hint_range(0.0, 1.0) = 0.48;

const float LAYERS = 70.0;
const int MARCH_STEPS = 140;

float hash_2d(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_2d(i), hash_2d(i + vec2(1.0, 0.0)), f.x),
		mix(hash_2d(i + vec2(0.0, 1.0)), hash_2d(i + vec2(1.0)), f.x), f.y);
}

float dune_height(vec2 q, float time) {
	vec2 p = q * 1.7;
	float t = time * 0.18;
	float height = 0.55 * (1.0 - abs(sin(p.x * 0.55 + p.y * 0.30 + t)));
	height += 0.35 * sin(p.x * 0.32 - p.y * 0.55 - t * 0.7);
	height += 0.18 * sin(p.x * 1.1 + p.y * 0.8 + t * 1.3);
	height += 0.45 * value_noise(p * 0.35 + vec2(t * 0.15, 0.0));
	return height * 0.9 + q.y * 0.16;
}

float terrace_jitter(vec2 p, float height) {
	float layer = floor(height * LAYERS);
	return hash_2d(vec2(floor(p.x * 22.0 + layer * 3.1), layer)) * 0.55;
}

void fragment() {
	// Use this effect's own rect, not the root viewport. This stays correct inside scaled UI,
	// embedded windows, and the visual preview scene.
	vec2 uv = vec2((UV.x - 0.5) * render_size.x / render_size.y, 0.5 - UV.y);
	uv *= 1.0 + 0.08 * dot(uv, uv);

	vec3 ray_origin = vec3(pointer.x * 0.6, 1.9 + pointer.y * 0.3, 0.0);
	float pitch = -0.3;
	vec3 forward = normalize(vec3(0.12, sin(pitch), cos(pitch)));
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), forward));
	vec3 up = cross(forward, right);
	vec3 ray_direction = normalize(forward + uv.x * right * 0.9 + uv.y * up * 0.9);

	float distance_along_ray = 0.5;
	float hit = 0.0;
	for (int index = 0; index < MARCH_STEPS; index++) {
		vec3 sample_point = ray_origin + ray_direction * distance_along_ray;
		float gap = sample_point.y - dune_height(sample_point.xz, elapsed);
		if (gap < 0.002 * distance_along_ray) {
			hit = 1.0;
			break;
		}
		distance_along_ray += gap * 0.45;
		if (distance_along_ray > 45.0) {
			break;
		}
	}
	// The reference stops at the first threshold crossing. A few cheap bisection-style
	// corrections remove the visible forward/backward shimmer of thin terraces in motion.
	if (hit > 0.5) {
		for (int index = 0; index < 4; index++) {
			vec3 refine_point = ray_origin + ray_direction * distance_along_ray;
			float refine_gap = refine_point.y - dune_height(refine_point.xz, elapsed);
			distance_along_ray += refine_gap * 0.35;
		}
	}

	vec3 point = ray_origin + ray_direction * distance_along_ray;
	float height = dune_height(point.xz, elapsed);
	vec2 epsilon = vec2(0.02, 0.0);
	vec3 normal = normalize(vec3(
		dune_height(point.xz - epsilon.xy, elapsed) - dune_height(point.xz + epsilon.xy, elapsed),
		2.0 * epsilon.x,
		dune_height(point.xz - epsilon.yx, elapsed) - dune_height(point.xz + epsilon.yx, elapsed)));

	float stratum = fract(height * LAYERS + terrace_jitter(point.xz, height));
	float edge = smoothstep(0.0, 0.28, stratum);
	float lip = smoothstep(0.7, 1.0, stratum) * 0.6;
	vec3 terracotta = vec3(0.58, 0.40, 0.34);
	vec3 cream = vec3(0.86, 0.81, 0.77);
	vec3 grey = vec3(0.48, 0.42, 0.40);
	float band = value_noise(point.xz * vec2(0.25, 0.5) + vec2(height * 1.6 + elapsed * 0.02));
	vec3 color = mix(terracotta, cream, smoothstep(0.35, 0.75, band));
	color = mix(color, grey, smoothstep(0.55, 0.95, value_noise(point.xz * 0.18 + vec2(7.0))) * 0.7);

	vec3 light_direction = normalize(vec3(-0.7, 0.55, 0.25));
	float diffuse = clamp(dot(normal, light_direction), 0.0, 1.0);
	float facing = clamp(dot(normal, -ray_direction), 0.0, 1.0);
	vec3 light = vec3(1.0, 0.93, 0.86) * (0.12 + diffuse) + vec3(0.18, 0.14, 0.14) * facing;
	color *= light;
	color *= mix(0.62, 1.0, edge);
	color += lip * diffuse * vec3(0.25, 0.22, 0.20);

	vec3 haze = mix(vec3(0.30, 0.22, 0.19), vec3(0.16, 0.13, 0.13), smoothstep(-0.3, 0.9, uv.x));
	color = mix(color, haze, hit > 0.5 ? smoothstep(4.0, 30.0, distance_along_ray) * 0.75 : 1.0);
	color *= 1.0 - 0.45 * dot(uv * 0.8, uv * 0.8);
	color = pow(max(color, vec3(0.0)), vec3(0.95));
	COLOR = vec4(color, overlay_opacity);
}
