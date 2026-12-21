shader_type canvas_item;
render_mode unshaded, blend_mix;

// The composite replaces the screen, so the VisualEffect fade is applied
// explicitly to both emission and absorption.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D nebula_tex : repeat_disable, filter_linear;
uniform vec2 render_size = vec2(1280.0, 720.0);
uniform float glow_gain : hint_range(0.0, 2.0) = 1.0;
#include "res://agent/views/visuals/pillars/PillarsCamera.gdshaderinc"
// Seconds since the run started drive the twinkle of the star field.
uniform float star_time = 0.0;
uniform float star_seed = 3.0;
uniform float star_strength : hint_range(0.0, 2.0) = 1.0;
// Composition mode only: the authored nebula palette stays identical on every background.
uniform float bright_background : hint_range(0.0, 1.0) = 0.0;

uniform int spot_count;
uniform vec4 spot_shape[8]; // UV centre, cavity radius, energy
// Bright surfaces have no headroom for additive light, while translucent dust needs a sublinear
// response to stay visible on them. These values affect compositing only, never the authored sky.
const float BRIGHT_EMISSION_REDUCTION = 0.012;
const float ABSORPTION_COVERAGE_POWER = 0.65;
const float ABSORPTION_STRENGTH = 0.48;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 435.345) + star_seed * 0.1373);
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// A narrow core, scattering halo and six diffraction spikes in pixel space.
vec3 beacon(vec2 d, vec3 tint, float scale) {
	d /= scale;
	float r = length(d);
	vec2 diagonal = abs(vec2(0.8660254 * d.x + 0.5 * d.y, 0.8660254 * d.x - 0.5 * d.y));
	float axis = min(abs(d.y), min(diagonal.x, diagonal.y));
	float spikes = exp(-axis * 2.0 - r * 0.14);
	float glow = 0.32 * exp(-r * 0.22) + 0.07 * exp(-r * 0.06);
	return tint * (glow + spikes * 0.68) + vec3(1.3 * exp(-r * r * 0.4));
}

vec3 star_layer(vec2 uv, float grid, float density, float pixel_radius, float twinkle_amount, vec3 cool, vec3 warm) {
	vec2 p = uv * render_size * (grid / render_size.y);
	vec2 cell = fract(p) - 0.5;
	vec2 id = floor(p) + vec2(star_seed * 1.37, star_seed * 0.71);
	float gate = hash21(id);
	if (gate > density) {
		return vec3(0.0);
	}
	vec2 offset = vec2(hash21(id + 100.0), hash21(id + 200.0)) - 0.5;
	vec2 delta = (cell - offset * (twinkle_amount > 0.0 ? 0.34 : 0.7)) * (render_size.y / grid);
	float radius = max(0.96, pixel_radius * clamp(render_size.y / 900.0, 0.9, 1.8));
	float r = length(delta) / radius;
	float glow = exp(-r * r * 1.3) + 0.09 * exp(-r * 0.7);
	float twinkle = 1.0;
	if (twinkle_amount > 0.0) {
		// One or two slow cycles per gas loop, with no upward gain: twinkle softly dims a giant
		// instead of flashing an additive white point brighter than its authored value.
		float rate = floor(1.0 + gate / density * 2.0) / loop_seconds;
		twinkle -= twinkle_amount * (0.5 + 0.5 * sin(TAU * (star_time * rate) + gate * 6.28));
	}
	float brightness = (0.4 + 0.6 * gate / density) * twinkle;
	vec3 tint = mix(cool, warm, hash21(id + 300.0));
	if (twinkle_amount > 0.0) {
		float extent = length(delta) * grid / render_size.y;
		float taper = 1.0 - smoothstep(0.15, 0.33, extent);
		return beacon(delta, tint, radius * (0.55 + 0.6 * gate / density)) * brightness * taper;
	}
	// Scale faint-star energy down when a grid cell approaches a single pixel.
	float sampling = smoothstep(1.0, 5.0, render_size.y / grid);
	return tint * glow * brightness * sampling;
}

