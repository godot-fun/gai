// A distant sky and the light of unresolved stars in the galactic plane.
// The returned alpha is optical density; RGB is the corresponding weighted pigment.
uniform sampler2D volume_texture : filter_linear, repeat_disable;
uniform bool volume_active = false;
uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec3 cam_pos;
uniform vec3 cam_right;
uniform vec3 cam_up;
uniform vec3 cam_forward;
uniform vec2 center;
uniform float focal = 640.0;
uniform float time = 0.0;
uniform float seed = 1.0;
uniform float spin = 0.0;
uniform float energy = 0.7;
uniform float collapse = 0.0;
uniform float blast_age = 99.0;
uniform float finale = 0.0;
uniform float form_weights[10];

vec4 sf_sky_star(vec2 px, float spacing, float density, float scale) {
	vec2 grid = px / spacing;
	vec2 cell = floor(grid);
	float id = sf_hash12(cell + 8.7);
	if (id > density) {
		return vec4(0.0);
	}
	vec2 pos = vec2(sf_hash12(cell + 0.17), sf_hash12(cell + 5.3)) * 0.78 + 0.11;
	vec2 p = (fract(grid) - pos) * spacing;
	float magnitude = sf_hash12(cell + 13.36);
	float size = max(0.54, (0.32 + 0.56 * magnitude) * scale);
	float q = dot(p, p) / (size * size);
	float pulse = 0.86 + 0.14 * cos(time * (0.55 + id) + pos.y * 71.0);
	float power = exp(-q) + 0.055 * exp(-q * 0.17);
	power *= (0.065 + magnitude * magnitude * magnitude * 0.50) * pulse;
	return vec4(sf_star_tint(id * 1.6, 0.52), 1.0) * power;
}

vec4 sf_galactic_cloud(vec2 plane) {
	vec2 p = sf_rotate(plane, -spin);
	float r = length(p);
	if (r > 1.65) {
		return vec4(0.0);
	}
	vec3 medium = sf_dust_lanes(p, r, seed);
	float fold = medium.x;
	float grit = medium.y;
	float transmission = medium.z;
	float phase = atan(p.y, p.x + 0.00001) - sf_arm_angle(r) + 0.76 * (fold - 0.5) + 0.35 * (grit - 0.5);
	float arm = sf_gauss(sin(phase) * 2.48);
	float spur = sf_gauss(sin(phase + 0.65 + 0.28 * (fold - 0.5)) * 5.2);
	float edge = 1.0 - smoothstep(0.78, 1.48, r + (fold - 0.5) * 0.28);
	float grain = sf_noise(p * 136.0 + vec2(grit * 7.0));
	float islands = smoothstep(0.23, 0.85, fold * 0.43 + grit * 0.42 + grain * 0.15);
	float split = sf_gauss(sin(phase - 1.22 + r * 0.79 - 0.63 * (grit - 0.5)) * 6.74);
	float bracket = 0.040 + 0.242 * arm + 0.122 * spur + 0.073 * split;
	vec2 filament = sf_rotate(p, -sf_arm_angle(r) * 0.88);
	float lace = sf_fbm(filament * vec2(41.0, 67.0) + vec2(7.2 * grit, 3.8 * fold));
	float veils = smoothstep(0.20, 0.73, lace * 0.68 + grit * 0.32);
	float clouds = bracket * (0.16 + 1.31 * islands) * edge * (0.28 + 1.31 * veils);
	float knots = 0.36 * smoothstep(0.52, 0.77, grit * 0.72 + grain * 0.28) * arm * edge;
	float bulge = 0.36 * exp(-r * 4.13) * (0.51 + 0.61 * grit + 0.32 * veils);
	float hydrogen = smoothstep(0.54, 0.76, fold) * smoothstep(0.14, 0.43, r);
	vec3 cold = sf_star_tint(0.07 + 0.28 * grit + hydrogen * 0.43, 0.06);
	vec3 warm = sf_star_tint(0.86 + 0.13 * fold, 0.13);
	vec3 tint = mix(warm, cold, smoothstep(0.25, 0.50, r + 0.45 * (fold - 0.5)));
	vec4 light = vec4(tint, 1.0) * clouds + vec4(warm, 1.0) * bulge;
	light += vec4(sf_star_tint(0.04 + hydrogen * 0.68, 0.45), 1.0) * knots;
	float dust = smoothstep(0.49, 0.74, (1.0 - lace) * 0.57 + fold * 0.43);
	float strands = sf_gauss(sin(phase - 0.22 + 0.26 * (lace - 0.5)) * 5.1);
	return light * mix(1.0, transmission * (1.0 - 0.84 * dust * strands), smoothstep(0.06, 0.22, r));
}

