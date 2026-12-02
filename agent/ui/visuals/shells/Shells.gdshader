shader_type canvas_item;
// Blending is disabled: the pass writes its emission and coverage verbatim, so the empty gas
// around the nebula stays exactly zero instead of keeping the viewport clear colour.
render_mode unshaded, blend_disabled;

// Gas pass of [Shells]: renders the emission nebula of amycardoso/creative-coding's Nebulae #4
// "Shells" into a small offscreen target. The composite pass then adds it to the screen.
//
// After the Cat's Eye Nebula (NGC 6543): the dying star throws off one shell per period, and a
// shell is never drawn. It is a soft compression in the gas density that travels out from a
// precessing centre, swells unevenly and thins as it ages, so the rings are a record of the
// rhythm. Every shell shape depends only on its age, which is why one loop of the phase uniform
// is one seamless period: a shell is born at the centre as the oldest dissolves at the edge, and
// inside sit two bipolar lobes.
//
// This pass is deliberately split from the screen: the gas costs a few hundred noise samples per
// pixel, so it runs at a fraction of the window resolution and a fraction of the frame rate,
// while the cheap composite keeps the chat underneath perfectly sharp.
//
// Output: RGB is the emission (dark themes) or the ink wash (light themes), alpha is coverage.
// The star field is not rendered here: it lives in the composite pass, where it can stay sharp
// and drift smoothly at the full window resolution.
// p5 renders in a texture space whose v runs upward, so the field is flipped into Godot's UV;
// without it the whole nebula is mirrored vertically.

const int SHELL_SLOTS = 14;
// The reference frame is portrait (2:3). A desktop window is not, so the nebula is scaled up on
// landscape screens instead of shrinking into a small ball in the middle.
const float FIELD_SCALE = 1.5;
const float LANDSCAPE_FIELD_SCALE = 0.75;
// The reference draws its emission straight onto black. Keeping the gain at exactly 1 means the
// core lands on the same pale value as the sketch instead of saturating into a white disc.
const float EMISSION_GAIN = 1.0;

uniform vec2 render_size = vec2(1280.0, 720.0);
// Loop phase in [0, 1); one loop is one mass-loss period.
uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 3.0;
// Load on the run: churns the gas envelope while a reply is being written. It must never brighten
// the nebula, or every message would read as a blink.
uniform float activity : hint_range(0.0, 1.0) = 0.0;
uniform float failure_tint : hint_range(0.0, 1.0) = 0.0;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform vec4 shell_cold : source_color = vec4(0.60, 0.04, 0.10, 1.0);
uniform vec4 shell_hot : source_color = vec4(0.90, 0.30, 0.05, 1.0);
uniform vec4 fog_tint : source_color = vec4(0.05, 0.62, 0.62, 1.0);
uniform vec4 core_tint : source_color = vec4(0.95, 0.38, 0.42, 1.0);
uniform vec4 spark_tint : source_color = vec4(0.30, 0.65, 1.0, 1.0);
uniform vec4 failure_color : source_color = vec4(1.0, 0.28, 0.22, 1.0);
uniform int spot_count = 0;
// (uv.x, uv.y, age seconds, strength): tool calls throw their own jet into the gas.
uniform vec4 spot_shape[8];

vec2 seed_offset() {
	return vec2(fract(seed * 0.1373), fract(seed * 0.2917)) * 100.0;
}

