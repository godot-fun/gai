
// STELLAR FIELD particle layer. Every particle position is computed here: the seeds come from
// INSTANCE_ID, the ten forms are generated procedurally, and the director's uniforms blend
// them, spin them, drag them into the singularity and blow them apart. No per-particle data
// is uploaded or updated from the CPU.
//
// layer 1: universe stars (the forms)
// layer 2: nebula gas (same forms, big soft blobs)
// layer 3: foreground out-of-focus dust motes (parallax against the camera)

uniform int layer = 1;
uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec3 cam_pos = vec3(0.0, 0.5, 2.4);
uniform vec3 cam_right = vec3(1.0, 0.0, 0.0);
uniform vec3 cam_up = vec3(0.0, 1.0, 0.0);
uniform vec3 cam_forward = vec3(0.0, 0.0, -1.0);
uniform vec2 center = vec2(640.0, 360.0);
uniform float focal = 640.0;
uniform float time = 0.0;
uniform float seed = 0.0;
uniform float fade = 1.0;
// One slot per [enum StellarFieldDirector.Form], in enum order: append new forms at the end and
// never reorder. The size is mirrored by StellarFieldDirector.FORM_COUNT.
uniform float form_weights[10];
uniform float morph_energy = 0.0;
uniform float spin = 0.0;
uniform float collapse = 0.0;
uniform float blast = 0.0;
uniform float turbulence = 0.35;
uniform float energy = 0.7;
uniform float exposure = 1.0;
uniform vec2 pointer = vec2(0.0);
uniform float pointer_strength = 0.0;
uniform float pointer_radius = 180.0;

varying vec4 v_color;
// Brightness travels separately from the hue: additive light multiplies it into the colour, ink
// spends it as alpha over a dark palette.
varying float v_intensity;
varying vec2 v_uv;
varying float v_spike;
varying float v_soft;

// ---------------------------------------------------------------- forms

// Blends one form into the cloud. The caller guards on the weight, so a parked form costs one
// compare per vertex and extra forms stay free until the morph brings them in.
void sf_add_form(inout vec3 p, inout float clump_sum, inout float weight_sum, vec3 q, float clump, float weight) {
	p += q * weight;
	clump_sum += clump * weight;
	weight_sum += weight;
}

vec3 sf_form_dust(vec3 s) {
	vec3 dir = sf_rand_dir(s.x, s.y);
	float radius = 0.5 + pow(s.z, 0.55) * 1.25;
	vec3 p = dir * radius;
	p.y *= 0.5;
	float lump = sf_noise3(dir * 2.7 + vec3(seed * 3.0)) - 0.5;
	p += sf_rand_dir(sf_hash11(s.z * 31.0 + seed), sf_hash11(s.x * 57.0 + 4.0 + seed)) * lump * 0.55;
	return p;
}

vec3 sf_form_galaxy(vec3 s, out float clump) {
	float arm = floor(s.y * 2.0);
	float radial = pow(s.x, 0.55);
	// Density wave: the arms trail outward and open as they go.
	float angle = arm * PI + radial * 2.9 + arm * 0.12;
	float scatter = sf_hash11(s.z * 91.7 + seed) - 0.5;
	angle += scatter * mix(0.20, 1.30, radial);
	float radius = radial * 1.30 + (sf_hash11(s.z * 37.3 + 2.0 + seed) - 0.5) * mix(0.05, 0.16, radial);
	float thick = (sf_hash11(s.z * 13.1 + 5.0 + seed) - 0.5) * mix(0.22, 0.08, radial);
	vec3 p = vec3(cos(angle) * radius, thick, sin(angle) * radius);
	// A little of the light fills a smooth exponential disk, so the arms sit in a haze.
	if (s.z < 0.14) {
		float disk_angle = sf_hash11(s.x * 71.0 + seed) * TAU;
		float disk_radius = pow(sf_hash11(s.y * 53.0 + 3.0 + seed), 0.55) * 1.60;
		float disk_thick = (sf_hash11(s.z * 23.0 + seed) - 0.5) * 0.055;
		p = vec3(cos(disk_angle) * disk_radius, disk_thick, sin(disk_angle) * disk_radius);
		clump = 0.10;
		// A dense spherical bulge owns the centre.
	} else if (s.z > 0.92) {
		vec3 dir = sf_rand_dir(sf_hash11(s.x * 7.7 + seed), sf_hash11(s.y * 3.3 + 9.0 + seed));
		p = dir * pow(sf_hash11(s.x * 11.3 + 4.0 + seed), 2.4) * 0.22;
		p.y *= 0.55;
		clump = 1.0;
	} else {
		// Bright knots along the arms.
		clump = clamp(sf_noise3(vec3(cos(angle) * 1.8, sin(angle) * 1.8, radius * 4.6)
			+ vec3(seed * 5.0, seed * 2.0, 0.0)) * 1.8, 0.0, 1.0);
	}
	return p;
}