// Only the sparse giants receive diffraction spikes and a slow twinkle.
vec3 starfield(vec2 uv) {
	vec3 cool = vec3(0.42, 0.71, 1.0);
	vec3 warm = vec3(1.0, 0.71, 0.38);
	vec3 field = vec3(0.0);
	field += star_layer(uv, 150.0, 0.073, 0.8, 0.0, cool, warm) * 0.38;
	field += star_layer(uv, 80.0, 0.05, 0.9, 0.0, cool, warm) * 0.5;
	field += star_layer(uv, 35.0, 0.06, 1.0, 0.0, cool, warm) * 0.8;
	field += star_layer(uv, 11.0, 0.092, 1.15, 0.05, cool, warm) * 1.45;
	return field * star_strength;
}

// Keep the overlay quiet along the edges of text and controls. Measure only
// local contrast, so the same blend mode covers each glyph on both themes.
float detail_mask(vec2 uv, vec2 pixel, vec3 screen) {
	vec2 d = pixel * 1.5;
	vec2 e = vec2(d.x, -d.y);
	vec3 contrast = abs(texture(screen_texture, uv + d).rgb - screen)
		+ abs(texture(screen_texture, uv - d).rgb - screen)
		+ abs(texture(screen_texture, uv + e).rgb - screen)
		+ abs(texture(screen_texture, uv - e).rgb - screen);
	return smoothstep(0.035, 0.52, dot(contrast, vec3(0.3, 0.6, 0.1)));
}

// Filter across the finite diameter of the cluster. A single texel here
// would let a fine dust filament turn the full optical halo on and off.
float source_visibility(vec2 centre) {
	vec2 radius = 0.016 * vec2(1.0 / aspect, 1.0);
	float light = 0.0;
	for (int i = 0; i < 12; i++) {
		float angle = float(i) * 2.399963;
		vec2 tap = radius * vec2(cos(angle), sin(angle)) * sqrt((float(i) + 0.5) / 12.0);
		light += 1.0 - smoothstep(0.54, 0.95, texture(nebula_tex, centre + tap).a);
	}
	return light / 12.0;
}

vec3 cluster(vec2 d) {
	vec3 ice = vec3(0.43, 0.84, 1.0);
	vec3 gold = vec3(1.0, 0.68, 0.36);
	float r = length(d);
	float streak = exp(-abs(d.y) * 290.0 - abs(d.x) * 9.5);
	float aureole = exp(-r * 21.0) * 0.75 + 0.13 * exp(-r * 5.0);
	vec3 light = ice * (aureole * 0.78 + 0.39 * streak);
	light += beacon(d * 1000.0, ice, 3.5) * 1.63;
	light += beacon((d - vec2(0.036, 0.014)) * 1000.0, gold, 1.52);
	light += beacon((d - vec2(-0.067, 0.027)) * 1000.0, ice, 1.64);
	light += beacon((d - vec2(-0.043, -0.058)) * 1000.0, gold, 1.0);
	light += star_layer(d * render_size.y / render_size, 118.0, 0.24, 1.04, 0.0, ice, gold) * exp(-r * 9.0);
	return light;
}

// Sunlit grains occupy two planes in front of the camera. Their blur grows
// toward the lens, with no single-pixel brightness impulses.
vec3 dust_plane(vec2 xy, float grid, float size, float density) {
	vec2 cell = xy * grid;
	vec2 id = floor(cell);
	float gate = hash21(id + 91.3);
	if (gate > density) { return vec3(0.0); }
	vec2 offset = vec2(hash21(id + 24.2), hash21(id - 30.5)) - 0.5;
	vec2 d = fract(cell) - 0.5 - 0.63 * offset;
	float r = length(d) / (size * (0.45 + gate / density));
	float grain = exp(-r * r) + 0.14 * exp(-r * 0.55);
	return mix(vec3(1.0, 0.33, 0.07), vec3(1.0, 0.91, 0.64), hash21(id + 17.4)) * grain;
}

