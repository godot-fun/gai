shader_type canvas_item;
// Blending is disabled: the pass writes its emission and coverage verbatim, so the empty gas
// around the pillars stays exactly zero instead of keeping the viewport clear colour.
render_mode unshaded, blend_disabled;

// Gas pass of [Pillars]: renders the photoevaporation nebula of amycardoso/creative-coding's
// Nebulae #2 "Pillars" into a small offscreen target. The composite pass then adds it to the
// screen.
//
// After the Pillars of Creation (Eagle Nebula, M16), the whole image comes from one rule.
// Domain-warped gas fills the frame and is lit by young stars above it. For every pixel the shader
// marches toward the light and adds up the optical depth: where light gets through, the gas is
// ionised, glows and thins out; where a dense knot shades it, the dust stays and swallows what is
// behind it. The pillars are never drawn, they are what the shadows keep. The ionising stars
// wander on a slow circle above the frame, so the columns lean and reshape over one loop, and the
// loop is seamless because every shape depends only on the phase.
//
// This pass is deliberately split from the screen: the march costs several hundred noise samples
// per pixel, so it runs at a fraction of the window resolution and a fraction of the frame rate,
// while the cheap composite keeps the chat underneath perfectly sharp.
//
// Output: RGB is the emission (dark themes) or the ink wash (light themes), alpha is the coverage
// used by the composite to hide the stars behind the gas. The star field is not rendered here: it
// lives in the composite pass, where it can stay sharp at the full window resolution.
//
// p5 renders in a texture space whose v runs upward, so the field is flipped into Godot's UV;
// without it the whole nebula is mirrored vertically.

// The reference frame is portrait (2:3). p.y is kept exactly as in the reference (0 at the bottom
// of the frame, 1.5 at the top), while p.x is centred so a wide desktop window shows more nebula
// on either side instead of stretching the columns.
const float FIELD_SCALE = 1.5;
// The reference marches 47 steps of 0.022 from every pixel toward the light; both numbers are kept
// so the shadows keep the reference's length. The march is what the gas pass costs, and it is
// measured on the GPU: 3.5 ms at a 1920x1080 target, a third of that on a 1080p window.
const float MARCH_STEP = 0.022;
const int MARCH_STEPS = 48;
// The reference draws on black; lifted a little so the added glow reads at full strength over an
// interface that is not perfectly black.
const float EMISSION_GAIN = 1.15;

uniform vec2 render_size = vec2(1280.0, 720.0);
// Loop phase in [0, 1); one loop is one orbit of the ionising stars.
uniform float phase : hint_range(0.0, 1.0) = 0.0;
uniform float seed = 3.0;
// Streaming pressure: a reply being written thickens the bank and thins the lit gas.
uniform float activity : hint_range(0.0, 1.0) = 0.0;
// One-shot brightening of the ionised front, used by turns, finished messages and the end of a run.
uniform float flare : hint_range(0.0, 1.0) = 0.0;
uniform float failure_tint : hint_range(0.0, 1.0) = 0.0;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform vec4 amber_tint : source_color = vec4(0.90, 0.48, 0.12, 1.0);
uniform vec4 teal_tint : source_color = vec4(0.05, 0.50, 0.62, 1.0);
uniform vec4 crimson_tint : source_color = vec4(0.55, 0.06, 0.08, 1.0);
uniform vec4 dust_tint : source_color = vec4(0.30, 0.11, 0.05, 1.0);
uniform vec4 front_tint : source_color = vec4(1.0, 0.68, 0.38, 1.0);
uniform vec4 failure_color : source_color = vec4(1.0, 0.28, 0.22, 1.0);
uniform int spot_count = 0;
// (uv.x, uv.y, age seconds, strength): a tool call ignites a young star of its own.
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

// The reference uses six octaves everywhere; the bank below is a low-frequency shape, so it is
// built from four and the marching inside it costs two thirds of a march.
float fbm(vec2 p, int octaves) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int index = 0; index < 6; index++) {
		if (index >= octaves) {
			break;
		}
		value += amplitude * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		amplitude *= 0.5;
	}
	return value;
}

// Domain-warped fbm; drift is a small looping offset, a point on a circle in phase space.
float warp(vec2 p, vec2 drift) {
	vec2 q = vec2(fbm(p + drift, 6), fbm(p + vec2(5.2, 1.3) - drift, 6));
	vec2 r = vec2(fbm(p + 4.0 * q + vec2(1.7, 9.2), 6), fbm(p + 4.0 * q + vec2(8.3, 2.8), 6));
	return fbm(p + 4.0 * r, 6);
}

// Gas density, as in the reference: two scales of domain-warped fbm.
float gas_field(vec2 p, vec2 drift) {
	float density = warp(p * 1.6, drift);
	density = mix(density, warp(p * 2.4 + vec2(10.0, 20.0), drift * 0.8), 0.35);
	return density;
}

// Dense knots high up, inside a band that fades out above and below them.
float knot_field(vec2 p) {
	float clumps = smoothstep(0.58, 0.72, fbm(p * vec2(4.0, 3.0) + 11.0, 6));
	return clumps * smoothstep(0.35, 0.6, p.y) * (1.0 - smoothstep(1.1, 1.45, p.y));
}

// The bank of gas the pillars are cut from: strong at the bottom, fading upward.
float bank_field(vec2 p) {
	return (0.55 + 0.6 * fbm(p * 2.5 + 3.0, 6)) * (1.0 - smoothstep(0.2, 1.5, p.y));
}

// The reference's tone mapping: keeps hot gas warm instead of clipping it to white.
vec3 tone_map(vec3 color) {
	color = color / (color + vec3(0.45)) * 1.35;
	return pow(color, vec3(0.9));
}

