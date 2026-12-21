// Four instanced draws. s is a star's permanent address, shared across every morph.
// Each generator returns a 3D position and writes (emissivity, temperature) into k.
uniform sampler2D volume_texture : filter_linear, repeat_disable;
uniform bool volume_active = false;
uniform int layer = 1;
uniform float density_gain = 1.0;
uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec3 cam_pos;
uniform vec3 cam_right;
uniform vec3 cam_up;
uniform vec3 cam_forward;
uniform vec2 center;
uniform float focal = 640.0;
uniform float time = 0.0;
uniform float seed = 1.0;
uniform float form_weights[10];
uniform float morph_energy = 0.0;
uniform int target_form = 1;
uniform bool weave = false;
uniform vec3 pulse = vec3(0.0);
uniform float spin = 0.0;
uniform float collapse = 0.0;
uniform float blast_age = 99.0;
uniform float finale = 0.0;
uniform float energy = 0.7;
uniform vec2 pointer = vec2(0.0);
uniform float pointer_strength = 0.0;
uniform float pointer_radius = 180.0;

varying vec3 v_tint;
varying float v_intensity;
varying float v_beacon;
varying float v_streak;

vec3 sf_form_dust(vec3 s, out vec2 k) {
	vec3 dir = sf_rand_dir(s.x, s.y);
	float crease = sin(7.0 * dir.y + 3.0 * dir.x + 4.0 * dir.z);
	float r = 0.45 + 0.91 * sqrt(s.z) + 0.14 * crease;
	float birth = 1.0 - exp(-3.8 * time);
	float ignition = 0.006 + 0.94 * smoothstep(0.12, 0.75, time);
	k = vec2((0.54 + 0.68 * abs(crease)) * ignition, 0.97 - s.z * 0.86);
	return dir * r * birth * vec3(1.0, 0.67, 1.0);
}

vec3 sf_form_galaxy(vec3 s, out vec2 k) {
	float scatter = sf_hash12(s.xy * 42.0) + sf_hash12(s.yz * 83.0) - 1.0;
	float r = 0.070 + pow(s.x, 0.68) * 1.31;
	float angle = sf_arm_angle(r) + floor(s.y * 2.0) * PI;
	float height = (fract(s.y * 2.0) - 0.5) * (0.035 + 0.065 * exp(-r * 4.0));
	// Condense young blue stars and hydrogen clouds around shared birth sites.
	// The gas layer has the same addresses but a larger, softer footprint.
	if (s.z < 0.098) {
		float association = floor(s.x * 76.0);
		float id = seed + association;
		float size = sf_hash11(id + 7.24);
		r = 0.28 + 0.94 * sf_hash11(id + 2.83);
		float phase = sf_arm_angle(r) + mod(association, 2.0) * PI;
		angle = phase + (sf_hash11(id) - 0.59) * 1.19 + (s.y - 0.5) * (0.094 + 0.18 * size);
		float dr = (fract(s.x * 76.0) - 0.5) * (0.021 + size * 0.12);
		r += dr;
		angle += dr * 2.56 / max(r, 0.32);
		float shell = s.z / 0.098;
		vec3 offset = sf_rand_dir(scatter * 0.5 + 0.5, s.z * 151.0);
		float hot = sf_hash11(id + 4.83) > 0.62 ? 0.66 : 0.081;
		k = vec2((0.66 + 1.35 * size) * (0.51 + 0.57 * shell), hot + 0.096 * scatter);
		return vec3(r * cos(angle), 0.014, r * sin(angle)) + offset * (0.008 + 0.026 * shell);
	} else if (s.z < 0.20) {
		angle = s.y * TAU;
		r *= 1.21;
		height = scatter * 0.16;
		k = vec2(0.21 + 0.14 * s.x, 0.07 + 0.36 * s.x);
	} else if (s.z > 0.916) {
		vec3 bulge = sf_rand_dir(s.x, s.y) * (0.009 + pow((s.z - 0.916) / 0.084, 1.46) * 0.35);
		k = vec2(0.19 + 0.23 * smoothstep(0.0, 0.10, length(bulge)), 0.79 + 0.20 * s.y);
		return bulge * vec3(1.0, 0.46, 1.0);
	} else {
		float feather = smoothstep(0.69, 0.74, s.z);
		angle += scatter * (0.69 + 0.30 * r) - 0.60 * feather;
		angle += 0.115 * sin(21.0 * r + 4.7 * floor(s.y * 2.0) + seed);
		r += (sf_hash12(s.zy * 120.0) - 0.5) * 0.085;
		vec2 arm = vec2(cos(angle), sin(angle)) * r;
		vec3 medium = sf_dust_lanes(arm, r, seed);
		float knots = smoothstep(0.31, 0.67, medium.x * 0.64 + medium.y * 0.36);
		float edge = 1.0 - smoothstep(0.82, 1.36, r + medium.x * 0.12);
		float tint = 0.03 + 0.24 * s.y + 0.27 * feather + 0.23 * knots;
		k = vec2((0.51 + knots * 1.39) * (0.60 + 0.40 * edge), mix(0.92, tint, smoothstep(0.20, 0.51, r)));
		k.x *= medium.z * smoothstep(0.075, 0.32, r);
	}
	k.x *= 1.0 - smoothstep(1.06, 1.64, r);
	return vec3(cos(angle) * r, height, sin(angle) * r);
}