// Integrate forward scatter along the projected path to the source.
// The near part of the path is blocked by silhouetted gas. Thin dust
// produces long spokes by varying the transmission close to the star.
vec3 shafts(vec2 uv, vec2 centre, float dist) {
	vec2 path = uv - centre;
	float sum = 0.0;
	float glow = 0.0;
	for (int i = 0; i < 32; i++) {
		float t = (float(i) + 0.5) / 32.0;
		vec4 medium = texture(nebula_tex, centre + path * (t * t * 0.82 + 0.06));
		sum += smoothstep(0.43, 0.91, medium.a);
		glow += pow(max(0.0, medium.b - 0.21), 2.0);
	}
	float energy = exp(-0.37 * sum - 3.1 * dist);
	return vec3(0.14, 0.48, 1.0) * energy * (0.076 + glow * 0.029);
}

// Scatter light from the hottest banks into nearby shadows. Sample a spiral
// with most taps clustered near the pixel and a sparse outer halo.
vec3 halation(vec2 uv) {
	vec3 accumulated = vec3(0.0);
	for (int i = 0; i < 24; i++) {
		float angle = float(i) * 2.399963;
		float t = (float(i) + 0.5) / 24.0;
		vec2 d = vec2(cos(angle) / aspect, sin(angle)) * (0.003 + 0.052 * t * t);
		vec3 c = texture(nebula_tex, uv + d).rgb;
		accumulated += c * smoothstep(0.50, 0.95, max(c.x, c.z));
	}
	return accumulated / 24.0;
}

// Project the spiralling disk at a shallow inclination. Differential rotation
// winds the inner stream faster than the outer tail. The same expansion clock
// as the gas shell keeps a refreshed star's disk continuous.
vec3 disk_light(vec2 delta, vec4 spot) {
	vec2 d = stellar_frame(delta, spot.xy) / (0.036 + 0.32 * spot.z);
	vec2 plane = d * vec2(1.0, 3.65);
	float r = max(length(plane), 0.0001);
	vec2 direction = plane / r;
	float turn = 7.2 * log(r + 0.14) - 23.0 * spot.z / (r + 0.44);
	float spiral = dot(direction, vec2(cos(turn), sin(turn)));
	float stream = pow(abs(spiral), 6.0);
	float band = exp(-abs(r - 0.86 + 0.125 * spiral) * 6.5);
	float edge = exp(-abs(r - 1.21 - 0.12 * spiral) * 26.0);
	float brightness = (band * (0.39 + stream) + 0.28 * edge) * (1.0 - 0.53 * direction.x);
	vec3 tint = mix(vec3(1.0, 0.21, 0.032), vec3(1.0, 0.90, 0.58), 1.0 - smoothstep(0.28, 1.65, r));
	return tint * brightness;
}

// Ballistic grains move with the shock, outside the much smaller disk.
// Angular sectors use independent radial velocities and keep a soft margin.
vec3 ejecta_grains(vec2 delta, vec4 spot) {
	vec2 p = delta / spot.z;
	float dist = length(p);
	if (dist < 0.55 || dist > 1.9) { return vec3(0.0); }
	float sector = 46.0 * (atan(p.y, p.x) / TAU + 0.5);
	vec2 id = vec2(floor(sector), dot(spot.xy, vec2(19.0, 31.0)));
	float offset = 0.22 + hash21(id) * 0.55;
	vec2 d = vec2((fract(sector) - offset) * 0.14 * dist, dist - 0.84 - 0.96 * hash21(id + 17.0));
	float footprint = max(0.009, FIELD_SCALE / (render_size.y * spot.z));
	d /= vec2(footprint, footprint + 0.021);
	float light = exp(-dot(d, d)) * (0.1 + 1.7 * hash21(id + 27.0));
	return vec3(1.0, 0.67, 0.35) * light;
}

