shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
const int BUBBLE_COUNT = 12;
const int CONTACT_LIMIT = BUBBLE_COUNT + 1; // All neighbours and two walls.
uniform vec4 states[BUBBLE_COUNT]; // seed, drainage, tear progress, error
uniform vec4 pools[BUBBLE_COUNT]; // tilt, seconds since inflation, joining seed and drainage
uniform vec4 joins[BUBBLE_COUNT]; // separation in radii, volume fraction, progress or -1
uniform vec4 motions[BUBBLE_COUNT]; // strain.xy, dry cap angle, wet foot or -1 for tools
uniform vec4 punctures[BUBBLE_COUNT]; // angle, depth, tear limits on the joining axis
uniform vec4 waves[BUBBLE_COUNT * 2]; // cosine and sine coefficients for orders 3..6 per film
uniform vec4 currents[BUBBLE_COUNT]; // transported film axes for the main and incoming lobes
uniform vec4 transports[BUBBLE_COUNT * 2]; // Marangoni velocity.xy, material displacement.zw per lobe
const float WAVE_HEIGHT = 0.014;
uniform vec4 contacts[BUBBLE_COUNT * CONTACT_LIMIT];
uniform vec4 seams[BUBBLE_COUNT * CONTACT_LIMIT]; // common chord coordinate.xy, drainage, reflection strength
uniform vec2 clock; // integrated flow, seconds
uniform bool light_mode;
uniform float extent;
uniform vec4 error_color : source_color;

varying flat vec4 state;
varying vec2 film_uv;
varying vec2 local_uv;
varying flat vec3 film_params; // descent, depth softness, liquid at the foot
varying flat vec4 joining; // axial limits.xy, volume fraction, blend
varying flat vec4 lobes;
varying flat vec4 incoming;
varying flat ivec2 contact_range;
varying flat vec4 cap_and_tear; // dry cap direction.xy, retraction phase.zw
varying flat vec4 puncture;
varying flat vec4 lights; // reflection offset.xy, tool marker.zw
varying flat vec4 axes; // gravity.xy, surface flow.zw
varying flat vec4 transport;
varying flat vec4 incoming_transport;
varying flat vec4 wave_cos;
varying flat vec4 wave_sin;

void vertex() {
	int index = clamp(int(round(COLOR.r * 255.0)), 0, states.length() - 1);
	int start = index * CONTACT_LIMIT;
	contact_range = ivec2(start, start + clamp(int(round(COLOR.g * 255.0)), 0, CONTACT_LIMIT));
	state = states[index];
	axes = vec4(normalize(vec2(pools[index].x, 1.0)), currents[index].xy);
	film_params.x = pools[index].y * 0.16 + 0.42 * state.y;
	vec4 motion = motions[index];
	vec2 s = motion.xy;
	float phase = clock.y * 2.2 + state.x * TAU;
	float distance_blur = clamp(1.0 - round(COLOR.b * 255.0) * 0.5, 0.0, 1.0);
	film_params.y = distance_blur * distance_blur;
	// As the tear opens, release the last deformation instead of snapping flat.
	float clarity = (1.0 - 0.72 * film_params.y) * (1.0 - smoothstep(0.0, 0.5, state.z));
	wave_cos = waves[index * 2] * clarity;
	wave_sin = waves[index * 2 + 1] * clarity;
	transport = transports[index * 2];
	transport.xy *= clarity;
	incoming_transport = vec4(0.0);
	vec4 tear = punctures[index];
	joining = vec4(tear.zw, joins[index].zw);
	film_params.z = motion.w < 0.0 ? state.y : motion.w;
	incoming = vec4(pools[index].zw, currents[index].zw);
	vec2 bounds = vec2(extent);
	lobes = vec4(0.0);
	if (joining.w >= 0.0) {
		incoming_transport = transports[index * 2 + 1];
		incoming_transport.xy *= clarity;
		float t = joining.w;
		float f = joining.z;
		vec2 separation = joins[index].xy * (1.0 - t);
		bounds += abs(separation) * max(f, 1.0 - f);
		vec2 radii = pow(vec2(1.0 - f, f), vec2(1.0 / 3.0));
		lobes = vec4(separation, mix(radii, vec2(1.0), t * t));
	}
	vec2 q = (UV * 2.0 - 1.0) * bounds;
	local_uv = q;
	// Inverse of the rim deformation used for the spray.
	film_uv = (q + mat2(vec2(s.x, s.y), vec2(s.y, -s.x)) * q) / (1.0 - dot(s, s));
	cap_and_tear = vec4(cos(motion.z), sin(motion.z), cos(PI * state.z), sin(PI * state.z));
	puncture = vec4(0.0);
	if (state.z >= 0.0) {
		puncture = vec4(cos(tear.x), sin(tear.x), sqrt(1.0 - tear.y * tear.y), tear.y);
	}
	lights.xy = vec2(0.044 * sin(phase * 0.37), 0.024 * cos(phase * 0.43));
	float angle = pools[index].y * 2.55 + state.x * TAU;
	lights.zw = motion.w < 0.0 ? vec2(cos(angle), sin(angle)) : vec2(0.0);
}

