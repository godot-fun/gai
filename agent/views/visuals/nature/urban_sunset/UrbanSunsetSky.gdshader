shader_type canvas_item;
render_mode unshaded, blend_mix;

// A Godot canvas-shader port of amycardoso's MIT-licensed p5 sketch "Urban Sunset":
// https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/urban-sunset
//
// The source's WebGL fragment shader paints the whole 400x600 frame; every step of it is ported
// here - the autumn-leaf / burnt-peach / rosy-granite / dim-grey sky ramp, the warm glow that
// sits on the top edge, the sun bloom above the middle, the three wispy cloud bands, the extra
// fbm texture, the vignette and the gamma lift. The skyline itself is CPU drawn above this canvas
// by UrbanSunset.gd.
//
// This shader paints one opaque frame; UrbanSunset.gd composites it with the skyline and lays
// the finished picture over the chat at a single alpha, so the dark city never hides the text.

uniform vec2 render_size = vec2(1280.0, 720.0);
uniform float elapsed = 0.0;
// Cloud drift clock, advanced by the effect so streaming can hurry the sky along.
uniform float cloud_time = 0.0;
uniform float cloud_seed = 0.0;
uniform float overlay_opacity : hint_range(0.0, 1.0) = 1.0;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float tool_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;

// The source palette: autumn-leaf, burnt-peach, rosy-granite, dim-grey and coffee-bean.
const vec3 AUTUMN_LEAF = vec3(0.933, 0.431, 0.071);
const vec3 BURNT_PEACH = vec3(0.792, 0.427, 0.318);
const vec3 ROSY_GRANITE = vec3(0.580, 0.553, 0.600);
const vec3 DIM_GREY = vec3(0.365, 0.373, 0.424);
// The source canvas is 400x600; cloud cells keep those proportions on wider windows.
const float SOURCE_ASPECT = 400.0 / 600.0;

float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453123);
}

// The source's value noise: hash corners, smooth them, then bilerp.
float value_noise(vec2 point) {
	vec2 cell = floor(point);
	vec2 local = fract(point);
	local = local * local * (3.0 - 2.0 * local);
	return mix(
		mix(hash21(cell), hash21(cell + vec2(1.0, 0.0)), local.x),
		mix(hash21(cell + vec2(0.0, 1.0)), hash21(cell + vec2(1.0, 1.0)), local.x),
		local.y);
}

// The source's fbm: six octaves, amplitude halved and frequency doubled per step.
float fbm(vec2 point) {
	float value = 0.0;
	float amplitude = 0.5;
	vec2 octave_point = point;
	for (int octave = 0; octave < 6; octave++) {
		value += amplitude * value_noise(octave_point);
		octave_point *= 2.0;
		amplitude *= 0.5;
	}
	return value;
}

// Four-stop ramp over the sky: warm at the top, grey at the horizon.
vec3 sky_gradient(float position) {
	if (position < 0.2) {
		return mix(AUTUMN_LEAF, BURNT_PEACH, position / 0.2);
	}
	if (position < 0.45) {
		return mix(BURNT_PEACH, ROSY_GRANITE, (position - 0.2) / 0.25);
	}
	if (position < 0.7) {
		return mix(ROSY_GRANITE, DIM_GREY, (position - 0.45) / 0.25);
	}
	return mix(DIM_GREY, DIM_GREY * 0.85, clamp((position - 0.7) / 0.3, 0.0, 1.0));
}

// One cloud band: three stretched fbm layers at different drift rates, summed.
float wispy_clouds(vec2 uv, float seed) {
	vec2 p = uv + vec2(seed) + vec2(cloud_seed);
	float n1 = fbm(p * vec2(0.8, 4.0) + cloud_time * 0.01);
	float n2 = fbm(p * vec2(1.2, 6.0) + vec2(50.0, 0.0) + cloud_time * 0.008);
	float n3 = fbm(p * vec2(0.6, 3.0) + vec2(100.0, 20.0) + cloud_time * 0.012);
	float c1 = smoothstep(0.35, 0.55, n1);
	float c2 = smoothstep(0.40, 0.60, n2);
	float c3 = smoothstep(0.30, 0.50, n3);
	return (c1 + c2 * 0.7 + c3 * 0.5) / 2.2;
}

void fragment() {
	// Godot's UV already runs top-down, which is what the source builds with its 1.0 - vUv.y flip.
	vec2 uv = UV;
	float aspect = (render_size.x / max(render_size.y, 1.0)) / SOURCE_ASPECT;
	vec2 scene_uv = vec2(uv.x * aspect, uv.y);

	vec3 sky = sky_gradient(uv.y);

	// Warm light pooling on the top edge.
	sky += AUTUMN_LEAF * exp(-uv.y * 5.0) * 0.5;

	// Sun bloom above the middle of the frame; tool work and finished replies flare it, errors dim it.
	float sun_distance = length(vec2(uv.x - 0.5, uv.y) * vec2(1.0, 2.5));
	float sun_glow = exp(-sun_distance * 4.0) * 0.35;
	sun_glow *= 0.94 + 0.06 * sin(elapsed * 0.7);
	sun_glow *= 1.0 + tool_pulse * 0.35 + success_pulse * 0.45 - failure_pulse * 0.55;
	sky += AUTUMN_LEAF * 1.1 * max(sun_glow, 0.0);

	// Low wispy band hugging the top of the frame.
	float low_clouds = wispy_clouds(scene_uv * vec2(1.5, 1.0), 0.0);
	low_clouds *= 1.0 - smoothstep(0.08, 0.45, uv.y);
	sky = mix(sky, mix(AUTUMN_LEAF * 1.3, BURNT_PEACH * 1.2, low_clouds), low_clouds * 0.95);

	// Middle band, gated away from both edges.
	float mid_clouds = wispy_clouds(scene_uv * vec2(1.8, 1.2), 30.0);
	mid_clouds *= (1.0 - smoothstep(0.15, 0.55, uv.y)) * smoothstep(0.05, 0.2, uv.y);
	sky = mix(sky, mix(BURNT_PEACH * 1.2, ROSY_GRANITE, mid_clouds), mid_clouds * 0.85);

	// High band over the grey upper sky.
	float high_clouds = wispy_clouds(scene_uv * vec2(2.0, 1.5), 70.0);
	high_clouds *= smoothstep(0.35, 0.7, uv.y) * (1.0 - smoothstep(0.6, 0.9, uv.y));
	sky = mix(sky, mix(ROSY_GRANITE * 1.1, DIM_GREY, high_clouds), high_clouds * 0.7);

	// The source's extra peach texture over the lower half.
	float extra_texture = fbm(scene_uv * vec2(3.0, 8.0) + cloud_time * 0.005 + vec2(cloud_seed));
	extra_texture = smoothstep(0.4, 0.6, extra_texture) * (1.0 - smoothstep(0.1, 0.5, uv.y));
	sky = mix(sky, BURNT_PEACH * 1.15, extra_texture * 0.5);

	// Reasoning thins the clouds' grip a little, response warms the whole wash.
	sky = mix(sky, sky * 1.06 + AUTUMN_LEAF * 0.03, reasoning_energy * 0.35 + response_energy * 0.25);

	float vignette = 1.0 - length((uv - 0.5) * vec2(0.8, 1.2)) * 0.3;
	sky *= vignette;
	sky = pow(max(sky, vec3(0.0)), vec3(0.95, 1.0, 1.05));

	COLOR = vec4(sky, overlay_opacity);
}