// Camera displacement in the exposure interval. Each sheet of motes is
// stationary in the local volume. A close pass produces a short streak
// along the particle's own projected velocity, never a radial screen filter.
uniform vec3 travel;

vec3 drift(vec3 ray, float focal) {
	float body = smoothstep(-7.0, -2.4, eye_local.z) * (1.0 - smoothstep(1.20, 2.20, eye_local.z));
	if (body == 0.0) { return vec3(0.0); }
	vec3 light = vec3(0.0);
	float u = 0.026;
	for (int i = 0; i < 24; i++) {
		float z = 0.087 * (u - 1.0 / u);
		u *= 1.353;
		float t = z - eye_local.z;
		float scale = 0.076 + abs(z) * 0.81;
		float dist = t / scale;
		if (dist < 0.09 || dist > 2.28) { continue; }
		float cell = scale * 0.091;
		vec2 sample_xy = eye_local.xy + ray.xy * t;
		vec2 q = sample_xy / cell + vec2(15.31, -18.6) * float(i);
		vec2 id = floor(q);
		float gate = hash21(id + 23.6);
		if (gate > 0.162) { continue; }
		vec2 uv = fract(q) - 0.5;
		uv -= (vec2(hash21(id + 7.3), hash21(id + 49.2)) - 0.5) * 0.66;
		float choice = hash21(id - 4.9);
		float near = 1.0 - smoothstep(0.09, 0.75, dist);
		float size = 0.0074 + 0.014 * pow(choice, 4.0);
		float coc = near * near * 0.039;
		float pixel = FIELD_SCALE * t / (render_size.y * focal * cell);
		float footprint = sqrt(size * size + coc * coc + 0.38 * pixel * pixel);
		vec2 velocity = (travel.xy - travel.z * ray.xy) / cell;
		float duration = min(0.108, 0.5 * length(velocity));
		vec2 tangent = velocity / max(0.0000001, length(velocity));
		vec2 d = uv - tangent * clamp(dot(uv, tangent), -duration, duration);
		float radius = length(d) / footprint;
		float flux = size * size / (footprint * (footprint + duration * 0.50));
		float beam = exp(-radius * radius) + 0.16 * exp(-radius * 0.64);
		float falloff = smoothstep(0.09, 0.29, dist) * (1.0 - smoothstep(1.25, 2.28, dist));
		float silver = smoothstep(0.11, 0.71, z + 0.41 * hash21(id - 61.4));
		vec3 tint = mix(vec3(1.0, 0.28, 0.061), vec3(0.13, 0.76, 1.0), silver);
		tint = mix(tint, vec3(1.0, 0.88, 0.65), 0.65 * hash21(id + 83.4));
		float weight = 0.18 + pow(hash21(id + 75.1), 2.0) * 2.02;
		light += tint * falloff * weight * flux * beam;
	}
	return light * body;
}

