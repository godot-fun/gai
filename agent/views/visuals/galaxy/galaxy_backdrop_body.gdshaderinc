
// GALAXY deep space — port of the backdrop pass in `src/shaders/postShaders.ts`
// (`backdropFrag`) plus the `Backdrop.ts` star field, folded into one full-screen pass.
//
// The original draws this on black; here it is additive over the app, so only light is added:
// the faint dust gradient and the far stars, never a gradient that hides the interface.

#include "res://agent/views/visuals/galaxy/galaxy_common.gdshaderinc"
#include "res://agent/views/visuals/galaxy/galaxy_nursery.gdshaderinc"

uniform int octaves = 4;
uniform float uTime = 0.0;
uniform float immersion = 0.0;
uniform float fade = 1.0;
uniform float uExposure = 1.0;
uniform vec3 cam_pos;
uniform float disk_weight = 0.0;
uniform float uGalaxyAngle = 0.0;
uniform vec2 resolution = vec2(1280.0, 720.0);
uniform vec3 cam_right = vec3(1.0, 0.0, 0.0);
uniform vec3 cam_up = vec3(0.0, 1.0, 0.0);
uniform vec3 cam_forward = vec3(0.0, 0.0, -1.0);
uniform vec2 frame_center = vec2(640.0, 360.0);
uniform float focal = 640.0;

// Suppress octaves smaller than a pixel before they shimmer in a moving shot.
// Use the projected footprint, including foreshortening at the far limb.
float fbm(vec3 p, float footprint) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		if (i >= octaves || footprint >= 0.92) {
			break;
		}
		v += amp * (1.0 - smoothstep(0.28, 0.92, footprint)) * snoise(p);
		footprint *= 2.03;
		p = p * 2.03 + vec3(1.7, -3.1, 2.3);
		amp *= 0.5;
	}
	return v * 0.5 + 0.5;
}

#include "res://agent/views/visuals/galaxy/galaxy_giant.gdshaderinc"

// A star stays inside its own cell, including its halo. Three scales give
// depth without searching a 3x3 neighbourhood per pixel. Wrap at the meridian.
vec3 star_layer(vec2 sph, float cells, float seed) {
	vec2 grid = sph * (cells / TAU);
	vec2 cell = floor(grid);
	cell.x = mod(cell.x, cells);
	float a = hash21(cell + seed);
	float b = hash21(cell + vec2(17.13, 9.71) + seed);
	vec2 offset = 0.2 + 0.6 * fract(vec2(a * 13.7, a * 7.31));
	vec2 delta = fract(grid) - offset;
	float size = 0.019 + b * b * 0.019;
	float twinkle = 0.82 + 0.18 * sin(uTime * (0.5 + a) + a * 40.0);
	float pixel = 0.49 * cells / (TAU * max(1.0, focal));
	float area = size * size + pixel * pixel;
	float light = exp(-dot(delta, delta) / area) * (size * size / area) * (0.045 + pow(b, 6.0) * 0.65);
	vec3 tint = mix(vec3(0.54, 0.72, 1.0), vec3(1.0, 0.77, 0.48), fract(a * 31.7));
	return tint * light * twinkle;
}

// Evaluate the disk in its own rotating coordinates. The oblate bulge is
// integrated along the ray, so its thickness survives even a grazing view.
vec3 bulge_light(vec3 eye, vec3 ray, vec3 normal) {
	vec3 o = eye + normal * dot(normal, eye) * 0.86;
	vec3 d = normalize(ray + normal * dot(normal, ray) * 0.86);
	float b = length(cross(o, d));
	vec3 old = vec3(1.0, 0.57, 0.29) * (0.44 * exp(-1.85 * b) + 0.18 * gaussian(b * 1.65));
	vec3 central = vec3(1.0, 0.82, 0.61) * 0.34 * gaussian(b * 3.25);
	return old + central + vec3(1.0, 0.96, 0.86) * 0.56 * gaussian(b * 10.5);
}