// Spherical harmonics with azimuthal orders m=3..6 and degrees 5, 6, 9, 10.
// (x+i*y)^m fixes the angular nodes. The latitude factor reverses the
// motion just inside the rim. Compute height and its analytic gradient.
vec3 surface_wave(vec2 q, float px) {
	mat2 turn = mat2(q, vec2(-q.y, q.x));
	vec2 p2 = turn * q;
	vec2 p3 = turn * p2;
	vec2 p4 = turn * p3;
	vec2 p5 = turn * p4;
	vec4 re = vec4(p2.x, p3.x, p4.x, p5.x);
	vec4 im = vec4(p2.y, p3.y, p4.y, p5.y);
	vec4 x = wave_cos * re + wave_sin * im;
	vec4 y = wave_sin * re - wave_cos * im;
	// Fade the finer pair before the spacing of the bands falls below a pixel.
	float detail = 1.0 - smoothstep(0.018, 0.04, px);
	x.zw *= detail;
	y.zw *= detail;
	vec4 order = vec4(3.0, 4.0, 5.0, 6.0);
	float zz = max(0.0, 1.0 - dot(q, q));
	// Latitude polynomials in z^2, normalised to 1 on the equator.
	// Orders 3 and 4 have one interior node per hemisphere, 5 and 6 have two.
	vec4 k = vec4(9.0, 11.0, 30.0, 34.0);
	vec4 curve = vec4(0.0, 0.0, 85.0, 323.0 / 3.0);
	vec4 latitude = 1.0 + zz * (curve * zz - k);
	vec4 h = x * q.x + y * q.y;
	vec2 slope = vec2(dot(x, order * latitude), dot(y, order * latitude));
	return vec3(slope + 2.0 * q * dot(h, k - 2.0 * zz * curve), dot(h, latitude));
}

// Project the tension gradient onto the sphere. Broad fingers of returning
// liquid travel through the falling bands. Trace only the film upstream,
// keeping the silhouette, reflections and underlying pixels stationary.
vec3 backtrace(vec2 q, float z, float px, vec4 flow, mat2 to_film, float seed) {
	float resolved = 1.0 - smoothstep(0.018, 0.043, px);
	float envelope = smoothstep(0.12, 0.49, dot(q, q)) * smoothstep(0.04, 0.31, z) * resolved;
	if (envelope <= 0.0) {
		return vec3(q, 0.0);
	}
	float normal_speed = dot(q, flow.xy);
	vec2 tangent = flow.xy - q * normal_speed;
	vec2 p = 4.0 * (to_film * q - flow.zw);
	vec2 phase = 2.0 * p + 1.35 * sin(p.yx + seed) + seed;
	vec2 weights = vec2(0.78, 0.54);
	float f = clamp((dot(sin(phase), weights) + 0.55) / 1.65, 0.0, 1.0);
	float finger = f * f * (3.0 - 2.0 * f);
	// The directional derivative of the finger profile gives a thicker
	// leading edge and a depleted wake without a second texture sample.
	vec2 v = to_film * tangent;
	vec2 slope = 2.0 * v + 1.35 * cos(p.yx + seed) * v.yx;
	float compression = -dot(cos(phase) * weights, slope) * f * (1.0 - f);
	// Project the tangent step back onto the sphere, including its z component.
	float dt = (0.055 + 0.28 * finger) * envelope;
	float speed2 = max(0.0, dot(flow.xy, flow.xy) - normal_speed * normal_speed);
	vec2 origin = (q - tangent * dt) * inversesqrt(1.0 + dt * dt * speed2);
	return vec3(origin, compression * envelope);
}

