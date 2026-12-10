shader_type canvas_item;
render_mode unshaded, blend_mix;

// Port of amycardoso's MIT-licensed Open Ocean fragment shader:
// https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/open-ocean
//
// The p5 sketch renders one full-screen quad. Godot's ColorRect supplies the same quad, while the
// controller supplies the viewport size, a per-run noise offset, and a monotonic elapsed clock.

uniform vec2 render_size = vec2(1280.0, 720.0);
uniform vec2 seed_offset = vec2(0.0);
uniform float elapsed = 0.0;
uniform float overlay_opacity : hint_range(0.0, 1.0) = 0.80;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float tool_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;

const float HORIZON = 0.45;


float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
}


float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);
	float a = hash21(cell);
	float b = hash21(cell + vec2(1.0, 0.0));
	float c = hash21(cell + vec2(0.0, 1.0));
	float d = hash21(cell + vec2(1.0, 1.0));
	return mix(mix(a, b, local.x), mix(c, d, local.x), local.y);
}


float fbm(vec2 point, int octaves) {
	float value = 0.0;
	float amplitude = 0.5;
	float frequency = 1.0;
	for (int octave = 0; octave < 8; octave++) {
		if (octave >= octaves) {
			break;
		}
		value += amplitude * value_noise(point * frequency);
		amplitude *= 0.5;
		frequency *= 2.0;
	}
	return value;
}


// Kept as a reusable part of the source's noise vocabulary. Ocean waves use directional layers
// below because that preserves the original's stronger horizontal, perspective-compressed swell.
float warped_fbm(vec2 point, float time_value) {
	vec2 q = vec2(
		fbm(point + time_value * 0.03, 4),
		fbm(point + vec2(5.2, 1.3) + time_value * 0.02, 4));
	vec2 r = vec2(
		fbm(point + 4.0 * q + vec2(1.7, 9.2) + time_value * 0.015, 4),
		fbm(point + 4.0 * q + vec2(8.3, 2.8) + time_value * 0.012, 4));
	return fbm(point + 4.0 * r, 4);
}


vec3 sky_gradient(float height) {
	vec3 zenith = vec3(0.30, 0.45, 0.65);
	vec3 middle = vec3(0.45, 0.55, 0.72);
	vec3 horizon = vec3(0.62, 0.68, 0.78);
	if (height < 0.3) {
		return mix(horizon, middle, height / 0.3);
	}
	return mix(middle, zenith, (height - 0.3) / 0.7);
}


float cloud_noise(vec2 uv) {
	return fbm(uv, 6);
}


float wispy_clouds(vec2 uv, float seed, float time_value) {
	vec2 point = uv + vec2(seed) + seed_offset * 0.001;
	float n1 = cloud_noise(point * vec2(0.8, 4.0) + time_value * 0.008);
	float n2 = cloud_noise(point * vec2(1.2, 6.0) + vec2(50.0, 0.0) + time_value * 0.006);
	float n3 = cloud_noise(point * vec2(0.6, 3.0) + vec2(100.0, 20.0) + time_value * 0.01);
	float c1 = smoothstep(0.35, 0.55, n1);
	float c2 = smoothstep(0.40, 0.60, n2);
	float c3 = smoothstep(0.30, 0.50, n3);
	return (c1 + c2 * 0.7 + c3 * 0.5) / 2.2;
}


float ocean_waves(vec2 uv, float time_value) {
	// Perspective foreshortening compresses wave spacing at the distant horizon and opens it in front.
	float perspective_y = pow(uv.y, 2.5);
	vec2 wave_uv = vec2(uv.x * 6.0, perspective_y * 30.0);

	vec2 swell_uv = wave_uv * vec2(0.2, 0.5) + vec2(time_value * 0.14, time_value * 0.07);
	float swells = fbm(swell_uv, 4);

	vec2 medium_uv = wave_uv * vec2(0.4, 0.9) + vec2(swells * 1.2, time_value * 0.12);
	medium_uv += vec2(time_value * 0.07, -time_value * 0.035);
	float medium_waves = fbm(medium_uv, 5);

	float ripple_fade = smoothstep(0.0, 0.35, uv.y);
	vec2 ripple_uv = wave_uv * vec2(0.8, 2.2) + vec2(time_value * 0.17, time_value * 0.1);
	float ripples = fbm(ripple_uv, 6) * ripple_fade;

	return swells * 0.5 + medium_waves * 0.3 + ripples * 0.2;
}


