shader_type canvas_item;
// Blending is disabled: the pass writes its emission and coverage verbatim, so the empty gas
// around the nebula stays exactly zero instead of keeping the viewport clear colour.
render_mode unshaded, blend_disabled;

// Cat's Eye Nebula, adapted from amycardoso/creative-coding's Nebulae #4 "Shells".
// Each shell is indexed by age. The oldest vanishes as a new one is born, and
// the shared wind follows a closed orbit so the entire gas pass loops.
// RGB stores emission or ink. Alpha stores foreground extinction on dark themes and ink coverage on paper.

const int SHELL_SLOTS = 14;
#include "ShellFrame.gdshaderinc"

uniform sampler3D turbulence : repeat_enable, filter_linear;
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
uniform float flight_seconds = 0.64;
// (uv.x, uv.y, seconds since impact, signed strength). Negative strength enables the return flight.
uniform vec4 spot_shape[8];

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_value(i), hash_value(i + vec2(1.0, 0.0)), f.x),
		mix(hash_value(i + vec2(0.0, 1.0)), hash_value(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Rotate successive octaves so the dust has no visible grid axes.
float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.50;
	for (int index = 0; index < 6; index++) {
		value += amplitude * noise(p);
		p = mat2(vec2(1.62, 1.22), vec2(-1.22, 1.62)) * p + vec2(1.7, 9.2);
		amplitude *= 0.5;
	}
	return value;
}

// Only the coarse displacement depends on each shell. Fine turbulence is shared across ages.
float warp(vec2 p, vec2 drift) {
	vec2 q = vec2(noise(p + drift), noise(p + 5.2 - drift));
	return noise(p * 1.8 + q * 1.3);
}

float bell(float x) {
	return exp(-x * x);
}

// A thin shock front trails a diffuse, one-sided skirt of cooling gas.
float shock(float d, float width) {
	float x = d / width;
	return bell(x) + 0.32 * bell((x + 2.0) * 0.28) + 0.4 * bell((x + 3.2) * 1.6);
}

#include "ExpelledGas.gdshaderinc"
#include "Supernova.gdshaderinc"
#include "SupernovaRemnant.gdshaderinc"
#include "PulsarWind.gdshaderinc"
#include "TidalStreams.gdshaderinc"
#include "Kilonova.gdshaderinc"
#include "EjectaCrossing.gdshaderinc"
#include "Horizon.gdshaderinc"

// Project a hollow ellipsoid in each polar wind. A ray crosses the far wall,
// the evacuated interior, then the near wall. A gradual change of inclination
// moves the two textured surfaces in opposite directions across the sky.
vec3 polar_walls(vec2 p, vec2 orbit, vec2 flow, float dust, float phase_angle) {
	float side = p.x < 0.0 ? -1.0 : 1.0;
	vec2 local = p * side;
	float t = local.x;
	float opening = 0.32 + 0.28 * hash_value(vec2(22.0));
	float width = 0.048 + t * opening + 0.027 * sin(t * 14.0 + orbit.x);
	local.y += 0.067 * sin(8.5 * t + 0.55 * orbit.y) + 0.015 * side;
	vec2 ray = vec2((t - 0.38) / 0.365, local.y / width);
	ray += flow * 0.43 + (dust - 0.5) * 0.088;
	float r2 = dot(ray, ray);
	if (r2 >= 1.32) {
		return vec3(0.0);
	}
	float depth = sqrt(max(0.0, 1.0 - r2) + 0.015) - sqrt(0.015);
	float limb = sqrt(max(0.0, 1.07 - r2)) - sqrt(max(0.0, 0.93 - r2));
	float slant = 0.26 + 0.19 * orbit.y + 0.23 * sin(TAU * fract(precession_phase));
	float near_wall = 0.0;
	float far_wall = 0.0;
	for (int i = 0; i < 2; i++) {
		float z = i == 0 ? -depth : depth;
		vec2 surface = ray + z * vec2(slant, 0.22 * orbit.x);
		float ribs = surface.y + 0.21 * sin(surface.x * 3.2 + z + orbit.y * 0.42);
		float cloud = fbm(vec2(surface.x * 2.1 + side, ribs * 8.0) + flow * 1.3 + 0.12 * orbit);
		float lines = bell((cloud - 0.56) * 19.0) + 0.48 * bell((cloud - 0.41) * 34.0);
		float surge = 0.5 + 0.5 * cos(9.0 * surface.x + cloud * 4.0 - phase_angle);
		float wall = (0.23 + lines) * (0.23 + 0.77 * surge) * smoothstep(0.18, 0.69, cloud);
		if (i == 0) {
			far_wall = wall;
		} else {
			near_wall = wall;
		}
	}
	float fade = smoothstep(0.04, 0.19, t) * (1.0 - smoothstep(0.85, 1.32, r2));
	fade *= (1.0 - smoothstep(0.43, 0.82, t)) * (0.18 + 1.22 * smoothstep(0.31, 0.7, dust + flow.y));
	vec3 back = mix(vec3(0.27, 0.11, 0.62), spark_tint.rgb, dust) * far_wall;
	vec3 front = mix(fog_tint.rgb, vec3(1.0, 0.49, 0.14), smoothstep(0.2, 0.6, t)) * near_wall;
	vec3 border = mix(spark_tint.rgb, shell_hot.rgb, smoothstep(0.16, 0.53, t));
	return fade * (back * (1.0 - 0.65 * near_wall) * 0.53 + front * 0.69
		+ border * (limb * 1.55 + 0.23 * bell((r2 - 1.0) * 48.0)) * (0.25 + near_wall + dust));
}

// Follow a bowed magnetic field line. Along-track distance measures the
// wake behind the moving knot, so even a short tool call has a continuous tail.
vec3 flight(vec2 st, vec2 anchor, float progress, bool returning, float dust) {
	float span = max(length(anchor), 0.001);
	vec2 axis = anchor / span;
	float u = dot(st, axis) / span;
	float v = dot(st, vec2(-axis.y, axis.x));
	float arc = u * (1.0 - u) * span * 0.64;
	float offset = v - arc;
	float head = returning ? 1.0 - progress : progress;
	float behind = (head - u) * (returning ? -1.0 : 1.0);
	float wake = smoothstep(-0.025, 0.02, behind) * exp(-8.2 * max(behind, 0.0));
	float knot = bell(offset / 0.005) * bell(behind * span / 0.012);
	float tail = bell(offset / 0.0021) + 0.36 * bell((offset + 0.012 * (dust - 0.5)) / 0.009);
	float taper = smoothstep(0.0, 0.09, progress) * (1.0 - smoothstep(0.89, 1.0, progress));
	vec3 hue = returning ? vec3(1.0, 0.58, 0.21) : vec3(0.28, 0.86, 1.0);
	return taper * smoothstep(0.01, 0.09, span) * (hue * (wake * tail + knot) + vec3(0.54 * knot));
}

// Resolve distant curved dust sheets in world space even from inside the
// wind. Each intersection moves at its own angular speed during the dolly.
vec3 nursery(vec3 origin, vec3 ray, float eye_z, vec3 offset, float t) {
	vec3 haze = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float layer = float(i);
		float radius = 0.74 - 0.213 * layer;
		float det = radius * radius - dot(origin, origin);
		if (det < 0.0) {
			continue;
		}
		float depth = sqrt(det);
		vec3 point = origin - ray * depth;
		vec3 sky = point / radius;
		sky.yz = rotate(sky.yz, 0.23 * sin(TAU * t + layer));
		vec3 p = sky * (3.8 + 1.65 * layer) + offset + layer * 11.0;
		float n = textureLod(turbulence, p / float(textureSize(turbulence, 0).x), 0.0).r;
		float f = textureLod(turbulence, (p * 2.19 + n * 1.82) / float(textureSize(turbulence, 0).x), 0.0).r;
		float g = textureLod(turbulence, (p * 5.66 + f * 2.5) / float(textureSize(turbulence, 0).x), 0.0).r;
		float k = textureLod(turbulence, (p * 16.4 + g * 2.3) / float(textureSize(turbulence, 0).x), 0.0).r;
		float density = n * 0.44 + f * 0.32 + g * 0.17 + k * 0.07;
		float fold = bell((density - 0.61) * 20.0) + 0.5 * bell((density - 0.56) * 45.0);
		float amount = smoothstep(0.46, 0.79, density) * (0.16 + fold + 0.45 * k);
		vec3 tint = mix(vec3(0.15, 0.28, 0.66), vec3(0.54, 0.15, 0.28), smoothstep(0.23, 0.62, sky.y + 0.31 * f));
		if (i == 1) {
			tint = vec3(0.045, 0.42, 0.56);
		}
		float visibility = smoothstep(0.0, 0.18, depth) * smoothstep(0.06, 0.31, eye_z + depth);
		haze += tint * amount * visibility * (0.36 + 0.13 * layer);
	}
	return haze;
}