vec3 sf_form_nebula(vec3 s, out float clump) {
	vec3 dir = sf_rand_dir(s.x, s.y);
	float radius = 0.42 + sf_fbm3(dir * 2.4 + vec3(seed * 1.7)) * 0.78;
	vec3 p = dir * radius;
	p.y *= 0.55;
	clump = sf_fbm3(p * 2.6 + vec3(seed + 5.0));
	return p;
}

vec3 sf_form_helix(vec3 s, out float clump) {
	float strand = floor(s.y * 2.0);
	float axis = (s.z - 0.5) * 2.0;
	float angle = axis * 4.2 + strand * PI;
	float radius = 0.33 + (s.x - 0.5) * 0.05;
	vec3 p = vec3(cos(angle) * radius, axis * 0.82, sin(angle) * radius);
	// Base pairs bridge the two strands.
	if (s.x > 0.9) {
		float bridge = fract(s.z * 7.0);
		float bridge_angle = axis * 4.2 + bridge * PI;
		p = vec3(cos(bridge_angle) * radius, axis * 0.82, sin(bridge_angle) * radius);
	}
	clump = 0.9;
	return p;
}

vec3 sf_form_singularity(vec3 s, out float clump) {
	float radius = mix(0.34, 1.0, pow(s.x, 1.6));
	float angle = s.y * TAU + radius * 2.6;
	float thick = (s.z - 0.5) * 0.018 / max(radius, 0.18);
	vec3 p = vec3(cos(angle) * radius, thick, sin(angle) * radius);
	// Polar jets: a thin share of the disk climbs the spin axis.
	if (s.z > 0.965) {
		float jet = (sf_hash11(s.x * 41.0 + seed) - 0.5) * 2.0;
		float height = pow(abs(jet), 1.6) * 1.5;
		float width = 0.02 + abs(jet) * 0.05;
		p = vec3((s.y - 0.5) * width * 2.0, sign(jet) * height, (s.x - 0.5) * width * 2.0);
	}
	clump = 0.95;
	return p;
}

// KNOT — a trefoil ribbon. The strand loops through itself, so the silhouette reads as topology
// instead of a cloud: the one form with a recognisable outline from every angle.
vec3 sf_form_knot(vec3 s, out float clump) {
	float t = s.x * TAU;
	// (2, 3) torus knot: two laps around the ring while the strand winds three times.
	float ring = 0.60 + 0.26 * cos(3.0 * t);
	float ring_slope = -0.78 * sin(3.0 * t);
	vec3 spine = vec3(ring * cos(2.0 * t), 0.42 * sin(3.0 * t), ring * sin(2.0 * t));
	// Analytic tangent, so the tube has a stable frame and does not pinch at the crossings.
	vec3 tangent = normalize(vec3(
		ring_slope * cos(2.0 * t) - 2.0 * ring * sin(2.0 * t),
		1.26 * cos(3.0 * t),
		ring_slope * sin(2.0 * t) + 2.0 * ring * cos(2.0 * t)));
	vec3 reference = abs(tangent.y) < 0.92 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	vec3 side = normalize(cross(tangent, reference));
	vec3 up = cross(tangent, side);
	// Thin, and thicker where the noise says so: a ribbon, not a pipe, so the crossings read.
	float tube = 0.028 + 0.020 * sf_noise3(vec3(t * 2.3, t * 5.1, seed));
	float arc = s.y * TAU;
	vec3 p = spine + (side * cos(arc) + up * sin(arc)) * tube * (0.35 + 0.65 * sqrt(s.z));
	clump = 0.60 + 0.40 * s.z;
	return p;
}

