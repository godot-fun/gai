shader_type canvas_item;
render_mode unshaded, blend_mix;

// Composite pass of [Pillars]: the twinkling star field plus one texture fetch of the gas, so it
// can run at full window resolution while the nebula itself is rendered small.
//
// Adds the nebula and stars to a dark interface, which tints it but never paints over it, and steps
// the glow back where the screen is already lit so bright text keeps its contrast.
//
// This pass replaces the screen, so the fade of [VisualEffect] (modulate alpha) cannot come from
// the output alpha and is folded into the blend by hand.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D nebula_tex : repeat_disable, filter_linear;
uniform vec2 render_size = vec2(1280.0, 720.0);
uniform float glow_gain : hint_range(0.0, 2.0) = 1.0;
// Seconds since the run started: drives the twinkle of the star field.
uniform float star_time = 0.0;
uniform float star_seed = 3.0;
uniform float star_strength : hint_range(0.0, 2.0) = 1.0;

// The gas loop is 14 s; a star twinkles a whole number of times per loop, so the sky never jumps
// when the nebula wraps.
const float LOOP_SECONDS = 14.0;
// The reference stretches its sky by 1.5 in y, which is what makes the star density read evenly on
// a portrait frame.
const float SKY_STRETCH = 1.5;
// Bright surfaces have no headroom for additive light, while translucent dust needs a sublinear
// response to stay visible on them. These values affect compositing only, never the authored sky.
const float BRIGHT_EMISSION_REDUCTION = 0.75;
const float ABSORPTION_COVERAGE_POWER = 0.65;
const float ABSORPTION_STRENGTH = 0.9;
const float MAX_ABSORPTION = 0.9;
// Classify the surface around a pixel instead of the pixel itself. Text contains dark cores and
// intermediate antialiasing coverage on a bright surface; driving the blend from those individual
// values changes the font's coverage ramp and reads as blur or an outline.
const float BACKGROUND_SAMPLE_RADIUS = 4.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 435.345) + star_seed * 0.1373);
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float luminance(vec3 color) {
	return dot(color, vec3(0.299, 0.587, 0.114));
}

// A small cross estimates the surface under text and control outlines. All pixels across a glyph
// then receive nearly the same effect strength, preserving the renderer's original antialiasing.
float surrounding_luminance(vec2 uv) {
	vec2 texel = 1.0 / max(render_size, vec2(1.0));
	vec2 horizontal = vec2(BACKGROUND_SAMPLE_RADIUS * texel.x, 0.0);
	vec2 vertical = vec2(0.0, BACKGROUND_SAMPLE_RADIUS * texel.y);
	float value = luminance(texture(screen_texture, uv + horizontal).rgb);
	value += luminance(texture(screen_texture, uv - horizontal).rgb);
	value += luminance(texture(screen_texture, uv + vertical).rgb);
	value += luminance(texture(screen_texture, uv - vertical).rgb);
	return value * 0.25;
}

// One depth layer of the reference star field: a soft point with a faint halo, gated by a density
// threshold. Fine stars stay still: animating a near-white subpixel point makes one physical pixel
// pulse against the dark interface. Only the sparse giants receive a small twinkle amount.
vec3 star_layer(vec2 uv, float grid, float density, float pixel_radius, float twinkle_amount, vec3 cool, vec3 warm) {
	vec2 p = uv * vec2(1.0, SKY_STRETCH) * grid;
	vec2 cell = fract(p) - 0.5;
	vec2 id = floor(p) + vec2(star_seed * 1.37, star_seed * 0.71);
	float gate = hash21(id);
	if (gate > density) {
		return vec3(0.0);
	}
	vec2 offset = vec2(hash21(id + 100.0), hash21(id + 200.0)) - 0.5;
	vec2 delta = cell - offset * 0.7;
	float radius = pixel_radius * grid * SKY_STRETCH / max(render_size.y, 1.0);
	float glow = smoothstep(radius, 0.0, length(delta));
	float halo = smoothstep(radius * 4.0, 0.0, length(delta)) * 0.08;
	float twinkle = 1.0;
	if (twinkle_amount > 0.0) {
		// One or two slow cycles per gas loop, with no upward gain: twinkle softly dims a giant
		// instead of flashing an additive white point brighter than its authored value.
		float rate = floor(1.0 + gate * 2.0) / LOOP_SECONDS;
		twinkle -= twinkle_amount * (0.5 + 0.5 * sin(TAU * (star_time * rate) + gate * 6.28));
	}
	float brightness = (0.4 + 0.6 * gate / density) * twinkle;
	return mix(cool, warm, hash21(id + 300.0)) * (glow + halo) * brightness;
}

// The reference's four layers, from fine dust to a handful of bright giants; each layer is a
// different size, so the field has depth instead of looking like one sheet of dots.
vec3 starfield(vec2 uv) {
	vec3 cool = vec3(0.72, 0.82, 1.0);
	vec3 warm = vec3(1.0, 0.88, 0.74);
	vec3 field = vec3(0.0);
	field += star_layer(uv, 150.0, 0.04, 0.8, 0.0, cool, warm) * 0.25;
	field += star_layer(uv, 80.0, 0.05, 0.9, 0.0, cool, warm) * 0.5;
	field += star_layer(uv, 35.0, 0.06, 1.0, 0.0, cool, warm) * 0.8;
	field += star_layer(uv, 15.0, 0.08, 1.15, 0.05, cool, warm);
	return field * star_strength;
}

void fragment() {
	float fade = clamp(COLOR.a, 0.0, 1.0);
	vec4 nebula = texture(nebula_tex, UV);
	vec3 screen = texture(screen_texture, SCREEN_UV).rgb;
	// Dust and lit gas both swallow the stars behind them, as the reference's optical depth
	// does. The falloff is steep because a coverage of 0.85 is dense dust: a linear remainder
	// would leave a third of the stars alive inside the pillars, where a crowd of single
	// pixels blinking at the far side of the columns reads as flicker instead of a night sky.
	vec3 stars = starfield(UV) * (1.0 - smoothstep(0.15, 0.62, clamp(nebula.a, 0.0, 1.0)));
	float background_luma = surrounding_luminance(SCREEN_UV);
	float lit = smoothstep(0.15, 0.75, background_luma);
	// Unlike the reference, this gas fills the whole frame and sits above an interface. Thin gas
	// is therefore pushed back towards the dark surface, where it only tints, while the dust,
	// the ionised rims and the newborn stars keep their strength: the columns stay readable
	// over text, and the screen keeps the contrast between the chat and the sky.
	float presence = 0.35 + 0.65 * smoothstep(0.1, 0.65, clamp(nebula.a, 0.0, 1.0));
	// A bright surface has no headroom for additive light. Suppress it more strongly there so it
	// cannot wash the newly darkened dust back towards white; a black surface keeps full emission.
	vec3 emission = (nebula.rgb * presence + stars)
		* (glow_gain * fade * (1.0 - BRIGHT_EMISSION_REDUCTION * lit));
	// RGB is emission, so a dark pixel means "no added light", not black paint. Pure addition is
	// therefore invisible over white. Let the same dust coverage absorb an already-bright screen;
	// multiplying by screen luminance leaves the established black-background result untouched.
	// The sublinear coverage curve gives translucent smoke enough weight to remain legible on white.
	float absorption_mask = pow(clamp(nebula.a, 0.0, 1.0), ABSORPTION_COVERAGE_POWER);
	float absorption = clamp(absorption_mask * background_luma * ABSORPTION_STRENGTH * fade,
		0.0, MAX_ABSORPTION);
	COLOR = vec4(screen * (1.0 - absorption) + emission, 1.0);
}
