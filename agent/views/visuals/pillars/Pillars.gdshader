shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Front-to-back integration of dusty gas lit by a cluster beyond the pillars.
// Alpha carries optical coverage into the high-resolution stellar pass.
#include "res://agent/views/visuals/pillars/PillarsCamera.gdshaderinc"

uniform vec2 render_size;
uniform float seed;
uniform float activity;
uniform float flare;
uniform float echo_progress;
uniform float failure_tint;
uniform vec4 amber_tint : source_color;
uniform vec4 teal_tint : source_color;
uniform vec4 crimson_tint : source_color;
uniform vec4 dust_tint : source_color;
uniform vec4 front_tint : source_color;
uniform vec4 failure_color : source_color;
uniform int spot_count;
uniform vec4 spot_shape[8]; // UV centre, cavity radius, energy

uniform sampler3D lattice : filter_linear, repeat_enable;

float lattice_noise(vec3 p) {
	return textureLod(lattice, p * (1.0 / 64.0), 0.0).r - 0.5;
}

float fbm(vec3 p) {
	return lattice_noise(p) + 0.52 * lattice_noise(p * 2.08 + 8.2) + 0.28 * lattice_noise(p * 4.23 + 2.1)
		+ 0.15 * lattice_noise(p * 8.65 - 3.2) + 0.08 * lattice_noise(p * 17.6);
}

// Each head shelters a fluted taper. Branches have separate depths.
float column(vec3 p, vec3 head, float radius, float tilt) {
	vec3 d = p - head;
	float h = max(-d.y, 0.0);
	d.x += h * tilt;
	d.y = max(d.y, 0.0) * 0.84;
	float neck = radius * (1.0 - 0.25 * smoothstep(0.0, radius * 2.5, h));
	return neck + h * (0.07 + h * 0.14) - length(d);
}

float cliffs(vec3 p) {
	float a = column(p, vec3(-0.29, 0.39, -0.07), 0.108, 0.79);
	a = max(a, column(p, vec3(-0.23, 0.14, -0.19), 0.052, 0.98));
	a = max(a, column(p, vec3(-0.64, 0.23, 0.06), 0.047, 0.72));
	a = max(a, column(p, vec3(-0.13, 0.49, -0.04), 0.032, 1.15));
	a = max(a, column(p, vec3(-0.42, 0.38, -0.12), 0.044, 0.57));
	float b = column(p, vec3(0.14, 0.164, 0.34), 0.108, 0.54);
	b = max(b, column(p, vec3(0.31, -0.07, 0.26), 0.063, 0.53));
	float c = column(p, vec3(0.54, -0.17, -0.31), 0.106, -0.13);
	c = max(c, column(p, vec3(0.42, -0.13, -0.41), 0.035, -0.43));
	c = max(c, column(p, vec3(0.78, 0.04, -0.18), 0.063, -0.28));
	return max(a, max(b, c));
}

float erosion(vec3 q) {
	vec3 warp = vec3(lattice_noise(q * 3.8), lattice_noise(q * 3.8 + 7.7), lattice_noise(q * 3.8 - 3.2));
	return 0.093 * fbm(q * 6.7 + warp * 1.55) + 0.13 * warp.x;
}

// A light echo only illuminates scattering material. Suppress both ends
// of the travel so triggering and retiring the pulse are continuous.
float echo(float distance_to_star) {
	float envelope = smoothstep(0.0, 0.12, echo_progress) * (1.0 - smoothstep(0.75, 1.0, echo_progress));
	float delta = distance_to_star - echo_progress * 2.7;
	return envelope * exp(-delta * delta * 27.0);
}