// LATTICE — a cut crystal. Stars are strung along the edges of an octahedron, with a second,
// smaller shell inside it: the diamond silhouette is unmistakable, and hard edges are the
// opposite of every organic form.
vec3 sf_form_lattice(vec3 s, out float clump) {
	float span = 0.70;
	float shell = s.z < 0.16 ? 0.46 : 1.0;
	// An octahedron has twelve edges, each joining two different axes with either sign.
	float axis_a = min(floor(s.x * 3.0), 2.0);
	float axis_b = mod(axis_a + 1.0 + floor(sf_hash11(s.z * 19.7 + seed) * 2.0), 3.0);
	vec3 corner_a = vec3(0.0);
	vec3 corner_b = vec3(0.0);
	if (axis_a < 0.5) {
		corner_a.x = 1.0;
	} else if (axis_a < 1.5) {
		corner_a.y = 1.0;
	} else {
		corner_a.z = 1.0;
	}
	if (axis_b < 0.5) {
		corner_b.x = 1.0;
	} else if (axis_b < 1.5) {
		corner_b.y = 1.0;
	} else {
		corner_b.z = 1.0;
	}
	corner_a *= (s.y < 0.5 ? -1.0 : 1.0) * span * shell;
	corner_b *= (sf_hash11(s.y * 47.1 + 2.0 + seed) < 0.5 ? -1.0 : 1.0) * span * shell;
	float along = fract(s.x * 7.0 + seed);
	vec3 p = mix(corner_a, corner_b, along);
	// A deterministic offset keeps the edges from looking drawn with a ruler, and the facets read
	// as broken crystal instead of a wireframe.
	p += sf_rand_dir(sf_hash11(s.z * 17.0 + seed), sf_hash11(s.y * 29.0 + 5.0 + seed)) * 0.018;
	// The corners where the edges meet carry the light; the middles stay dim so the cage reads.
	clump = mix(0.38, 1.0, smoothstep(0.72, 1.0, abs(along * 2.0 - 1.0)));
	return p;
}

// RING — a ringed star: a small dense core inside three razor-thin bands with clean lanes between
// them. The only form whose structure is gaps, and the sharpest silhouette in the set.
vec3 sf_form_ring(vec3 s, out float clump) {
	// The star the bands orbit: dense, warm, and small enough to stay a point of light.
	if (s.z < 0.06) {
		vec3 core = sf_rand_dir(s.x, s.y) * pow(s.z / 0.06, 0.55) * 0.11;
		core.y *= 0.92;
		clump = 1.0;
		return core;
	}
	// Three bands, each with air between it and the next: the gaps are the shape.
	float band = floor(sf_hash11(s.z * 61.0 + seed) * 3.0);
	float radius = mix(0.40, 0.53, s.x);
	if (band > 0.5) {
		radius = mix(0.58, 0.68, s.x);
	}
	if (band > 1.5) {
		radius = mix(0.74, 0.92, s.x);
	}
	float angle = s.y * TAU;
	float thin = (fract(s.z * 7.31) - 0.5) * 0.018;
	vec3 p = vec3(cos(angle) * radius, thin, sin(angle) * radius);
	p += sf_rand_dir(sf_hash11(s.x * 13.0 + seed), sf_hash11(s.y * 31.0 + seed)) * 0.008;
	// The inner bands are hot, the outer one is cold dust.
	clump = mix(0.90, 0.30, smoothstep(0.40, 0.92, radius));
	return p;
}

// ---------------------------------------------------------------- GAI letterforms

// One point on one stroke of the GAI letterforms. LOGO (the wordmark) and EMBLEM (the badge) share
// this, so the brand is written down once: letters are 0.84 tall and centred on the origin.
vec2 sf_gai_stroke(float letter, float pick, float along) {
	if (letter < 0.5) {
		if (pick < 0.857) {
			// G: a ring open only on the right, so it does not read as a C, plus the bar into the gap.
			float angle = 0.52 + along * 5.24;
			return vec2(cos(angle), sin(angle)) * 0.40;
		}
		return mix(vec2(0.05, 0.0), vec2(0.40, 0.0), along);
	}
	if (letter < 1.5) {
		if (pick < 0.41) {
			return mix(vec2(-0.36, -0.42), vec2(0.0, 0.42), along);
		}
		if (pick < 0.83) {
			return mix(vec2(0.36, -0.42), vec2(0.0, 0.42), along);
		}
		return mix(vec2(-0.19, -0.12), vec2(0.19, -0.12), along);
	}
	return mix(vec2(0.0, -0.42), vec2(0.0, 0.42), along);
}

// Which letter a star belongs to. The shares follow the stroke lengths (G 2.27, A 2.21, I 0.84), so
// the single stroke of the I is not three times as dense as the A beside it.
float sf_gai_letter(float pick) {
	if (pick > 0.843) {
		return 2.0;
	}
	return pick > 0.427 ? 1.0 : 0.0;
}