vec4 interference(vec2 q, float z, float drain, float px, float pool, float noise_seed, float compression, vec2 axis, vec4 flow) {
	float seed = noise_seed * TAU;
	float t = clock.x * 0.55 + seed;
	float descent = film_params.x;
	mat2 to_film = mat2(vec2(axis.x, -axis.y), axis.yx);
	vec3 source = backtrace(q, z, px, flow, to_film, seed);
	float height = dot(source.xy, axes.xy);
	vec2 material_uv = to_film * source.xy;
	vec2 p = vec2(material_uv.x, dot(material_uv, axes.xy) - descent) * vec2(2.8, 3.5) + seed;
	vec2 warp = sin(p.yx + vec2(t, -t) + sin(p * 1.6 + seed));
	p += warp * 0.82;
	float eddy = sin(p.x + sin(p.y * 2.1)) * cos(p.y - t);
	float ripple = sin(3.1 * p.x + 2.4 * p.y + eddy * 3.0);
	float depth = height * 0.5 + 0.5 + 0.066 * eddy + 0.018 * ripple;
	// Thin streaks gather in the folds of the draining film.
	float folds = sin((depth - descent * 0.5) * 28.0 + 2.7 * eddy + warp.y);
	float streaks = smoothstep(-0.12, 1.0, folds) * (1.0 - z * z) * (1.0 - smoothstep(0.015, 0.05, px));
	// Gravity depletes the crown first. The lower film and its meniscus stay wet.
	float thickness = mix(370.0, 48.0, drain) + (420.0 + 160.0 * drain) * depth;
	thickness += 55.0 * warp.x + 26.0 * streaks + 105.0 * pool + 110.0 * compression + 178.0 * source.z;
	thickness *= 1.0 - smoothstep(0.38, 1.0, drain) * (1.0 - smoothstep(0.04, 0.44, depth));
	// An ultrathin patch loses its reflected colour. Existing currents disturb
	// the boundary as the patch spreads from the weak point near the crown.
	float dry = 0.0;
	if (drain > 0.60) {
		float spread = smoothstep(0.60, 0.99, drain);
		float level = dot(q, cap_and_tear.xy) + 0.038 * eddy + 0.014 * ripple;
		dry = spread * smoothstep(0.975 - 0.24 * spread, 1.05 - 0.18 * spread, level);
		thickness = mix(thickness, 7.0, dry);
	}
	float path = 2.0 * max(3.0, thickness) * sqrt(1.33 * 1.33 - 1.0 + z * z);
	vec3 wave = 0.5 - 0.5 * cos(TAU * path / vec3(630.0, 535.0, 455.0));
	vec3 spectral = mix(wave, wave.gbr, 0.1);
	return vec4(spectral + vec3(0.08 * wave.b, 0.06 * wave.r, 0.25 * wave.g), dry);
}

// A curved softbox, a pin light and a slender reflected horizon.
float reflections(vec2 q, float r, float px) {
	vec2 axis = vec2(-0.57, -0.822);
	float facing = dot(q, axis);
	float across = dot(q, vec2(-axis.y, axis.x));
	float arc = abs(r - (0.73 + state.x * 0.085) + 0.05 * across);
	float softbox = (1.0 - smoothstep(0.026, 0.065 + px, arc)) * smoothstep(0.54, 0.71, facing);
	softbox *= 0.54 + 0.46 * smoothstep(0.008, 0.023 + px, abs(across - 0.19));
	float halo = (1.0 - smoothstep(0.0, 0.21, arc)) * smoothstep(0.32, 0.8, facing);
	float pin = 1.0 - smoothstep(0.014, 0.052 + px, length(q - vec2(-0.64, -0.17)));
	float horizon = (1.0 - smoothstep(0.006, 0.026 + px, abs(r - 0.89))) * smoothstep(0.56, 0.89, -facing);
	return softbox * 0.72 + halo * 0.28 + pin * 0.9 + horizon * 0.68;
}

// Take each difference before averaging. On an antialiased stroke one
// neighbour may be brighter and the other darker, cancelling in a mean.
float detail_mask(vec2 uv, vec3 source, vec3 low, vec2 pixel) {
	vec2 offset = pixel * vec2(0.95, 0.45);
	vec3 a = textureLod(screen_texture, uv + offset, 0.0).rgb;
	vec3 b = textureLod(screen_texture, uv - offset, 0.0).rgb;
	vec3 contrast = max(abs(source - low), (abs(a - source) + abs(b - source)) * 0.8);
	// Also protect the far side of a thin stroke. Use derivatives of the
	// existing taps so an antialiased corner cannot fall between them.
	vec3 detail = fwidth(source);
	vec3 edges = max(max(abs(a - source), abs(b - source)), max(detail, 0.67 * max(fwidth(a), fwidth(b))));
	vec3 weights = vec3(0.28, 0.55, 0.17);
	float ink = smoothstep(0.010, 0.033, dot(edges, weights));
	return max(ink, 0.98 * smoothstep(0.012, 0.105, dot(max(contrast, 0.65 * detail), weights)));
}