// Wind piles up translucent sheets around the cavity. Seen edge-on they
// form braided arcs. The blue inner front overtakes pockets of warmer gas.
vec3 wind_front(vec2 p, vec3 offset, vec2 orbit) {
	vec2 v = (p - CLUSTER.xy) * vec2(0.87, 1.12);
	vec3 q = vec3(v, orbit.x * 0.045) + offset;
	vec2 fold = vec2(fbm(q * 2.2), fbm(q * 2.2 + 15.0));
	vec3 twisted = q + vec3(fold * 0.15, 0.03 * orbit.y);
	float crimp = fbm(twisted * 5.3);
	float silk = fbm(twisted * 19.0 + crimp * 1.2);
	float r = length(v + fold * 0.17) + crimp * 0.115 + silk * 0.032;
	float t = smoothstep(-0.39, 0.55, fold.y + 0.57 * crimp);
	float inner = abs(r - 0.61 - 0.09 * fold.x);
	float outer = abs(r - 0.94 + 0.075 * crimp);
	float veil = exp(-inner * 16.0) * (0.46 + silk * 0.35);
	float threads = exp(-inner * 156.0) + 0.47 * exp(-abs(inner - 0.026) * 134.0);
	vec3 blue = mix(vec3(0.04, 0.15, 0.49), vec3(0.20, 0.96, 1.0), t);
	vec3 ion = blue * (veil + threads * 0.85) * (0.24 + t);
	float hot = exp(-outer * 125.0) + 0.4 * exp(-outer * 19.0);
	ion += vec3(1.0, 0.34, 0.09) * hot * (1.2 - t) * (0.55 + silk);
	// A short flash illuminates a corrugated shell in two spectral bands.
	// Its leading edge is warm, its broader cooling wake is blue-green.
	float progress = echo_progress * 2.7;
	float envelope = smoothstep(0.0, 0.09, echo_progress) * (1.0 - smoothstep(0.63, 0.97, echo_progress));
	float radius = length(v) + (crimp * 0.13 + silk * 0.058) * min(1.0, progress);
	float front = radius - progress;
	float rim = exp(-abs(front) * 105.0);
	float wake = exp(-abs(front + 0.068 - 0.056 * silk) * 26.0);
	float sparks = max(0.0, 0.55 + 0.8 * silk + 0.37 * crimp);
	vec3 flash = vec3(1.0, 0.47, 0.19) * rim * (1.1 + 0.62 * fold.y);
	flash += vec3(0.048, 0.76, 1.0) * wake * (0.54 + 0.42 * t);
	return ion * (2.0 + 2.15 * echo(r)) + flash * envelope * sparks;
}

vec3 far_sky(vec2 p, vec2 star, vec3 offset, vec2 orbit, out float haze) {
	vec3 q = vec3(p, 0.0) + offset;
	vec2 swirl = vec2(fbm(q * 2.0), fbm(q * 2.0 + 13.1));
	vec3 flow = q + vec3(swirl * 0.35, orbit.y * 0.06);
	float billow = fbm(flow * 3.8);
	float g = fbm(flow * 9.0 + billow * 2.7);
	float r = length((p - star) * vec2(0.87, 1.1) + swirl * 0.23);
	float wave = r + billow * 0.14 + g * 0.055;
	float veil = exp(-abs(wave - 0.72) * 8.0);
	float filament = exp(-abs(wave - 0.75) * 58.0);
	float gas = smoothstep(-0.65, 0.85, billow + 0.6 * g);
	vec3 cold = vec3(0.006, 0.012, 0.047) + (vec3(0.01, 0.43, 0.62) + teal_tint.rgb * 0.66) * gas * gas;
	vec3 warm = mix(vec3(0.026, 0.01, 0.039), vec3(0.67, 0.13, 0.08), gas * gas);
	vec3 sky = mix(cold, warm, smoothstep(0.52, 1.17, wave));
	sky += vec3(0.55, 0.2, 0.47) * veil * gas + vec3(1.1, 0.43, 0.16) * filament * gas;
	// The cluster backlights holes in the gas. Each opening projects a fan
	// of light that widens with distance from the stars.
	vec2 v = p - star;
	vec2 dir = v / max(length(v), 0.001);
	float shaft = fbm(vec3(dir * 8.0, orbit.x * 0.22) + offset);
	float shaft_mask = smoothstep(0.035, 0.16, r) * exp(-r * 2.5);
	sky += vec3(0.23, 0.68, 1.0) * pow(0.72 + 0.61 * shaft, 5.0) * 1.6 * shaft_mask;
	sky += vec3(0.08, 0.37, 0.78) * exp(-r * 4.0) * (0.65 + 3.0 * gas);
	sky += vec3(0.16, 0.54, 0.93) * echo(wave) * (0.25 * veil + filament) * gas;
	haze = 0.15 + 0.3 * gas + 0.15 * veil;
	return sky;
}

