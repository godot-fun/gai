shader_type canvas_item;
render_mode unshaded, blend_mix;

// A Godot canvas-shader port of amycardoso's MIT-licensed p5 sketch "Drifting Clouds":
// https://github.com/amycardoso/creative-coding/tree/main/sketches/landscape/drifting-clouds
//
// The source runs one full-screen fragment shader: a deep blue sky ramp, then four parallax cloud
// passes, each a pair of FBM fields confined to a horizontal band and shaded by sampling the same
// field towards the sun. All four passes are ported one layer at a time, in the source's own
// coordinates and constants.
//
// On top of the source this adds the sun the volumetric probe implies: a warm disc with its halo,
// painted into the sky *before* the clouds so they occlude it, plus a silver lining on the cloud
// edges that face it. Without a visible light source the passes read as a flat wallpaper.
//
// Agent events never add new imagery here, they only work the sky that is already there: the sun
// (warmth and bloom), the wind (only ever faster, never backwards), the cloud contrast, how much
// cloud material the sky holds, and, on a failure, the storm grey. The effect therefore stays a
// sky, not a dashboard.

uniform vec2 render_size = vec2(1280.0, 720.0);
// Wind travel in the source's u_time units. It is integrated on the CPU so reasoning, tool work and
// the gust that opens a new turn can speed the passes up without the cloud field jumping.
uniform float wind_phase = 0.0;
// Slow downward bedding of the passes, in noise units, so the layers slide over each other. It
// only ever grows, like the wind travel: nothing in this sky travels back.
uniform float vertical_lift = 0.0;
// Per-layer noise offsets (haze, background, hero, wisps), reseeded for every run.
uniform vec4 layer_seed_offset = vec4(0.0);
uniform float overlay_opacity : hint_range(0.0, 1.0) = 1.0;
uniform float response_energy : hint_range(0.0, 1.0) = 0.0;
uniform float reasoning_energy : hint_range(0.0, 1.0) = 0.0;
uniform float tool_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float success_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float failure_pulse : hint_range(0.0, 1.0) = 0.0;
// How much cloud material the sky holds: reasoning and streamed content tower the cumulus up.
uniform float cloud_growth : hint_range(0.0, 1.0) = 0.0;
uniform float sun_height : hint_range(0.0, 1.0) = 0.80;

// The source's sky stops: bright blue at the bottom, cerulean in the middle, cobalt at the zenith.
const vec3 SKY_ZENITH = vec3(0.03, 0.13, 0.42);
const vec3 SKY_MID = vec3(0.10, 0.32, 0.72);
const vec3 SKY_BOTTOM = vec3(0.32, 0.55, 0.85);
// The sun the volumetric probe implies, in the source's flipped uv (y up). It climbs from the top
// of the cloud band towards the zenith over a run, so the light direction changes while the agent
// works; DriftingClouds drives it.
const float SUN_X = 0.80;
const vec3 SUN_CORE = vec3(1.0, 0.97, 0.88);
const vec3 SUN_HALO = vec3(1.0, 0.86, 0.62);
// The source's volumetric light probe, mirrored to point at the sun: density this far towards the
// light is compared with the density here, which lights a cloud's top and shadows its underside.
const vec2 LIGHT_OFFSET = vec2(0.05, 0.09);
// The second sampling frequency that adds the cumulus cauliflower detail.
const float CAULIFLOWER_SCALE = 1.6;
const vec2 CAULIFLOWER_OFFSET = vec2(31.7, 9.3);
// The source's cloud palette: white tops, a light blue-grey shadow. Deeper shadows (about 0.38 /
// 0.45 / 0.64) were tried and made the cumulus read as flat grey smoke instead.
const vec3 CLOUD_WHITE = vec3(1.0);
const vec3 CLOUD_SHADOW = vec3(0.50, 0.55, 0.70);