// Light spilling between the ridges in front of the central star. Sample
// only the already attenuated warm source. The intervening veils determine
// when a shaft appears, its angular width and the position of the glint.
vec3 crepuscular(vec2 uv, Flight view) {
	float fade = smoothstep(-2.1, -1.28, eye_local.z) * (1.0 - smoothstep(-0.38, -0.13, eye_local.z));
	if (fade <= 0.0) { return vec3(0.0); }
	vec2 centre = project_direction(view, -eye_local.xy / -eye_local.z);
	vec2 delta = uv - centre;
	vec2 d = delta * vec2(aspect, 1.0);
	float r = length(d);
	float source = 0.0;
	float light = 0.0;
	float shadows = 0.0;
	for (int i = 0; i < 28; i++) {
		float t = (float(i) + 0.5) / 28.0;
		vec3 c = texture(nebula_tex, centre + delta * (0.018 + 0.93 * t * t)).rgb;
		float hot = smoothstep(0.54, 1.27, c.r + 0.58 * c.g - 0.41 * c.b);
		source += hot * (1.0 - smoothstep(0.08, 0.49, t));
		light += hot;
		shadows += 1.0 - smoothstep(0.02, 0.17, c.r + c.b);
	}
	float aperture = smoothstep(1.2, 7.7, source);
	float falloff = exp(-4.25 * r - 0.076 * shadows);
	float edge = exp(-abs(d.y) * 272.0 - abs(d.x) * 4.71);
	vec3 amber = vec3(1.0, 0.31, 0.067) * min(0.43, light * 0.023) * falloff;
	vec3 flare = vec3(1.0, 0.56, 0.24) * edge * 0.29 * (1.0 - smoothstep(-0.99, -0.46, eye_local.z));
	return fade * aperture * (amber + flare);
}

#include "res://agent/views/visuals/pillars/PillarsPlasmaLight.gdshaderinc"