// The near wall is grazed by a line of sight across a second, much larger
// cavity. Trace it in its own plane so its edge sweeps past the distant peaks.
vec4 near_wall(vec2 xy, vec3 offset, vec2 orbit) {
	vec3 q = vec3(xy * vec2(1.0, 1.28), 0.02 * orbit.y) + offset + 19.0;
	vec2 curl = vec2(fbm(q * 2.6), fbm(q * 2.6 - 5.3));
	vec3 lane = q + vec3(curl * 0.20, 0.0);
	float rolls = fbm(lane * 5.5);
	float grain = fbm(lane * 17.0 + rolls);
	float cloud = 0.56 * rolls + 0.26 * grain + 0.16 * fbm(lane * 43.0 + grain);
	float bank = -xy.y - 0.63 + 0.44 * xy.x + 0.12 * sin(xy.x * 8.0 + 1.1);
	float arch = xy.y - 0.85 - xy.x * 0.49 + 0.1 * sin(5.0 * xy.x);
	float edge = max(bank, arch) + 0.17 * cloud + 0.16 * curl.y;
	float body = smoothstep(-0.08, 0.06, edge);
	float rim = exp(-abs(edge + 0.02) * 59.0);
	float bloom = exp(-abs(edge) * 14.0);
	vec3 color = mix(vec3(0.009, 0.004, 0.026), vec3(0.23, 0.054, 0.108), smoothstep(-0.5, 0.52, cloud));
	vec3 light = mix(vec3(0.95, 0.31, 0.09), vec3(0.16, 0.71, 1.0), smoothstep(0.0, 0.24, arch - bank));
	float striation = exp(-abs(edge - 0.09 + 0.06 * grain) * 18.0);
	float reflected = smoothstep(-0.25, 0.64, cloud) * (0.07 + 0.23 * striation);
	vec3 emission = light * ((0.45 * rim + 0.21 * bloom) * (0.84 + rolls) + body * reflected);
	return vec4(body * color * (0.3 + 0.7 * bloom) + emission, body);
}

// A pair of polar jets bores through a turbulent shell. The projected axis
// is tied to the anchor so subsequent calls energise the same outflow.
vec3 outflow(vec2 delta, float radius, vec2 anchor, vec3 offset) {
	vec2 d = stellar_frame(delta, anchor) / radius;
	float h = abs(d.y);
	vec3 q = vec3(delta * 32.0, radius * 3.0) + offset;
	float gas = fbm(q);
	float plume = fbm(q * 2.3 + gas);
	float width = 0.029 + 0.175 * h;
	float bow = exp(-abs(h + 1.9 * d.x * d.x - 1.56 + 0.13 * plume) * 25.0);
	float jet_tip = bow * exp(-abs(d.x) * 3.8);
	float pinch = sin(20.0 * h - radius * 108.0 + 9.0 * gas + 2.5 * plume);
	float x = abs(d.x + gas * width * 0.43) / width;
	float jet = exp(-x * x * 6.0) * exp(-h * 1.28) * (1.04 + 0.42 * pinch);
	float cone = exp(-abs(x - 1.0) * 3.0) * (1.0 + plume) * smoothstep(0.0, 0.4, h);
	float shock = exp(-abs(length(d * vec2(1.0, 0.75)) - 1.0 + gas * 0.22) * 12.0);
	float rim = shock * (0.5 + 0.5 * plume) * (0.55 + 0.45 * abs(d.x));
	vec3 jets = vec3(0.19, 0.75, 1.0) * (jet * 3.8 + cone * 0.85) * (1.0 - smoothstep(0.7, 1.85, h));
	vec3 shell = mix(vec3(1.0, 0.16, 0.05), front_tint.rgb, 0.5 + 0.5 * gas) * rim;
	jets += vec3(0.56, 0.82, 1.0) * jet_tip * 1.56;
	return jets + shell * 1.35;
}

