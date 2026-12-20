shader_type canvas_item;
render_mode unshaded, blend_mix;

// The lens draws first. Both passes sample the same pre-effect chat pixels.
uniform sampler2D desktop : hint_screen_texture, repeat_disable, filter_linear;
uniform bool draw_packets = false;
uniform vec2 lens_center_px;
uniform vec2 viewport_size;
uniform float ring_radius = 36.0;
uniform float ring_radius_close = 30.0;
uniform float lens_close = 0.0;
uniform float context_usage = 0.0;
uniform float flow_activity = 0.0;
uniform float light_theme = 0.0;
uniform float elapsed = 0.0;
uniform float intake_strength = 1.0;
uniform float lens_scale = 1.0;
uniform float charge = 0.0;
uniform float impact = 0.0;
uniform float discharge = 0.0;
uniform bool output_active = false;
const int WAKE_SAMPLES = 32;
uniform float output_wake[WAKE_SAMPLES];
uniform float spiral_length = 1.0;
uniform float spiral_radius = 1.0;
uniform float spiral_sweep;
uniform float spiral_rotation;
uniform vec4 pulse_color : source_color;
uniform vec4 current_color : source_color;
uniform vec4 glint_color : source_color;
uniform vec4 deep_color : source_color;
uniform vec4 impact_color : source_color;

// Accumulate tinted light locally. The final pass converts to straight alpha so
// untouched chat pixels remain transparent on both dark and light backgrounds.
vec4 radiance(vec3 tint, float energy) {
	return vec4(tint * energy, energy);
}

float glow(float d, float w) {
	float x = d / w;
	return 1.0 / (1.0 + x * x);
}

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

// Each strand bundle bends as a unit. Compressing its cross section near the
// aperture makes suspended grains accelerate into the glass with the current.
vec4 current(vec2 p, float u, float lane, float phase, vec3 tint) {
	float t = elapsed * 0.52 + phase;
	float height = min(viewport_size.y, viewport_size.x * 0.72);
	float sweep = sin(u * 6.7 + t) * 0.065 + sin(u * 10.3 + t * 0.62) * 0.032;
	float spread = smoothstep(0.0, 0.95, u);
	float y = p.y - height * (spread * lane + sweep * smoothstep(0.0, 0.48, u));
	float width = 6.0 + height * (0.037 + 0.018 * sin(8.0 * u + t)) * spread;
	float v = y / width;
	if (abs(v) > 3.5) {
		return vec4(0.0);
	}
	float twist = sin(7.0 * u + t * 1.4 + 0.8 * v);
	float fiber = v * 3.6 + twist * 1.8 + sin(9.0 * u - t + v) * 0.72;
	float d = abs(fract(fiber) - 0.5) * width / 3.6;
	float glint = 0.5 + 0.5 * sin(fiber * 1.9 + 10.0 * u + 3.0 * t);
	float gleam = pow(0.5 + 0.5 * cos(u * 12.0 + t * 3.7 + v * 0.7), 6.0);
	float silk = exp(-v * v * 0.74) * (0.052 + glow(d, 0.78) * (0.078 + 0.17 * glint + 0.19 * gleam));
	float spine = glow(y + width * 0.58 * twist, 0.94) * (0.17 + 0.10 * sin(t + 9.0 * u) + 0.21 * gleam);
	vec2 grid = vec2((p.x - elapsed * (54.0 + phase * 8.0)) / 32.0, v * 2.0);
	vec2 cell = floor(grid);
	vec2 offset = fract(grid) - 0.2 - 0.6 * vec2(hash(cell), hash(cell + 8.2));
	float grain = length(offset * vec2(32.0, width * 0.5));
	float dust = (glow(grain, 0.9) + 0.13 * glow(grain, 2.6)) * exp(-v * v * 0.32) * hash(cell + 3.7);
	tint = mix(tint, vec3(1.0), (1.0 - light_theme) * (0.24 * gleam + 0.28 * dust));
	dust *= smoothstep(0.0, 0.22, u);
	float fade = smoothstep(0.0, 0.19, u) * (1.0 - smoothstep(0.75, 1.02, u));
	fade *= (1.0 - smoothstep(2.6, 3.5, abs(v))) * (1.0 + 0.38 * charge * (1.0 - u));
	return radiance(tint, (silk + spine + dust) * fade * (0.62 + 0.38 * flow_activity));
}