// A rotating Kepler-like spiral, tilted to expose its far edge above
// the forming star. Winding increases towards the inner edge.
vec3 natal_disk(vec3 origin, vec3 ray, float eye_z, float t, vec3 offset) {
	float life = pulse_window(t, vec4(0.0, 0.105, 0.206, 0.35));
	if (life <= 0.0) {
		return vec3(0.0);
	}
	vec3 normal = normalize(vec3(0.86, 0.43, -0.34));
	float denom = dot(normal, ray);
	if (abs(denom) < 0.015) {
		return vec3(0.0);
	}
	float z = -dot(normal, origin) / denom;
	vec3 q = origin + ray * z;
	float r = length(q);
	float outer = mix(0.205, 0.072, smoothstep(0.12, 0.35, t));
	if (r > outer || z > eye_z) {
		return vec3(0.0);
	}
	vec3 east = normalize(cross(normal, vec3(0.0, 1.0, 0.0)));
	vec2 plane = vec2(dot(q, east), dot(q, cross(normal, east)));
	vec2 spiral = rotate(plane, 1.9 * log(0.012 + r) + 25.0 * t) / max(0.001, r);
	float a = textureLod(turbulence, (offset + vec3(spiral * 2.4, r * 52.0)) / float(textureSize(turbulence, 0).x), 0.0).r;
	float b = textureLod(turbulence, (offset + vec3(spiral * 7.5, r * 180.0 + a)) / float(textureSize(turbulence, 0).x), 0.0).r;
	float rings = bell((a + b * 0.42 - 0.81) * 9.0);
	float fade = smoothstep(0.006, 0.025, r) * (1.0 - smoothstep(outer * 0.29, outer, r));
	vec3 tint = mix(vec3(1.0, 0.79, 0.35), vec3(0.92, 0.13, 0.023), smoothstep(0.01, 0.108, r));
	return tint * life * fade * (0.15 + 1.17 * rings + b * 0.42) * smoothstep(0.015, 0.22, abs(denom));
}