// A ray through the elevated dust layer samples a different part of the
// spiral than the hot midplane. Extinction only acts on the emitted light.
vec3 dust_transmission(vec2 p, float detail, float incidence, float footprint) {
	float r = length(p);
	float theta = atan(p.y, p.x + 1e-6) + uGalaxyAngle + spiral_shear(r, uTime);
	vec2 disk = r * vec2(cos(theta), sin(theta));
	float phase = theta - spiral_phase(r);
	vec2 flow = r * vec2(cos(phase), sin(phase));
	float folds = fbm(vec3(1.45 * flow + disk * 1.7, 7.3), footprint * 3.8);
	float clumps = fbm(vec3(4.2 * flow + disk * 5.2, 2.4 * folds), footprint * 11.0);
	float bend = phase + 0.88 * (folds - 0.5) + 0.36 * (clumps - 0.5) + detail * 0.095;
	float ridge = gaussian(sin(bend + 0.25) * 5.4);
	float secondary = gaussian(sin(bend - 0.56) * 10.0);
	float broken = smoothstep(0.26, 0.67, 0.44 * folds + 0.56 * clumps + detail * 0.16);
	float opacity = (0.18 + 1.3 * ridge + 0.65 * secondary) * broken
		* smoothstep(0.14, 0.75, r) * (1.0 - smoothstep(2.8, 4.9, r));
	return exp(-vec3(1.65, 2.65, 4.1) * opacity / (0.57 + incidence));
}

vec3 spiral_light(vec3 ray) {
	float c = cos(GALAXY_TILT);
	float s = sin(GALAXY_TILT);
	vec3 normal = vec3(0.0, c, s);
	vec3 tangent = vec3(0.0, -s, c);
	float incidence = -dot(ray, normal);
	if (incidence < 0.001) {
		return vec3(0.0);
	}
	float distance_to_disk = dot(cam_pos, normal) / incidence;
	vec3 hit = cam_pos + ray * distance_to_disk;
	float footprint = distance_to_disk / (max(focal, 1.0) * sqrt(incidence));
	vec2 p = vec2(hit.x, dot(hit, tangent));
	float r = length(p);
	if (r > 5.2) {
		return vec3(0.0);
	}
	float theta = atan(p.y, p.x + 1e-6) + uGalaxyAngle + spiral_shear(r, uTime);
	float phase = theta - spiral_phase(r);
	vec2 orbit = r * vec2(cos(theta), sin(theta));
	vec2 flow = r * vec2(cos(phase), sin(phase));
	float cloud = fbm(vec3(orbit * 1.46 + flow * 0.9, 1.2 + uTime * 0.009), footprint * 2.6);
	float curls = fbm(vec3(orbit * 4.35 + flow * 1.92, 2.1 * cloud), footprint * 6.5);
	float grit = fbm(vec3(orbit * 18.8 + flow * 3.4, curls * 1.3), footprint * 21.0);
	float drift = (cloud - 0.5) * 0.95 + (curls - 0.5) * 0.47 + (grit - 0.5) * 0.21;
	float lane = sin(phase + drift);
	float arc = gaussian(lane * 2.95);
	float ridge = gaussian(lane * 10.0);
	float spur = gaussian(sin(phase + drift - 0.42) * 6.0);
	float knots = smoothstep(0.39, 0.7, grit * 0.5 + curls * 0.32 + cloud * 0.18);
	float arm = 1.0 - smoothstep(-0.88, 0.88, cos(phase));
	float trail = gaussian(sin(phase + drift - 1.34 - 0.24 * sin(2.2 * r + arm)) * 4.5);
	float density = (0.145 + 0.84 * arc + 0.35 * ridge + 0.56 * spur + 0.48 * trail)
		* (0.27 + 1.35 * knots + 0.38 * grit);
	float edge = 1.0 - smoothstep(2.28, 4.97, r);
	float nursery = stellar_nursery(r, arm);
	float light = arm_light(r, nursery) * (arc + 0.3 * spur);
	vec3 young = mix(vec3(0.37, 0.22, 1.0), vec3(0.24, 0.89, 1.0), cloud);
	young += vec3(0.23, 0.39, 0.61) * light;
	vec3 gas = mix(vec3(1.0, 0.68, 0.41), young, smoothstep(0.53, 1.94, r));
	vec3 disk = gas * density * smoothstep(0.15, 0.84, r) * 0.45;
	// Ionized hydrogen lights small broken knots on the leading edges.
	float emission = nursery * (0.2 + 0.8 * arc) * smoothstep(0.38, 0.74, curls + 0.45 * (grit - 0.5));
	disk += vec3(1.0, 0.077, 0.26) * emission * (0.58 + 0.29 * light) * smoothstep(0.74, 1.58, r);
	vec2 parallax = vec2(ray.x, dot(ray, tangent)) / incidence;
	vec3 transmission = dust_transmission(p - parallax * 0.078, grit - 0.5, incidence, footprint);
	vec3 core = bulge_light(cam_pos, ray, normal);
	vec3 diffuse = vec3(0.29, 0.31, 0.72) * (0.034 + 0.15 * cloud) * exp(-0.32 * r);
	return (disk * edge + core * (1.0 - 0.35 * immersion) + diffuse) * transmission
		* (1.0 - smoothstep(4.6, 5.2, r)) * (1.0 - 0.34 * immersion);
}