// Sparse drifting pinpoints behind the flow. Use screen-space distances
// for round particles even where the strands are steep or close together.
vec4 stardust(vec2 p, float extent, float energy) {
	vec2 grid = (p - vec2(12.0, -2.4) * elapsed) / 36.0;
	vec2 cell = floor(grid);
	float seed = hash(cell);
	vec2 delta = (fract(grid) - 0.22 - 0.56 * vec2(hash(cell + 3.0), hash(cell + 9.0))) * 36.0;
	float d = length(delta);
	float pulse = 0.5 + 0.5 * cos(elapsed * (1.1 + seed) + 47.0 * seed);
	float star = glow(d, 0.48 + seed * 0.48) * (0.12 + pulse * 0.57);
	float bright = smoothstep(0.85, 1.0, seed) * pulse * pulse;
	star += bright * (0.25 * glow(d, 2.3) + 0.76 * glow(delta.x, 0.42) * glow(delta.y, 3.8)
			+ 0.62 * glow(delta.y, 0.42) * glow(delta.x, 4.7));
	float fade = 1.0 - smoothstep(0.5, 1.0, abs(p.y) / max(extent, 1.0));
	vec3 tint = mix(deep_color.rgb, current_color.rgb, hash(cell + 2.3));
	tint = mix(tint, glint_color.rgb, smoothstep(0.84, 0.96, hash(cell + 13.0)));
	tint = mix(tint, vec3(1.0), (1.0 - light_theme) * (0.18 + 0.5 * bright));
	return radiance(tint, star * energy * fade * (1.0 - smoothstep(6.0, 8.0, d)));
}

// A ribbon turns edge-on at the crests. The near side carries sharp fibers
// and sparks, while the far side loses contrast and shifts toward the deep hue.
vec4 ribbon(vec2 p, float u, float amplitude, float phase, float lane) {
	float depth = 0.5 + 0.5 * cos(phase);
	float swell = 0.81 + 0.18 * cos(u * 5.4 + lane * 2.0 - elapsed * 0.53);
	float y = p.y - sin(phase) * amplitude * swell;
	float width = 4.0 + amplitude * (0.09 + 0.16 * abs(cos(phase + 0.5)));
	// Approximate the screen-space footprint of a projected filament. Near
	// vertical crossings the individual fibers merge into a soft sheet.
	float slope = amplitude * spiral_sweep * cos(phase) * swell / spiral_length;
	float footprint = sqrt(1.0 + slope * slope);
	float v = y / width;
	if (abs(v) > 3.6) {
		return vec4(0.0);
	}
	float run = u * 17.0 - elapsed * 3.4 + lane;
	float twist = sin(phase * 1.7 + v * 0.72 + lane);
	float coord = v * 3.3 + 1.65 * twist + 0.42 * sin(run * 0.52 + v * 2.1);
	float spacing = width / (3.3 * footprint);
	float gap = abs(fract(coord) - 0.5) * spacing;
	float shimmer = 0.5 + 0.5 * sin(run + 2.6 * coord + sin(coord * 1.2));
	float fibers = mix(0.34, glow(gap, 0.75), smoothstep(1.9, 4.0, spacing)) * (0.065 + 0.22 * shimmer);
	float film = exp(-v * v * 0.87) * (0.047 + fibers);
	float ridge = glow(y / footprint, 0.88) * (0.24 + 0.17 * sin(run));
	float edge = glow((y - width * 0.9 * twist) / footprint, 0.76) * (0.16 + 0.10 * cos(run * 0.7));
	// Grains travel in the local coordinates of the ribbon, not screen space.
	vec2 grid = vec2((p.x - elapsed * (86.0 + lane * 9.0)) / 25.0, v * 2.3);
	vec2 cell = floor(grid);
	vec2 offset = fract(grid) - 0.23 - 0.54 * vec2(hash(cell + lane), hash(cell + 7.2));
	float d = length(offset * vec2(25.0, width / 2.3));
	float sparkle = smoothstep(0.34, 1.0, hash(cell + 2.4)) * exp(-v * v * 0.25);
	float dust = (glow(d, 0.99) + 0.16 * glow(d, 2.6)) * sparkle * smoothstep(5.0, 18.0, width);
	vec3 tint = mix(deep_color.rgb, current_color.rgb, smoothstep(0.28, 0.83, depth));
	tint = mix(tint, vec3(1.0), (1.0 - light_theme) * depth * (0.10 + 0.33 * dust));
	float fade = smoothstep(0.0, 0.19, u) * (1.0 - smoothstep(2.7, 3.6, abs(v)));
	float wave = pow(0.5 + 0.5 * cos(run - lane - 0.48 * v), 5.0);
	float energy = (film + ridge + edge + dust) * (0.52 + 0.72 * depth);
	energy *= 1.0 + wave * 0.46 + discharge * 0.45 * (1.0 - smoothstep(0.0, 0.54, u));
	return radiance(tint, energy * fade);
}