// Detached knots between the pillars and their source. A narrow wake points
// away from the cluster, with a hot cap only on the illuminated hemisphere.
vec4 globule(vec3 eye, vec3 ray, vec3 center, float width, vec3 offset) {
	vec2 p = (eye.xy + ray.xy * (center.z - eye.z) - center.xy) / width;
	if (dot(p, p) > 72.0) { return vec4(0.0); }
	vec2 axis = normalize(CLUSTER.xy - center.xy);
	float along = dot(p, axis);
	float side = dot(p, vec2(axis.y, -axis.x));
	float gas = fbm(vec3(p * 1.2, center.z) + offset);
	float head = length(vec2(side, max(0.0, along))) + max(0.0, -along) * 0.12;
	float edge = 1.0 - head + gas * 0.92;
	float absorb = 0.69 * smoothstep(-0.85, 0.79, edge) * exp(min(along, 0.0) * 0.23) * smoothstep(-8.0, -5.0, along);
	float glow = exp(-abs(edge) * 3.5 + min(along, 0.0) * 0.47) * smoothstep(-5.0, 0.8, along);
	vec3 color = mix(vec3(0.19, 0.045, 0.015), vec3(0.005, 0.003, 0.025), absorb) * absorb;
	return vec4(color + front_tint.rgb * glow * (0.6 + 0.4 * gas), absorb);
}

// Increasing footprints approximate the penumbra from an extended source.
// Near the surface retain the fine structure; farther away only the bulk of
// a column can occult the cluster. The last probe catches cast shadows.
float sunlight(vec3 p, vec3 sun, vec3 q, float upstream) {
	float depth = smoothstep(-0.034, 0.083, upstream) * 2.3;
	vec3 mid = sun * 0.146;
	float shield = cliffs(p + mid) + 0.115 * lattice_noise((q + mid) * 3.8);
	depth += smoothstep(-0.060, 0.090, shield) * 2.3;
	depth += smoothstep(-0.081, 0.103, cliffs(p + sun * 0.29)) * 2.7;
	depth += smoothstep(-0.107, 0.128, cliffs(p + sun * 0.53)) * 2.7;
	return exp(-depth);
}

// Intersect the path to the cluster with the central depth of each group.
// This tests blockers even in the empty space in front of the pillars.
float shadow_plane(vec3 p, vec3 slope, float z, vec3 wind) {
	vec3 v = p + slope * max(z - p.z, 0.0);
	float rough = lattice_noise((v + wind) * 3.8) * 0.13 + lattice_noise((v + wind) * 13.0) * 0.05;
	float depth = cliffs(v) + rough;
	return smoothstep(-0.05, 0.057, depth) * smoothstep(0.0, 0.12, z - p.z);
}

// Integrate scattering in sparse dust between the camera and the first
// opaque surface. Surviving shafts widen continuously away from the source.
vec3 scattering(vec3 p, vec3 ray, vec3 wind) {
	vec3 light = CLUSTER - p;
	vec3 slope = light / max(0.01, light.z);
	float shade = shadow_plane(p, slope, -0.31, wind) + shadow_plane(p, slope, -0.07, wind)
		+ shadow_plane(p, slope, 0.34, wind);
	vec3 q = p + wind;
	float fog = 0.42 + lattice_noise(q * 2.3) + 0.44 * lattice_noise(q * 7.1);
	float sun = max(0.0, dot(normalize(light), normalize(ray)));
	float forward = 0.15 + 1.7 * pow(sun, 8.0);
	float flux = exp(-shade * 4.5) / (0.18 + dot(light, light));
	vec3 tint = mix(vec3(1.0, 0.42, 0.16), vec3(0.3, 0.80, 1.0), sun * sun);
	return tint * max(0.0, fog) * forward * flux;
}