// Within the disk, integrate a thick band of emission and absorbing dust.
// Each sample stays in the rotating galaxy, so clouds slide past one another.
vec3 arm_volume(vec3 ray) {
	vec3 normal = vec3(0.0, cos(GALAXY_TILT), sin(GALAXY_TILT));
	vec3 tangent = vec3(0.0, -normal.z, normal.y);
	vec3 eye = vec3(cam_pos.x, dot(cam_pos, normal), dot(cam_pos, tangent));
	vec3 dir = vec3(ray.x, dot(ray, normal), dot(ray, tangent));
	float c = cos(uGalaxyAngle);
	float s = sin(uGalaxyAngle);
	mat2 spin = mat2(vec2(c, s), vec2(-s, c));
	float visibility = 1.0;
	vec3 emission = vec3(0.0);
	int steps = octaves < 3 ? 5 : 10;
	for (int i = 0; i < 10; i++) {
		if (i >= steps) {
			break;
		}
		float t = (float(i) + 0.5) / float(steps);
		float depth = 0.24 + 4.6 * t * t;
		vec3 p = eye + dir * depth;
		p.xz = spin * p.xz;
		float r = length(p.xz);
		float phase = atan(p.z, p.x + 1e-6) + spiral_shear(r, uTime) - spiral_phase(r);
		float height = p.y - 0.08 * sin(p.x * 3.0 + p.z * 1.4);
		float warp = snoise(p * 1.73 + vec3(5.1, 0.0, 2.3));
		float n = fbm(p * vec3(3.8, 5.1, 3.8) + warp * 0.53, 5.1 * depth / focal);
		float band = gaussian(height * 2.3 + warp * 0.64);
		float lane = gaussian(sin(phase + warp * 0.42) * 2.2);
		float dust = smoothstep(0.46, 0.74, n) * band;
		float density = smoothstep(0.36, 0.76, n + 0.11 * warp) * (0.22 + 0.78 * lane);
		float light = (0.018 + density * density * 1.2) * (0.07 + 0.93 * band);
		vec3 blue = mix(vec3(0.32, 0.19, 1.0), vec3(0.13, 0.71, 1.0), n);
		vec3 cloud = mix(blue, vec3(0.97, 0.14, 0.43), smoothstep(0.1, 0.76, warp));
		cloud = mix(vec3(1.0, 0.57, 0.23), cloud, smoothstep(0.48, 1.62, r));
		emission += cloud * light * visibility * (2.35 / float(steps));
		visibility *= exp(-dust * 5.5 / float(steps));
	}
	// A thin, broken ridge of backlit dust crosses the central glow.
	vec3 dust = eye + dir * 1.28;
	dust.xz = spin * dust.xz;
	float ripple = fbm(dust * 3.7, 4.8 / focal);
	float fine = fbm(dust * 17.0 + ripple * 2.3, 22.0 / focal);
	float cloud_height = dust.y + 0.74 * (ripple - 0.5) + 0.19 * (fine - 0.5);
	float ridge = gaussian(cloud_height * 6.2) * smoothstep(0.31, 0.72, fine);
	vec3 core = bulge_light(cam_pos, ray, normal);
	vec3 sky = emission + core * (0.26 + 0.47 * visibility);
	sky *= exp(-vec3(0.9, 1.34, 1.95) * ridge);
	vec3 rim = mix(vec3(0.17, 0.51, 1.0), vec3(1.0, 0.14, 0.31), smoothstep(0.43, 0.7, ripple));
	return sky + rim * gaussian((abs(cloud_height) - 0.21) * 9.0) * smoothstep(0.44, 0.78, fine) * 0.26;
}

