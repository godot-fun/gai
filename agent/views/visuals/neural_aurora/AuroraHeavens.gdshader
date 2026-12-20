shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraReprise.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraDepths.gdshaderinc"

// A bright point at each of a few irregularly spaced cells. Depth determines
// the size, parallax, colour temperature and flicker of the photosphere.
vec3 starscape(vec2 p, float scale, float t) {
	p = p * scale + voyage.z * 47.2;
	vec2 cell = floor(p);
	float seed = hash21(cell);
	vec2 q = fract(p) - vec2(0.17) - 0.66 * vec2(hash21(cell + 2.63), hash21(cell - 1.57));
	float color = hash21(cell + 43.0);
	float size = 0.8 + 0.5 * sin(t * (1.0 + color) + 40.0 * seed);
	float r = length(q);
	float px = scale / span;
	float star = exp(-r * r / (0.00054 + 0.61 * px * px));
	star += exp(-r * 12.0) * 0.145;
	if (seed > 0.964) {
		star += 0.29 * exp(-min(abs(q.x), abs(q.y)) * 103.0 - 10.0 * r);
	}
	return mix(air.rgb, vec3(1.0, 0.9, 0.7), color) * size * star * pow(seed, 7.0);
}

// Project a rotated photosphere. The same latitudes travel around its limb
// while the light source crosses the observer's plane.
vec3 satellite(vec3 background, vec2 p, float radius, float azimuth, float phase, bool bands) {
	vec2 q = p / radius;
	float r = length(q);
	float px = 1.0 / (radius * span);
	vec2 direction = axis(azimuth);
	vec3 illuminant = normalize(vec3(direction, phase));
	float light = clamp(dot(q, direction) + 0.86, 0.0, 1.0);
	vec3 sky = background + mix(air.rgb, daystar.rgb, light) * exp(-abs(r - 1.0) * 8.7) * (0.017 + 0.092 * light);
	if (r > 1.0 + px) {
		return sky;
	}
	float z = sqrt(max(0.0, 1.0 - dot(q, q)));
	vec3 sphere = vec3(q, z);
	float lambert = clamp(dot(sphere, illuminant), 0.0, 1.0);
	vec2 ground = turn(azimuth * 0.28) * q / (0.6 + 0.4 * z);
	ground.x -= voyage.x * (bands ? 0.075 : 0.009);
	ground += vec2(voyage.z * 51.0, 0.0);
	float surface = turbulence(ground * 4.1);
	vec3 pigment;
	if (bands) {
		float eddies = turbulence(ground * vec2(1.7, 24.0) + surface * 2.4);
		float swirls = sin(ground.y * 48.0 + 6.0 * eddies);
		float streaks = turbulence(ground * vec2(7.0, 240.0) + 9.3 * eddies);
		pigment = mix(air.rgb * 0.49, daystar.rgb, smoothstep(0.24, 0.78, eddies + 0.094 * swirls));
		pigment *= (0.33 + streaks) * (0.29 + 0.48 * eddies);
	} else {
		float maria = turbulence(ground * 7.3 + surface * 3.2);
		float rock = turbulence(ground * 63.0 + maria);
		float highlands = 0.27 + 0.28 * smoothstep(0.28, 0.5, maria);
		pigment = mix(daystar.rgb, vec3(1.0), 0.32 + 0.27 * rock);
		pigment *= highlands * (0.24 + 0.77 * rock + 0.51 * surface);
	}
	float edge = exp(-abs(1.0 - r) * 31.0);
	vec3 color = nightside.rgb * (0.036 + surface * 0.057) + pigment * sqrt(lambert);
	color += mix(air.rgb, daystar.rgb, light) * light * (0.186 * edge + 0.45 * exp(-abs(r - 0.992) * 167.0));
	return mix(color, sky, smoothstep(1.0 - px, 1.0 + px, r));
}

vec3 ringed_giant(vec3 sky, vec2 p, float radius, float t) {
	vec2 q = p / radius;
	float tilt = -0.32 + 0.124 * sin(voyage.z * 17.0) + 0.093 * track();
	vec2 plane = turn(-tilt * mirror_x()) * q;
	float orbit = length(plane * vec2(1.0, 4.7 + 0.7 * cos(0.3 * t)));
	float bands = noise(vec2(orbit * 63.0, voyage.z * 16.0));
	float stripes = bands + 0.53 * noise(vec2(orbit * 268.0, -t * 0.083));
	float breakage = smoothstep(0.0, 0.061, abs(orbit - 1.7)) * (0.29 + 0.58 * smoothstep(0.18, 0.83, stripes));
	float canopy = smoothstep(1.11, 1.37, orbit) * (1.0 - smoothstep(2.1, 2.55, orbit));
	vec3 dust = mix(air.rgb, daystar.rgb, clamp(bands * 1.4, 0.0, 1.0)) * canopy * breakage * stripes;
	vec3 world = satellite(sky, p, radius, -0.41 - 1.84 * mirror_x(), 0.13 - 0.62 * track(), true);
	if (plane.y > 0.0 || length(q) > 1.0) {
		world = world * (1.0 - 0.5 * canopy * breakage) + dust * 0.49;
	}
	return world;
}