// Normal-based projection folds the scene back at the rim. Use only coarse
// colour from the current viewport so individual letters cannot be mirrored.
vec3 environment_light(vec2 uv, vec2 pixel, vec2 local, vec2 q, float z, float px) {
	vec2 reflected = 2.0 * q * z;
	// Keep very large films from stretching the last screen row into a solid band.
	vec2 center = uv - local * pixel / px;
	float span = min(2.8 / px, 0.36 / pixel.y);
	vec2 env_uv = center + reflected * span * pixel;
	float lod = clamp(log2(0.27 / px), 4.0, 6.5);
	return textureLod(screen_texture, env_uv, lod).rgb;
}

float wet_edge(vec2 q, float r, float bottom, float pool, float px) {
	// The lip thins as liquid is transferred to the hanging drop.
	float lip = 1.0 - smoothstep(0.0, px + 0.012, abs(r - (0.978 - pool * 0.064)));
	float bead_r = film_params.z * 0.052;
	float drop = length(q - axes.xy * (0.977 - bead_r));
	float bead = 1.0 - smoothstep(bead_r - px, bead_r + px, drop);
	float sparkle = 1.0 - smoothstep(0.0, 0.019 + px, length(q - axes.xy * (0.97 - bead_r) + vec2(0.015)));
	return (0.52 * lip * smoothstep(0.68, 0.98, bottom) + 0.23 * bead + 0.7 * sparkle) * film_params.z;
}

// Smooth union of two moving lobes. Blend their local normals and film colours
// across the liquid bridge as surface tension pulls the boundary to a sphere.
vec4 fusion_surface(vec2 q) {
	vec2 a = (q + lobes.xy * joining.z) / lobes.z;
	vec2 b = (q - lobes.xy * (1.0 - joining.z)) / lobes.w;
	float ra = length(a);
	float rb = length(b);
	float t = joining.w;
	// Start on the existing contact chord before rounding the bridge.
	float width = 1.36 * t * (1.0 - t);
	float blend = clamp(0.5 + 0.5 * (ra - rb) / max(width, 0.0001), 0.0, 1.0);
	float radius = mix(ra, rb, blend) - width * blend * (1.0 - blend);
	return vec4(mix(a, b, blend), max(0.0, radius), blend * (1.0 - t));
}

// A burst interrupted the join. Map both lobes to one continuous sphere
// with a shared outline at z=0 and a single puncture.
vec3 fusion_tear_normal(vec2 local, vec2 q, float z) {
	float span = length(lobes.xy);
	if (span < 0.0001) {
		return vec3(q, z);
	}
	vec2 axis = lobes.xy / span;
	vec2 side = vec2(-axis.y, axis.x);
	float lo = joining.x;
	float hi = joining.y;
	float x = dot(local, axis) + span * joining.z;
	x = clamp(2.0 * (x - lo) / (hi - lo) - 1.0, -1.0, 1.0);
	vec2 yz = vec2(dot(local, side), z);
	yz *= sqrt(max(0.0, 1.0 - x * x) / max(0.000001, dot(yz, yz)));
	return vec3(axis * x + side * yz.x, yz.y);
}