vec4 outflow(vec2 p) {
	float u = p.x / spiral_length;
	float sample_pos = clamp(u, 0.0, 1.0) * float(WAKE_SAMPLES - 1);
	int i = min(int(sample_pos), WAKE_SAMPLES - 2);
	float power = mix(output_wake[i], output_wake[i + 1], sample_pos - float(i));
	if (power < 0.001) {
		return vec4(0.0);
	}
	// Match the envelope and angular velocity of output_spiral_position.
	float radius = spiral_radius * smoothstep(0.0, 0.48, u) * (1.0 - smoothstep(0.68, 1.1, u) * 0.55);
	float phase = spiral_sweep * u - spiral_rotation;
	vec4 sum = ribbon(p, u, radius, phase, 0.0);
	sum += ribbon(p, u, radius, phase + TAU / 3.0, 2.0);
	sum += ribbon(p, u, radius, phase + TAU * 2.0 / 3.0, 4.0);
	float jet = glow(p.y, 1.45 + 10.0 * u) * (1.0 - smoothstep(0.0, 0.25, u));
	jet *= smoothstep(0.0, 6.0, p.x);
	sum += radiance(current_color.rgb, jet * (0.48 + 0.72 * discharge));
	sum += stardust(p, 55.0 + 1.64 * radius, 0.86 * smoothstep(0.0, 0.13, u));
	float edge = p.x / max(lens_center_px.x - ring_radius * lens_scale, 1.0);
	return sum * power * (1.0 - smoothstep(0.80, 1.03, edge));
}

// A tilted elliptical stream passes behind the lens on the far side.
vec4 orbit(vec2 p, float radius, float dist, float tilt, float phase, vec3 tint) {
	vec2 axis = vec2(cos(tilt), sin(tilt));
	vec2 q = vec2(dot(p, axis), dot(p, vec2(-axis.y, axis.x)));
	float flatten = 0.29 + 0.045 * sin(elapsed * 0.65 + phase);
	vec2 plane = vec2(q.x, q.y / flatten);
	float r = length(plane);
	float d = (r - radius) * max(r, 0.01) / max(length(vec2(plane.x, plane.y / flatten)), 0.01);
	float front = smoothstep(-6.0, 6.0, q.y);
	float visible = mix(smoothstep(0.88, 1.12, dist) * 0.54, 1.0, front);
	vec2 node = vec2(cos(phase), sin(phase));
	float arc = max(0.0, dot(plane / max(r, 0.01), node));
	float point = length(q - node * vec2(radius, radius * flatten));
	float path = (glow(d, 0.74) + 0.12 * glow(d, 3.5)) * (0.18 + 0.62 * pow(arc, 5.0));
	float dust = pow(0.5 + 0.5 * cos(33.0 * (atan(plane.y, plane.x + 0.0001) - phase)), 9.0);
	path += glow(d - 3.0, 0.84) * dust * (0.08 + 0.35 * arc);
	tint = mix(tint, glint_color.rgb, 0.61 * glow(point, 2.65));
	return radiance(tint, visible * (path + glow(point, 1.55) * 1.6 + glow(point, 5.0) * 0.24));
}