float hash_value(vec2 p) {
	p += seed_offset();
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float hash21(vec2 p) {
	p = fract((p + seed_offset()) * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_value(i), hash_value(i + vec2(1.0, 0.0)), f.x),
		mix(hash_value(i + vec2(0.0, 1.0)), hash_value(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int index = 0; index < 6; index++) {
		value += amplitude * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		amplitude *= 0.5;
	}
	return value;
}

// Domain-warped fbm; drift is a small looping offset, a point on a circle in phase space.
float warp(vec2 p, vec2 drift) {
	vec2 q = vec2(fbm(p + drift), fbm(p + vec2(5.2, 1.3) - drift));
	vec2 r = vec2(fbm(p + 4.0 * q + vec2(1.7, 9.2)), fbm(p + 4.0 * q + vec2(8.3, 2.8)));
	return fbm(p + 4.0 * r);
}

// The reference builds its lobes with mat2(cos, -sin, sin, cos).
vec2 rotate(vec2 p, float angle) {
	return vec2(cos(angle) * p.x + sin(angle) * p.y, -sin(angle) * p.x + cos(angle) * p.y);
}

// The reference's tone mapping: keeps hot shells warm instead of clipping them to white.
vec3 tone_map(vec3 color) {
	color = color / (color + vec3(0.45)) * 1.35;
	return pow(color, vec3(0.9));
}

void fragment() {
	float aspect = render_size.x / max(render_size.y, 1.0);
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float field_scale = FIELD_SCALE * mix(1.0, LANDSCAPE_FIELD_SCALE, smoothstep(0.9, 1.45, aspect));
	vec2 st = uv - 0.5;
	st.x *= aspect;
	st *= field_scale;
	float radius = length(st);
	vec2 drift = 0.08 * vec2(cos(TAU * phase), sin(TAU * phase));

	// The gas, as in the reference: two warped fbm layers blended.
	float gas = warp(st * 4.5 + 2.0, drift);
	gas = mix(gas, warp(st * 6.5 + vec2(10.0, 20.0), drift * 0.8), 0.35);

	// Domain-warp the radius itself so the ripples bend with the gas.
	vec2 warped = st + 0.05 * (vec2(fbm(st * 5.0 + drift), fbm(st * 5.0 + 9.0 - drift)) - 0.5);

	// The rhythm: shells per period, spacing and precession are fixed by the seed.
	float shell_number = 8.0 + floor(hash_value(vec2(3.0)) * 5.0);
	float spacing = (0.50 + 0.18 * hash_value(vec2(6.0))) / shell_number;
	float precession = 1.5 + hash_value(vec2(4.0)) * 2.0;
	float ripples = 0.0;
	for (int index = 0; index < SHELL_SLOTS; index++) {
		float k = float(index);
		if (k > shell_number) {
			break;
		}
		float age = k + phase;
		float life = age / shell_number;
		vec2 offset = 0.008 * age * vec2(cos(age * 0.9 * precession), sin(age * 0.9));
		vec2 q = warped - offset;
		float distance_to_centre = length(q);
		vec2 direction = q / max(distance_to_centre, 1e-4);
		// The shell radius itself is domain-warped, which is what breaks the rings into filaments.
		float bend = 0.14 + 0.06 * activity;
		float shell_radius = age * spacing * (1.0 + bend * (warp(direction * 1.3 + age * 0.3, vec2(0.0)) - 0.5));
		float width = 0.012 + 0.02 * life;
		float birth = smoothstep(0.0, 0.8, age);
		float death = 1.0 - smoothstep(0.7, 1.0, life);
		ripples += exp(-pow((distance_to_centre - shell_radius) / width, 2.0)) * (1.0 - life * 0.6) * birth * death;
	}

	// Tool calls punch a jet of gas: an expanding ring around their own spot. It is fed through
	// the same shell density as the rings, so it reads as another compression in the gas rather
	// than as a separate light source of its own.
	float jets = 0.0;
	for (int index = 0; index < spot_count; index++) {
		vec4 spot = spot_shape[index];
		vec2 centre = vec2(spot.x - 0.5, 0.5 - spot.y) * vec2(aspect, 1.0) * field_scale;
		float age = spot.z;
		float distance_to_spot = length(st - centre);
		float front = age * 0.13;
		float width = 0.022 + 0.045 * age;
		jets += exp(-pow((distance_to_spot - front) / width, 2.0)) * exp(-age * 1.1) * spot.w;
	}

	// The envelope the shells live in; a busy run thickens it very slightly, so the nebula answers
	// to load without pulsing in brightness.
	float envelope = exp(-pow(radius / 0.42, 3.0));
	float pressure = 1.0 + 0.12 * activity;
	float density = gas * envelope * (0.35 + 0.9 * (ripples + jets * 0.45)) * pressure;
	density = smoothstep(0.12, 0.75, density);

	// Bipolar core: two warped, elongated bubbles inside the shell pattern.
	float axis = hash_value(vec2(9.0)) * 3.14 + 0.06 * sin(TAU * phase);
	vec2 lobe_axis = rotate(st, axis);
	float stretch = 2.0 + hash_value(vec2(10.0));
	float tilt = 0.5 + hash_value(vec2(12.0)) * 0.7;
	vec2 lobe_tilt = rotate(lobe_axis, tilt);
	float core_gas = warp(st * 10.0 + 5.0, drift);
	float lobe_a = exp(-pow((length(lobe_axis * vec2(1.0, stretch)) - 0.11) / 0.035, 2.0));
	float lobe_b = exp(-pow((length(lobe_tilt * vec2(stretch * 0.8, 1.0)) - 0.09) / 0.03, 2.0));
	float core = (lobe_a + lobe_b) * smoothstep(0.3, 0.8, core_gas);
	float fog = exp(-radius * radius / 0.012) * (0.4 + 0.6 * core_gas);

	vec3 shell_hue = mix(shell_cold.rgb, shell_hot.rgb, smoothstep(0.3, 0.8, ripples * gas));
	vec3 color = shell_hue * density * 0.95;
	color += fog_tint.rgb * fog * 0.75;
	color += core_tint.rgb * core * 0.9;
	color += spark_tint.rgb * exp(-radius * radius / 0.0003) * 1.2;

	float coverage = clamp(density + fog * 0.9 + core * 0.85 + jets * 0.35 * envelope, 0.0, 1.0);
	float vignette = clamp(1.0 - radius * 0.3, 0.0, 1.0);
	color *= vignette;
	color = mix(color, color * 0.35 + failure_color.rgb * dot(color, vec3(0.4)) * 1.6, failure_tint);

	vec3 emission = tone_map(color * EMISSION_GAIN);
	// The reference draws into an 8-bit canvas, so its tone-mapped emission clips at white. Keep
	// that clip: without it the crowded core piles up past white and blooms into a grey disc.
	emission = min(emission, vec3(1.0));
	if (light_mode > 0.5) {
		// Paper cannot be brightened, so the nebula is drawn as ink instead: the same hues,
		// compressed into an ink band.
		float luma = dot(color, vec3(0.299, 0.587, 0.114));
		emission = clamp(mix(vec3(luma), color, 2.1), 0.0, 1.0) * 0.45 * vignette;
	}
	COLOR = vec4(emission, clamp(coverage * vignette, 0.0, 1.0));
}