// Integrate back to front across the equatorial wind. The older thin-shell
// projection lies in the central plane, between the two halves of the volume.
// A tilted dusty torus absorbs the far side and scatters light on its inner rim.
vec4 wind_volume(vec3 eye, vec3 ray, vec3 shells, vec2 view, vec2 orbit, float cycle, vec2 streams, float grain_mask) {
	const int STEPS = 32;
	const float BOUND = 0.57;
	float tilt = inclination(view);
	eye.xz = rotate(eye.xz, tilt);
	ray.xz = rotate(ray.xz, tilt);
	eye.yz = rotate(eye.yz, 0.46 * view.x);
	ray.yz = rotate(ray.yz, 0.46 * view.x);
	// Closest point on the ray to the star, and the visible chord of the
	// volume. Once inside, stop at the camera instead of sampling behind it.
	float eye_z = dot(eye, ray);
	vec3 origin = eye - ray * eye_z;
	float chord2 = BOUND * BOUND - dot(origin, origin);
	if (chord2 <= 0.0) {
		return vec4(shells, 1.0);
	}
	float chord = sqrt(chord2);
	float near_limit = min(chord, eye_z);
	if (near_limit <= -chord) {
		return vec4(shells, 1.0);
	}

	float inside = 1.0 - smoothstep(0.18, 0.63, camera_path.x);
	float cycle_time = stellar_cycle;
	vec3 shade = vec3(0.0);
	float transmission = 1.0;
	vec3 offset = vec3(seed_offset(), seed * 0.13);
	float voxel = 1.0 / float(textureSize(turbulence, 0).x);
	if (inside > 0.0) {
		float vignette = 0.25 + 0.75 * smoothstep(0.04, 0.17, length(origin) / camera_path.x);
		vec3 distant = nursery(origin, ray, eye_z, offset, cycle_time);
		shells = mix(shells, shells * 0.105 + distant * vignette, inside);
		if (near_surface() >= 1.0) {
			return vec4(shells, 1.0);
		}
	}
	shells += natal_disk(origin, ray, eye_z, cycle_time, offset);
	float age = fract(cycle);
	float front = 0.028 + 0.51 * age;
	float life = smoothstep(0.0, 0.09, age) * (1.0 - smoothstep(0.74, 1.0, age));
	// The apparent limb of the expanding ellipsoid is tangent to the
	// sightline. Integrate its thin ionisation skin analytically so even
	// a sub-step shell can cross the denser, coarsely sampled torus.
	vec3 shape = vec3(0.72, 1.12, 1.12);
	vec3 line = ray * shape;
	vec3 base = origin * shape;
	float nearest = -dot(line, base) / dot(line, line);
	vec3 tangent = origin + ray * nearest;
	float radius = length(tangent * shape);
	vec3 local = tangent * 16.0 + offset;
	float wisp = textureLod(turbulence, local * voxel, 0.0).r - 0.5;
	float ripple = textureLod(turbulence, (local * 3.1 + wisp * 2.3) * voxel, 0.0).r - 0.5;
	float d = radius - front + (0.043 * wisp + 0.019 * ripple + 0.025 * streams.y) * smoothstep(0.02, 0.13, front);
	float thickness = 0.0035 + 0.006 * age;
	float arc = shock(d, thickness) + 0.43 * shock(d + 0.023 + wisp * 0.018, thickness * 0.61);
	float skin = life * arc * (0.16 + 1.16 * smoothstep(-0.21, 0.35, wisp + ripple * 0.6));
	skin *= smoothstep(0.0, 0.19, chord) * smoothstep(0.0, 0.11, near_limit);
	vec3 ion = mix(vec3(0.12, 0.79, 1.0), vec3(1.0, 0.41, 0.13), smoothstep(0.13, 0.37, front));
	float jitter = streams.y * 0.52;
	vec3 hot_ion = vec3(1.0, 0.53, 0.19);
	for (int i = 0; i < STEPS; i++) {
		if (i == STEPS / 2) {
			shade += shells * (1.0 + 0.62 * skin);
			shade += ion * skin * grain_mask * 0.58;
		}
		// Split the ray at the tangent plane to avoid a pop as the camera enters.
		float ds = (i < STEPS / 2 ? chord + min(near_limit, 0.0) : max(near_limit, 0.0)) * 2.0 / float(STEPS);
		float z = min(near_limit, 0.0) + (float(i - STEPS / 2) + 0.5 + jitter * 0.18) * ds;
		vec3 q = origin + ray * z;
		float r = length(q);
		float ring = length(q.yz);
		float axis = q.x + 0.036 * sin(q.y * 17.0 + orbit.x) + 0.024 * cos(q.z * 23.0 + orbit.y);
		vec3 uvw = q * 7.5 + offset + vec3(orbit * 0.18, view.y);
		float broad = textureLod(turbulence, uvw * voxel, 0.0).r - 0.5;
		float fine = textureLod(turbulence, (uvw * 2.91 + broad * 1.6) * voxel, 0.0).r - 0.5;
		float detail = textureLod(turbulence, (uvw * 8.1 + fine * 3.4) * voxel, 0.0).r - 0.5;
		float cloud = broad + 0.57 * fine + 0.25 * detail + 0.61 * streams.x;
		float grain = smoothstep(0.01, 0.38, cloud) * (0.4 + 1.6 * bell((fine + detail * 0.46) * 7.0));
		float belt = length(vec2((ring - 0.286 - 0.11 * cloud) * 0.85, axis + 0.067 * cloud));
		float density = bell(belt / 0.054) * (0.055 + 1.9 * grain);
		// Cool dust gathers just outside the ionised inner face. Long slant
		// paths through the near bank cast silhouettes over the far lobes.
		float bank = bell((ring - 0.31 - 0.07 * cloud) / 0.066) * bell((axis + 0.075 * fine) / 0.085);
		float dust = bank * smoothstep(-0.2, 0.23, fine + 0.39 * broad + streams.y);
		float jet_radius = length(q * shape) + 0.079 * cloud;
		float wave = life * bell((jet_radius - front) / (0.014 + age * 0.012));
		float impact = wave * (0.045 + grain) * (1.0 + 3.0 * density);
		float light = bell((ring - 0.215 - 0.082 * cloud) / 0.024);
		vec3 hot = mix(vec3(0.47, 0.055, 0.024), hot_ion, light);
		float edge = 1.0 - smoothstep(0.44, BOUND, r);
		float absorb = density * 13.0 + wave * 1.2 + dust * 12.0;
		vec3 source = hot * density * (0.29 + 9.5 * light) + ion * impact * 2.45;
		float step_light = exp(-absorb * ds * edge);
		if (i >= STEPS / 2) {
			transmission *= step_light;
		}
		// Evaluate emission at the midpoint of each absorbing slice.
		shade = shade * step_light + source * ds * edge * grain_mask * sqrt(step_light);
	}
	// Fade the remote wind out before dropping the volume integration at
	// low altitude. This avoids a one-frame change when the limb goes by.
	return mix(vec4(shade, transmission), vec4(shells, 1.0), near_surface());
}