float hash21(vec2 point) {
	return fract(sin(dot(point, vec2(127.1, 311.7))) * 43758.5453);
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

// The source's FBM. The octave count is a parameter here: the volumetric probe only needs the
// broad shape of the field, and skipping its fine octaves is invisible but a third cheaper.
float fbm(vec2 point, int octaves) {
	float value = 0.0;
	float amplitude = 0.5;
	float frequency = 1.0;
	for (int octave = 0; octave < 5; octave++) {
		if (octave >= octaves) {
			break;
		}
		value += amplitude * value_noise(point * frequency);
		amplitude *= 0.5;
		frequency *= 2.0;
	}
	return value;
}

// How hard the sun is shining: streamed content, a running tool and a finished reply all lift it,
// a failure dims it. One value drives the disc in the sky and the afterglow over the clouds.
// It is capped at 1.0: every sun term is additive, so an unbounded energy is what once summed to a
// clipped white hole instead of a disc.
float sun_energy() {
	return clamp(0.55 + response_energy * 0.15 + tool_pulse * 0.20 + success_pulse * 0.10
		- failure_pulse * 0.35, 0.30, 1.0);
}

// y: 0 = bottom of the sky, 1 = zenith. The source's two-segment ramp, warmed towards the sun.
vec3 sky_gradient(float height, float aspect, vec2 uv, float sun_energy) {
	vec3 sky;
	if (height < 0.4) {
		sky = mix(SKY_BOTTOM, SKY_MID, height / 0.4);
	} else {
		sky = mix(SKY_MID, SKY_ZENITH, (height - 0.4) / 0.6);
	}
	// Sunlight scattering: a broad warm wash, then the core glow and the disc itself. Painted
	// before the clouds so a pass in front of the sun covers it, exactly like the real sky. The
	// whole budget here is a third of a stop or so on top of the sky: a sun is a small bright disc
	// in a slightly brighter sky, not a lamp washing the frame out.
	float distance_to_sun = length((uv - vec2(SUN_X, sun_height)) * vec2(aspect, 1.0));
	float scatter = exp(-distance_to_sun * 2.6);
	float bloom = exp(-distance_to_sun * 10.0);
	float disc = 1.0 - smoothstep(0.020, 0.031, distance_to_sun);
	sky = mix(sky, SUN_HALO, clamp(scatter * 0.14 * sun_energy, 0.0, 0.35));
	sky += SUN_HALO * bloom * 0.15 * sun_energy;
	sky = mix(sky, SUN_CORE, clamp(disc * sun_energy, 0.0, 0.92));
	return sky;
}

// Everything up to the knee passes through untouched; the headroom above it is compressed, so a
// pixel that would have clipped at 1.0 still carries the shape of the highlight.
vec3 shoulder(vec3 color) {
	const float KNEE = 0.82;
	vec3 over = max(color - vec3(KNEE), vec3(0.0));
	return min(color, vec3(KNEE)) + over / (1.0 + over * 2.2);
}

// One parallax cloud pass. x is the cloud's opacity, y its light (0 = shadow, 1 = sunlit), and z
// the silver lining where the pass faces the sun.
// [param scale] and [param drift] are the source's per-layer parallax pair, [param band_lo] ..
// [param band_hi] confine the pass to a horizontal band of the sky, and [param thresh] is the
// density at which a cloud starts to form, so distant passes stay thin.
vec3 cloud_density(vec2 uv, float aspect, float scale, float drift, float seed, float seed_offset,
		float band_lo, float band_hi, float thresh) {
	vec2 point = uv * vec2(aspect, 1.0) * scale + vec2(wind_phase * drift + seed + seed_offset, seed);
	point.y += vertical_lift * (0.35 + seed * 0.0015);
	float broad = fbm(point, 5);
	float cauliflower = fbm(point * CAULIFLOWER_SCALE + CAULIFLOWER_OFFSET, 5);
	// The source's 0.6 / 0.4 pair, rebalanced towards the cauliflower frequency and given a fine
	// micro-detail layer so the silhouettes stay fluffy instead of mushy at window resolution.
	float density = broad * 0.52 + cauliflower * 0.40 + fbm(point * 3.7 + 17.3, 3) * 0.08;

	// Agent activity towers the cumulus up by lowering the density a cloud needs to hold.
	float shape = smoothstep(thresh - cloud_growth * 0.030, thresh - cloud_growth * 0.030 + 0.09, density);
	// Vertical band confinement. The upper cutoff is a reversed smoothstep in the source; it is
	// written out here so the edge stays defined whichever way the compiler evaluates it.
	shape *= smoothstep(band_lo - 0.05, band_lo + 0.08, uv.y);
	shape *= 1.0 - smoothstep(band_hi - 0.08, band_hi + 0.05, uv.y);

	vec2 lit_point = point + LIGHT_OFFSET;
	float lit_density = fbm(lit_point, 3) * 0.6 + fbm(lit_point * CAULIFLOWER_SCALE + CAULIFLOWER_OFFSET, 3) * 0.4;
	float difference = lit_density - density;
	// Reasoning sharpens the shading, so thinking reads as volume the eye can follow instead of a
	// flat wash over the whole sky.
	float contrast = 5.5 + reasoning_energy * 3.0;
	float light = clamp(difference * contrast + 0.5, 0.0, 1.0);
	// The silver lining only lives on the silhouette: the edge factor peaks where the pass is
	// half-formed, and the probe has to point strongly at the sun for it to catch light at all.
	float edge = 4.0 * shape * (1.0 - shape);
	float rim = clamp(difference * 14.0, 0.0, 1.0) * edge;
	return vec3(shape, light, rim);
}

void fragment() {
	// The source flips y so that 1 is the zenith.
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float aspect = render_size.x / max(render_size.y, 1.0);
	float energy = sun_energy();
	vec3 sky = sky_gradient(uv.y, aspect, uv, energy);

	// Sunlight: the tops warm up and brighten while the agent streams content; a failed run
	// instead greys the tops and deepens the shadows.
	float warmth = clamp(response_energy * 0.5 + success_pulse * 0.5 + tool_pulse * 0.3, 0.0, 1.0);
	float sunlight = clamp(1.0 + response_energy * 0.10 + success_pulse * 0.14 + tool_pulse * 0.12
		- failure_pulse * 0.45, 0.0, 1.4);
	vec3 cloud_white = mix(CLOUD_WHITE, vec3(1.0, 0.965, 0.90), warmth) * sunlight;
	vec3 cloud_shadow = CLOUD_SHADOW * mix(1.0, 0.72, failure_pulse);
	vec3 lining = SUN_HALO * sunlight;

	// Layer 1: distant haze, high and slow. It is washed towards the sky so it stays atmospheric.
	vec3 haze = cloud_density(uv, aspect, 4.0, 0.025, 0.0, layer_seed_offset.x, 0.55, 0.92, 0.50);
	vec3 haze_color = mix(cloud_shadow, cloud_white * 0.92, haze.y);
	haze_color += lining * haze.z * 0.35;
	sky = mix(sky, mix(haze_color, sky, 0.58), haze.x * 0.32);

	// Layer 2: background cumulus.
	vec3 background = cloud_density(uv, aspect, 5.0, 0.045, 47.0, layer_seed_offset.y, 0.38, 0.80, 0.49);
	vec3 background_color = mix(cloud_shadow, cloud_white, background.y);
	background_color += lining * background.z * 0.45;
	sky = mix(sky, mix(background_color, sky, 0.22), background.x * 0.62);

	// Layer 3: the hero clouds, mid-band and prominent.
	vec3 hero = cloud_density(uv, aspect, 6.0, 0.070, 120.0, layer_seed_offset.z, 0.20, 0.65, 0.47);
	vec3 hero_color = mix(cloud_shadow, cloud_white, hero.y);
	hero_color += lining * hero.z * 0.55;
	sky = mix(sky, hero_color, hero.x * 0.90);

	// Layer 4: the near foreground wisps, low and fast, with the strongest lining.
	vec3 wisp = cloud_density(uv, aspect, 9.0, 0.100, 200.0, layer_seed_offset.w, 0.05, 0.40, 0.49);
	vec3 wisp_color = mix(cloud_shadow, cloud_white, wisp.y);
	wisp_color += lining * wisp.z * 0.65;
	sky = mix(sky, wisp_color, wisp.x * 0.66);

	// The sun reads through the thin passes in front of it: a tight afterglow is painted over the
	// clouds so the light source never disappears into grey. It stays tight, because a wide
	// additive glow is what turns the disc into a white patch.
	float sun_distance = length((uv - vec2(SUN_X, sun_height)) * vec2(aspect, 1.0));
	sky += SUN_CORE * exp(-sun_distance * 18.0) * 0.24 * energy;
	// A gust of tool work catches the sun: the halo blooms a little, it never floods the sky.
	sky += SUN_HALO * exp(-sun_distance * 7.0) * tool_pulse * 0.12;

	// A failure drains the colour out of the sky before the overlay fades.
	float luma = dot(sky, vec3(0.299, 0.587, 0.114));
	sky = mix(sky, vec3(luma) * 0.70, failure_pulse * 0.60);

	// Soft shoulder instead of a hard clip. The sun is the only thing that can push a channel past
	// 1.0, and clipping there flattened it into a featureless white hole; compressing the headroom
	// keeps a gradient across the disc and its halo.
	sky = shoulder(sky);

	// The source's gentle vignette, then its gamma touch-up. The vignette is a touch deeper here
	// so a full-window sky still has a centre to look into.
	vec2 vignette_center = (uv - 0.5) * vec2(0.8, 1.2);
	sky *= clamp(1.0 - length(vignette_center) * 0.16, 0.0, 1.0);
	sky = pow(max(sky, vec3(0.0)), vec3(0.95));

	COLOR = vec4(sky, overlay_opacity);
}