// Two open lobes of a stellar wind. Ripples are a function of direction so the folds
// remain attached to the shell as the camera moves through it.
vec3 sf_form_nebula(vec3 s, out vec2 k) {
	float t = s.x * 2.0 - 1.0;
	float a = s.y * TAU;
	float lobe = abs(t);
	vec2 wave = vec2(cos(a), sin(a));
	float fold = sf_fbm(wave * 2.6 + vec2(t * 1.7, seed + t * 3.0));
	float rim = sf_lobe_radius(wave, t, seed, time);
	float r = rim * (0.84 + 0.34 * fold) * (1.0 - 0.41 * pow(s.z, 4.0));
	float lip = smoothstep(0.75, 0.94, lobe);
	k = vec2((0.22 + 0.70 * fold + lip * 0.55) * (1.0 - s.z * 0.49), 0.09 + smoothstep(0.13, 0.98, lobe + (fold - 0.5) * 0.67) * 0.87);
	return vec3(wave.x * r + 0.17 * sin(t * 3.7), t * (0.76 + (fold - 0.5) * 0.33), wave.y * r);
}

vec3 sf_form_helix(vec3 s, out vec2 k) {
	float u = s.x;
	float strand = floor(s.y * 2.0);
	float bridge = step(0.70, s.z);
	float pair = (floor(s.x * 33.0) + 0.5) / 33.0;
	u = mix(u, pair, bridge);
	float axis = u * 2.0 - 1.0;
	float a = axis * 6.8 + strand * PI;
	float width = s.z < 0.50 ? 0.018 : 0.078;
	float radius = 0.235 + (fract(s.y * 2.0) - 0.5) * width;
	float spark = sf_gauss((s.x - pair) * 400.0);
	k = vec2(0.60 + 0.52 * spark, mix(0.045, 0.85, strand));
	if (bridge > 0.0) {
		radius *= fract(s.y * 2.0);
		k = vec2(0.22 + 0.45 * smoothstep(0.14, 0.21, radius), mix(0.34, k.y, radius * 4.0));
	}
	return vec3(cos(a) * radius, axis * 1.08, sin(a) * radius);
}

// The disk is also the destination of every collapse. Orbit phase is periodic in
// spin, and each radius has its own bounded density waves and inward drift.
vec3 sf_form_singularity(vec3 s, out vec2 k) {
	float r = 0.235 + pow(s.x, 1.42) * 1.02;
	float a = s.y * TAU + 3.5 * r + 0.20 * sin(32.0 * r + time * 1.1);
	float wave = sin(63.0 * r + a * 3.0 - time * 1.6);
	float height = (s.z - 0.5) * (0.022 + 0.065 * r * r);
	k = vec2((0.51 + 0.21 * wave) * (1.0 - smoothstep(0.65, 1.26, r)), 0.94 - 0.78 * smoothstep(0.42, 1.02, r));
	if (s.z > 0.955) {
		float h = 0.19 + s.x * 1.28;
		height = h * sign(s.z - 0.9775);
		a += h * 14.0 - time * 1.26;
		r = (0.012 + 0.051 * h * h) * sf_hash12(s.xy * 79.0);
		float surge = 0.67 + 0.33 * cos(h * 24.0 - time * 3.47);
		k = vec2(0.36 * surge * (1.0 - smoothstep(0.36, 1.43, h)), 0.06 + 0.26 * h);
	}
	return vec3(cos(a) * r, height, sin(a) * r);
}