// Project a surface normal onto the front hemisphere. The reflected sky
// and two moving lights curve around the surface without sampling the chat.
vec4 crystal(vec2 uv, float t, vec3 hot) {
	float z = sqrt(max(0.0, 1.0 - dot(uv, uv)));
	vec3 n = vec3(uv, z);
	vec3 ray = reflect(vec3(0.0, 0.0, -1.0), n);
	vec3 key = normalize(vec3(-0.56 + 0.16 * sin(t), -0.72, 0.51));
	float spec = clamp(dot(n, key), 0.0, 1.0);
	float light_strip = ray.y + ray.x * 0.32 + 0.28 * sin(ray.x * 3.1 + t) + 0.42;
	float reflection = glow(light_strip, 0.065) * smoothstep(0.0, 0.55, -uv.y);
	float bounce = glow(ray.y - ray.x * 0.42 - 0.7, 0.14) * smoothstep(0.0, 0.5, uv.y);
	float rim = pow(1.0 - z, 2.0);
	vec3 ice = mix(hot, vec3(1.0), 0.67 * (1.0 - light_theme));
	vec4 surface = radiance(ice, 0.76 * pow(spec, 98.0) + 0.28 * reflection + 0.42 * rim);
	surface += radiance(deep_color.rgb, bounce * 0.45 + 0.16 * pow(spec, 8.0));
	return surface;
}

// Nested arcs wrap the beam around the core, leaving its middle open for text.
vec4 caustic(float a, float r, float radius, float t, vec3 hot) {
	float curl = a * 2.0 - t * 1.7 + r * 0.16;
	float thread = r - radius + 5.6 + 2.6 * sin(curl) + 1.2 * sin(5.0 * a + t);
	float strength = 0.58 + 0.40 * sin(3.0 * a + t - r * 0.08);
	float split = 0.9 + 1.65 * sin(curl * 2.0);
	vec4 sum = radiance(hot, glow(thread, 0.76) * strength + glow(thread, 3.7) * 0.14);
	sum += radiance(deep_color.rgb, glow(thread + split, 0.74) * 0.62);
	return sum;
}