vec3 totality(vec3 sky, vec2 p, float radius, float t) {
	vec2 q = p / radius;
	float r = length(q);
	float d = r - 1.0;
	vec2 radial = q / max(r, 0.001);
	float plasma = turbulence(radial * 3.82 + q * 0.67 + vec2(t * 0.124, 0.0));
	float rays = turbulence(radial * 37.0 + plasma * 5.9 + q * 1.34 - 0.26 * t);
	float prominence = exp(-abs(d) * 6.5 + 6.7 * (plasma - 0.61));
	float arc = exp(-abs(d) / max(0.009, 1.1 / (radius * span)));
	float bead = length(q - axis(3.4 + 1.8 * track()));
	float flash = 1.8 * exp(-bead * 15.0) + 0.24 * exp(-bead * 3.9);
	vec3 flame = mix(jewel.rgb, daystar.rgb, clamp(rays * 1.57, 0.0, 1.0));
	vec3 corona = flame * (0.118 * exp(-abs(d) * 1.64) + prominence * rays * rays * 2.23);
	vec3 disk = mix(nightside.rgb * 0.023, sky + corona, smoothstep(-0.011, 0.012, d));
	return disk + mix(daystar.rgb, vec3(1.0), flash * 0.48) * (flash + 1.03 * arc);
}

// Curtains are sampled along their folds. Their lower edges share the
// magnetic drift, and finer vertical filaments travel across them faster.
vec3 streamers(vec2 p, float t) {
	vec3 color = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		float k = float(i);
		float u = p.x * (3.9 + 0.88 * k) + k * 4.6 + 8.3 * voyage.z;
		float bend = 0.36 * sin(u * 1.47 + t * 0.54) + 0.16 * sin(u * 3.1 - 0.36 * t);
		float line = (p.y + 0.047 + 0.128 * k) / scale_y();
		line += 0.087 * sin(u + bend * 2.7 - 0.37 * t) + 0.084 * bend;
		float pleat = abs(cos(u + 2.7 * bend - t * 0.37));
		float filaments = noise(vec2((u + 0.36 * bend) * 47.0 + t * 3.7, k + t * 0.31));
		float light = exp(min(line, 0.0) * (5.4 + pleat * 6.4)) * (1.0 - smoothstep(-0.014, 0.052, line));
		light *= 0.51 + 0.49 * filaments + 0.85 * exp(-abs(line) * 85.0);
		vec3 pigment = mix(air.rgb, jewel.rgb, smoothstep(0.02, 0.29, -line + k * 0.047));
		pigment = mix(pigment, vec3(0.029, 1.0, 0.67), 0.68 * smoothstep(0.01, 0.09, line + 0.126));
		color += pigment * light * (0.096 + 0.29 * square(pleat));
	}
	return color;
}

// A ray-marched appearance from successive advected density ridges. The
// lower banks cross the moon last, lit by both its disk and the horizon.
vec3 clouds(vec3 sky, vec2 p, vec2 light_at, float t, float relief) {
	vec2 uv = (p - vec2(0.0, shoreline())) * vec2(2.51, 6.48);
	uv.x += 0.63 * traverse() - 0.064 * t + voyage.z * 76.0;
	float broad = turbulence(uv * 0.62 + vec2(0.0, 0.082 * t));
	float folds = turbulence(uv * 1.67 + broad * 3.1 - vec2(t * 0.04, 0.0));
	float fluff = turbulence(uv * 6.2 + folds * 3.4 + vec2(t * 0.057));
	float lower = smoothstep(-0.51, 0.12, p.y / scale_y());
	float density = 0.61 * broad + 0.27 * folds + 0.12 * fluff + 0.24 * lower;
	float mist = smoothstep(0.5, 0.74, density);
	float edge = exp(-abs(density - 0.588) * 30.0);
	float ray = exp(-length(p - light_at) * 2.86);
	vec3 veil = mix(nightside.rgb, air.rgb, 0.43 * lower + 0.41 * folds);
	vec3 glow = mix(jewel.rgb, daystar.rgb, clamp(ray + 0.18 + 0.34 * lower, 0.0, 1.0));
	vec3 billow = veil * (0.064 + 0.166 * fluff) + glow * (0.021 + 0.19 * lower) * (0.42 + ray);
	billow += glow * edge * (0.026 + 0.36 * ray * ray + 0.074 * lower) * (0.7 + folds);
	return mix(sky, billow, mist * relief);
}