vec3 sf_form_knot(vec3 s, out vec2 k) {
	float t = s.x * TAU;
	// The trefoil's tangent and normal give a continuous frame even at crossings.
	vec2 spine = vec2(sin(t) + 2.0 * sin(2.0 * t), cos(t) - 2.0 * cos(2.0 * t));
	vec2 normal = normalize(vec2(sin(t) - 4.0 * sin(2.0 * t), cos(t) + 4.0 * cos(2.0 * t)));
	float twist = 7.0 * t + floor(s.y * 7.0) * TAU / 7.0 - time * 0.47;
	float filament = cos(twist) * 0.063 + (s.z - 0.5) * 0.013;
	vec2 p = spine * 0.268 + normal * filament;
	float altitude = 0.29 * sin(3.0 * t) + 0.053 * sin(twist);
	float flare = pow(0.5 + 0.5 * cos(t * 3.0 - time * 1.16), 6.0);
	k = vec2(0.55 + flare * 0.57 + altitude * 0.78, 0.29 + 0.25 * sin(t * 3.0) + 0.39 * flare);
	return vec3(p.x, altitude, p.y);
}

vec3 sf_form_lattice(vec3 s, out vec2 k) {
	// Four equatorial, four upper and four lower edges per octahedron.
	float side = floor(s.y * 4.0);
	float edge = floor(s.z * 3.0);
	float angle = side * PI * 0.5;
	vec3 a = vec3(cos(angle), 0.0, sin(angle));
	vec3 b = edge < 1.0 ? vec3(-a.z, 0.0, a.x) : vec3(0.0, edge < 2.0 ? 1.0 : -1.0, 0.0);
	bool inner = fract(s.y * 4.0) < 0.21;
	float along = s.x;
	float tip = pow(abs(2.0 * along - 1.0), 12.0);
	float runner = sf_gauss((along - fract(time * 0.24 + side * 0.38 + edge * 0.31)) * 27.0);
	vec3 p = mix(a, b, along);
	if (inner) {
		p = sf_rot_y(p * 0.48, 0.75 - time * 0.34);
	}
	float rail = (floor(fract(s.z * 3.0) * 3.0) - 1.0) * (1.0 - tip);
	p += normalize(cross(a, b)) * rail * 0.027;
	k = vec2(0.56 + 0.52 * tip + 0.46 * runner, inner ? 0.83 : 0.04 + 0.35 * along + 0.47 * runner);
	return p * 0.85;
}

float sf_penumbra(vec3 p, vec4 body) {
	vec3 radial = normalize(body.xyz);
	vec3 ray = p - body.xyz;
	float distance_out = dot(ray, radial);
	float footprint = length(ray - radial * distance_out);
	float penumbra = 0.008 + max(0.0, distance_out) * 0.22;
	float shade = 1.0 - smoothstep(body.w - penumbra, body.w + penumbra, footprint);
	return 1.0 - shade * 0.91 * smoothstep(0.0, 0.06, distance_out);
}

