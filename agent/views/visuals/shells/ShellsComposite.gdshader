shader_type canvas_item;
render_mode unshaded, blend_mix;

// Composite pass of [Shells]: the moving star field plus the upscaled gas, so it can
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

uniform sampler3D turbulence : repeat_enable, filter_linear;
uniform float glow_gain : hint_range(0.0, 2.0) = 1.0;
uniform float ink_strength : hint_range(0.0, 1.0) = 0.62;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
// Seconds since the run started: drives the drift and the twinkle of the star field.
uniform float star_time = 0.0;
uniform float star_seed = 3.0;
uniform float star_strength : hint_range(0.0, 2.0) = 1.0;

// How far the whole field travels per second, in screen heights. Slow enough to read as a long
// exposure rather than as scrolling.
const float STAR_DRIFT = 0.0016;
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
	float radius = pixel_radius * grid * clamp(render_size.y / 760.0, 0.72, 1.7) / max(render_size.y, 1.0);
	float r = length(delta) / radius;
	float glow = exp(-2.4 * r * r);
	float halo = 0.10 * exp(-0.24 * r * r);
	if (depth > 1.5) {
		vec2 a = abs(delta) / radius;
		halo += 0.38 * exp(-0.33 * r - 2.8 * min(a.x, a.y)) + 0.09 * exp(-0.5 * r);
	}
	float brightness = 0.35 + 0.65 * gate / density;
	float twinkle = 0.76 + 0.24 * sin(TAU * (star_time * (0.25 + gate * 1.6) + gate * 6.28));
	vec3 tint = mix(vec3(0.72, 0.82, 1.0), vec3(1.0, 0.90, 0.76), hash21(id + 300.0));
	return tint * ((glow + halo) * brightness * twinkle);
}

// Six depth layers, from fine dust to a handful of bright giants. Closer layers are coarser,
// brighter and drift faster, so the field has real parallax instead of sliding as one sheet.
vec3 starfield(vec2 uv) {
	vec2 direction = vec2(cos(star_seed * 0.29), sin(star_seed * 0.29));
	vec3 field = vec3(0.0);
	field += star_layer(uv, direction, 290.0, 0.028, 0.5, 0.4) * 0.3;
	field += star_layer(uv, direction, 175.0, 0.036, 0.6, 0.55) * 0.5;
	field += star_layer(uv, direction, 100.0, 0.047, 0.75, 0.8) * 0.7;
	field += star_layer(uv, direction, 52.0, 0.056, 0.95, 1.05) * 0.9;
	field += star_layer(uv, direction, 25.0, 0.065, 1.25, 1.35);
	field += star_layer(uv, direction, 10.0, 0.094, 2.15, 1.75) * 1.2;
	return field * star_strength;
}

// Resolve the compact stellar core and its diffraction spikes at display resolution.
float diffraction(vec2 p) {
	vec2 a = abs(p);
	return exp(-a.x * 33.0 - a.y * 820.0) + exp(-a.y * 49.0 - a.x * 820.0);
}

vec3 stellar_point(vec2 p) {
	float r = length(p);
	vec2 diagonal = vec2(p.x + p.y, p.x - p.y) * 0.7071;
	float rays = 0.65 * diffraction(p) + 0.33 * diffraction(diagonal * 1.45);
	return vec3(0.66, 0.86, 1.0) * (rays + 0.5 * exp(-r * 75.0)) + vec3(exp(-r * r * 85000.0));
}

#include "StellarAge.gdshaderinc"
#include "Photosphere.gdshaderinc"
#include "Pulsar.gdshaderinc"
#include "BinaryStars.gdshaderinc"
#include "MergerFlash.gdshaderinc"

// Two overlapping stereographic maps keep pinpoints intact at the poles
// and eliminate a longitude seam during the turn through deep space.
vec3 stellar_sky(vec3 ray, float focal) {
	float back = smoothstep(-0.35, 0.35, ray.z);
	vec3 stars = vec3(0.0);
	if (back < 1.0) {
		stars += starfield(ray.xy * (2.0 * focal / (1.0 - ray.z))) * (1.0 - back);
	}
	if (back > 0.0) {
		stars += starfield(ray.xy * (2.0 * focal / (1.0 + ray.z)) + 7.12) * back;
	}
	return stars;
}

#include "HorizonStars.gdshaderinc"

// Recover fine shell rims lost to bilinear upscaling, without lifting empty sky.
vec4 sample_gas(vec2 uv) {
	vec2 d = 1.0 / vec2(textureSize(nebula_tex, 0));
	vec4 center = texture(nebula_tex, uv);
	vec4 neighbors = texture(nebula_tex, uv + d.xy) + texture(nebula_tex, uv - d.xy)
		+ texture(nebula_tex, uv + vec2(d.x, -d.y)) + texture(nebula_tex, uv - vec2(d.x, -d.y));
	return clamp(center + mix(0.36, 0.01, horizon_path.z) * (center - neighbors * 0.25), 0.0, 1.0);
}