// One star of the mark: the stroke it sits on, the stroke's weight, and the letter's place in the
// line (G at -0.52, A at 0.28, I at 0.90 before the scale). [param scale] makes the same letters a
// wordmark at 1.0 or a badge at 0.58.
vec3 sf_gai_point(vec3 s, float scale) {
	float letter = sf_gai_letter(s.x);
	float pick = fract(s.z * 4.7 + seed * 0.19);
	float along = fract(s.y * 3.7 + seed * 0.31);
	vec2 local = sf_gai_stroke(letter, pick, along);
	// Stroke weight: a disc of jitter, so the line has body without a second uniform.
	local += sf_rand_dir(sf_hash11(s.z * 71.0 + seed), sf_hash11(s.y * 23.0 + 4.0 + seed)).xy * 0.034;
	float center_x = letter < 0.5 ? -0.52 : (letter < 1.5 ? 0.28 : 0.90);
	float depth = (sf_hash11(s.x * 31.0 + seed) - 0.5) * 0.09;
	return vec3(local.x + center_x, local.y, depth) * scale;
}

// LOGO — the GAI wordmark. The letters stand in a plane that faces the camera, so the name reads as
// a signboard in space instead of as another cloud. A tenth of the stars are the haze behind it,
// which is what keeps the letters floating rather than pasted on.
vec3 sf_form_logo(vec3 s, out float clump) {
	if (s.y > 0.88) {
		// Haze: a wide, soft field behind the mark, dim enough to stay out of the letters' way.
		clump = 0.12;
		return vec3((s.x - 0.5) * 2.6, (s.z - 0.5) * 1.7, (fract(s.x * 7.7 + seed) - 0.5) * 0.8);
	}
	clump = 0.95;
	return sf_gai_point(s, 1.0);
}

// EMBLEM — the app icon. The same wordmark at 58% inside two thin orbital rings, so the name reads
// as a badge floating in space: the form to land on when the app wants to sign the frame.
vec3 sf_form_emblem(vec3 s, out float clump) {
	if (s.y > 0.88) {
		// Halo behind the badge, dimmer than the wordmark's so the rings stay crisp.
		clump = 0.10;
		return vec3((s.x - 0.5) * 2.1, (s.z - 0.5) * 2.1, (fract(s.x * 5.3 + seed) - 0.5) * 0.6);
	}
	if (s.y > 0.58) {
		// Two thin rings. The inner one is warm like the letters, the outer one is the thin accent
		// line an icon frame needs.
		bool inner = sf_hash11(s.z * 13.0 + seed) < 0.5;
		float radius = (inner ? 0.70 : 0.82) + (fract(s.z * 5.3 + seed) - 0.5) * 0.006;
		float angle = s.x * TAU + radius * 4.0;
		clump = inner ? 0.88 : 0.48;
		return vec3(cos(angle) * radius, sin(angle) * radius, (fract(s.y * 7.7 + seed) - 0.5) * 0.08);
	}
	clump = 0.90;
	return sf_gai_point(s, 0.58);
}

// ---------------------------------------------------------------- vertex