vec3 sf_form_ring(vec3 s, out vec2 k) {
	float band = floor(s.z * 3.0);
	float inner = band < 1.0 ? 0.354 : (band < 2.0 ? 0.619 : 0.885);
	float width = band < 1.0 ? 0.169 : (band < 2.0 ? 0.189 : 0.292);
	float r = inner + width * s.x;
	float a = s.y * TAU + band * spin;
	float groove = 0.58 + 0.42 * cos(s.x * 46.0 + 1.5 * sin(22.0 * s.x));
	float rim = sf_gauss((s.x - 0.94) * 55.0);
	float h = (fract(s.z * 3.0) - 0.5) * 0.019;
	k = vec2(0.29 + 0.50 * groove + rim * 0.82, 0.96 - band * 0.40 - 0.14 * s.x);
	vec4 inner_body = sf_planet(true, time);
	vec4 outer_body = sf_planet(false, time);
	if (s.z > 0.971) {
		// Each planet sweeps a crescent of fine dust into its wake.
		bool first = s.z > 0.984;
		vec4 body = first ? inner_body : outer_body;
		float tail = 0.06 + 0.66 * s.x;
		vec3 dust = sf_rand_dir(s.y, fract(s.z * 272.0)) * body.w * (0.22 + 0.53 * s.x);
		k = vec2(0.81 * (1.0 - s.x), first ? 0.12 : 0.86);
		return sf_rot_y(body.xyz + dust, -tail);
	}
	vec3 p = vec3(cos(a) * r, h, sin(a) * r);
	k.x *= sf_penumbra(p, inner_body) * sf_penumbra(p, outer_body);
	return p;
}

// The lengths of the G arc, bar, A legs, crossbar and I set their sample shares.
// Uniform arc length avoids the bright gaps caused by retessellating each stroke.
vec2 sf_gai_stroke(vec3 s) {
	vec2 p;
	float u = s.x;
	if (s.y < 0.452) {
		if (s.y < 0.353) {
			float a = 0.62 + u * 5.21;
			p = vec2(cos(a), sin(a)) * 0.389;
		} else if (s.y < 0.387) {
			p = mix(vec2(0.35, -0.171), vec2(0.385, 0.0), u);
		} else {
			p = vec2(mix(0.04, 0.385, u), 0.0);
		}
		p.x -= 0.54;
	} else if (s.y < 0.852) {
		p = s.y < 0.784 ? mix(vec2(s.y < 0.618 ? -0.35 : 0.35, -0.39), vec2(0.0, 0.39), u)
			: vec2(mix(-0.211, 0.211, u), -0.10);
		p.x += 0.30;
	} else {
		p = vec2(0.91, mix(-0.39, 0.39, u));
	}
	return p;
}

vec3 sf_gai_point(vec3 s, float scale, out vec2 k) {
	vec2 p = sf_gai_stroke(s);
	float phase = p.x * 3.0 - p.y * 2.0 - time * 0.84;
	float glint = pow(0.5 + 0.5 * cos(phase), 9.0);
	float w = 0.024 + 0.020 * glint;
	vec3 jitter = sf_rand_dir(fract(s.z * 26.5), sf_hash12(s.xy * 64.0)) * w;
	k = vec2(0.65 + 0.51 * glint, 0.05 + 0.42 * s.y + 0.48 * glint);
	return (vec3(p, sin(phase) * 0.025) + jitter) * scale;
}

vec3 sf_form_logo(vec3 s, out vec2 k) {
	if (s.z > 0.77) {
		k = vec2(0.19, 0.08 + s.x * 0.56);
		return sf_rand_dir(s.x, s.y) * vec3(1.5, 0.83, 0.72) * (0.54 + fract(s.z * 14.0) * 0.57);
	}
	return sf_gai_point(s, 1.0, k);
}

vec3 sf_form_emblem(vec3 s, out vec2 k) {
	if (s.z < 0.46) {
		return sf_gai_point(s, 0.58, k);
	}
	float a = TAU * s.x;
	bool outer = s.z > 0.73;
	float r = (outer ? 0.82 : 0.70) + (s.y - 0.5) * (outer ? 0.007 : 0.017);
	float flare = pow(0.5 + 0.5 * cos(a * 2.0 + time * (outer ? 0.42 : -0.65)), 11.0);
	float tick = smoothstep(0.92, 0.98, cos(a * 72.0));
	if (outer && s.z > 0.88) {
		r -= 0.05 * tick * fract(s.z * 8.0);
	}
	k = vec2(0.41 + 0.53 * flare + tick * 0.18, outer ? 0.86 : 0.12 + flare * 0.33);
	return vec3(cos(a) * r, sin(a) * r, 0.028 * sin(a * 3.0 + time * 0.62));
}

// During a direct morph, each star leaves the old form at its own time.
// Scale the outgoing weights together so their relative distribution survives.
float sf_share(int slot, vec2 shares) {
	return slot == target_form ? shares.x : form_weights[slot] * shares.y;
}