// Intersect the eight planes of an octahedron. The two shells share vertex
// positions with the particle rails, including the counter-rotating inner one.
vec4 sf_crystal(vec3 eye, vec3 ray, bool inner) {
	float angle = spin + (inner ? 0.75 - time * 0.34 : 0.0);
	float extent = inner ? 0.408 : 0.85;
	vec3 origin = sf_rot_y(eye, -angle);
	vec3 view = sf_rot_y(ray, -angle);
	float near_t = 0.0;
	float far_t = 8.0;
	vec3 normal = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		vec3 face = vec3((i & 1) == 0 ? 1.0 : -1.0, (i & 2) == 0 ? 1.0 : -1.0, i < 4 ? 1.0 : -1.0);
		float projected = dot(face, view);
		float side = extent - dot(face, origin);
		if (abs(projected) < 0.0001) {
			if (side < 0.0) {
				return vec4(0.0);
			}
		} else {
			float t = side / projected;
			if (projected > 0.0) {
				far_t = min(far_t, t);
			} else if (t > near_t) {
				near_t = t;
				normal = face;
			}
		}
	}
	if (far_t <= near_t) {
		return vec4(0.0);
	}
	vec3 hit = (origin + view * near_t) / extent;
	vec3 uvw = abs(hit);
	float edge = min(uvw.x, min(uvw.y, uvw.z));
	vec3 reflected = reflect(view, normal * 0.57735);
	float fresnel = pow(1.0 - clamp(-dot(view, normal) * 0.57735, 0.0, 1.0), 3.0);
	float tilt = dot(reflected, vec3(0.23, 0.78, -0.58));
	float line = tilt + hit.y * 0.48 + hit.x * 0.22 + 0.42 * sin(time * 0.64);
	float shine = sf_gauss(line * 6.2) + 0.51 * sf_gauss((line - 0.21) * 31.0);
	float rim = exp(-edge * 26.0);
	float light = 0.015 + 0.077 * fresnel + 0.069 * rim + 0.13 * shine;
	float tint = inner ? (0.71 + uvw.z * 0.26) : 0.07 + 0.26 * uvw.y + 0.14 * tilt;
	float depth = 1.0 - exp((near_t - far_t) * 19.0);
	return vec4(sf_star_tint(tint, 0.04 + 0.21 * shine), 1.0) * light * depth;
}

// Occasional beacons live in the far field rather than on the current figure.
vec4 sf_beacon(vec2 px, float scale) {
	vec2 grid = px / (130.0 * scale);
	vec2 cell = floor(grid);
	float mag = sf_hash12(cell + seed);
	if (mag < 0.64) {
		return vec4(0.0);
	}
	vec2 pos = vec2(sf_hash12(cell + 0.31), sf_hash12(cell + 32.7)) * 0.62 + 0.19;
	vec2 p = sf_rotate((fract(grid) - pos) * 130.0, -0.19);
	float r = length(p);
	vec2 axes = abs(p);
	float spike = exp(-min(axes.x, axes.y) * 2.6 - max(axes.x, axes.y) * 0.31);
	float flicker = 0.77 + 0.23 * sin(time * 1.1 + mag * 88.0);
	float power = 0.52 * sf_gauss(r / 1.44) + 0.32 * spike + 0.096 * exp(-r * 0.29);
	return vec4(sf_star_tint(sf_hash12(cell - seed), 0.56), 1.0) * power * flicker * mag * mag;
}