vec4 lens(vec2 p, float r, float radius) {
	float a = atan(p.y, p.x + 0.0001);
	float d = r - radius;
	float t = elapsed * 0.8;
	float breath = 0.5 + 0.5 * sin(t * 1.8);
	vec3 hot = mix(current_color.rgb, impact_color.rgb, impact * 0.75);
	vec3 glass = mix(deep_color.rgb, hot, 0.5 + 0.5 * sin(a * 2.0 - t));
	vec4 sum = radiance(glass, glow(d, 14.0) * (0.16 + 0.07 * breath + 0.12 * impact));
	if (d < 0.0) {
		sum += crystal(p / radius, t, hot);
	}
	sum += caustic(a, r, radius, t, hot);
	float azimuth = 0.5 + 0.5 * sin(2.0 * a + 0.65 * t);
	sum += radiance(hot, glow(d, 0.81) * (0.64 + 0.62 * azimuth) + glow(d, 3.3) * (0.14 + impact * 0.28));
	// The two sides light at different times as a phrase passes through.
	float inlet = length(p + vec2(radius, 0.0));
	float outlet = length(p - vec2(radius, 0.0));
	sum += radiance(deep_color.rgb, charge * (glow(inlet, 3.2) * 0.52 + glow(inlet, 13.0) * 0.26));
	sum += radiance(hot, discharge * (glow(outlet, 3.8) + glow(outlet, 13.0) * 0.42));
	// A diffraction spike brightens briefly at absorption, then retracts.
	float flare = glow(p.y, 0.74) * glow(p.x, 24.0 + 65.0 * impact);
	flare += glow(p.x, 0.74) * glow(p.y, 5.0 + 11.0 * impact) * 0.64;
	float star = glow(r, 2.55) * 1.75 + glow(r, 7.0 + 4.0 * impact) * (0.42 + 0.25 * charge);
	sum += radiance(hot, (flare + star) * (0.48 + 0.22 * breath + 0.62 * impact));
	float eddy = sin(a * 2.0 - t * 2.2 + r * 0.28) * 0.5 + 0.5;
	sum += radiance(glass, glow(d + 15.0, 4.0) * pow(eddy, 3.0) * 0.46);
	// Grain in narrow concentric shells follows the rotating glass.
	vec2 cells = vec2(fract((a - t * 0.34) / TAU) * 88.0, (d - 18.0) / 7.0);
	vec2 cell = floor(cells);
	vec2 grain_offset = vec2(hash(cell + 0.5), hash(cell + 7.9)) - 0.5;
	float particle = length((fract(cells) - 0.5 - grain_offset * 0.55) * vec2(0.0714 * r, 7.0));
	float speck = glow(particle, 0.77) * smoothstep(0.82, 1.0, hash(cell));
	sum += radiance(glass, speck * smoothstep(15.0, 24.0, d) * (1.0 - smoothstep(28.0, 72.0, d)));
	sum += orbit(p, radius * 2.38, r / radius, -0.32 + sin(t * 0.46) * 0.13, t * 1.62, hot) * 1.35;
	sum += orbit(p, radius * 1.85, r / radius, 0.48 + cos(t * 0.32) * 0.15, -t * 1.31, deep_color.rgb) * 1.3;

	// Clockwise usage from twelve o'clock. A separate track keeps the reading
	// independent of orbit speed, highlights and the source color of an impact.
	float turn = fract(a / TAU + 0.25);
	float tick = abs(fract(turn * 60.0 + 0.5) - 0.5);
	float major = step(abs(fract(turn * 12.0 + 0.5) - 0.5), 0.075);
	float ticks = (1.0 - smoothstep(0.01, 0.18, tick)) * (1.0 - smoothstep(0.3, 1.7 + major, abs(d - 14.0)));
	sum += radiance(current_color.rgb, ticks * (0.24 + major * 0.34));
	float fill = 1.0 - smoothstep(context_usage - 0.002, context_usage + 0.002, turn);
	fill = context_usage <= 0.0 ? 0.0 : (context_usage >= 1.0 ? 1.0 : fill);
	float endpoint = context_usage * TAU;
	float tip = length(p - (radius + 9.0) * vec2(sin(endpoint), -cos(endpoint)));
	sum += radiance(pulse_color.rgb, glow(d - 9.0, 0.82) * (0.13 + 0.95 * fill) + glow(tip, 1.85) * 1.55);
	return sum;
}