vec4 ancestral_cloud(vec3 camera, vec3 sight, float aspect, float interior, out float roll, out vec4 tool_flow) {
	// The ancestral, distant lobes occupy a plane through the star. Hide
	// that plane on the outward leg while keeping all foreground gas.
	float facing = smoothstep(0.08, 0.39, -sight.z);
	vec2 st = camera.xy + sight.xy * camera.z / max(0.08, -sight.z);
	float angle = TAU * fract(phase);
	vec2 orbit = vec2(cos(angle), sin(angle));
	vec2 drift = 0.105 * orbit;

	// Turn the long axis up on narrow panels. Both poles share the same twisting wind.
	float azimuth = TAU * fract(precession_phase);
	vec2 view = vec2(cos(azimuth), sin(azimuth));
	roll = sky_rotation(aspect, orbit, view);
	// The shock eclipses the older wind. Avoid integrating two volumes
	// through the same pixel during the close passage.
	float visibility = (1.0 - interior) * (1.0 - pulse_window(blast_age, vec4(1.79, 2.43, 5.74, 6.55)));
	tool_flow = vec4(0.0, 0.0, 0.5, 0.5);
	vec4 empty = vec4(0.0, 0.0, 0.0, 1.0);
	if (visibility <= 0.0) {
		return empty;
	}
	vec2 sky = rotate(st, roll);
	vec2 p = sky * vec2(1.0 + 0.14 * view.y, 1.0 - 0.07 * view.y);
	p.y += p.x * (0.065 + 0.15 * hash_value(vec2(16.0))) * sin(8.0 * abs(p.x) + orbit.x * 0.45);
	vec2 flow = vec2(fbm(p * 4.7 + drift), fbm(p * 4.7 + 9.0 - drift)) - 0.5;
	vec2 eddy = p + 0.115 * flow;
	float gas = fbm(eddy * 13.0 + drift);
	float dust = fbm(eddy * 29.0 + flow * 2.4 - drift);
	// Fold a second flow along the first. Thin ridges trace the boundaries of the dust lanes.
	vec2 streams = vec2(gas, dust) - 0.5;
	float fibre = fbm(eddy * 18.0 + streams * 2.3 + drift);
	float strand = bell((fibre - 0.52) * 16.0);
	float grain = 0.47 + 0.73 * strand + 0.45 * smoothstep(0.32, 0.68, fibre);
	float knots = smoothstep(0.24, 0.78, 0.55 * gas + 0.45 * dust);
	vec2 q0 = p + 0.068 * flow + 0.022 * streams;
	vec2 warped = (q0 + 0.016 * orbit) * vec2(0.84, 1.22);
	float radius = length(warped);

	float shell_number = 8.0 + floor(hash_value(vec2(3.0)) * 5.0);
	float spacing = (0.50 + 0.18 * hash_value(vec2(6.0))) / shell_number;
	float precession = 1.5 + hash_value(vec2(4.0)) * 2.0;
	float ripples = 0.0;
	float lace = 0.0;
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
		// Even the largest bend moves the front by at most 10% of its radius.
		// Reject distant shells before evaluating their angular turbulence.
		float width = 0.012 + 0.02 * life;
		float nominal = age * spacing;
		if (abs(distance_to_centre - nominal) > 0.10 * nominal + 4.0 * width) {
			continue;
		}
		vec2 direction = q / max(distance_to_centre, 1e-4);
		float bend = 0.14 + 0.06 * activity;
		float shell_radius = age * spacing * (1.0 + bend * (warp(direction * 1.3 + age * 0.3, vec2(0.0)) - 0.5));
		float birth = smoothstep(0.0, 0.8, age);
		float death = 1.0 - smoothstep(0.7, 1.0, life);
		float front = (distance_to_centre - shell_radius) / width;
		float weight = birth * death * (1.0 - life * 0.45);
		ripples += bell(front) * weight;
		lace += shock(front, 0.19) * weight;
	}

	// The pinched waist opens into two translucent, fluted fans. Sample along
	// wind directions so bright radial strands meet the moving arcs at their tips.
	float pole = abs(q0.x);
	float span = 0.085 + 0.54 * pole;
	float latitude = abs(q0.y) / span;
	float wind = fbm(vec2(pole * 4.0, q0.y / span * 8.0) + drift + flow * 0.9);
	float fan = smoothstep(0.035, 0.22, pole) * (1.0 - smoothstep(0.36, 0.83, pole));
	float veil = fan * bell(latitude * 1.2) * (0.2 + knots) * smoothstep(0.26, 0.72, wind);
	float plume = fan * shock(latitude - 0.81 + 0.16 * (wind - 0.5), 0.034);
	float envelope = exp(-pow(radius / 0.42, 3.0));
	float density = envelope * (0.18 + ripples * 0.57) * (0.2 + knots);
	density = smoothstep(0.12, 0.75, density);
	float rim = lace * (0.08 + 1.65 * knots * knots) * smoothstep(0.10, 0.29, radius);
	vec3 shell_hue = mix(shell_cold.rgb, shell_hot.rgb, smoothstep(0.28, 0.88, knots + 0.15 * lace));
	float streamers = bell((wind - 0.56) * 24.0) * fan * bell(latitude * 1.55);
	float halo = bell((radius - 0.38) / 0.17) * knots * knots;
	vec3 color = shell_hue * density * 0.95 * 0.34;
	color += mix(spark_tint.rgb, core_tint.rgb, dust) * (streamers * knots * 0.26 + halo * strand * 0.27);
	color += shell_hue * (rim * 0.98 + plume * knots * 0.59);
	color += vec3(0.26, 0.17, 0.62) * (veil * 1.08 + ripples * knots * 0.26);

	// A broad backlit veil connects the discrete shells. Ripples on the nearer
	// plane eclipse the receding pole as the view rocks across the equator.
	float cirrus = fbm(p * 6.3 - 0.34 * orbit + flow * 1.18);
	float mist = bell((radius - 0.32) / 0.29) * smoothstep(0.26, 0.77, cirrus);
	color += mix(vec3(0.11, 0.18, 0.55), vec3(0.43, 0.08, 0.22), wind) * mist * (0.19 + 0.39 * knots);
	vec3 lobes = polar_walls(p, orbit, flow, dust, angle);
	float shadow = smoothstep(0.44, 0.71, cirrus + streams.y * 0.27);
	color *= 1.0 - shadow * 0.6;
	color += lobes * (1.0 - shadow * smoothstep(-0.18, 0.18, p.x) * 0.89);

	// Nested oxygen bubbles cut through a darker, dusty equatorial belt.
	vec2 core_pos = q0 + 0.023 * streams + 0.011 * (fibre - 0.5) - 0.009 * orbit;
	core_pos = rotate(core_pos, 0.36 * view.x - 0.12 * orbit.y);
	core_pos.y *= 1.0 - 0.18 * view.y;
	float twist = hash_value(vec2(18.0));
	vec2 eye = rotate(core_pos, -0.31 - 0.62 * twist + 0.065 * orbit.x + 1.55 * radius);
	float cavity = length(eye * vec2(0.65 + 0.18 * twist, 1.55 - 0.38 * twist));
	float inner = length(rotate(core_pos, 0.94 - radius * 2.2) * vec2(0.83, 1.42));
	float bubble = shock(cavity - 0.157 - 0.005 * orbit.y, 0.006);
	float curl = shock(inner - 0.094 + 0.004 * orbit.x, 0.0045);
	float folds = shock(cavity - 0.119 + 0.013 * (wind - 0.5), 0.003);
	float wisps = shock(cavity - 0.198 + 0.023 * (dust - 0.5), 0.004);
	float fog = bell(cavity / 0.185) * (0.13 + 0.66 * knots);
	float belt = bell(eye.x / 0.052) * bell(eye.y / 0.23) * smoothstep(0.3, 0.65, dust);
	color *= (1.0 - 0.76 * bell(cavity / 0.18)) * (1.0 - 0.65 * belt);
	color += fog_tint.rgb * (fog + (0.92 * bubble + 0.42 * folds + 0.36 * wisps) * (0.08 + knots)) * (1.0 - 0.73 * belt);
	color += core_tint.rgb * curl * (0.04 + knots * knots * 1.6);
	color += spark_tint.rgb * (wisps + 0.6 * folds) * dust * 0.55;
	color *= grain;
	// Small, dense condensations catch the light along the shock fronts.
	float clumps = noise(eddy * 172.0 + streams * 3.4 + orbit * 0.22);
	float embers = smoothstep(0.71, 0.96, clumps) * knots;
	color += vec3(1.0, 0.69, 0.34) * embers * (rim + 0.38 * plume + 0.58 * veil);
	color += vec3(0.68, 1.0, 0.95) * embers * (bubble + folds + curl);
	color += spark_tint.rgb * (0.29 * bell(inner / 0.095) + 0.44 * bell(length(st) / 0.027));

	// Vary the balance of hydrogen and oxygen with the stellar seed. Keep
	// white points neutral and preserve the contrast of the dark dust lanes.
	float temperature = hash_value(vec2(27.0)) * 2.0 - 1.0;
	float oxygen = max(0.0, min(color.g, color.b) - color.r);
	float hydrogen = max(0.0, color.r - color.b);
	color.g += 0.32 * temperature * (hydrogen - oxygen);
	color.b += 0.32 * temperature * oxygen;
	color = max(color, vec3(0.0));

	vec3 gas_eye = vec3(rotate(camera.xy, roll), camera.z);
	vec3 gas_ray = -vec3(rotate(sight.xy, roll), sight.z);
	vec4 volume = wind_volume(gas_eye, gas_ray, color * facing, view, orbit, phase, streams * facing, mix(1.0, grain, facing));
	float occluded = (1.0 - smoothstep(0.98, 1.0, length(cross(camera, sight)) / stellar_radii.x)) * step(dot(sight, camera), 0.0);
	volume.rgb *= 1.0 - near_surface() * (0.86 + 0.14 * occluded);
	volume.a = mix(volume.a, 1.0, near_surface());
	tool_flow = mix(tool_flow, vec4(flow, dust, knots), visibility);
	return mix(empty, volume, visibility);
}