// Diffuse only the nebula. Two rotated crosses give bright gas a soft skirt
// while the underlying chat and pinpoint stars stay in focus.
vec3 scatter(vec2 uv, vec2 d) {
	vec2 n = vec2(-d.y, d.x);
	vec2 pixel = 1.0 / render_size;
	return (texture(nebula_tex, uv + d * pixel).rgb + texture(nebula_tex, uv - d * pixel).rgb
		+ texture(nebula_tex, uv + n * pixel).rgb + texture(nebula_tex, uv - n * pixel).rgb) * 0.25;
}

// Integrate a soft, warm veil around the hot disk. A fixed spiral keeps
// the kernel centred on the lens and stable while the disk rotates.
vec3 disk_glare(vec2 uv) {
	vec2 d = render_size.y / render_size;
	vec3 light = vec3(0.0);
	float turn = fract(52.982 * fract(dot(uv * render_size, vec2(0.06711, 0.005837))));
	vec2 axis = vec2(cos(turn), sin(turn));
	for (int i = 0; i < 36; i++) {
		float r = (float(i) + 0.5) / 36.0;
		vec2 v = axis * d * (0.003 + 0.079 * r * r);
		vec3 gas = textureLod(nebula_tex, uv + v, 0.0).rgb;
		light += gas * smoothstep(0.12, 0.83, gas.r + 0.27 * gas.g);
		axis = mat2(vec2(-0.737369, 0.67549), vec2(-0.67549, -0.737369)) * axis;
	}
	return light * (1.0 / 36.0);
}