void fragment() {
	float aspect = render_size.x / max(render_size.y, 1.0);
	// p5's v runs upward; the field is flipped into Godot's UV so the nebula is not mirrored.
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec2 p = vec2((uv.x - 0.5) * aspect * FIELD_SCALE, uv.y * FIELD_SCALE);
	vec2 drift = 0.08 * vec2(cos(TAU * phase), sin(TAU * phase));

	// A tool call ignites a young star at its own anchor: it clears the dust around it and glows.
	float spot_light = 0.0;
	for (int index = 0; index < spot_count; index++) {
		vec4 spot = spot_shape[index];
		vec2 centre = vec2((spot.x - 0.5) * aspect * FIELD_SCALE, (1.0 - spot.y) * FIELD_SCALE);
		float age = spot.z;
		float radius = 0.09 + 0.12 * age;
		float distance_to_spot = length(p - centre);
		// A newborn star swells over its first quarter second: ignition must not pop a hole in the
		// dust in a single frame, or a busy run reads as a strobing frame.
		float ignition = smoothstep(0.0, 0.25, age);
		spot_light += exp(-pow(distance_to_spot / radius, 2.0)) * exp(-age * 0.9) * spot.w * ignition;
	}
	spot_light = clamp(spot_light, 0.0, 1.0);

	// The ionising stars wander on a slow circle above the frame; the columns lean with them.
	vec2 light = vec2(0.5 * cos(TAU * phase), 3.0 + 0.3 * sin(TAU * phase));
	vec2 direction = normalize(light - p);

	// The optical depth: march toward the light and add up what shades it. The per-pixel jitter
	// turns the march's step pattern into noise instead of rings.
	float jitter = hash21(uv * render_size * 2.0);
	float tau = 0.0;
	for (int index = 1; index < MARCH_STEPS; index++) {
		vec2 q = p + direction * MARCH_STEP * (float(index) + jitter);
		tau += knot_field(q) * 0.9 + bank_field(q) * 0.035;
	}
	float lit = exp(-tau * 1.2);
	// A newborn star is a second light: close to it the gas is ionised outright.
	lit = clamp(lit + spot_light * 0.7, 0.0, 1.0);

	float gas = gas_field(p, drift);
	// What survives: the shaded bank, plus the knots that cast the shadows, with a frayed edge.
	float body = smoothstep(0.15, 0.75, bank_field(p) * (1.0 - lit) + knot_field(p) + 0.45 * (gas - 0.5));
	// Shaded gas keeps its dust; lit gas is ionised and thins out. A newborn star clears its cavity.
	float dust = body * (0.6 + 0.8 * gas);
	dust *= 1.0 - 0.8 * spot_light;
	float ionised = gas * (0.25 + 0.75 * lit);
	// The surface where light meets dense gas glows brightest, as pure geometry: no event value is
	// allowed in here, because [coverage] is built from it and scales the whole image in the
	// composite. Agent events reach the picture only through the added rim colour below.
	float front = body * (1.0 - body) * 4.0 * exp(-max(tau - 0.2, 0.0) * 0.6) * gas;

	vec3 emission_hue = mix(amber_tint.rgb, teal_tint.rgb, smoothstep(0.2, 1.6, p.y + 0.4 * (gas - 0.5)));
	emission_hue = mix(emission_hue, crimson_tint.rgb, smoothstep(0.55, 0.8, gas) * 0.4);
	vec3 color = emission_hue * smoothstep(0.15, 0.85, ionised) * 0.9;

	// Dust absorbs what is behind it and shows only a faint reddish body.
	float absorb = exp(-dust * 2.6);
	color *= absorb;
	// Inside the dust: its own warped texture, lit more on the side facing the stars.
	color += dust_tint.rgb * body * (0.12 + 1.5 * gas * gas) * (0.35 + 0.9 * exp(-tau * 0.35));
	color += front_tint.rgb * front * (0.45 + 0.15 * flare) * (1.0 + 0.2 * activity);
	// The newborn star itself, and the ionised rim it carves out of the dust.
	color += front_tint.rgb * spot_light * 0.26;

	float coverage = clamp(body * 0.85 + ionised * 0.55 + front + spot_light * 0.25, 0.0, 1.0);
	float vignette = clamp(1.0 - length(uv - 0.5) * 0.4, 0.0, 1.0);
	color *= vignette;
	coverage *= vignette;
	color = mix(color, color * 0.35 + failure_color.rgb * dot(color, vec3(0.4)) * 1.6, failure_tint);

	vec3 emission = tone_map(color * EMISSION_GAIN);
	// The reference draws into an 8-bit canvas, so its tone-mapped emission clips at white. Keep
	// that clip: without it the crowded front piles up past white and blooms into a grey disc.
	emission = min(emission, vec3(1.0));
	if (light_mode > 0.5) {
		// Paper cannot be brightened, so the nebula is printed instead: the dust that keeps the
		// pillars is the ink, and the ionised gas around it is left as bare paper. The glow
		// becomes negative space, which is what a print of an emission nebula does.
		float ink = clamp(dust * 1.05 + body * 0.2, 0.0, 1.0) * (1.0 - 0.4 * spot_light);
		vec3 ink_color = dust_tint.rgb * (0.55 + 0.75 * gas);
		ink_color = mix(ink_color, crimson_tint.rgb, smoothstep(0.55, 0.9, gas) * 0.45);
		emission = clamp(ink_color, 0.0, 1.0);
		coverage = clamp(ink * vignette, 0.0, 1.0);
	}
	COLOR = vec4(emission, coverage);
}