vec3 sf_shape(vec3 s, vec2 shares, out vec2 light) {
	vec3 p = vec3(0.0);
	light = vec2(0.0);
	vec2 k;
	float weight;
	if (form_weights[0] > 0.0) {
		weight = sf_share(0, shares);
		p += sf_form_dust(s, k) * weight;
		light += k * weight;
	}
	if (form_weights[1] > 0.0) {
		weight = sf_share(1, shares);
		p += sf_form_galaxy(s, k) * weight;
		light += k * weight;
	}
	if (form_weights[2] > 0.0) {
		weight = sf_share(2, shares);
		p += sf_form_nebula(s, k) * weight;
		light += k * weight;
	}
	if (form_weights[3] > 0.0) {
		weight = sf_share(3, shares);
		p += sf_form_helix(s, k) * weight;
		light += k * weight;
	}
	if (form_weights[4] > 0.0) {
		weight = sf_share(4, shares);
		p += sf_form_singularity(s, k) * weight;
		light += k * weight;
	}
	if (form_weights[5] > 0.0) {
		weight = sf_share(5, shares);
		p += sf_form_knot(s, k) * weight;
		light += k * weight;
	}
	if (form_weights[6] > 0.0) {
		weight = sf_share(6, shares);
		p += sf_form_lattice(s, k) * weight;
		light += k * weight;
	}
	if (form_weights[7] > 0.0) {
		weight = sf_share(7, shares);
		p += sf_form_ring(s, k) * weight;
		light += k * weight;
	}
	// Only rotate the orbital contribution. Applying a fractional rotation to the
	// blended point would jump when spin wraps and shear the wordmark in a morph.
	float signboard = max(form_weights[8], form_weights[9]);
	p = sf_rot_y(p, spin);
	vec3 mark = vec3(0.0);
	if (form_weights[8] > 0.0) {
		weight = sf_share(8, shares);
		mark += sf_form_logo(s, k) * weight;
		light += k * weight;
	}
	if (form_weights[9] > 0.0) {
		weight = sf_share(9, shares);
		mark += sf_form_emblem(s, k) * weight;
		light += k * weight;
	}
	p += sf_rot_y(mark, 0.075 * sin(time * 0.53 + seed));
	p.y += sin(time * 0.65) * 0.008 * (1.0 - signboard);
	return p;
}

float sf_weave_delay(float index, float lane, float jitter) {
	return 0.55 * (0.79 * index + 0.13 * jitter + 0.016 * lane);
}

// Staggered streams arc out of the old figure and land in the new one.
// The offset and its first derivative vanish at both ends of each flight.
vec3 sf_weave(vec3 p, float phase, float lane) {
	float lift = sin(PI * phase);
	float heading = lane * 2.40 + phase * 2.62;
	vec3 arc = vec3(cos(heading), sin(lane + phase * 3.8) * 0.74, sin(heading));
	return p + (0.46 + 0.047 * lane) * lift * lift * arc;
}

// Move each orbit through the disk at a different time. A tangential approach
// preserves angular momentum even where the source and destination lie opposite.
vec3 sf_infall(vec3 source, vec3 disk, float lag, float depth, out float fraction) {
	float u = smoothstep(0.025 + 0.28 * lag, 0.78 + 0.20 * lag, depth);
	float orbit = length(source.xz);
	float angle = (1.12 + 1.81 / (0.43 + orbit)) * u;
	vec3 arriving = sf_rot_y(source, angle);
	arriving.y *= 1.0 - 0.92 * u;
	arriving.xz *= 1.0 - 0.69 * u;
	float join = smoothstep(0.34, 1.0, u);
	fraction = u;
	return mix(arriving, sf_rot_y(disk, -2.7 * (1.0 - u)), join);
}

