// An extended source behind the hole. Directions come from the end of
// the ray march. A single source can appear on either side of the lens.
// Only its radiance enters the world. It contributes no opaque background.

// Local clock, motion rate (zero hides this layer). The four flow
// channels carry periodic travel, acceleration and the source position.
uniform vec2 u_light_clock;
uniform vec4 u_light_flow;

mat2 sky_rotation(float a) {
	float s = sin(a);
	float c = cos(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

// Allow a small source to elongate into an arc where the mapping loses
// angular resolution. Filter it away where many cells fall into one pixel.
vec3 lensed_cluster(vec2 p, float foot, float density, float size) {
	vec2 cell = p * density;
	vec2 id = floor(cell);
	vec2 seed = eh_hash22(id + density);
	vec2 d = fract(cell) - 0.21 - seed * 0.58;
	float flux = eh_hash12(id + 5.84);
	float mag = pow(flux, 9.0);
	float pix = foot * density;
	float radius = size * (0.028 + 0.036 * mag);
	float w2 = radius * radius + 0.42 * pix * pix;
	float dd = dot(d, d);
	float star = exp(-dd / w2) * radius * radius / w2;
	float glow = exp(-dd * 37.0) * 0.058 * mag;
	float attenuation = (1.0 - smoothstep(0.15, 0.21, max(abs(d.x), abs(d.y)))) * (1.0 - smoothstep(0.21, 0.47, pix));
	vec3 tint = mix(vec3(1.0, 0.49, 0.18), vec3(0.25, 0.61, 1.0), smoothstep(0.12, 0.56, seed.y));
	return tint * (star + glow) * attenuation * (0.054 * flux + 2.71 * mag);
}

// Beyond the finite integration sphere the remaining bend is small.
// Integrate its transverse acceleration along the outgoing tangent.
// This smooths the jumps when adjacent rays take different last steps.
vec3 escaping_light(vec3 x, vec3 velocity, float h2) {
	float speed2 = max(dot(velocity, velocity), 1e-6);
	vec3 ray = velocity * inversesqrt(speed2);
	float r2 = max(dot(x, x), 1.0);
	float u = dot(x, ray);
	float c = max(0.0, u * inversesqrt(r2));
	float tail = 0.5 * h2 * (2.0 + c) / (speed2 * r2 * r2 * (1.0 + c) * (1.0 + c));
	return normalize(ray - (x - u * ray) * tail);
}

// Sample a curved stellar streak in its own trajectory coordinates. The
// earlier positions of its head are at larger radii along the same lane.
vec3 falling_light(vec2 path, float radius, float footprint, float count, float depth, float drift, float surge) {
	float lane = path.x * count;
	float key = mod(floor(lane), count);
	vec2 seed = eh_hash22(vec2(key, count));
	// Quantized speeds make each lane advance by a whole number of
	// 32-cell patterns across the 1024-unit travel wrap.
	float speed = floor((0.219 + 0.52 * seed.y) * depth * 32.0 + 0.5) / 32.0;
	float along = path.y * (0.16 + 0.71 * depth) + drift * speed + seed.x;
	vec2 star = eh_hash22(vec2(key, mod(floor(along), 32.0) + count));
	float power = pow(star.y, 7.0);
	float t = fract(along) - 0.12;
	float dy = fract(lane) - (0.20 + 0.60 * star.x);
	float width = (0.68 + 0.64 * power) * footprint * count / (EH_TAU * radius);
	float w = min(0.12, width);
	float head = 0.009 + 0.022 * power;
	float trail = (0.016 + 0.072 * seed.y) * (0.56 + 0.84 * power) * (0.63 + 2.0 * surge);
	float fade = max(0.0, t) / trail;
	float wake = exp(-fade * (0.68 + 0.4 * fade)) * smoothstep(-head, 0.01, t) * (1.0 - smoothstep(0.54, 0.86, t));
	float core = bell(t / head);
	float flare = bell(dy / (2.7 * w)) * 0.105 * bell(t / (1.9 * head));
	float beam = bell(dy / w) * (core + 0.33 * wake) + flare;
	float cut = (1.0 - smoothstep(0.14, 0.20, abs(dy))) * min(1.0, w / width);
	vec3 tint = mix(vec3(1.0, 0.36, 0.102), vec3(0.075, 0.45, 1.0), smoothstep(0.1, 0.38, seed.x));
	tint += vec3(0.64, 0.61, 0.55) * core * power;
	return tint * cut * beam * (0.009 + 0.78 * power) * (0.42 + 0.71 * surge);
}

// Shear light into bundles along the same paths as the short exposures.
// Integer turns keep the detail continuous across the angular seam.
vec3 light_veil(float turns, float r, float span, float drift, float surge) {
	// Travel wraps after 1024 units. Advance each noise lookup by an
	// integer number of texture tiles over that distance.
	float flow = (r + 0.625 * drift) / 640.0;
	float lod = clamp(log2(max(1.0, 720.0 * span)), 0.0, 6.0);
	vec3 wind = textureLod(noise_tex, vec2(turns * 3.0, flow * 44.0), lod).rgb;
	float bend = (wind.r - 0.47) * 0.033 + (wind.g - 0.36) * 0.009;
	float longitude = turns + bend;
	vec3 light = textureLod(noise_tex, vec2(longitude * 5.0, flow * 28.0 + wind.r * 0.038), lod + 0.4).rgb;
	vec3 lace = textureLod(noise_tex, vec2(longitude * 23.0, flow * 104.0 + wind.g * 0.032), lod + 1.65).rgb;
	vec3 fine = textureLod(noise_tex, vec2(longitude * 39.0 + 0.08 * lace.r, flow * 205.0), lod + 2.6).rgb;
	float bundle = smoothstep(0.43, 0.80, 0.82 * wind.r + 0.26 * wind.g);
	float fibres = smoothstep(0.28, 0.74, 0.61 * light.g + 0.34 * lace.r + 0.19 * light.r);
	float lightness = 0.72 * light.r + 0.28 * lace.g;
	float sheet = pow(lightness, 4.2) * (0.029 + 1.16 * fibres * fibres);
	float highlight = pow(fibres, 3.7) * pow(lace.r, 2.5) * pow(2.0 * fine.r, 3.0);
	float glint = bell((fine.r + 0.19 * lace.g - 0.69) * 21.0);
	float current = (0.05 + 2.34 * glint) * (0.19 + 2.1 * fine.g * fine.g);
	vec3 cool = mix(vec3(0.21, 0.041, 0.75), vec3(0.012, 0.41, 1.0), smoothstep(0.32, 0.76, light.r));
	vec3 tint = mix(cool, vec3(1.0, 0.32, 0.047), smoothstep(0.53, 0.76, wind.b + bend));
	vec3 col = tint * sheet * (0.41 + 0.49 * current);
	col += mix(tint, vec3(0.58, 0.82, 1.0), 0.21) * highlight * (0.084 + 0.52 * current);
	return col * bundle * (0.21 + 0.62 * surge) * smoothstep(1.94, 3.72, r);
}

// The last bundle of light from each direction is squeezed against the
// advancing dark edge. Opposite sides fall at different times.
vec3 last_light(vec2 path, float radius, float pixel, float drift, vec3 sky) {
	float angle = EH_TAU * path.x;
	float travel = u_capture_age - 1.132;
	float weight = u_light_clock.y * smoothstep(0.67, 0.89, u_capture_age) * (1.0 - smoothstep(1.14, 1.40, u_capture_age));
	if (weight < 0.0001) {
		return sky;
	}
	float lod = clamp(log2(max(1.0, pixel * 235.0)), 0.0, 6.0);
	float flight = (radius + 0.625 * drift) / 640.0;
	vec3 bend = textureLod(noise_tex, vec2(path.x * 2.0, flight * 26.0), lod + 0.5).rgb;
	float tilt = 0.14 * sin(angle + 1.7) + 0.16 * cos(2.0 * angle + 1.5);
	float span = max(0.0, radius - 1.14);
	span *= 0.76 + 0.07 * span;
	float fold = travel * 23.0 + span * (1.0 + tilt + 0.82 * (bend.r - 0.5) + 0.32 * (bend.b - 0.28));
	float width = max(0.071, 3.7 * pixel);
	float echo = fold + span * (bend.g - 0.31) * 0.56;
	float after = smoothstep(0.11, 0.76, fold);
	float capture = bell(fold / 0.51);
	float rim = bell(fold / width) + 0.51 * bell(echo / width);
	float heat = 1.0 - smoothstep(1.78, 3.62, radius);
	float source = dot(sky, vec3(0.27, 0.56, 0.17));
	// Edge highlights inherit the individual lanes. The innermost
	// traces cool through gold to the red of the infalling core.
	vec3 tint = mix(vec3(0.15, 0.63, 1.0), vec3(1.0, 0.27, 0.035), heat);
	vec3 shifted = mix(sky, tint * source * 1.38, 0.84 * heat);
	vec3 light = shifted * (1.0 + 6.2 * capture + 16.5 * rim);
	light += tint * rim * smoothstep(0.003, 0.046, source) * (0.045 + 0.16 * bend.g);
	return mix(sky, light * (1.0 - 0.99 * after), weight);
}

vec3 collapsing_stars(vec2 sp, float r, float pix, float surge, float drift) {
	if (r <= 1.18) {
		return vec3(0.0);
	}
	float a = atan(sp.y, sp.x + 1e-7);
	float offset = max(0.31, r - 0.90);
	float twist = -0.78 * log(offset * 0.34) + 0.46 / offset;
	float slope = r / offset * (0.78 + 0.46 / offset);
	vec2 first = vec2((a - twist) / EH_TAU, r);
	vec2 second = vec2((a - 0.76 * twist) / EH_TAU, r);
	vec3 col = falling_light(first, r, pix * length(vec2(1.0, slope)), 159.0, 0.91, drift, surge);
	col += 0.58 * falling_light(second, r, pix * length(vec2(1.0, 0.76 * slope)), 307.0, 1.24, drift, surge);
	float span = pix * length(vec2(1.0, slope)) / (EH_TAU * r);
	col += light_veil(first.x, r, span, drift, surge);
	return last_light(first, r, pix, drift, col * smoothstep(1.18, 2.43, r));
}

// Resolve the nucleus through the same source-plane map as the arms.
// The mirror image has reversed parity. Its diffraction spikes curve too.
vec3 quasar_light(vec2 d, float foot) {
	vec2 u = sky_rotation(0.24) * d;
	float rr = dot(u, u);
	float w = max(0.00061, 0.74 * foot);
	float spike = bell(u.y / w) * exp(-abs(u.x) * 58.0);
	spike += 0.52 * bell(u.x / w) * exp(-abs(u.y) * 89.0);
	vec2 v = 0.7071 * vec2(u.x - u.y, u.x + u.y);
	spike += 0.17 * (bell(v.x / w) + bell(v.y / w)) * exp(-106.0 * length(v));
	float core = exp(-rr / (2.5e-6 + w * w)) * 3.2;
	vec3 rays = vec3(0.48, 0.79, 1.0) * (0.87 * spike + core) * (0.00061 / w);
	return rays + vec3(1.0, 0.49, 0.16) * 0.84 * exp(-length(u) * 221.0);
}

vec3 folded_space(vec3 ray, vec3 east, float gap, vec2 radial) {
	float z = dot(ray, u_fwd);
	vec2 p = vec2(dot(ray, east), dot(ray, cross(east, u_fwd))) / max(0.6, 0.5 + 0.5 * z);
	float t = u_light_clock.x;
	float shadow_units = max(length(radial), 0.6);
	vec2 unit = radial / shadow_units;
	float a = atan(radial.y, radial.x + 1e-6);
	float onset = smoothstep(1.45, 6.25, shadow_units);
	float local_age = u_capture_age + onset * (0.16 + 0.027 * sin(a * 3.0));
	float sweep = u_light_clock.y * smoothstep(0.72, 1.14, local_age) * (1.0 - smoothstep(1.15, 1.33, u_capture_age));
	float throat = 1.0 / shadow_units;
	float pressure = sweep * (0.12 + 0.63 * throat);
	float twist = (0.33 + 2.4 * sweep) * throat;
	pressure *= 1.0 + 0.18 * sin(a * 2.0 + twist * 2.1);
	p += unit * pressure;
	// Keep the initial source beside the infalling body on narrow
	// displays. Rotate the source plane, preserving image parity.
	float portrait = 1.0 - smoothstep(0.76, 1.43, u_aspect);
	p = sky_rotation(twist - 1.81 * portrait) * p;
	float pinch = smoothstep(0.69, 1.0, u_aspect) * (1.0 - smoothstep(1.23, 1.72, u_aspect));
	vec2 center = u_light_flow.zw * (1.0 - 0.72 * pinch);
	float tilt = 0.28 * cos(t * 0.38) + 0.19;
	vec2 q = sky_rotation(tilt) * (p - center);
	q.y *= 2.7;
	float r = length(q);
	float foot = max(length(dFdx(p)), length(dFdy(p)));
	float spin = -1.76 * log(0.015 + r) + 0.15 * t;
	vec2 disk = sky_rotation(spin) * q;
	// Filter in the rotating galaxy's plane. A pixel can span many
	// more source texels on one side of the Einstein arc than the other.
	float plane = max(length(dFdx(disk)), length(dFdy(disk)));
	float lod = clamp(log2(max(1.0, plane * 450.0)), 0.0, 6.2);
	vec2 warp = textureLod(noise_tex, disk * 0.78 + 0.72, lod).rg - vec2(0.51, 0.31);
	vec2 arm = disk + 0.064 * warp;
	vec3 gas = textureLod(noise_tex, arm * 1.93 + 0.11, lod + 0.92).rgb;
	vec3 mist = textureLod(noise_tex, arm * 5.8 + gas.rg * 0.13, lod + 2.36).rgb;
	vec3 knots = textureLod(noise_tex, arm * 12.42 + 0.16 * mist.rg, lod + 3.37).rgb;
	float lane = arm.y / (0.014 + r * 0.38);
	float spine = bell((lane + 0.24 * (gas.g - 0.34)) * 3.2);
	float band = bell(lane * 0.9) * exp(-r * 6.8);
	float dust = smoothstep(0.19, 0.59, 0.52 * gas.g + 0.48 * mist.g);
	float web = 0.3 * mist.b + 0.16 * gas.r + 0.54 * knots.g;
	float traces = (0.046 + 1.55 * dust) * (0.02 + 5.7 * web * web * web);
	vec3 ice = mix(vec3(0.20, 0.043, 0.67), vec3(0.009, 0.44, 1.0), smoothstep(0.13, 0.68, gas.r + 0.38 * warp.x));
	vec3 nebula = mix(ice, vec3(0.95, 0.42, 0.13), smoothstep(0.48, 0.80, gas.g + 0.14 * mist.r));
	vec3 col = nebula * band * traces * 0.56;
	col += vec3(0.22, 0.54, 1.0) * band * spine * traces * 0.45;
	col += vec3(0.05, 0.17, 0.54) * exp(-r * 6.3) * (0.26 + dust) * pow(mist.r, 3.0) * 0.39;
	float heart = length(vec2(q.x, 0.58 * q.y));
	col += vec3(0.74, 0.91, 1.0) * (0.078 * exp(-heart * 29.0) + 0.35 * exp(-heart * 283.0));
	col += quasar_light(p - center, foot);
	vec2 field = p + vec2(0.030 * sin(t * 0.23), 0.02 * cos(t * 0.32));
	vec3 stars = lensed_cluster(field, foot, 53.0, 0.96);
	// Fine clusters merge into the dust on the smaller ray targets.
	if (u_disk_layers > 2) {
		stars += lensed_cluster(field + 4.22, foot, 138.0, 1.18) * 0.82;
		stars += lensed_cluster(arm, plane, 124.0, 1.42) * band * 2.4;
	}
	col += stars * (0.48 + 1.94 * band * dust);
	float eclipse_far = smoothstep(1.052, 1.19, local_age) * (1.0 - smoothstep(1.25, 1.46, u_capture_age + 0.053 * onset));
	return col * (1.0 - 0.996 * eclipse_far * u_light_clock.y) * smoothstep(0.14, 0.69, z) * smoothstep(0.18, 0.48, gap);
}
