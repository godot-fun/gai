shader_type canvas_item;
render_mode unshaded, blend_mix;

// Composite pass of [Shells]: the moving star field plus one texture fetch of the gas, so it can
// run at full window resolution while the nebula itself is rendered small.
//
// Dark themes add the nebula and the stars to the interface, which tints it but never paints
// over it, and step the glow back where the screen is already lit so bright text keeps its
// contrast. Light themes cannot be brightened, so the same nebula is blended in as ink instead
// and the stars are left out: paper does not have a night sky.
//
// This pass replaces the screen, so the fade of [VisualEffect] (modulate alpha) cannot come from
// the output alpha and is folded into the blend by hand.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D nebula_tex : repeat_disable, filter_linear;
uniform vec2 render_size = vec2(1280.0, 720.0);
uniform float glow_gain : hint_range(0.0, 2.0) = 1.0;
uniform float ink_strength : hint_range(0.0, 1.0) = 0.62;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
// Seconds since the run started: drives the drift and the twinkle of the star field.
uniform float star_time = 0.0;
uniform float star_seed = 3.0;
uniform float star_strength : hint_range(0.0, 2.0) = 1.0;

// How far the whole field travels per second, in screen heights. Slow enough to read as a long
// exposure rather than as scrolling.
const float STAR_DRIFT = 0.0042;
float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 435.345) + star_seed * 0.1373);
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// One depth layer. Every star is a soft point with a faint halo, tinted slightly cool or warm,
// and each one twinkles at its own rate.
vec3 star_layer(vec2 uv, vec2 direction, float grid, float density, float pixel_radius, float depth) {
	vec2 p = (uv + direction * (star_time * STAR_DRIFT * depth)) * grid;
	vec2 cell = fract(p) - 0.5;
	vec2 id = floor(p) + vec2(star_seed * 1.37, star_seed * 0.71);
	float gate = hash21(id);
	if (gate > density) {
		return vec3(0.0);
	}
	vec2 offset = vec2(hash21(id + 100.0), hash21(id + 200.0)) - 0.5;
	vec2 delta = cell - offset * 0.7;
	float radius = pixel_radius * grid / max(render_size.y, 1.0);
	float glow = smoothstep(radius, 0.0, length(delta));
	float halo = smoothstep(radius * 5.0, 0.0, length(delta)) * 0.16;
	float brightness = 0.35 + 0.65 * gate / density;
	float twinkle = 0.6 + 0.4 * sin(TAU * (star_time * (0.25 + gate * 1.6) + gate * 6.28));
	vec3 tint = mix(vec3(0.72, 0.82, 1.0), vec3(1.0, 0.90, 0.76), hash21(id + 300.0));
	return tint * ((glow + halo) * brightness * twinkle);
}

// Five depth layers, from fine dust to a handful of bright giants. Closer layers are coarser,
// brighter and drift faster, so the field has real parallax instead of sliding as one sheet.
vec3 starfield(vec2 uv) {
	vec2 direction = vec2(cos(star_seed * 0.29), sin(star_seed * 0.29));
	vec3 field = vec3(0.0);
	field += star_layer(uv, direction, 320.0, 0.05, 0.5, 0.4) * 0.3;
	field += star_layer(uv, direction, 200.0, 0.055, 0.6, 0.55) * 0.5;
	field += star_layer(uv, direction, 105.0, 0.06, 0.75, 0.8) * 0.7;
	field += star_layer(uv, direction, 52.0, 0.07, 0.95, 1.05) * 0.9;
	field += star_layer(uv, direction, 25.0, 0.09, 1.25, 1.35);
	field += star_layer(uv, direction, 10.0, 0.11, 1.9, 1.75) * 1.2;
	return field * star_strength;
}

void fragment() {
	float fade = clamp(COLOR.a, 0.0, 1.0);
	vec4 nebula = texture(nebula_tex, UV);
	vec3 screen = texture(screen_texture, SCREEN_UV).rgb;
	if (light_mode > 0.5) {
		COLOR = vec4(mix(screen, nebula.rgb, nebula.a * ink_strength * fade), 1.0);
	} else {
		// Gas hides the stars behind it, as in the reference.
		vec3 stars = starfield(UV) * (1.0 - 0.85 * clamp(nebula.a * 1.3, 0.0, 1.0));
		float lit = smoothstep(0.15, 0.75, dot(screen, vec3(0.299, 0.587, 0.114)));
		vec3 emission = (nebula.rgb + stars) * (glow_gain * fade * (1.0 - 0.55 * lit));
		COLOR = vec4(screen + emission, 1.0);
	}
}