void fragment() {
	float fade = clamp(COLOR.a, 0.0, 1.0);
	vec2 texel = 1.0 / vec2(textureSize(nebula_tex, 0));
	vec4 nebula = texture(nebula_tex, UV);
	// Gradually restore contrast as the gas buffer drops below display resolution.
	vec3 blur = texture(nebula_tex, UV + texel).rgb + texture(nebula_tex, UV - texel).rgb
		+ texture(nebula_tex, UV + vec2(texel.x, -texel.y)).rgb
		+ texture(nebula_tex, UV + vec2(-texel.x, texel.y)).rgb;
	float sharpen = mix(0.13, 0.53, smoothstep(1.0, 1.7, texel.y * render_size.y));
	nebula.rgb = clamp(nebula.rgb + (nebula.rgb - blur * 0.25) * sharpen, vec3(0.0), vec3(1.0));
	vec3 screen = texture(screen_texture, SCREEN_UV).rgb;
	fade *= 1.0 - 0.84 * detail_mask(SCREEN_UV, SCREEN_PIXEL_SIZE, screen);
	// Distant stars disappear behind dense material.
	Flight view = flight();
	vec2 film = (UV - 0.5) * vec2(aspect, -1.0) * FIELD_SCALE;
	vec3 direction = flight_ray(view, film);
	vec3 stars = vec3(0.0);
	float outside = exterior_visibility();
	if (outside > 0.0) {
		vec2 sky_uv = (view.eye.xy + direction.xy * (1.85 - view.eye.z)) * vec2(1.0 / aspect, -1.0) * 0.326;
		stars = starfield(sky_uv) * (1.0 - smoothstep(0.15, 0.62, clamp(nebula.a, 0.0, 1.0)));
		vec2 centre = project_cluster(view);
		vec2 delta_uv = UV - centre;
		vec2 local = delta_uv * render_size / render_size.y;
		float visible = source_visibility(centre);
		float distance_to_light = length(local);
		float clear = 1.0 - smoothstep(0.58, 0.94, nebula.a);
		stars += cluster(local) * clear * (0.56 + 0.72 * visible);
		stars += shafts(UV, centre, distance_to_light) * (0.28 + 0.72 * clear);

		float flare = 4.0 * visible * (1.0 - visible);
		float streak = exp(-abs(local.y) * 260.0 - abs(local.x) * 4.0);
		float caustic = exp(-abs(distance_to_light - 0.097) * 89.0);
		float limb = smoothstep(0.55, 0.82, nebula.a) * (1.0 - smoothstep(0.82, 1.0, nebula.a));
		stars += flare * vec3(1.0, 0.48, 0.17) * (0.09 * caustic + 0.84 * limb * exp(-distance_to_light * 8.0));
		stars += vec3(0.43, 0.65, 1.0) * visible * (0.31 + 1.45 * flare) * (streak + 0.53 * exp(-distance_to_light * 8.0));
		vec2 ray = direction.xy;
		vec2 near_dust = view.eye.xy + ray * (-1.23 - view.eye.z);
		vec2 mid_dust = view.eye.xy + ray * (-0.77 - view.eye.z);
		vec3 grains = dust_plane(near_dust, 12.0, 0.035, 0.058) * 0.26;
		grains += dust_plane(mid_dust, 34.0, 0.046, 0.10) * 0.52;
		stars += grains * (0.12 + 0.88 * nebula.a) * (1.0 - smoothstep(-1.68, -1.24, view.eye.z));
		stars *= outside;
	}
	stars += crepuscular(UV, view);
	vec3 solar_eye = solar_axes(eye_local / sun_radius);
	float immersed = immersion_at(solar_eye);
	if (immersed < 1.0) {
		stars += drift(direction / max(direction.z, 0.025), view.focal) * (1.0 - immersed);
	}
	if (immersed > 0.0) {
		stars += immersed * embers(solar_eye, solar_axes(direction), view.focal, nebula.rgb);
		stars += radial_light(UV, view, solar_eye);
	}
	stars += halation(UV) * mix(0.17, 0.24, immersed);
	// Young stars are embedded in the dust, in front of the distant sky.
	for (int i = 0; i < spot_count; i++) {
		vec4 spot = spot_shape[i];
		vec2 delta = (UV - spot.xy) * render_size;
		vec2 world = delta * vec2(1.0, -1.0) * FIELD_SCALE / render_size.y;
		if (length(world) < 1.95 * spot.z) {
			stars += (disk_light(world, spot) + ejecta_grains(world, spot)) * spot.w;
		}
		float radius = clamp(render_size.y / 220.0, 1.9, 5.5);
		if (dot(delta, delta) < 10000.0 * radius * radius) {
			vec3 core = beacon(delta, vec3(1.0, 0.65, 0.31), radius);
			core += vec3(1.0, 0.32, 0.12) * exp(-length(delta) / (radius * 6.5)) * 0.46;
			stars += core * spot.w * 1.34;
		}
	}
	// Use one blend mode across each glyph, including antialiased edges.
	float lit = clamp(bright_background, 0.0, 1.0);
	// Thin gas only tints the interface.
	float presence = 0.35 + 0.65 * smoothstep(0.1, 0.65, clamp(nebula.a, 0.0, 1.0));
	// A bright surface has no headroom for additive light. Suppress it more strongly there so it
	// cannot wash the newly darkened dust back towards white; a black surface keeps full emission.
	vec3 emission = (nebula.rgb * presence + stars) * glow_gain;
	// A gentle shoulder compresses the blue star's halo before screen blending.
	vec3 shoulder = max(emission - 0.65, vec3(0.0));
	emission = min(emission, vec3(0.65)) + 0.35 * (1.0 - exp(-shoulder / 0.35));
	// On white, reserve enough headroom for the brightest channel. Compress
	// the highlights first, then apply the same linear fade to both terms.
	float absorption_mask = pow(clamp(nebula.a, 0.0, 1.0), ABSORPTION_COVERAGE_POWER);
	float peak = max(emission.r, max(emission.g, emission.b));
	float chroma = peak - min(emission.r, min(emission.g, emission.b));
	float opacity = min(0.64, 0.045 + absorption_mask * ABSORPTION_STRENGTH + 0.49 * chroma);
	emission = mix(emission, pow(emission, vec3(0.83)) * (1.0 + 0.24 * chroma), lit);
	float absorption = opacity * lit * fade;
	emission *= mix(vec3(1.0) - screen, vec3(opacity * (1.0 - BRIGHT_EMISSION_REDUCTION * lit)), lit) * fade;
	COLOR = vec4(screen * (1.0 - absorption) + emission, 1.0);
}