vec4 river(vec2 p) {
	float r = length(p);
	float closing = smoothstep(0.0, 1.0, lens_close);
	float radius = mix(ring_radius, ring_radius_close, closing);
	float aperture = ring_radius * lens_scale;
	vec4 sum = vec4(0.0);
	if (p.x < 0.0 && intake_strength > 0.0 && viewport_size.x >= 320.0 && viewport_size.y >= 220.0) {
		float u = -p.x / max(lens_center_px.x, 1.0);
		sum += current(p, u, -0.28, 0.0, deep_color.rgb);
		sum += current(p, u, -0.09, 2.1, current_color.rgb);
		sum += current(p, u, 0.12, 3.5, deep_color.rgb);
		sum += current(p, u, 0.29, 5.2, current_color.rgb);
		float span = min(viewport_size.y * 0.48, viewport_size.x * 0.31) * (0.28 + 0.72 * smoothstep(0.0, 0.76, u));
		if (abs(p.y) < span) {
			sum += stardust(p, span, 0.77 * (1.0 - smoothstep(0.82, 1.0, u)));
		}
		sum *= smoothstep(u - 0.24, u + 0.02, intake_strength * 1.3 - 0.26);
	}
	if (output_active && p.x > aperture && abs(p.y) < spiral_radius * 2.0 + 16.0) {
		sum += outflow(p - vec2(aperture, 0.0));
	}
	// Short channels compress many strands into the same pixels.
	float space = smoothstep(380.0, 1040.0, min(viewport_size.x, viewport_size.y * 1.8));
	sum *= mix(0.56, 1.0, space) * mix(1.0, 0.83, light_theme);
	float compression = smoothstep(0.0, 0.60, closing);
	float scale = lens_scale * (1.0 - 0.91 * compression);
	if (r < 160.0 * scale && compression < 1.0) {
		sum += lens(p / scale, r / scale, radius) * (1.0 - smoothstep(120.0, 160.0, r / scale)) * (1.0 - compression * compression);
	}
	if (closing > 0.0) {
		float release = smoothstep(0.30, 1.0, closing);
		float wave = glow(r / lens_scale - 154.0 * release, 1.6 + 1.4 * release) * sin(release * PI);
		float streak = glow(p.x, lens_scale * (28.0 + 135.0 * release)) * glow(p.y, 1.08);
		float flash = glow(r, 4.0 + 13.0 * (1.0 - compression)) * 1.8 + streak * 1.4;
		sum += radiance(current_color.rgb, wave * 0.70 + flash * 1.5 * sin(closing * PI));
		if (release > 0.0 && r < 192.0 * lens_scale) {
			float a = atan(p.y, p.x + 0.0001);
			vec2 sector = vec2(floor(57.0 * (a / TAU + 0.5)), 5.0);
			float reach = (74.0 + 112.0 * hash(sector)) * lens_scale;
			float along = r - reach * release;
			float across = r * sin(57.0 * a) / 57.0;
			float sparks = glow(along, 2.8) * glow(across, 0.48) * sin(release * PI);
			sum += radiance(mix(deep_color.rgb, glint_color.rgb, hash(sector + 7.0)), sparks);
		}
		sum += radiance(deep_color.rgb, glow(r / lens_scale - 104.0 * release, 5.4) * sin(release * PI) * 0.38);
	}
	vec3 tint = sum.rgb / max(sum.a, 0.0001);
	tint = mix(tint, vec3(1.0), smoothstep(0.68, 2.42, sum.a) * (1.0 - light_theme) * 0.86);
	float opacity = mix(sum.a, sum.a / (1.0 + 0.68 * sum.a), light_theme);
	return vec4(tint, clamp(opacity, 0.0, 0.96) * (1.0 - closing));
}

void fragment() {
	vec4 paint = COLOR;
	if (!draw_packets) {
		paint = river(UV * viewport_size - lens_center_px);
		paint.a *= COLOR.a;
	}
	// Leave glyphs and syntax highlights legible underneath moving strokes.
	if (paint.a > 0.001) {
		vec3 base = textureLod(desktop, SCREEN_UV, 0.0).rgb;
		vec3 ink = mix(base, 1.0 - base, light_theme);
		float stroke = smoothstep(0.21, 0.48, max(ink.r, max(ink.g, ink.b)));
		// Protect the spaces inside small characters as well as their edges.
		vec2 step_px = SCREEN_PIXEL_SIZE * 1.5;
		vec3 local = textureLod(desktop, SCREEN_UV + step_px, 0.0).rgb;
		local += textureLod(desktop, SCREEN_UV - step_px, 0.0).rgb;
		step_px.y *= -1.0;
		local += textureLod(desktop, SCREEN_UV + step_px, 0.0).rgb;
		local += textureLod(desktop, SCREEN_UV - step_px, 0.0).rgb;
		float contrast = length(base - local * 0.25);
		paint.a *= 1.0 - max(0.97 * stroke, 0.74 * smoothstep(0.04, 0.32, contrast));
	}
	COLOR = paint;
}