void fragment() {
	float fade = clamp(COLOR.a, 0.0, 1.0);
	vec4 nebula = sample_gas(UV);
	vec3 screen = texture(screen_texture, SCREEN_UV).rgb;
	vec2 p = (UV - 0.5) * render_size / render_size.y;
	float aspect = render_size.x / render_size.y;
	float focal = focal_length(aspect);
	vec3 sight = sightline(p * vec2(1.0, -1.0), focal);
	float beacon = pulsar_window();
	vec4 star = vec4(0.0);
	if (beacon < 1.0) {
		star = star_light(sight, p, focal, stellar_cycle);
	}
	if (beacon > 0.0) {
		vec4 source = vec4(0.0);
		if (binary_orbit.x < -24.0) {
			source = pulsar_light(sight, p, focal);
		} else if (binary_orbit.x < 0.35) {
			source = binary_light(sight, p, focal);
		}
		vec3 burst = contact_light(sight, p, focal) * (1.0 - smoothstep(2.3, 7.4, horizon_path.x));
		source.rgb += (1.0 - source.rgb) * burst;
		star = mix(star, source, beacon);
	}
	// Once the front is in front of the core, the tiny stellar disc can
	// no longer punch a hole through the gas between us and the remnant.
	star.a *= 1.0 - pulse_window(blast_age, vec4(0.0, 0.24, 6.0, 10.0));
	star.rgb *= 1.0 - pulse_window(blast_age, vec4(2.1, 3.27, 5.5, 9.0));
	float luma = dot(screen, vec3(0.299, 0.587, 0.114));
	// Leave a narrow margin around high-contrast glyphs on either theme.
	vec2 d = SCREEN_PIXEL_SIZE * 1.5;
	vec3 nearby = (texture(screen_texture, SCREEN_UV + d).rgb + texture(screen_texture, SCREEN_UV - d).rgb
		+ texture(screen_texture, SCREEN_UV + vec2(d.x, -d.y)).rgb + texture(screen_texture, SCREEN_UV - vec2(d.x, -d.y)).rgb) * 0.25;
	float edge = length(nearby - screen);
	fade *= 1.0 - 0.89 * smoothstep(0.025, 0.21, edge);
	if (light_mode > 0.5) {
		// Reserve the paper beneath the star, like a highlight in watercolour.
		float reserve = clamp(star.b, 0.0, 1.0);
		float ink = nebula.a * ink_strength * fade * smoothstep(0.36, 0.87, luma) * (1.0 - reserve);
		vec3 wash = mix(screen, nebula.rgb, ink);
		if (horizon_path.z > 0.0) {
			LightRay path = trace_light(sight);
			float shadow = 1.0 - escape_fraction(path, horizon_path.y / render_size.y);
			// Keep the broad images of the aligned stars as translucent
			// indigo arcs on paper. The faint point field stays off.
			vec3 sun = resolved_suns(source_direction(path));
			float arc = (1.0 - shadow) * (1.0 - smoothstep(0.76, 1.0, nebula.a));
			arc *= 1.0 - exp(-1.63 * max(sun.r, sun.b));
			vec3 pigment = mix(vec3(0.043, 0.21, 0.61), vec3(0.67, 0.19, 0.045), smoothstep(0.0, 0.67, sun.r - sun.b));
			wash = mix(wash, pigment, arc * fade * horizon_path.z * smoothstep(0.36, 0.87, luma));
			float density = shadow * (1.0 - nebula.a) * horizon_path.z;
			wash = mix(wash, vec3(0.034, 0.052, 0.11), 0.86 * density * fade * smoothstep(0.36, 0.87, luma));
		}
		// Warm and cool ink let the eye follow each member of the pair
		// even as they cross, leaving the shared flash white.
		float warm = pair_visibility() * (1.0 - smoothstep(0.0, 0.35, binary_orbit.x)) * smoothstep(0.018, 0.18, star.r - star.b);
		vec2 channels = mix(star.br, star.rb, warm);
		float magnet = max(star.a, channels.x - 0.35 * channels.y) * (1.0 - 0.72 * channels.y) * fade * beacon;
		vec3 dye = mix(vec3(0.048, 0.24, 0.56), vec3(0.74, 0.097, 0.041), warm);
		wash = mix(wash, dye, 0.72 * magnet * smoothstep(0.36, 0.87, luma));
		vec3 pigment = mix(vec3(0.66, 0.075, 0.026), vec3(1.0, 0.79, 0.38), clamp(star.g, 0.0, 1.0));
		float warmth = pulse_window(stellar_cycle, vec4(0.095, 0.18, 0.66, 0.705));
		float paint = max(star.a, min(0.72, star.r)) * warmth * fade * smoothstep(0.36, 0.87, luma);
		COLOR = vec4(mix(wash, pigment, paint * 0.72), 1.0);
	} else {
		// The core only shines through the near bank. Background stars also
		// pass through the luminous shells behind it.
		float peak = max(nebula.r, max(nebula.g, nebula.b));
		float clear_sky = pow(max(0.0, 1.0 - peak), 2.4 / 1.12);
		vec3 stars = vec3(0.0);
		if (horizon_path.z < 1.0) {
			stars = stellar_sky(sight, focal) * (0.07 + 0.93 * clear_sky * (1.0 - nebula.a)) * (1.0 - 0.61 * near_surface());
		}
		if (horizon_path.z > 0.0) {
			stars = mix(stars, bent_starlight(sight, focal) * clear_sky * (1.0 - nebula.a), horizon_path.z);
			// Darken only the unlit background beneath the shadow. Keep
			// the chat, text and icons at their original positions.
			screen *= 1.0 - 0.96 * nebula.a * horizon_path.z * fade * (1.0 - smoothstep(0.105, 0.23, luma));
		}
		stars *= 1.0 - 0.93 * pulse_window(blast_age, vec4(-0.09, 0.12, 5.71, 8.01));
		stars = stars * (1.0 - star.a) + star.rgb * (1.0 - 0.71 * (1.0 - beacon) * nebula.a);
		vec2 spread = vec2(0.0052, 0.0021) * render_size.y;
		vec3 bloom = scatter(UV, spread) * 0.18 + scatter(UV, vec2(-spread.y, spread.x * 2.4)) * 0.12;
		if (horizon_path.z > 0.0) {
			vec3 glare = disk_glare(UV);
			float impact = length(cross(normalize(eye_position()), sight)) * horizon_path.y;
			glare *= 0.48 + 0.52 * smoothstep(1.86, 2.67, impact);
			vec3 veil = glare * vec3(0.39, 0.28, 0.25) * (1.0 - 0.58 * nebula.rgb);
			bloom = mix(bloom, 0.61 * bloom + veil, horizon_path.z);
		}
		nebula.rgb = nebula.rgb * 0.94 + bloom;
		// Roll intense knots off gradually, leaving headroom for the stellar core.
		vec3 excess = max(nebula.rgb - 0.49, vec3(0.0));
		nebula.rgb = min(nebula.rgb, vec3(0.49)) + excess / (1.0 + 1.32 * excess);
		// Near the photosphere the gas target also carries depth-tested
		// foreground sparks. The gas pass has already masked the far side.
		nebula.rgb *= 1.0 - star.a * (1.0 - near_surface());
		// Limit the area-light contribution of a close photosphere on chat.
		float lit = smoothstep(0.12, 0.69, luma);
		stars *= 1.0 - 0.12 * star.a * (1.0 - beacon);
		// When the collision floods the gas with light, reserve headroom
		// for the hot core. Keep the two cooler edges spectrally distinct.
		float burst = pulse_window(binary_orbit.x, vec4(0.047, 0.39, 3.4, 10.0));
		nebula.rgb *= 1.0 - 0.63 * burst * star.rgb;
		vec3 source = nebula.rgb + stars;
		vec3 over = max(source - 0.59, vec3(0.0));
		vec3 shoulder = max(0.426 - screen, vec3(0.14));
		vec3 mapped = min(source, vec3(0.59)) + shoulder * (1.0 - exp(-over / shoulder));
		vec3 emission = mix(source, mapped, 0.86 * burst) * (glow_gain * fade * (1.0 - lit));
		COLOR = vec4(screen + emission, 1.0);
	}
}