vec3 milky_way(vec2 p, float t, float gas) {
	vec2 plane = turn(0.457 * mirror_x() + 0.113 * track()) * (p + vec2(0.0, 0.093));
	plane.y += 0.067 * sin(plane.x * 6.4 + gas * 5.0);
	float orbit = length(plane * vec2(0.41, 1.0));
	vec2 gal = turn(1.7 * orbit - 0.054 * t) * plane;
	float dust = turbulence(gal * vec2(6.0, 17.0) + vec2(gas * 3.49));
	float cells = turbulence(gal * vec2(28.0, 61.0) + dust * 4.6);
	float ridge = exp(-abs(plane.y - 0.077 * (dust - 0.43)) * 11.7);
	float lanes = smoothstep(0.26, 0.63, cells * dust + 0.16) + 0.036;
	vec3 hue = mix(air.rgb, jewel.rgb, clamp(0.47 + 0.64 * sin(4.7 * plane.x + 6.2 * gas), 0.0, 1.0));
	vec3 central = mix(hue, daystar.rgb, exp(-orbit * 5.4));
	vec3 filaments = central * (0.13 * ridge + 1.46 * ridge * ridge) * lanes;
	return filaments + starscape(plane, 114.0, t) * ridge * (0.43 + lanes);
}

vec3 arcs(vec2 p, float t, float gas) {
	vec2 q = p - vec2(0.34 * mirror_x(), 0.204);
	float r = length(q) + 0.02 * gas;
	float radius = 0.559 + 0.106 * track();
	float strand = clamp(0.5 + 8.1 * (r - radius), 0.0, 1.0);
	vec3 hue = mix(air.rgb, jewel.rgb, strand);
	hue = mix(hue, daystar.rgb, smoothstep(0.56, 0.98, strand));
	float glints = 0.47 + 0.48 * cos((r - radius) * 397.0 + 4.6 * gas - 1.45 * t);
	float ring = exp(-abs(r - radius) * 25.0) * (0.49 + glints * glints * 0.41);
	ring += exp(-abs(r - radius - 0.105) * 138.0) * 0.18;
	ring += exp(-abs(r - radius + 0.144) * 91.0) * 0.29;
	return hue * ring * (0.36 + 0.58 * gas);
}

// A memory can rise behind the mountains. Refraction grows near the limb
// and the nearer ridges, buildings, cloud shadows and masts occlude it later.
vec3 lunar_window(vec3 sky, vec2 p, float t, float gas) {
	vec2 center = sun_position();
	center.x *= -1.16;
	if (subject == BEACON) {
		center.x = variant_id == 0 ? -0.39 * mirror_x() : 0.061 * mirror_x();
	} else if (subject == DUNES) {
		center.x = -0.514 * mirror_x();
	} else if (subject == ARCADES) {
		center.x = -traverse() * mirror_x();
	}
	center.x = clamp(center.x, -0.5 * extent.x + 0.194, 0.5 * extent.x - 0.194);
	center.y = (-0.193 - 0.061 * sin(PI * voyage.y)) * scale_y();
	float radius = (0.143 + 0.078 * echo_weight) * (0.94 + 0.15 * voyage.z);
	vec2 q = (p - center) / radius;
	float r = length(q);
	float z = sqrt(max(0.0, 1.0 - r * r));
	float a = atan(q.y, q.x + 0.001);
	vec2 uv = q / (0.47 + z);
	vec3 memory = recall(uv + 0.027 * (gas - 0.5));
	float veil = turbulence(q * 4.71 + gas + vec2(0.064 * t, 0.034 * t));
	vec3 crystal = mix(air.rgb, jewel.rgb, 0.5 + 0.5 * cos(2.39 * a + 0.69 * t));
	float glimmer = pow(max(0.0, 1.0 - z), 1.76);
	vec3 body = memory * (0.93 - 0.61 * veil) + nightside.rgb * (0.083 + 0.067 * gas);
	body += crystal * glimmer * 0.51;
	float edge = 1.0 - smoothstep(0.977, 1.006, r);
	float ring = 0.41 * exp(-abs(r - 1.0) * 21.0) + 1.09 * exp(-abs(r - 1.0) * 119.0);
	float side = 0.57 + 0.43 * sin(a - 0.47 * t);
	sky = mix(sky, body, echo_weight * edge);
	sky += mix(crystal, daystar.rgb, 0.59) * ring * echo_weight * side;
	return sky;
}