// Dust in the open cluster. Integrate in the gas frame, back to front.
// Hot blue stars have hollowed out an irregular cavity. Light strikes the
// exposed walls and scatters through the thinner parts of the cloud.
vec3 nursery_cloud(vec2 plane, vec3 background) {
	mat2 basis = transpose(nursery_rotation());
	vec3 eye = -nursery_center.xyz;
	eye.xy = basis * eye.xy;
	vec3 ray = vec3(basis * plane, 1.0);
	vec3 col = background;
	int steps = octaves < 3 ? 4 : 8;
	for (int i = 0; i < 8; i++) {
		if (i >= steps) {
			break;
		}
		float z = 2.8 - (float(i) + 0.5) * (5.6 / float(steps));
		float depth = z - eye.z;
		if (depth <= 0.0) {
			break;
		}
		vec3 p = eye + ray * depth;
		float y = p.y - 0.33 * sin(1.8 * p.x + 0.2 * p.z);
		float radius = length(vec3(p.x * 0.4, y * 0.79, p.z * 0.61));
		if (radius >= 1.94) {
			continue;
		}
		float weight = smoothstep(0.0, 0.93, depth) * (1.0 - smoothstep(1.05, 1.94, radius));
		weight *= 8.0 / float(steps);
		float pixel = depth / focal;
		vec3 gas_pos = p + vec3(1.9, -5.4, 3.1) * giant_heat;
		float billow = snoise(gas_pos * vec3(0.64, 0.89, 0.78));
		float folds = fbm(gas_pos * 1.64 + billow * 0.59, 2.3 * pixel);
		float ripples = fbm(gas_pos * 6.33 + folds * 2.47, 8.5 * pixel);
		float veins = fbm(gas_pos * 21.1 + ripples * 1.95, 29.0 * pixel);
		float relief = 0.38 * billow + (folds - 0.5) * 0.89 + (ripples - 0.5) * 0.49;
		relief += 0.2 * (veins - 0.5);
		float edge = radius - 0.87 + relief;
		float rim = gaussian(edge * 9.0);
		float thread = gaussian((edge + 0.041) / (0.024 + 2.8 * pixel));
		float density = smoothstep(0.28, 0.79, 0.42 * folds + 0.43 * ripples + 0.15 * veins);
		float opacity = density * smoothstep(-0.02, 0.36, edge) * (1.0 - smoothstep(0.39, 0.91, edge));
		float scatter = 0.0;
		for (int j = 0; j < 6; j++) {
			vec3 offset = p - birth_site(j);
			scatter += 0.12 / (0.05 + dot(offset, offset));
		}
		vec3 blue = mix(vec3(0.12, 0.18, 0.98), vec3(0.19, 0.88, 1.0), ripples);
		vec3 hydrogen = mix(vec3(0.92, 0.08, 0.34), vec3(1.0, 0.47, 0.12), folds);
		blue = mix(blue, vec3(0.07, 0.91, 0.87) * (0.64 + 0.74 * ripples), giant_heat);
		hydrogen = mix(hydrogen, vec3(1.0, 0.36 + 0.44 * folds, 0.13), giant_heat);
		vec3 gas = blue * (0.16 + 0.74 * scatter) * density * density * (1.0 - smoothstep(-0.28, 0.17, edge));
		gas += mix(blue, hydrogen, smoothstep(-0.45, 0.3, y)) * 0.27 * density * gaussian(edge * 3.1);
		gas += hydrogen * (0.18 * rim + 0.51 * thread) * (0.13 + density) * (0.35 + scatter);
		col *= exp(-vec3(1.07, 1.52, 1.87) * opacity * weight);
		col += gas * weight * 0.84;
	}
	return mix(background, col, nursery_light);
}