// Concentric ejecta leave on ballistic arcs. On the return, a staggered turn
// around the orbital axis draws the next form from the inside out.
vec3 sf_flight(vec3 destination, vec3 away, float speed, float lag, float age, out float flying) {
	float opening = smoothstep(0.039, 0.225, age);
	float returning = smoothstep(0.91 + lag * 0.7, 2.53 + 0.86 * lag, age);
	float radius = 0.114 + speed * (1.0 - exp(-age * 2.0));
	vec3 point = away * radius;
	point = sf_rot_y(point, returning * (1.58 + 0.79 * lag));
	point.y *= 1.0 - 0.57 * returning;
	float lift = sin(PI * returning);
	vec3 forming = sf_rot_y(destination, -1.89 * (1.0 - returning));
	forming *= 1.0 + 0.11 * lift;
	flying = opening * (1.0 - returning);
	return destination * (1.0 - smoothstep(0.0, 0.166, age)) + mix(point, forming, returning) * opening;
}

// Sample positions at both ends of a short shutter interval. The projected
// difference follows the flow across the screen, including its return journey.
vec3 sf_motion(vec3 p, vec3 s, vec3 randoms, inout vec2 light, out vec3 past) {
	float lag = 0.56 * s.x + 0.44 * randoms.z;
	float age = blast_age;
	past = p;
	if (collapse > 0.001 || age < 0.32) {
		vec2 disk_light;
		vec3 disk = sf_rot_y(sf_form_singularity(s, disk_light), spin);
		float amount = age < 0.32 ? 1.0 : collapse;
		float previous = max(0.0, 1.0 - (1.0 - amount) * 1.09);
		float transit;
		past = sf_infall(p, disk, lag, previous, transit);
		p = sf_infall(p, disk, lag, amount, transit);
		light = mix(light, disk_light, transit);
		light.x += 0.46 * sin(PI * transit);
	}
	if (age < 3.44) {
		vec3 away = sf_rand_dir(randoms.x, randoms.y);
		float crest = 0.5 + 0.5 * sin(13.4 * away.y + 7.2 * away.x + 3.0 * away.z + seed);
		float speed = (0.63 + 1.52 * pow(s.z, 0.58)) * (0.86 + 0.28 * crest);
		float flying;
		past = sf_flight(past, away, speed, lag, max(0.0, age - 0.044), flying);
		p = sf_flight(p, away, speed, lag, age, flying);
		float heat = 0.05 + 0.82 * s.z + 0.08 * crest;
		light = mix(light, vec2(0.50 + 0.88 * crest, heat), flying);
	}
	past *= 1.0 - finale;
	return p * (1.0 - finale);
}

vec2 sf_vortex(vec2 screen, out float push) {
	vec2 d = (screen - pointer) / max(pointer_radius, 1.0);
	push = pointer_strength * exp(-dot(d, d) * 1.6);
	return screen + (d * 0.35 + vec2(-d.y, d.x) * 0.65) * push * pointer_radius;
}

#include "res://agent/views/visuals/stellar_field/sf_trails.gdshaderinc"

