// One pixel projected onto the tangent plane. This also works inside the
// divergent ray loop where screen-space derivatives would be undefined.
vec2 tangent_footprint(vec3 normal, vec3 ray, float depth, float px, vec3 frequency) {
	float denom = min(-0.025, dot(normal, ray));
	vec3 grad = frequency - normal * dot(frequency, ray) / denom;
	return abs(grad.xy) * px * depth * (LENS / PIXEL_COVERAGE);
}

// A warped pair of wave trains develops forked crests. Return a slope
// in world space, not a painted stripe: both light and view see the relief.
vec3 bed_normal(vec3 p, vec3 n, vec3 ray, float depth, float px, float apron, float patchiness) {
	vec3 k = vec3(99.0, 14.0, 38.0);
	float width = length(tangent_footprint(n, ray, depth, px, k));
	float coverage = 1.0 - smoothstep(1.0, 3.0, width);
	if (coverage < 0.001 || apron < 0.01) {
		return n;
	}
	vec2 st = p.xz;
	vec2 q = vec2(st.x + st.y * 0.37, st.y - st.x * 0.37);
	float curl = noise2(q * vec2(2.4, 4.8));
	float bed = noise2(st * 1.9 + 14.4);
	float bed_phase =
	    dot(p, k) + 12.0 * bed + 5.5 * curl + 1.43 * noise2(q * 11.0) + 0.65 * noise2(q * vec2(30.4, 18.2));
	float offset = dot(q, vec2(-16.2, 7.9)) + 13.0 * patchiness;
	float blend = smoothstep(0.16, 0.85, noise2(q * 3.1 + 7.4));
	// The steep lee side occupies less of each cycle. Filter each harmonic
	// independently as the footprint lengthens at a grazing angle.
	vec2 w = vec2(bed_phase, bed_phase + offset);
	vec2 profile = sin(w) - 0.46 * cos(2.0 * w) * (1.0 - smoothstep(0.6, 1.6, width));
	float amplitude = mix(0.14, 1.0, smoothstep(0.22, 0.69, patchiness));
	float slope = mix(profile.x, profile.y, blend) * coverage * apron * amplitude;
	vec3 tangent = normalize(k - n * dot(k, n));
	return normalize(n + tangent * slope * 0.104);
}

// Travel across a particle cell during a 1/120 s exposure.
float sand_shutter() {
	return wind_speed * HOP_SPEED * 29.0 / 120.0;
}

// Interpolate between lattice samples in advected time. The newest
// interval runs from the last saved launch to the live gust at the lip.
float launch_wind(float age) {
	float slot = age * gust_grid.x - gust_grid.y;
	if (slot < 0.0) {
		return mix(gust_history[0], gust, -slot / max(gust_grid.y, 0.00001));
	}
	int last = gust_history.length() - 1;
	slot = min(slot, float(last));
	int i = min(last - 1, int(slot));
	return mix(gust_history[i], gust_history[i + 1], slot - float(i));
}

float flow_packet(float path, float z) {
	return noise2(vec2(path * 1.64, z * 1.83));
}