// March at fixed depths, keeping the sample planes stationary in world space.
// Alpha here is remaining transmittance. Stop when the far layers are opaque.
vec4 trace_pillars(vec3 eye, vec3 ray, vec3 offset, vec2 orbit, float spot_light) {
	float transmittance = 1.0;
	vec3 color = vec3(0.0);
	const int STEPS = 72;
	const float STEP = 1.8 / float(STEPS);
	float ray_length = length(ray);
	// Narrow wind-swept filaments stay coherent through the depth of a column.
	float reference = 0.34 * smoothstep(-2.63, -0.65, eye.z);
	vec3 uvw = vec3(eye.xy + (reference - eye.z) * ray.xy, 0.0) + offset;
	vec2 curl = vec2(fbm(uvw * 3.4), fbm(uvw * 3.4 + 7.4));
	vec3 wisps = uvw + vec3(curl * 0.20, orbit.y * 0.046);
	float fibers = fbm(wisps * 10.2);
	float lace = fbm(wisps * 32.0 + fibers * 1.4);
	float detail = smoothstep(90.0, 440.0, render_size.y);
	float threads = fbm(wisps * 77.0 + 2.1 * lace + fibers);
	float fringe = 0.095 * fibers + (0.026 + 0.014 * detail) * lace + detail * 0.016 * threads;
	vec3 wind = offset + vec3(orbit.y, orbit.x, orbit.y) * 0.027;
	for (int i = 0; i < STEPS; i++) {
		float near_z = -0.90 + float(i) * STEP;
		float far_z = near_z + STEP;
		if (far_z <= eye.z) { continue; }
		near_z = max(near_z, eye.z);
		float path = ray_length * (far_z - near_z);
		vec3 point = eye + ray * (0.5 * (near_z + far_z) - eye.z);
		point.xy += curl * 0.094;
		if (i % 4 == 1) {
			color += scattering(point, ray, wind) * (path * 4.0 * 0.13 * transmittance);
		}
		float shape = cliffs(point);
		if (shape > -0.24) {
			vec3 q = point + wind;
			float grit = erosion(q);
			float edge = shape + grit + fringe - spot_light * 0.15;
			if (edge > -0.12) {
				vec3 sun = normalize(CLUSTER - point);
				float upstream = cliffs(point + sun * 0.055) + erosion(q + sun * 0.055) + fringe * 0.48;
				float facing = smoothstep(-0.056, 0.09, edge - upstream);
				float lit = sunlight(point, sun, q, upstream);
				float density = smoothstep(-0.032, 0.061, edge);
				float absorb = exp(-density * path * 36.0);
				float front = exp(-abs(edge + 0.015) * 125.0) * lit * facing;
				float ripple = 0.5 + 0.5 * sin(point.y * 12.0 - TAU * phase * 3.0 + grit * 30.0);
				float marble = fbm(q * 20.0 + 12.0 * grit);
				float ridge = exp(-abs(marble + 0.35 * lace + 0.17 * threads - 0.17) * 13.0);
				float surface = exp(-abs(edge) * 18.0);
				float veins = smoothstep(-0.28, 0.51, marble + 0.34 * lace);
				float backlight = pow(max(0.0, dot(sun, normalize(ray))), 6.0);
				vec3 dust = vec3(0.006, 0.007, 0.021) + dust_tint.rgb * sqrt(lit) * 0.76;
				dust += vec3(0.036, 0.104, 0.183) * (0.14 + veins) * (1.0 - facing) * (1.0 - lit);
				dust += amber_tint.rgb * pow(facing, 2.0) * lit * (0.4 + veins);
				dust += vec3(0.31, 0.073, 0.019) * veins * veins * (0.24 + 0.76 * facing);
				dust += mix(vec3(0.11, 0.27, 0.35), vec3(1.0, 0.39, 0.09), facing) * ridge * surface * 0.47;
				float exposure = facing * facing * smoothstep(-0.01, 0.055, edge - upstream);
				vec3 glow = front_tint.rgb * front * (1.02 + 0.25 * ripple + exposure * (flare * 1.8 + activity * ripple));
				glow *= 0.83 + backlight * 0.87 + 0.95 * veins;
				glow += vec3(0.39, 0.79, 1.0) * echo(length(CLUSTER - point) + 0.65 * grit) * front * 2.4;
				// The thinner, hotter skin sits just outside the dusty front.
				float skin = exp(-abs(edge + 0.038 + 0.009 * threads) * 185.0);
				glow += mix(vec3(0.96, 0.08, 0.025), vec3(0.14, 0.71, 1.0), backlight) * skin * lit * facing * 0.81;
				glow += mix(crimson_tint.rgb, amber_tint.rgb, 0.52) * exp(-abs(edge) * 28.0) * lit * 0.37;
				glow += vec3(0.017, 0.042, 0.081) * lit * backlight * smoothstep(-0.12, -0.025, edge);
				color += transmittance * (dust * (1.0 - absorb) + glow * path * 20.0);
				transmittance *= absorb;
				if (transmittance < 0.015) { break; }
			}
		}
	}
	return vec4(color, transmittance);
}

#include "res://agent/views/visuals/pillars/PillarsSun.gdshaderinc"
#include "res://agent/views/visuals/pillars/PillarsInterior.gdshaderinc"
#include "res://agent/views/visuals/pillars/PillarsFusion.gdshaderinc"

