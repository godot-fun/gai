shader_type canvas_item;
render_mode blend_add, unshaded;

#include "res://agent/ui/visuals/stellar_field/sf_common.gdshaderinc"

// STELLAR FIELD particle layer. Every particle position is computed here: the seeds come from
// INSTANCE_ID, the five forms are generated procedurally, and the director's uniforms blend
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
uniform vec4 form_weights = vec4(0.0, 1.0, 0.0, 0.0);
uniform float form_weight_singularity = 0.0;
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
varying vec2 v_uv;
varying float v_spike;
varying float v_soft;

// ---------------------------------------------------------------- forms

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
		if (form_weights.x > 0.002) {
			p += sf_form_dust(s) * form_weights.x;
			c += 0.62 * form_weights.x;
			weight_sum += form_weights.x;
		}
		if (form_weights.y > 0.002) {
			float clump_galaxy;
			p += sf_form_galaxy(s, clump_galaxy) * form_weights.y;
			c += clump_galaxy * form_weights.y;
			weight_sum += form_weights.y;
		}
		if (form_weights.z > 0.002) {
			float clump_nebula;
			p += sf_form_nebula(s, clump_nebula) * form_weights.z;
			c += clump_nebula * form_weights.z;
			weight_sum += form_weights.z;
		}
		if (form_weights.w > 0.002) {
			float clump_helix;
			p += sf_form_helix(s, clump_helix) * form_weights.w;
			c += clump_helix * form_weights.w;
			weight_sum += form_weights.w;
		}
		if (form_weight_singularity > 0.002) {
			float clump_disk;
			p += sf_form_singularity(s, clump_disk) * form_weight_singularity;
			c += clump_disk * form_weight_singularity;
			weight_sum += form_weight_singularity;
		}
		clump = c / max(weight_sum, 0.001);

		// Differential rotation: the inner orbits run laps around the rim.
		float radius = length(p.xz);
		p = sf_rot_y(p, spin * (0.45 + 0.95 / (0.35 + radius)));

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
		tint = mix(vec3(0.18, 0.40, 0.96), vec3(0.38, 0.34, 0.92), r4);
		tint = mix(tint, vec3(1.0, 0.62, 0.42), heat * 0.8);
	} else if (layer == 3) {
		// Foreground bokeh: big, round, barely lit.
		size_world = 0.028 + r4 * 0.062;
		lum = mix(0.008, 0.030, pow(r3, 2.0));
		soft = 1.0;
		tint = sf_star_tint(r4, 0.0);
	} else {
		spike = smoothstep(0.80, 0.97, pow(r3, 1.2)) * 0.9;
		// The knots along the arms carry the warm light, the field stays blue-white.
		tint = mix(tint, vec3(1.0, 0.80, 0.50), clamp(clump - 0.35, 0.0, 1.0) * 0.5);
	}

	// Aerial perspective: far matter sinks into the background.
	float aerial = mix(0.55, 1.0, clamp(1.0 - (depth - 1.2) * 0.16, 0.0, 1.0));
	float intensity = lum * energy * exposure * aerial * fade * mix(1.0, 0.55, c);
	// Behind the lens the particles fade instead of popping out.
	intensity *= smoothstep(0.0, 0.35, view.z);
	// Matter inside the photon sphere is gone: it leaves a dark hole in the disk.
	float horizon = max(c, form_weight_singularity * 0.9);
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
	v_color = vec4(tint * intensity, 1.0);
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
	COLOR = vec4(v_color.rgb * shape, 1.0);
}
