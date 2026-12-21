// Convolve a narrow filament with the footprint of one ray step.
// Widen its profile at a grazing angle without adding energy.
float strand(float x, float width, float variance) {
	float scale = inversesqrt(width * width + variance);
	return width * scale * bell(x * scale);
}

// In the rotating frame the gas leaves each star in a broad trailing
// arm. Radial shear wraps the outer stream into a second, finer turn.
vec4 tidal_layer(vec3 hit, vec3 offset, float altitude, float width, float heat, vec2 step_xz) {
	float age = binary_orbit.x;
	float r = length(hit.xz);
	vec2 local = spin(hit.xz, -binary_orbit.z);
	vec2 wrapped = spin(local, tail_lag(r));
	float side = smoothstep(-0.23, 0.23, wrapped.y);
	float height = altitude + 0.054 * sin(3.8 * wrapped.x + 0.78 * age) * sin(3.16 * r);
	vec3 q = vec3(wrapped.x * 2.83, r * 2.74 - age * 0.48, wrapped.y + altitude * 1.34) + offset;
	float a = cloud_sample(q) - 0.5;
	float b = cloud_sample(q.zxy * 2.53 + 1.5 * a) - 0.5;
	float c = cloud_sample(q.yzx * 6.43 + 1.6 * b + 1.23 * a) - 0.5;
	float d = cloud_sample(q * 17.89 + 1.37 * c + 1.65 * b) - 0.5;
	float f = a + 0.62 * b + 0.27 * c + 0.11 * d;
	float clumping = smoothstep(-0.31, 0.45, f);
	float field = wrapped.x + (a * 0.82 + b * 0.48 + c * 0.23 + d * 0.07) * width;
	float lateral = field / width;
	float dr = dot(hit.xz, step_xz) / max(0.01, r);
	float dx = spin(step_xz, tail_lag(r) - binary_orbit.z).x - wrapped.y * tail_gradient(r) * dr;
	float variance = 0.18 * dx * dx / (width * width);
	float fog = strand(lateral, 0.617, variance) * bell(height / (0.16 + width * 0.38));
	float band = strand(lateral + 0.12 * b, 0.21, variance) + 0.54 * strand(lateral - 0.35 - 0.16 * a, 0.086, variance);
	float braid = strand(lateral + 0.28 + 0.25 * c, 0.075, variance) * (0.6 + d);
	float knots = bell((f - 0.19) * 15.2) + 0.47 * bell((b + 0.59 * c - 0.12) * 21.7);
	float line = (band + braid) * bell((height + 0.12 * b) / (0.086 + 0.12 * width));
	float inner = smoothstep(0.68, 1.13, r + 0.08 * (2.0 * side - 1.0));
	float tail = inner * (1.0 - smoothstep(1.33, 4.35, r + 0.37 * f));
	float density = (0.14 + 0.91 * clumping) * tail;
	float wave = 0.5 + 0.5 * sin(21.7 * r + 5.42 * f - 5.2 * age);
	float haze = (0.017 + 0.026 * wave * wave) * bell(height * 5.7) * density;
	vec3 blue = mix(vec3(0.098, 0.094, 0.72), vec3(0.051, 0.62, 1.13), 0.47 + a);
	vec3 amber = mix(vec3(0.64, 0.027, 0.29), vec3(1.18, 0.54, 0.11), 0.53 + b);
	vec3 tint = mix(amber, blue, side);
	vec3 fire = mix(vec3(1.27, 0.68, 0.25), vec3(0.23, 0.73, 1.31), side);
	vec3 gas = tint * ((0.23 + 0.49 * knots + 0.37 * clumping) * fog * density + haze);
	gas += mix(fire, vec3(1.0, 0.92, 1.0), clumping * 0.42) * line * density * (0.64 + 0.46 * c);
	// A twisted reconnection layer straddles the neutral point. Its
	// footpoints stay on opposite sides of the two facing surfaces.
	float along = (local.y + 1.08) * 0.5;
	float envelope = pulse_window(along, vec4(0.0, 0.11, 0.89, 1.0));
	float twist = along * 11.9 - age * 2.69 + a * 1.7;
	float spine = local.x + 0.17 * sin(6.28 * along) + 0.045 * f;
	vec2 bridge = vec2(spine, altitude) + 0.076 * vec2(cos(twist), sin(twist));
	float thread = bell(length(bridge) * 19.0) + 0.46 * bell(length(bridge - 0.1 * vec2(cos(twist), sin(twist))) * 32.0);
	float streamer = bell(length(vec2(spine, altitude)) * 6.6) * (0.05 + 0.79 * clumping * clumping);
	vec3 ion = mix(vec3(1.13, 0.22, 0.082), vec3(0.074, 0.54, 1.25), along);
	float discharge = smoothstep(-21.0, -6.0, age) * (1.0 - smoothstep(-0.1, 0.18, age));
	gas += (ion * streamer + vec3(0.65, 0.62, 1.0) * thread * (0.35 + 0.54 * knots)) * envelope * discharge * 1.59;
	float extinction = 0.71 * density * fog * (1.0 - clumping);
	return vec4(gas * (0.64 + 0.56 * heat), extinction);
}