vec4 exterior(vec3 eye, vec3 ray, vec3 offset, vec2 orbit, float spot_light) {
	vec2 sky_p = eye.xy + ray.xy * (CLUSTER.z - eye.z);
	float haze;
	vec3 sky = far_sky(sky_p, CLUSTER.xy, offset, orbit, haze);
	vec2 shell_p = eye.xy + ray.xy * (0.68 - eye.z);
	sky += wind_front(shell_p, offset, orbit);
	vec4 knots = globule(eye, ray, vec3(-0.005, 0.37, 0.61), 0.021, offset);
	knots += globule(eye, ray, vec3(0.067, 0.42, 0.72), 0.009, offset);
	sky = sky * (1.0 - knots.a) + knots.rgb;
	haze = mix(haze, 1.0, knots.a);
	vec4 volume = trace_pillars(eye, ray, offset, orbit, spot_light);
	vec3 color = volume.rgb + sky * volume.a;
	vec2 near_xy = eye.xy + ray.xy * max(0.0, -1.12 - eye.z);
	vec4 wall = near_wall(near_xy, offset, orbit) * (1.0 - smoothstep(-1.67, -1.12, eye.z));
	color = color * (1.0 - wall.a) + wall.rgb;
	float coverage = 1.0 - volume.a * (1.0 - haze) * (1.0 - wall.a);
	return vec4(color, coverage);
}

void fragment() {
	vec2 orbit = vec2(cos(TAU * phase), sin(TAU * phase));
	Flight view = flight();
	vec2 uv = vec2(UV.x, 1.0 - UV.y);
	vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.5) * FIELD_SCALE;
	vec3 offset = fract(seed * vec3(0.1373, 0.2917, 0.3191)) * 32.0;
	vec3 bearing = flight_ray(view, p);
	vec3 solar_eye = solar_axes(eye_local / sun_radius);
	float immersed = immersion_at(solar_eye);
	float spot_light = 0.0;
	vec3 ejecta = vec3(0.0);
	for (int i = 0; i < spot_count; i++) {
		vec4 spot = spot_shape[i];
		vec2 centre = vec2((spot.x - 0.5) * aspect * FIELD_SCALE, (1.0 - spot.y) * FIELD_SCALE);
		vec2 delta = p + vec2(0.0, FIELD_SCALE * 0.5) - centre;
		float r = length(delta) / spot.z;
		if (r < 2.5) {
			spot_light += exp(-r * r) * spot.w;
			ejecta += outflow(delta, spot.z, spot.xy, offset) * spot.w;
		}
	}

	vec4 scene = vec4(0.0, 0.0, 0.0, 1.0);
	if (immersed < 1.0) {
		// Exterior layers are parameterised by world Z. The inner flow
		// uses physical ray length even as the lens turns toward the star.
		vec3 ray = bearing / max(0.025, bearing.z);
		float entry = opening(eye_local, ray, offset);
		if (entry < 1.0 || eye_local.z > 0.14) {
			scene = exterior(view.eye, ray, offset, orbit, spot_light);
		}
		if (entry > 0.0 && eye_local.z < 1.81) {
			vec4 core = interior(eye_local, ray, offset, orbit, scene.rgb, spot_light);
			scene = mix(scene, vec4(core.rgb, 1.0 - core.a * (1.0 - scene.a)), entry);
		}
	}
	if (immersed > 0.0) {
		vec3 solar_ray = normalize(solar_axes(bearing));
		// An ultra-wide frame can see past the limb during the bank.
		vec3 medium = scene.rgb;
		if (solar_ray.z > 0.01) {
			medium = stellar_plunge(solar_eye, solar_ray, offset, spot_light);
		}
		if (solar_eye.z < 0.0 && immersed < 1.0) {
			scene.rgb = sunspot(solar_eye, solar_ray, offset, scene.rgb, medium);
		} else {
			scene = mix(scene, vec4(medium, 1.0), immersed);
		}
	}
	vec3 color = scene.rgb + front_tint.rgb * spot_light * 0.62 + ejecta;
	color *= 1.0 - 0.82 * dot(uv - 0.5, uv - 0.5);
	color = mix(color, color * 0.35 + failure_color.rgb * dot(color, vec3(0.4)) * 1.6, failure_tint);
	COLOR = vec4(1.0 - exp(-color * 1.55), scene.a);
}