void fragment() {
	vec2 q = film_uv;
	float px = max(length(dFdx(q)), 0.0001);
	// Clip each side against the same pressure boundary in undeformed coordinates.
	// Blend out the free oscillation locally so the films meet without gaps.
	vec2 local = local_uv;
	vec4 basis = vec4(local, dot(local, local), 1.0);
	float gap = 2.0;
	int nearest = 0;
	for (int i = contact_range.x; i < contact_range.y; i++) {
		float distance_to_film = -dot(contacts[i], basis);
		if (distance_to_film < gap) {
			gap = distance_to_film;
			nearest = i;
		}
	}
	float freedom = smoothstep(0.0, 0.23, gap);
	q = mix(local, q, freedom);
	vec3 wave = vec3(0.0);
	bool oscillating = px < 0.064 && dot(wave_cos, wave_cos) + dot(wave_sin, wave_sin) > 0.000001;
	if (oscillating) {
		float resolved = 1.0 - smoothstep(0.029, 0.064, px);
		wave = surface_wave(q, px) * (0.5 * freedom * resolved);
		// Keep the silhouette inside the padded quad even outside the unit disk.
		q *= 1.0 + WAVE_HEIGHT * clamp(wave.z, -1.0, 1.0);
	}
	float r = length(q);
	vec2 outline = q;
	float weight = 0.0;
	if (joining.w >= 0.0) {
		vec4 shape = fusion_surface(q);
		q = shape.xy;
		r = shape.z;
		weight = shape.w;
	}
	float softness = film_params.y;
	float edge = px * (1.0 + 1.4 * softness) + 0.018 * softness;
	float coverage = 1.0 - smoothstep(1.0 - edge, 1.0 + edge * 0.4, r);
	coverage *= smoothstep(-0.65 * px, 0.45 * px, gap);
	float z = sqrt(max(0.0, 1.0 - r * r));
	float tear = 0.0;
	float rear_only = 0.0;
	if (state.z >= 0.0) {
		// Project the same expanding circle on the front and rear hemispheres.
		// On the silhouette z=0, both reach the rim at the CPU release time.
		vec3 surface = joining.w >= 0.0 ? fusion_tear_normal(outline, q, z) : vec3(q, z);
		float along = dot(surface.xy, puncture.xy);
		float across = dot(surface.xy, vec2(-puncture.y, puncture.x));
		float plane = cap_and_tear.z - along * puncture.z;
		// Uneven film thickness lets parts of the rim retract faster. Taper
		// the corrugation to zero at the silhouette and at both poles.
		float fold = sin(14.0 * across + 4.0 * along + state.x * TAU);
		fold += 0.44 * sin(32.0 * across - 5.0 * along + fold);
		plane += fold * surface.z * cap_and_tear.w * cap_and_tear.w * (0.008 + 0.008 * state.y);
		// A rim puncture starts on both faces at once. Let the rear film
		// lag mid-tear, with zero delay at the actual contact and silhouette.
		float separation = puncture.w > 0.0 ? puncture.w : 0.25 * cap_and_tear.w * cap_and_tear.w;
		vec2 boundary = plane + vec2(-surface.z, surface.z) * separation;
		vec2 aa = max(vec2(0.35 * px), 0.68 * fwidth(boundary));
		vec2 intact = smoothstep(-aa, aa, boundary);
		rear_only = max(0.0, intact.y - intact.x);
		float rear = 0.28 + 0.12 * state.y;
		coverage *= mix(intact.x, intact.y, rear);
		// Retracting liquid gathers into a narrow, bright rim.
		float lip = (0.008 + 0.022 * state.z) * cap_and_tear.w;
		vec2 rims = 1.0 - smoothstep(vec2(0.0), aa + lip, abs(boundary));
		tear = max(rims.x, rims.y * 0.86) * (0.81 + 0.17 * fold);
		vec2 ridge = 1.0 - smoothstep(vec2(0.0), aa + 3.5 * lip, abs(boundary));
		wave.z += 0.48 * max(ridge.x * intact.x, ridge.y * rear_only);
		coverage *= 1.0 - smoothstep(0.89, 0.987, state.z);
	}
	// Evaluate screen derivatives on both sides of the rim before discarding.
	vec3 seen = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
	vec3 low = textureLod(screen_texture, SCREEN_UV, 2.6).rgb;
	float ink = detail_mask(SCREEN_UV, seen, low, SCREEN_PIXEL_SIZE);
	if (coverage <= 0.0 || ink >= 1.0) {
		discard;
	}

	float grazing = 1.0 - z;
	float rim = smoothstep(0.935 - edge, 1.0, r);
	float sheen = 0.05 + 0.65 * grazing * grazing + 0.25 * r * r;
	float bottom = dot(q, axes.xy);
	float pool = smoothstep(0.71, 0.98, bottom) * smoothstep(0.84, 0.99, r) * film_params.z;
	// Bend only the film's normal. The UI and its detail mask stay in screen space.
	vec3 normal = vec3(q, z);
	if (oscillating) {
		vec3 slope = vec3(WAVE_HEIGHT * wave.xy, 0.0);
		normal = normalize(normal + slope - normal * dot(normal, slope));
	}
	vec4 optical = interference(q, normal.z, state.y, edge, pool, state.x, wave.z, axes.zw, transport);
	if (weight > 0.0) {
		optical = mix(optical, interference(q, z, incoming.y, edge, pool, incoming.x, 0.0, incoming.zw, incoming_transport), weight);
	}
	vec3 film = optical.rgb;
	coverage *= 1.0 - 0.8 * optical.a * (1.0 - 0.65 * rim) * (1.0 - tear) * (1.0 - state.w);
	film = mix(film, error_color.rgb * (0.8 + 0.6 * film.r), state.w * 0.88);
	// A common light source shifts with screen position as bubbles drift.
	vec2 glint_pos = normal.xy + lights.xy + (SCREEN_UV - 0.5) * vec2(0.22, 0.14);
	float shine = reflections(glint_pos, length(glint_pos), edge);
	vec3 environment = environment_light(SCREEN_UV, SCREEN_PIXEL_SIZE, local, normal.xy, normal.z, px);
	// Let a rear film show through the clear centre, without blurring the UI.
	coverage *= (1.0 - ink) * (0.92 - 0.48 * softness);
	coverage *= 0.48 + 0.52 * smoothstep(0.25, 0.74, r);
	vec3 result;
	if (light_mode) {
		result = seen * (1.0 - (1.0 - film) * sheen * 0.92 - rim * 0.13);
		result = mix(result, film, 0.055 * r * r);
		result *= 1.0 - 0.15 * smoothstep(0.42, 0.95, r) * (1.0 - rim);
	} else {
		result = seen + (1.0 - seen) * (film * sheen + vec3(0.13, 0.16, 0.2) * rim);
	}
	float fresnel = smoothstep(0.42, 0.87, r) * (1.0 - rim * 0.7);
	result += clamp(environment - low, vec3(-0.65), vec3(0.65)) * fresnel * 0.31;
	shine += wet_edge(q, r, bottom, pool, px);
	// A travelling bead of light distinguishes active tools without a separate UI badge.
	vec2 tracer = lights.zw;
	if (dot(tracer, tracer) > 0.5 && state.z < 0.0) {
		float marker = length(q - tracer * 0.91);
		float along = dot(q, vec2(-tracer.y, tracer.x));
		float trail = smoothstep(0.18, 0.91, dot(q, tracer)) * (1.0 - smoothstep(0.0, 0.14, along));
		trail *= 1.0 - smoothstep(0.0, 0.062 + px, abs(r - 0.91));
		vec3 tint = light_mode ? vec3(0.12, 0.48, 0.63) : vec3(0.52, 0.95, 1.0);
		result = mix(result, tint, 0.92 * trail);
		shine += 1.0 - smoothstep(0.035, 0.083 + px, marker);
	}
	// A fine grazing reflection follows the outer contour, separate from the softbox.
	float fringe = 1.0 - smoothstep(0.0, 0.009 + px, abs(r - 0.982));
	float facing = dot(q, vec2(0.81, -0.586));
	shine += fringe * (1.0 - softness) * (0.12 + 0.67 * smoothstep(0.58, 1.0, abs(facing)));
	shine *= (1.0 - 0.38 * softness) * (1.0 - 0.90 * rear_only);
	vec3 flash = mix(vec3(0.96, 0.99, 1.0), error_color.rgb, state.w * 0.6);
	result = mix(result, flash, min(1.0, shine + tear * 0.94));
	// Liquid retreats from the centre into the two menisci. Both neighbours
	// measure along the same chord, even when the dividing film is curved.
	if (gap < 0.14) {
		vec4 seam = seams[nearest];
		float along = abs(dot(local, seam.xy));
		float ends = smoothstep(0.48, 0.96, along);
		float thin = seam.z * (1.0 - ends);
		float gathered = seam.z * ends * (1.0 - smoothstep(1.0, 1.26, along)) * (1.0 - softness);
		float width = 1.28 - 0.49 * thin + 0.24 * gathered;
		float line = 1.0 - smoothstep(0.12 * px, width * px, abs(gap));
		float meniscus = 1.0 - smoothstep(0.0, 0.075 - 0.033 * thin + 0.026 * gathered, abs(gap));
		vec3 reflection = light_mode ? vec3(0.15, 0.36, 0.52) : vec3(0.79, 0.95, 1.0);
		float glint = meniscus * (0.13 + 0.09 * gathered) + line * (0.42 + 0.3 * rim);
		result = mix(result, seen, 0.34 * thin * meniscus);
		result = mix(result, reflection, seam.w * glint * (1.0 - 0.64 * thin));
	}
	COLOR = vec4(result, coverage * COLOR.a);
}