void fragment() {
	vec2 q = (UV * resolution - frame_center) / max(focal, 1.0);
	vec3 dir = normalize(cam_forward + cam_right * q.x - cam_up * q.y);
	vec2 sph = vec2(atan(dir.z, dir.x), asin(clamp(dir.y, -1.0, 1.0)));
	vec3 stars = (star_layer(sph, 168.0, 0.0) + 0.62 * star_layer(sph, 406.0, 13.0) + 0.42 * star_layer(sph, 790.0, 73.0));
	vec3 disk = vec3(0.0);
	if (disk_weight > 0.001) {
		float inside = smoothstep(0.52, 0.99, immersion);
		disk = spiral_light(dir) * (1.0 - 0.82 * inside);
		if (inside > 0.001) {
			disk += arm_volume(dir) * inside;
		}
		disk *= disk_weight;
	}
	if (nursery_light > 0.0001) {
		disk = nursery_cloud(q, disk);
	}
	float stellar_cover = 0.0;
	if (giant_light > 0.0001) {
		vec3 ray = encounter_ray(q);
		vec3 behind = disk;
		if (companion_body.w > 0.001) {
			behind = companion_light(q, ray, behind);
		}
		disk = mix(disk, stellar_encounter(q, ray, behind), giant_light);
		stars *= stellar_transmission(q);
		stellar_cover = disk_cover(ray, giant_body) * giant_light;
	}
#ifdef GALAXY_INK
	// Compress highlights gradually. A hard cap turns the clouds and the
	// entire surface of a nearby giant into solid patches of a single colour.
	float level = galaxy_ink_level(disk);
	float ink = 0.83 * (1.0 - exp(-level * 1.53));
	vec3 pigment = galaxy_ink_tint(disk);
	if (stellar_cover > 0.0) {
		// The hottest cells leave small highlights of paper between the washes.
		float close = stellar_cover * smoothstep(0.016, 0.086, giant_body.w / length(giant_body.xyz));
		float heat = smoothstep(0.19, 0.86, level);
		vec3 deep = mix(vec3(0.58, 0.08, 0.012), vec3(0.02, 0.09, 0.42), giant_heat);
		vec3 high = mix(vec3(1.0, 0.48, 0.045), vec3(0.06, 0.68, 0.89), giant_heat);
		pigment = mix(pigment, mix(deep, high, heat), close);
		ink = mix(ink, 0.89 - 0.65 * heat, close);
	}
	ink += min(0.26, galaxy_ink_level(stars));
	COLOR = vec4(pigment, min(1.0, ink) * uExposure * fade);
#else
	float n = fbm(dir * 3.6 + vec3(3.0, 1.0, -2.0), 3.6 / max(focal, 1.0));
	vec3 sky = vec3(0.012, 0.031, 0.088) * smoothstep(0.32, 0.98, n);
	COLOR = vec4((sky + stars + disk) * uExposure * fade, 1.0);
#endif
}