vec3 sand_light(vec3 p, vec3 normal, vec2 illumination, float lip, vec3 ray, float z, float px, float t) {
	float visibility = illumination.x;
	float sky = illumination.y;
	vec3 sun = normalize(SUN_DIRECTION);
	vec3 view = normalize(-ray);
	float facing = clamp(dot(normal, view), 0.0, 1.0);
	float direct = max(dot(normal, sun), 0.0);
	float bed = dust(p.xz * vec2(1.11, 1.43));
	float patchiness = dust(p.xz * vec2(3.1, 1.97) + 12.7);

	float ridge = p.x - crest_x(p.z);
	float spine = exp(-abs(ridge) * 2.2) * (1.0 - smoothstep(0.05, 0.27, abs(crest_height(p.z) - p.y)));
	// Resolve the sharp outline below the resolution of the baked field.
	// Blending its height mask directly would imprint the texel grid here.
	lip = mix(lip, exp(-24.0 * abs(ridge)), smoothstep(0.79, 0.945, spine));
	float supply = flow_packet(-ridge - DRIFT_SPEED * t, p.z);
	float relief = smoothstep(0.15, 0.9, noise2(p.xz * vec2(5.4, 8.3)));
	float ridge_light = lip * (0.17 + 0.75 * spine * (0.59 + 0.38 * supply + 0.17 * relief));
	float slope = smoothstep(0.035, 0.38, abs(ridge));
	float apron = (1.0 - spine * (1.0 - slope)) * (1.0 - smoothstep(0.35, 0.86, -normal.x));
	vec3 micro = bed_normal(p, normal, ray, z, px, apron, patchiness);
	float ndl = max(0.0, mix(direct, dot(micro, sun), smoothstep(0.0, 0.21, direct)));
	float micro_sky = clamp(1.0 + 3.74 * (micro.y - normal.y) + 0.48 * dot(micro - normal, view), 0.57, 1.32);
	float light = pow(ndl, 0.66) * visibility * (0.98 + 0.13 * (patchiness - 0.5) + 0.38 * (1.0 - micro_sky));
	float grazing = 1.0 - facing;
	vec3 shade = mix(vec3(0.015, 0.028, 0.078), vec3(0.117, 0.195, 0.312), normal.y * 0.53 + 0.11 * p.y);
	shade += vec3(0.178, 0.095, 0.057) * grazing * grazing;
	shade += vec3(0.157, 0.074, 0.036) * spine * spine;
	// Warm reflection from the neighboring sunlit slopes competes with the
	// blue skylight. The light is strongest on the upper lee face.
	float bounce = smoothstep(0.1, 0.88, normal.x) * smoothstep(0.1, 1.34, p.y);
	shade += vec3(0.11, 0.037, 0.009) * bounce;
	shade *= (0.82 + 0.32 * bed + 0.94 * (micro_sky - 1.0)) * sky;
	shade += vec3(0.119, 0.056, 0.029) * (1.0 - sky) * (0.35 + 0.65 * normal.y);
	vec3 col = shade;
	col += vec3(1.44, 0.542, 0.155) * light;
	col += vec3(0.34, 0.53, 0.30) * light * light;
	// A broad reflection from the larger facets sits under the pinpricks
	// of individual grains. It travels over the relief with the camera.
	vec3 half_angle = normalize(view + sun);
	float specular = pow(max(0.0, dot(micro, half_angle)), 29.0);
	col += vec3(0.42, 0.28, 0.164) * specular * visibility * (0.26 + 0.82 * patchiness);
	col += vec3(0.52, 0.29, 0.11) * pow(grazing, 7.0) * (0.16 + 0.84 * visibility);
	col += vec3(0.72, 0.41, 0.23) * ridge_light + vec3(0.65, 0.61, 0.39) * ridge_light * ridge_light;
	// Sand skimming up the stoss slope feeds the airborne sheet at the lip.
	float width = px * z;
	if (ridge > -0.09 && ridge < 2.6 && p.z < 8.0) {
		float path = -ridge - DRIFT_SPEED * t;

		float track = p.z + 0.065 * sin(p.x * 3.0 + p.z * 2.5) + 0.028 * bed;
		float streams = dust(vec2(path * 1.8, track * 25.0));
		float veil = smoothstep(0.32, 0.79, streams) * smoothstep(0.2, 0.85, supply);
		float reach = smoothstep(-0.09, 0.04, ridge) * (1.0 - smoothstep(0.14, 2.6, ridge));
		reach *= smoothstep(0.24, 0.96, p.y) * smoothstep(0.0, 0.25, direct) * visibility;
		float salt = grains(vec2((-ridge - HOP_SPEED * t) * 29.0, track * 98.0), clamp(62.0 * width, 0.051, 0.13),
		                    t, sand_shutter());
		float line = noise2(vec2(path * 4.6, track * 84.0));
		col += vec3(1.0, 0.73, 0.39) * reach * (0.19 + 0.11 * gust) * (veil * (0.38 + 1.5 * line) + 1.9 * salt);
	}
	// After impact the last short hops slow down and fan out on the
	// slip face. Keep the launch time continuous with the ballistic pass.
	if (ridge < -0.41 && ridge > -1.23 && p.z < 7.45) {
		float run = max(0.0, -ridge - 0.66);
		float arc = -ridge + 2.42 * run * run;
		float history = launch_wind(arc / HOP_SPEED);
		float path = arc - HOP_SPEED * t;
		float track = p.z + run * (0.24 * (bed - 0.5) + 0.07 * normal.z);
		float taper = smoothstep(0.41, 0.74, -ridge) * (1.0 - smoothstep(0.83, 1.23, -ridge));
		taper *=
		    smoothstep(0.09, 0.47, -normal.x) * smoothstep(2.5, 3.3, p.z) * (1.0 - smoothstep(6.1, 7.45, p.z));
		float packet = flow_packet(path, p.z);
		float channels = dust(vec2(path * 3.9, track * 44.0));
		float sparse = smoothstep(0.35, 0.79, channels) * (0.22 + 0.78 * packet);
		float beads =
		    grains(vec2(path * 29.0, track * 95.0), clamp(65.0 * width, 0.051, 0.128), t, sand_shutter());
		col += vec3(0.54, 0.31, 0.16) * taper * (0.38 + 0.62 * history) * sparse * (0.29 + 1.28 * beads);
	}
	if (width < 0.009) {
		vec2 grain_uv = (p.xz + vec2(0.11, 0.42) * p.y) * 161.0;
		float grain = 0.67 * noise2(grain_uv) + 0.33 * noise2(grain_uv * 1.73);
		float amount = (1.0 - smoothstep(0.002, 0.009, width)) * smoothstep(0.03, 0.35, facing);
		col *= 1.0 + (grain - 0.5) * 0.57 * amount;
		// A sparse population of reflective facets changes with the eye,
		// while the mineral grains themselves stay locked to the surface.
		float facet = noise2(grain_uv * 0.63 + view.xz * 3.0);
		float glint = smoothstep(0.76, 0.96, grain) * smoothstep(0.44, 0.85, facet);
		col += vec3(1.22, 0.91, 0.54) * glint * amount * (0.088 + 0.912 * visibility) * (1.0 + 0.72 * specular);
	}
	col = star_sand(col, p, ridge, lip, width, t, bed, patchiness);
	// Compress the hottest part of the shoulder without clipping the troughs.
	vec3 excess = max(vec3(0.0), col - 0.74);
	return min(col, vec3(0.74)) + 0.34 * (1.0 - exp(-excess / 0.34));
}