void vertex() {
	if (layer == 4) {
		vec3 trail_color;
		float trail_power;
		float head;
		VERTEX = sf_trail_vertex(float(INSTANCE_ID), UV, trail_color, trail_power, head);
		v_tint = trail_color;
		v_intensity = trail_power;
		v_streak = 0.0;
		v_beacon = head;
	} else {
		// Split the instance number before hashing so even the last 4K stars have
		// independent random coordinates on a single-precision GPU.
		float id = float(INSTANCE_ID);
		vec2 key = vec2(mod(id, 256.0), floor(id / 256.0)) + vec2(seed, float(layer) * 34.83);
		vec3 s = vec3(sf_hash12(key), sf_hash12(key + 7.77), sf_hash12(key + 19.56));
		vec3 randoms = vec3(sf_hash12(key + 56.7), sf_hash12(key + 12.34), sf_hash12(key + 91.4));
		float magnitude = sf_hash12(key + 109.22);
		float scale = min(resolution.x, resolution.y) / 810.0;
		vec2 velocity = vec2(0.0);
		float beacon = 0.0;
		float size_px;
		vec2 screen;
		float power;
		float temp;
		float heat = 0.0;
		float perspective = 1.0;
		float focus = 1.0;

		if (layer == 3) {
			// Recycle outside the visible rectangle. The near layer never drifts empty.
			vec2 drift = vec2(time * (0.003 + s.z * 0.006), 0.024 * sin(time * 0.23 + randoms.x * TAU));
			vec2 parallax = cam_forward.xy * (0.075 + 0.08 * s.z);
			screen = (fract(s.xy + drift + parallax) * 1.36 - 0.18) * resolution;
			size_px = (1.7 + 13.2 * pow(randoms.y, 3.4)) * scale;
			temp = 0.10 + 0.86 * randoms.x;
			power = (0.012 + 0.052 * magnitude) * (1.0 - 0.70 * randoms.y);
		} else {
			vec2 light;
			float progress = form_weights[target_form];
			vec2 shares = vec2(progress, 1.0);
			float lane = floor(s.z * 6.0);
			float lag = sf_weave_delay(s.x, lane, randoms.z);
			if (weave) {
				shares.x = smoothstep(lag, lag + 0.45, progress);
				shares.y = (1.0 - shares.x) / max(0.0001, 1.0 - progress);
			}
			vec3 p = sf_shape(s, shares, light);
			vec3 offset = sf_rand_dir(randoms.x, randoms.z);
			float grain = 0.0025 + 0.018 * pow(randoms.y, 4.0);
			if (layer == 2) {
				grain += 0.018 + 0.043 * randoms.z;
			}
			float scatter = weave ? 0.046 * randoms.y : 0.044 + 0.13 * randoms.y;
			p += offset * (grain + morph_energy * scatter);
			vec3 past;
			p = sf_motion(p, s, randoms, light, past);
			if (weave) {
				float previous = smoothstep(lag, lag + 0.45, progress - 0.031);
				past = sf_weave(past, previous, lane);
				p = sf_weave(p, shares.x, lane);
				// No residual flash when this path rejoins the stationary star.
				float leading = sf_gauss((shares.x - 0.81) * 8.0) * (1.0 - smoothstep(0.82, 1.0, shares.x));
				light.x += 0.65 * leading;
				light.y = mix(light.y, 0.90, 0.68 * leading);
			}

			vec3 d = p - cam_pos;
			float depth = max(dot(d, cam_forward), 0.25);
			perspective = length(cam_pos) / depth;
			float atten = focal / depth;
			screen = center + vec2(dot(d, cam_right), -dot(d, cam_up)) * atten;
			if (layer == 1 && magnitude > 0.75) {
				vec3 prior = past - cam_pos;
				float previous_depth = max(dot(prior, cam_forward), 0.25);
				vec2 start = center + vec2(dot(prior, cam_right), -dot(prior, cam_up)) * (focal / previous_depth);
				velocity = (screen - start) * smoothstep(0.75, 0.95, magnitude) * (0.33 + 0.49 * randoms.z);
			}
			float depth_light = mix(0.42, 1.12, smoothstep(0.72, 1.26, perspective));
			// The disk is thin in world Y. Foreground stars pierce the dust, while
			// distant ones look through most of the integrated column of gas.
			if (volume_active) {
				float column = sf_volume_sample(volume_texture, screen / resolution).a;
				float behind = 1.0 - smoothstep(-0.55, 0.48, perspective - 1.0);
				behind = mix(behind, 1.0 - smoothstep(-0.055, 0.056, p.y), form_weights[1]);
				depth_light *= 1.0 - column * (0.16 + 0.81 * behind);
			}
			float twinkle = 0.89 + 0.11 * sin(time * (0.72 + s.z) + randoms.y * TAU);
			float crest = sf_gauss((length(p) - pulse.x) * 9.0) * pulse.z;
			temp = clamp(light.y + (randoms.x - 0.5) * 0.22, 0.0, 1.0);
			temp = mix(temp, pulse.y, 0.27 * crest);
			float lum = light.x * depth_light * twinkle * (1.0 + 0.77 * crest);
			if (layer == 2) {
				size_px = (0.030 + 0.047 * randoms.y) * atten;
				power = lum * (0.006 + magnitude * 0.020) * density_gain;
			} else {
				beacon = smoothstep(0.992, 1.0, magnitude) * smoothstep(0.19, 0.90, light.x);
				float bright = magnitude * magnitude * magnitude;
				float blur = smoothstep(0.25, 0.69, abs(perspective - 1.0));
				// Split the extra flux across area and brightness to avoid blown highlights.
				float flux = sqrt(density_gain);
				size_px = (0.43 + 0.67 * bright + 0.48 * beacon) * scale * perspective * sqrt(flux);
				focus = max(size_px, 0.12) / max(size_px, 0.58);
				size_px = max(size_px, 0.58) * (1.0 + blur * 1.25);
				power = lum * (0.055 + 0.51 * bright + beacon * 0.54) * flux * focus * focus / (1.0 + blur * 1.7);
				heat = 0.07 + 0.25 * bright + beacon * 0.18;
			}
		}

		// Continuous vortex with a quiet centre. A particle exactly at the pointer
		// has zero displacement, so crossing the centre cannot flip its direction.
		float push;
		screen = sf_vortex(screen, push);
		heat += 0.32 * push;

		vec2 corner = UV * 2.0 - 1.0;
		float extent = layer == 1 ? 2.75 + 10.0 * beacon : 1.0;
		vec2 quad = corner * size_px * extent;
		float speed = length(velocity);
		float streak = 0.0;
		if (speed > 0.035) {
			vec2 axis = velocity / speed;
			float extent_px = min(speed, scale * (15.0 + 31.0 * pow(randoms.z, 7.0)));
			streak = extent_px / size_px;
			quad.x -= (1.0 - UV.x) * extent_px;
			quad = quad.x * axis + quad.y * vec2(-axis.y, axis.x);
			power /= 1.0 + 0.28 * sqrt(streak);
		}
		VERTEX = screen + quad;
		v_intensity = power * (0.42 + 0.80 * energy) * (1.0 - smoothstep(0.10, 0.94, finale));
		v_tint = sf_star_tint(temp, min(heat, 0.95));
		v_beacon = beacon;
		v_streak = streak;
	}
}