void vertex() {
	float id = floor(float(INSTANCE_ID) + 1.0);
	float r0 = sf_hash11(id * 0.731 + seed * 13.13);
	float r1 = sf_hash11(id * 1.913 + seed * 7.71 + 3.1);
	float r2 = sf_hash11(id * 3.377 + seed * 2.31 + 8.4);
	float r3 = sf_hash11(id * 5.117 + seed * 5.13 + 1.9);
	float r4 = sf_hash11(id * 7.733 + seed * 9.37 + 6.2);
	vec3 s = vec3(r0, r1, r2);

	float clump = 0.7;
	vec3 p = vec3(0.0);
	if (layer == 3) {
		// Foreground dust lives next to the lens and drifts very slowly.
		float depth = 1.10 + r0 * 2.10;
		float drift = time * 0.05;
		p = cam_pos + cam_forward * depth
			+ cam_right * ((r1 - 0.5) * 2.4 + drift)
			+ cam_up * ((r2 - 0.5) * 1.6 + sin(time * 0.21 + r3 * 9.0) * 0.05);
		clump = 0.5 + r3 * 0.5;
	} else {
		float weight_sum = 0.0;
		float c = 0.0;
		if (form_weights[0] > 0.002) {
			sf_add_form(p, c, weight_sum, sf_form_dust(s), 0.62, form_weights[0]);
		}
		if (form_weights[1] > 0.002) {
			float k = 0.0;
			vec3 q = sf_form_galaxy(s, k);
			sf_add_form(p, c, weight_sum, q, k, form_weights[1]);
		}
		if (form_weights[2] > 0.002) {
			float k = 0.0;
			vec3 q = sf_form_nebula(s, k);
			sf_add_form(p, c, weight_sum, q, k, form_weights[2]);
		}
		if (form_weights[3] > 0.002) {
			float k = 0.0;
			vec3 q = sf_form_helix(s, k);
			sf_add_form(p, c, weight_sum, q, k, form_weights[3]);
		}
		if (form_weights[4] > 0.002) {
			float k = 0.0;
			vec3 q = sf_form_singularity(s, k);
			sf_add_form(p, c, weight_sum, q, k, form_weights[4]);
		}
		if (form_weights[5] > 0.002) {
			float k = 0.0;
			vec3 q = sf_form_knot(s, k);
			sf_add_form(p, c, weight_sum, q, k, form_weights[5]);
		}
		if (form_weights[6] > 0.002) {
			float k = 0.0;
			vec3 q = sf_form_lattice(s, k);
			sf_add_form(p, c, weight_sum, q, k, form_weights[6]);
		}
		if (form_weights[7] > 0.002) {
			float k = 0.0;
			vec3 q = sf_form_ring(s, k);
			sf_add_form(p, c, weight_sum, q, k, form_weights[7]);
		}
		if (form_weights[8] > 0.002) {
			float k = 0.0;
			vec3 q = sf_form_logo(s, k);
			sf_add_form(p, c, weight_sum, q, k, form_weights[8]);
		}
		if (form_weights[9] > 0.002) {
			float k = 0.0;
			vec3 q = sf_form_emblem(s, k);
			sf_add_form(p, c, weight_sum, q, k, form_weights[9]);
		}
		clump = c / max(weight_sum, 0.001);

		// Differential rotation: the inner orbits run laps around the rim. The two brand forms are
		// signboards, though: the full rotation would turn the letters edge-on within seconds, so
		// they sway on the spot instead and only join the spin as the morph hands the cloud on.
		float radius = length(p.xz);
		float signboard = clamp(max(form_weights[8], form_weights[9]), 0.0, 1.0);
		p = sf_rot_y(p, spin * (0.45 + 0.95 / (0.35 + radius)) * (1.0 - signboard));
		if (signboard > 0.002) {
			p = sf_rot_y(p, sin(time * 0.5 + seed) * 0.15 * signboard);
		}

		// Structure: a static per-particle offset so the cloud has grain, not noise.
		p += sf_rand_dir(r3, r4) * turbulence * 0.075;

		// A morph smears the cloud before it settles into the next form.
		if (morph_energy > 0.002) {
			p += sf_rand_dir(r4, r1) * morph_energy * (0.10 + 0.55 * r2);
		}
	}

	// Collapse: matter spirals in, flattens into a disk and shears with radius.
	float c = clamp(collapse, 0.0, 1.0);
	if (c > 0.002) {
		float radius = length(p.xz);
		p.xz *= mix(1.0, 0.32, c);
		p.y *= mix(1.0, 0.26, c);
		p = sf_rot_y(p, c * c * 9.0 / (0.45 + radius));
	}

	// Detonation: a radial impulse that decays back into the form targets.
	if (blast > 0.002) {
		vec3 away = normalize(p + vec3(0.0001, 0.0001, 0.0001));
		p += away * blast * (0.30 + 1.35 * r4);
	}

	vec3 d = p - cam_pos;
	vec3 view = vec3(dot(d, cam_right), dot(d, cam_up), dot(d, cam_forward));
	float depth = max(view.z, 0.05);
	float atten = focal / depth;
	vec2 screen = center + vec2(view.x, -view.y) * atten;

	// Pointer: the reticle pushes matter aside and swirls it.
	if (pointer_strength > 0.002) {
		vec2 away = screen - pointer;
		float distance2 = max(length(away), 0.001);
		float falloff = exp(-(distance2 * distance2) / (pointer_radius * pointer_radius));
		vec2 push = away / distance2;
		screen += (push * 0.7 + vec2(-push.y, push.x) * 0.5) * falloff * pointer_strength * pointer_radius * 0.85;
	}

	// Brightness: many faint stars, a few brilliant ones, plus the arm clumps.
	float lum = mix(0.011, 0.28, pow(r3, 3.0)) * mix(0.28, 2.0, clump);
	float heat = c * 0.85 + blast * 0.5;
	float size_world = 0.0030 + pow(r4, 2.6) * 0.0060;
	float soft = 0.0;
	float spike = 0.0;
	vec3 tint = sf_star_tint(r4, heat);

	if (layer == 2) {
		// Gas: large, dim, and cold except where the collapse heats it.
		size_world = 0.018 + r4 * 0.040;
		lum = mix(0.0016, 0.008, pow(r3, 1.6)) * mix(0.30, 1.5, clump);
		soft = 0.85;
#ifdef SF_INK
		tint = mix(vec3(0.11, 0.19, 0.43), vec3(0.19, 0.15, 0.37), r4);
		tint = mix(tint, vec3(0.40, 0.16, 0.08), heat * 0.8);
#else
		tint = mix(vec3(0.18, 0.40, 0.96), vec3(0.38, 0.34, 0.92), r4);
		tint = mix(tint, vec3(1.0, 0.62, 0.42), heat * 0.8);
#endif
	} else if (layer == 3) {
		// Foreground bokeh: big, round, barely lit.
		size_world = 0.028 + r4 * 0.062;
		lum = mix(0.008, 0.030, pow(r3, 2.0));
		soft = 1.0;
		tint = sf_star_tint(r4, 0.0);
	} else {
		spike = smoothstep(0.80, 0.97, pow(r3, 1.2)) * 0.9;
		// The knots along the arms carry the warm light, the field stays blue-white.
#ifdef SF_INK
		tint = mix(tint, vec3(0.42, 0.21, 0.09), clamp(clump - 0.35, 0.0, 1.0) * 0.6);
#else
		tint = mix(tint, vec3(1.0, 0.80, 0.50), clamp(clump - 0.35, 0.0, 1.0) * 0.5);
#endif
	}

	// Aerial perspective: far matter sinks into the background.
	float aerial = mix(0.55, 1.0, clamp(1.0 - (depth - 1.2) * 0.16, 0.0, 1.0));
	float intensity = lum * energy * exposure * aerial * fade * mix(1.0, 0.55, c);
	// Behind the lens the particles fade instead of popping out.
	intensity *= smoothstep(0.0, 0.35, view.z);
	// Matter inside the photon sphere is gone: it leaves a dark hole in the disk.
	float horizon = max(c, form_weights[4] * 0.9);
	if (horizon > 0.002) {
		float inner = length(p.xz);
		intensity *= mix(1.0, smoothstep(0.16, 0.34, inner), horizon * 0.95);
	}
	// The blast blows the dust out of the lens plane for a moment.
	intensity *= 1.0 + blast * 0.8;

	float size_px = max(size_world * atten, 0.7);
	float quad = size_px * mix(4.5, 3.5, soft);
	quad = max(quad, 2.0);

	VERTEX = screen + (UV - 0.5) * quad;
	v_uv = UV;
	v_color = vec4(tint, 1.0);
	v_intensity = intensity;
	v_spike = spike;
	v_soft = soft;
}