// A thin, turbulent sheet inside the thick arms. Evaluate the sharp
// folds where each ray intersects the sheet to avoid banding at a
// grazing angle. Noise is stretched along the outgoing material.
vec3 tidal_folds(vec2 p, vec3 offset) {
	float t = binary_orbit.x;
	float r = length(p);
	if (r > 4.53 || r < 0.47) {
		return vec3(0.0);
	}
	vec2 arm = spin(p, tail_lag(r) - binary_orbit.z);
	float side = smoothstep(-0.24, 0.24, arm.y);
	vec3 q = vec3(arm.x * 3.5, r * 4.33 - 1.12 * t, arm.y * 1.47) + offset;
	float a = cloud_sample(q) - 0.5;
	float b = cloud_sample(q.zxy * 2.4 + a * 1.69) - 0.5;
	float c = cloud_sample(q.yzx * 5.88 + a * 1.41 + b * 1.84) - 0.5;
	float d = cloud_sample(q * 16.5 + b * 2.11 + c * 1.61) - 0.5;
	float e = cloud_sample(q.zxy * 38.0 + c * 1.55 + d * 1.36) - 0.5;
	float f = a + 0.67 * b + 0.28 * c + 0.115 * d + 0.041 * e;
	float depth = arm.x / (0.20 + 0.37 * r) + f * 0.79;
	float vein = shock(depth * 0.52 + 0.22 * c + 0.086 * d, 0.034);
	vein += shock(depth + 0.49 + 0.13 * b + 0.033 * d, 0.045);
	float ridge = bell((f - 0.18) * 15.9) + 0.49 * bell((b + 0.49 * c - 0.13) * 32.0);
	float pocket = smoothstep(-0.34, 0.49, a + 0.63 * b + 0.46 * c);
	float stream = bell(depth * 0.91) * (0.19 + 0.61 * ridge + 0.28 * d);
	float start = smoothstep(0.69, 1.09, r + (side - 0.5) * 0.16);
	float edge = (1.0 - smoothstep(1.31, 4.1, r + f * 0.89)) * start;
	vec3 edge_tint = mix(vec3(0.85, 0.054, 0.14), vec3(0.12, 0.15, 1.04), side);
	vec3 tint = mix(vec3(1.11, 0.57, 0.16), vec3(0.093, 0.79, 1.19), side);
	vec3 light = mix(edge_tint, tint, pocket) * stream + (tint + 0.19) * vein * 0.66;
	float shockwave = 0.5 + 0.5 * cos(23.41 * r - 3.3 * t + 4.15 * f);
	light += edge_tint * 0.26 * pow(shockwave, 5.0) * ridge * (0.5 + e);
	return light * edge * (0.095 + 0.93 * pocket) * (0.71 + 0.49 * e);
}

// Sample adjacent layers front to back across the tilted orbital plane.
// The finite column keeps both arms volumetric as the camera climbs.
vec4 tidal_streams(vec3 eye, vec3 ray, float jitter) {
	float age = binary_orbit.x;
	float strength = pulse_window(age, vec4(-24.0, -17.0, 0.18, 3.34));
	vec3 camera = (eye / stellar_radii.x - binary_centre()) / tail_radius();
	float slope = abs(ray.y);
	if (slope < 0.012 || strength <= 0.0) {
		return vec4(0.0, 0.0, 0.0, 1.0);
	}
	vec3 offset = vec3(seed_offset(), 0.074 * seed);
	float heat = smoothstep(-12.0, 0.0, age);
	vec3 light = vec3(0.0);
	float transmission = 1.0;
	const int LAYERS = 19;
	float dh = 0.795 / float(LAYERS);
	vec2 step_xz = ray.xz * (dh / slope);
	float ds = 4.65 / float(LAYERS) * strength * smoothstep(0.012, 0.31, slope) / (0.52 + 0.64 * slope);
	for (int i = 0; i < LAYERS; i++) {
		float h = (float(i) + 0.5 - float(LAYERS) * 0.5 + 0.23 * jitter) * dh * sign(ray.y);
		float depth = (h - camera.y) / ray.y;
		vec3 hit = camera + ray * depth;
		float radius = length(hit.xz);
		if (depth < 0.0 || radius > 4.68) {
			continue;
		}
		float spread = 0.21 + 0.14 * radius + 0.16 * heat;
		vec4 fog = tidal_layer(hit, offset, h, spread, heat, step_xz);
		light += transmission * fog.rgb * ds;
		transmission *= exp(-ds * fog.a);
	}
	float plane = -camera.y / ray.y;
	if (plane > 0.0) {
		vec3 point = camera + ray * plane;
		vec3 folds = tidal_folds(point.xz, offset);
		light += folds * strength * (0.79 + 0.56 * heat) * smoothstep(0.082, 0.55, slope);
	}
	return vec4(light, transmission);
}