void fragment() {
	float aspect = render_size.x / max(render_size.y, 1.0);
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	float field_scale = field_height(aspect);
	vec2 screen = (uv - 0.5) * vec2(aspect, 1.0);
	vec2 screen_pos = screen - camera_path.yz;
	vec3 camera = eye_position();
	vec3 sight = sightline(screen, focal_length(aspect));
	float roll;
	vec4 tool_flow;
	float inner = pulsar_window() * (1.0 - smoothstep(0.038, 0.32, camera_path.x));
	vec4 volume = ancestral_cloud(camera, sight, aspect, inner, roll, tool_flow);
	float t = stellar_cycle;
	// Orient the explosion and the subsequent gas filaments along the
	// parent cloud's long axis, including on tall windows.
	float jitter = fract(52.982 * fract(dot(uv * render_size, vec2(0.06711, 0.005837)))) - 0.5;
	vec3 nova_eye = vec3(rotate(camera.xy, roll - 0.436), camera.z);
	vec3 nova_ray = vec3(rotate(sight.xy, roll - 0.436), sight.z);
	if (inner < 1.0) {
		volume = stellar_debris(nova_eye, nova_ray, volume, jitter);
	}
	if (inner > 0.0 && horizon_path.z < 1.0) {
		volume = mix(volume, pulsar_sky(camera, sight), inner);
	}
	// Expose for the bright outflow, then let the old supernova
	// reappear behind its drifting embers as the ejecta cool.
	volume.rgb *= 1.0 - 0.58 * pulse_window(binary_orbit.x, vec4(-0.3, 1.5, 15.0, 21.0));
	if (horizon_path.z > 0.0) {
		volume = mix(volume, horizon_volume(sight), horizon_path.z);
	}
	if (binary_orbit.x > -24.0 && binary_orbit.x < 3.34) {
		vec4 tails = tidal_streams(camera, sight, jitter);
		volume = vec4(tails.rgb + volume.rgb * tails.a, volume.a * tails.a);
	}
	if (binary_orbit.x > 0.0 && binary_orbit.x < 29.7 && horizon_path.z < 1.0) {
		vec4 debris = kilonova_volume(camera, sight, jitter);
		debris = mix(debris, vec4(0.0, 0.0, 0.0, 1.0), horizon_path.z);
		volume = vec4(debris.rgb + volume.rgb * debris.a, volume.a * debris.a);
	}
	float crossing = pulse_window(horizon_path.x, vec4(1.72, 5.48, 7.43, 10.51));
	if (crossing > 0.0) {
		vec4 curtains = ejecta_crossing(camera, sight, crossing);
		volume = vec4(curtains.rgb + volume.rgb * curtains.a, volume.a * curtains.a);
	}
	float farewell = pulse_window(horizon_path.x, vec4(47.5, 52.5, 55.9, 59.3));
	if (farewell > 0.0) {
		vec4 tide = cooling_tide(camera, sight, farewell);
		volume = vec4(tide.rgb + volume.rgb * tide.a, volume.a * tide.a);
	}
	vec3 color = volume.rgb;
	float outward = pulse_window(blast_age, vec4(4.0, 6.5, 16.0, 22.0));
	if (outward > 0.0) {
		float escape = smoothstep(4.77, 8.18, blast_age);
		color += distant_clouds(sight, vec3(seed_offset(), seed * 0.138)) * (outward * escape);
		vec4 gas_wall = expelled_gas(camera, sight, stellar_radii.y, t);
		// Watch the same skin cool from gold to blue as the camera turns.
		vec3 launch = vec3(1.0, 0.39, 0.086) * dot(gas_wall.rgb, vec3(0.62, 0.91, 0.45));
		gas_wall.rgb = mix(launch, gas_wall.rgb, escape);
		float strength = outward * (0.22 + 0.78 * smoothstep(0.725, 0.766, t)) * (1.0 - 0.88 * smoothstep(0.842, 0.92, t));
		volume.a *= mix(1.0, gas_wall.a, strength);
		color = color * mix(1.0, gas_wall.a, strength) + gas_wall.rgb * strength;
	}
	vec2 flow = tool_flow.xy;
	float dust = tool_flow.z;
	float knots = tool_flow.w;
	float jets = 0.0;
	for (int index = 0; index < spot_count; index++) {
		vec4 spot = spot_shape[index];
		vec2 centre = (vec2(spot.x - 0.5, 0.5 - spot.y) * vec2(aspect, 1.0) - camera_path.yz) * field_scale;
		if (spot.z < 0.0) {
			color += flight(screen_pos * field_scale, centre, 1.0 + spot.z / flight_seconds, false, dust) * abs(spot.w);
			continue;
		}
		float age = spot.z;
		if (spot.w < 0.0 && age < flight_seconds) {
			color += flight(screen_pos * field_scale, centre, age / flight_seconds, true, dust) * abs(spot.w);
		}
		float distance_to_spot = length(screen_pos * field_scale - centre + flow * 0.04 * age);
		jets += shock(distance_to_spot - age * 0.105, 0.006 + 0.007 * age) * exp(-age * 1.35) * abs(spot.w) * (1.0 - smoothstep(2.1, 2.5, age));
	}
	color += mix(fog_tint.rgb, shell_hot.rgb, knots) * jets * (0.2 + knots);
	color = mix(color, color * 0.35 + failure_color.rgb * dot(color, vec3(0.4)) * 1.6, failure_tint);

	float peak = max(color.r, max(color.g, color.b));
	float coverage = 1.0 - exp(-2.4 * peak);
	if (light_mode < 0.5) {
		coverage = 1.0 - volume.a;
	}
	vec3 emission = 1.0 - exp(-color * 1.12);
	if (light_mode > 0.5) {
		emission = color * (0.58 / max(peak, 0.001));
	}
	COLOR = vec4(emission, coverage);
}