void fragment() {
	vec2 px = UV * resolution - center;
	float scale = max(min(resolution.x, resolution.y) / 880.0, 0.61);
	vec2 drift = cam_forward.xy * 0.085 + vec2(cam_right.y, cam_up.z) * 0.085;
	vec2 sky = px / resolution.y + drift;
	vec2 cloud_pos = sf_rotate(sky, 0.35) * vec2(2.45, 5.9) + vec2(seed, time * 0.004);
	float cloud = sf_fbm(cloud_pos);
	float ribbon = sf_gauss((sky.y + 0.45 * sky.x - 0.18 + 0.41 * (cloud - 0.5)) * 5.0);
	float veins = sf_fbm(cloud_pos * 3.7 + vec2(cloud * 7.0));
	float haze = smoothstep(0.28, 0.74, cloud) * (0.002 + ribbon * (0.011 + 0.031 * veins));
	haze *= smoothstep(0.15, 0.61, veins);
	vec4 light = vec4(sf_star_tint(0.15 + cloud * 0.34, 0.0), 1.0) * haze;
	vec2 stars = sky * resolution.y;
	light += sf_sky_star(stars + seed * 11.3, 13.0 * scale, 0.19 + ribbon * 0.23, scale) * 0.56;
	light += sf_sky_star(stars + drift * 0.65 * resolution.y + seed, 36.0 * scale, 0.39, 1.48 * scale);
	light += sf_beacon(stars + seed * 47.0, scale);
	light *= 1.0 - 0.38 * collapse;
#ifdef SF_INK
	light *= 0.66;
#endif

	// Match the pinhole projection in the particle layer. Intersect only rays on
	// the visible side of the disk; grazing rays otherwise create a strip at infinity.
	float galaxy = form_weights[1] * smoothstep(2.30, 3.38, blast_age) * (1.0 - smoothstep(0.0, 0.64, collapse));
	if (galaxy > 0.001) {
		vec3 ray = cam_forward + (px.x * cam_right - px.y * cam_up) / focal;
		if (ray.y < -0.001) {
			vec2 plane = cam_pos.xz - ray.xz * (cam_pos.y / ray.y);
			light += sf_galactic_cloud(plane) * galaxy * (0.72 + energy * 0.49);
		}
	}

	float crystal = smoothstep(0.47, 0.97, form_weights[6]) * smoothstep(2.73, 3.44, blast_age) * (1.0 - smoothstep(0.0, 0.33, collapse));
	if (crystal > 0.001) {
		vec3 ray = normalize(cam_forward + (px.x * cam_right - px.y * cam_up) / focal);
		vec3 eye = cam_pos - vec3(0.0, sin(time * 0.65) * 0.008, 0.0);
		vec3 foot = eye - ray * dot(eye, ray);
		if (dot(foot, foot) < 0.73) {
			light += (sf_crystal(eye, ray, false) + sf_crystal(eye, ray, true)) * crystal;
		}
	}

	if (volume_active) {
		vec4 medium = sf_volume_sample(volume_texture, UV);
		vec3 density = medium.rgb * medium.rgb;
		vec3 emission = sf_star_tint(0.08, 0.11) * density.r;
		emission += sf_star_tint(0.46, 0.06) * density.g;
		emission += sf_star_tint(0.84, 0.08) * density.b;
		light *= 1.0 - medium.a * 0.91;
		light += vec4(emission, dot(density, vec3(1.0)));
	}

	light *= 1.0 - finale;
#ifdef SF_INK
	COLOR = vec4(light.rgb / max(light.a, 0.001), min(light.a, 0.5));
#else
	COLOR = vec4(light.rgb, 1.0);
#endif
}