void fragment() {
	vec2 p = (UV - 0.5) * extent;
	float t = voyage.x;
	vec2 source = sun_position();
	vec2 q = p - source;
	float r = length(q);
	vec2 plane = p + vec2(track() * 0.034, 0.007 * t);
	float gas = turbulence(plane * 3.14 + voyage.z * 21.7);
	float clouds_far = turbulence(plane * 6.76 + 3.16 * gas - vec2(0.013 * t, 0.0));
	float glow = exp(-r * (4.5 - gas));
	float horizon = exp(-abs(p.y - shoreline() + 0.068) * 6.85);
	float dust = square(clouds_far) * square(gas);
	vec3 sky = nightside.rgb * (0.027 + 0.073 * gas);
	sky += (air.rgb * (0.096 * gas + 0.29 * dust) + jewel.rgb * 0.178 * dust) * (0.47 + horizon);
	sky += mix(jewel.rgb, daystar.rgb, 0.61) * horizon * (0.086 + 0.34 * glow);
	sky += daystar.rgb * glow * (0.084 + 0.19 * clouds_far);
	sky += starscape(plane * 0.74, 48.0, t) * 0.59 + starscape(plane, 18.1, t) * 0.74;
	float radius = (vista() ? 0.135 : 0.08) * (0.84 + 0.52 * voyage.z) * mix(1.0, approach(), 0.42);
	float cloud_cover = 0.62;
	if (firmament == MOON) {
		sky = satellite(sky, q, radius * 1.12, 4.47, 2.36 + 1.91 * track(), false);
	} else if (firmament == GIANT) {
		sky = ringed_giant(sky, q, radius * 1.31, t);
		cloud_cover = 0.31;
	} else if (firmament == ECLIPSE) {
		sky = totality(sky, q, radius, t);
		cloud_cover = 0.41;
	} else if (firmament == SISTERS) {
		sky = satellite(sky, q, radius, 3.95, -0.22 + 0.38 * track(), false);
		for (int i = 0; i < 3; i++) {
			float f = float(i);
			float a = 2.71 + 0.48 * f + t * (0.037 + f * 0.017);
			vec2 pos = q - axis(a) * radius * (1.49 + 0.48 * f) * vec2(mirror_x(), 0.71);
			sky = satellite(sky, pos, radius * (0.28 - 0.074 * f), 4.27, f - 0.16, false);
		}
	} else if (firmament == STREAM) {
		sky += streamers(p, t);
		cloud_cover = 0.26;
	} else if (firmament == NEBULA) {
		sky += milky_way(p, t, gas);
		cloud_cover = 0.28;
	} else if (firmament == DAWN) {
		float disk = 1.0 - smoothstep(0.32, 0.339, r / radius);
		float rays = noise(q / max(r, 0.001) * 47.0 + vec2(0.33 * t, 0.0));
		sky += mix(jewel.rgb, daystar.rgb, 0.64) * exp(-r * 4.96) * (0.24 + 0.61 * rays * rays);
		sky += daystar.rgb * (0.95 * exp(-r * 16.0) + 0.84 * disk);
		cloud_cover = 0.92;
	} else {
		sky += arcs(p, t, gas);
		sky = satellite(sky, q, radius * 0.65, 4.42, 0.35, false);
	}
	sky = clouds(sky, p, source, t, cloud_cover);
	if (subject == ISLES) {
		vec2 current = vec2(p.x * 4.7 + 0.19 * t, p.y * 9.36);
		float puff = turbulence(current + 2.1 * gas);
		float foam = turbulence(current * 6.41 + 4.17 * puff - 0.09 * t);
		vec3 sea = mix(nightside.rgb, air.rgb, puff * 0.83 + 0.19 * foam);
		sea = mix(sea, daystar.rgb, square(foam) * 0.59);
		float cloud = smoothstep(0.15, 0.62, p.y + 0.47 * puff + 0.16 * foam);
		sky = mix(sky, sea * (0.16 + 0.29 * puff + 0.18 * foam), cloud);
	}
	if (ocean()) {
		sky = submerged(sky, p, t, gas);
	} else if (subject == GROVE) {
		sky = woodland(sky, p, t, gas);
	}
	if (!vista()) {
		// Leave an opening in the nebula for a sharply defined foreground.
		float strength = smoothstep(0.132, 0.638, length(p * vec2(0.96, 1.18)));
		sky *= mix(0.057, 0.5, strength);
		sky *= 1.0 - smoothstep(0.059, 0.391, p.y);
	}
	if (shared_stage) {
		sky *= 0.63 + 0.34 * smoothstep(0.16, 0.56, length(p));
	}
	if (echo_kind == MOONGLASS) {
		sky = lunar_window(sky, p, t, gas);
	}
	float vignette = 1.0 - smoothstep(0.28, 0.71, length(UV - 0.5));
	sky *= 0.39 + 0.61 * vignette;
	COLOR = vec4(radiance(sky * 0.57, FRAGCOORD.xy), 0.0);
}