// ---------------------------------------------------------------- fragment

void fragment() {
	vec2 p = (v_uv - 0.5) * 2.0;
	float r2 = dot(p, p);
	float r = sqrt(r2);
	float core = exp(-r2 * 26.0);
	float halo = exp(-r2 * 4.0) * 0.22 + exp(-r2 * 1.1) * 0.05;
	float spikes = pow(max(cos(atan(p.y, p.x) * 3.0), 0.0), 44.0) * exp(-r * 2.6);
	float star = core + halo + spikes * v_spike;
	// Out-of-focus dust reads as a disc with a brighter rim.
	float disc = (1.0 - smoothstep(0.88, 1.0, r)) * (0.35 + 0.65 * smoothstep(0.30, 1.0, r));
	float shape = mix(star, disc * 0.55, v_soft);
	shape *= 1.0 - smoothstep(0.82, 1.0, r);
#ifdef SF_INK
	// The ink pass spends the brightness the glow pass would have summed as alpha over a near-black
	// palette, so the same composition lands as dust on a white page. Each layer keeps its own gain
	// because the gas is authored far dimmer than the stars.
	float ink_gain = layer == 2 ? 15.0 : (layer == 3 ? 2.4 : 1.6);
	float ink_alpha = clamp(v_intensity * ink_gain * shape, 0.0, 1.0) * 0.85;
	COLOR = vec4(v_color.rgb, ink_alpha);
#else
	COLOR = vec4(v_color.rgb * v_intensity * shape, 1.0);
#endif
}