void fragment() {
	// Godot CanvasItem UVs already start at the top-left. The source p5/WebGL sketch flips its
	// coordinates, but carrying that flip into a ColorRect puts the ocean above the horizon.
	vec2 uv = UV;
	float time_value = elapsed;
	vec3 color;

	vec3 haze_color = vec3(0.58, 0.64, 0.74);
	vec3 cloud_bright = vec3(0.76, 0.80, 0.86);
	vec3 cloud_shadow = vec3(0.45, 0.52, 0.64);
	vec3 ocean_deep = vec3(0.025, 0.07, 0.27);
	vec3 ocean_middle = vec3(0.045, 0.145, 0.39);
	vec3 ocean_horizon = vec3(0.24, 0.39, 0.62);
	vec3 sky_horizon = vec3(0.62, 0.68, 0.78);

	if (uv.y < HORIZON) {
		float sky_y = 1.0 - uv.y / HORIZON;
		vec3 sky = sky_gradient(sky_y);

		float low_clouds = wispy_clouds(uv * vec2(1.5, 1.0), 0.0, time_value);
		low_clouds *= smoothstep(0.45, 0.02, sky_y);
		vec3 low_color = mix(cloud_shadow, cloud_bright, low_clouds * 0.8 + 0.2);
		sky = mix(sky, low_color, low_clouds * 0.95);

		float middle_clouds = wispy_clouds(uv * vec2(1.8, 1.2), 30.0, time_value);
		middle_clouds *= smoothstep(0.1, 0.35, sky_y) * smoothstep(0.65, 0.45, sky_y);
		vec3 middle_color = mix(cloud_shadow, cloud_bright * 0.95, middle_clouds * 0.7 + 0.3);
		sky = mix(sky, middle_color, middle_clouds * 0.85);

		float high_clouds = wispy_clouds(uv * vec2(2.0, 1.5), 70.0, time_value);
		high_clouds *= smoothstep(0.45, 0.7, sky_y) * smoothstep(0.95, 0.75, sky_y);
		vec3 high_color = mix(cloud_shadow * 0.95, cloud_bright * 0.9, high_clouds);
		sky = mix(sky, high_color, high_clouds * 0.65);

		float horizon_haze = exp(-sky_y * 8.0);
		sky = mix(sky, haze_color, horizon_haze * 0.35);
		float cloud_lift = response_energy * 0.06 + reasoning_energy * 0.08 + success_pulse * 0.05;
		sky = mix(sky, sky + cloud_bright * cloud_lift, 0.35);
		color = sky;
	} else {
		float ocean_y = (uv.y - HORIZON) / (1.0 - HORIZON);
		float waves = ocean_waves(vec2(uv.x, ocean_y), time_value);

		vec3 base_color = mix(ocean_horizon, ocean_deep, pow(ocean_y, 0.5));
		base_color = mix(base_color, ocean_middle, smoothstep(0.15, 0.6, ocean_y) * 0.5);
		base_color = mix(base_color, base_color * 0.72, failure_pulse * 0.28);

		float wave_highlight = smoothstep(0.35, 0.6, waves);
		float wave_shadow = smoothstep(0.4, 0.2, waves);
		float contrast_scale = smoothstep(0.0, 0.25, ocean_y);

		vec3 ocean = base_color;
		vec3 highlight_color = base_color * (1.6 + success_pulse * 0.18) + vec3(0.05, 0.08, 0.12);
		vec3 shadow_color = base_color * (0.4 - failure_pulse * 0.08);
		ocean = mix(ocean, highlight_color, wave_highlight * contrast_scale * 0.85);
		ocean = mix(ocean, shadow_color, wave_shadow * contrast_scale * 0.6);

		float specular_fade = smoothstep(0.08, 0.3, ocean_y) * (1.0 - smoothstep(0.3, 0.7, ocean_y));
		float specular = pow(max(wave_highlight, 0.0), 3.0) * specular_fade * (0.4 + tool_pulse * 0.1);
		ocean += vec3(specular) * vec3(0.8, 0.85, 0.9);

		float horizon_fog = exp(-ocean_y * 35.0);
		ocean = mix(ocean, sky_horizon, horizon_fog * 0.88);
		color = ocean;
	}

	float horizon_distance = abs(uv.y - HORIZON);
	float horizon_blend = exp(-horizon_distance * horizon_distance / 0.0004);
	color = mix(color, haze_color * 0.95, horizon_blend * (0.30 + tool_pulse * 0.04));

	vec2 vignette_center = (uv - 0.5) * vec2(0.8, 1.2);
	float vignette = 1.0 - length(vignette_center) * 0.25;
	color *= clamp(vignette, 0.0, 1.0);

	color = color / (color + vec3(0.5));
	color *= 1.25;
	color = pow(max(color, vec3(0.0)), vec3(0.9));
	COLOR = vec4(color, overlay_opacity);
}