void fragment() {
	vec2 q = UV * 2.0 - 1.0;
	float r2 = dot(q, q);
	float cover;
	vec3 tint = v_tint;
	if (layer == 1) {
		float extent = 2.75 + 10.0 * v_beacon;
		vec2 p = q * extent;
		p.x -= (1.0 - UV.x) * v_streak;
		float d2 = dot(p, p);
		float core = exp(-1.56 * d2);
		cover = core + 0.081 * exp(-0.32 * d2);
		if (v_streak > 0.0) {
			float swept = clamp(-p.x / v_streak, 0.0, 1.0);
			float tail = sf_gauss(p.y * (1.34 + 1.01 * swept)) * (1.0 - swept) * (1.0 - 0.53 * swept);
			cover += tail * smoothstep(0.0, 1.7, -p.x) * 0.74;
			r2 = q.y * q.y;
		}
		if (v_beacon > 0.01) {
			vec2 axes = abs(sf_rotate(p, -0.19));
			float spikes = exp(-min(axes.x, axes.y) * 2.4 - max(axes.x, axes.y) * 0.19);
			cover += v_beacon * (0.52 * spikes + 0.08 * exp(-d2 * 0.055));
		}
#ifndef SF_INK
		tint = mix(tint, vec3(1.0, 0.975, 0.91), core * (0.15 + 0.65 * v_beacon));
#endif
	} else if (layer == 2) {
		cover = exp(-r2 * 5.9);
	} else if (layer == 4) {
		if (v_beacon > 0.5) {
			vec2 axes = abs(sf_rotate(q, -0.19));
			float flare = exp(-min(axes.x, axes.y) * 54.0 - max(axes.x, axes.y) * 2.48);
			cover = exp(-r2 * 172.0) + 0.57 * flare + 0.134 * exp(-r2 * 8.1);
		} else {
			cover = exp(-q.y * q.y * 14.0) + 0.094 * exp(-q.y * q.y * 3.5);
			r2 = q.y * q.y;
		}
	} else {
		cover = exp(-4.0 * r2) + 0.27 * sf_gauss((r2 - 0.67) * 5.3);
	}
	cover *= v_intensity * (1.0 - smoothstep(0.65, 1.0, r2));
#ifdef SF_INK
	COLOR = vec4(tint, min(cover * (layer == 2 ? 1.6 : 1.45), 1.0));
#else
	COLOR = vec4(tint * cover, 1.0);
#endif
}
