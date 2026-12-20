shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraReprise.gdshaderinc"

// This screen is the private transparent flow viewport. Only the light emitted by the
// sheets and motes contributes to bloom or to the image reflected inside the glass.
uniform sampler2D strands : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform bool light_theme = false;

float stars(vec2 p, float t) {
	vec2 cell = floor(p);
	float seed = hash21(cell);
	vec2 d = fract(p) - 0.25 - 0.5 * vec2(seed, hash21(cell + 43.1));
	float twinkle = 0.65 + 0.35 * sin(t * 1.7 + seed * 321.0);
	return smoothstep(0.67, 1.0, seed) * twinkle * (exp(-dot(d, d) * 520.0) + 0.16 * exp(-length(d) * 12.0));
}

vec3 flare(vec2 p, float size, vec3 hue) {
	vec2 q = p / size;
	float r = length(q);
	float beam = exp(-abs(q.y) * 650.0 - abs(q.x) * 9.0);
	beam += 0.31 * exp(-abs(q.x) * 820.0 - abs(q.y) * 57.0);
	float light = exp(-r * 190.0) * 3.4 + exp(-r * 51.0) + 0.43 * beam;
	return hue * light + vec3(0.97, 0.96, 0.89) * (0.24 * light + exp(-r * 260.0) * 4.0);
}

#include "res://agent/views/visuals/neural_aurora/AuroraPlanet.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraTide.gdshaderinc"

#include "res://agent/views/visuals/neural_aurora/AuroraLake.gdshaderinc"

vec3 starlight(vec2 uv, vec2 p, float t, float mip_bias) {
	vec3 sharp = textureLod(strands, uv, 0.0).rgb;
	vec3 glow = textureLod(strands, uv, 1.7 + mip_bias).rgb * 0.66;
	glow += textureLod(strands, uv, 3.1 + mip_bias).rgb * 0.72;
	glow += textureLod(strands, uv, 4.7 + mip_bias).rgb * 0.91;
	glow += textureLod(strands, uv, 6.3 + mip_bias).rgb * 0.75;
	// A continuous sky already has its own clouds and luminous solids.
	// Reserve the swirling haze for sparse, much brighter strands.
	float scenic = voyage.w * (subject >= PEACOCK ? 1.0 : 0.76);
	if (scenic >= 0.999) {
		return sharp * 3.56 + glow * (0.19 + 0.27 * smoothstep(0.31, 1.12, peak(glow)));
	}
	float cloud = turbulence(p * 5.6 + t * 0.034);
	float vapor = turbulence(turn(length(p) * 4.0) * p * 12.0 + cloud * 2.0 + vec2(t * 0.08, 0.0));
	float haze = 0.43 + vapor * vapor * 4.18;
	float detail_glow = 0.19 + 0.27 * smoothstep(0.31, 1.12, peak(glow));
	float mix_sky = scenic * (subject >= PEACOCK ? 1.0 : 1.0 - smoothstep(0.046, 0.21, peak(glow)));
	return sharp * mix(2.27, 3.56, mix_sky) + glow * mix(haze, detail_glow, mix_sky);
}

// Logarithmic arms in a tilted plane, foreshortened by the curved surface of the bead.
vec3 galaxy(vec2 p, float radius, float t, float release) {
	vec2 plane = turn(galaxy_tilt(t)) * p;
	vec2 s = plane / radius;
	s.y *= galaxy_aspect(t);
	s *= 1.0 + 0.38 * dot(s, s) * (1.0 - release);
	float orbit = length(s);
	s = turn(spiral_angle(orbit, t) - 0.59 * smoothstep(0.5, 1.0, completion)) * s;
	float spiral = exp(-abs(s.y) * 10.0);
	float grains = turbulence(s * 18.0 + t * 0.04);
	float outer = 1.0 - smoothstep(0.16, 0.97, orbit);
	vec3 hue = mix(vec3(0.02, 0.46, 0.98), vec3(1.0, 0.52, 0.19), smoothstep(-0.5, 0.5, s.x));
	vec3 light = hue * outer * (0.13 + 0.82 * spiral) * grains * grains * 2.76;
	light += vec3(0.58, 0.84, 1.0) * outer * stars(s * 8.1, t) * 2.1;
	return light + flare(plane, 0.51, vec3(1.0, 0.67, 0.4)) * 0.89;
}

// Let the rim borrow the pigments of each silhouette. The palette changes
// continuously through the bridge, including the glints on opposite sides.
vec3 rim_color(vec4 cue, float side) {
	int form = int(cue.x);
	if (form == LOTUS || form == TREE) {
		return mix(vec3(1.0, 0.673, 0.25), mix(vec3(1.0, 0.107, 0.52), vec3(0.23, 0.43, 1.0), cue.z), side);
	}
	if (form == PHOENIX) {
		return mix(vec3(1.0, 0.732, 0.219), vec3(1.0, 0.091, 0.137), side);
	}
	if (form == DRAGON) {
		return mix(vec3(1.0, 0.599, 0.071), vec3(0.028, 0.94, 0.716), side);
	}
	if (form == MEDUSA) {
		return mix(vec3(0.651, 0.19, 1.0), vec3(0.076, 0.94, 1.0), side);
	}
	return mix(WARM, COLD, side);
}

vec3 corona(vec2 n, float angle, float d, float px, float t, vec3 hue) {
	float plasma = turbulence(turn(t * 0.18) * n * 4.0 + t * 0.15);
	float fibers = turbulence(turn(d * 4.5 + t * 0.08 + 0.11 * plasma) * n * 42.0);
	float crown = exp(-abs(d) * 30.0 + 3.9 * (plasma - 0.55)) * smoothstep(-0.014, 0.008, d);
	float light = exp(-abs(d) * 86.0) * 0.54 + crown * fibers * fibers * 2.95;
	for (int i = 0; i < 5; i++) {
		float phase = t * 0.52 + float(i) * TAU / 5.0;
		float y = d + 0.054 * (plasma - 0.68) + 0.009 * sin(angle * 4.0 + phase + plasma * 5.0);
		light += exp(-abs(y) / max(0.00135, px)) * (0.34 + 0.31 * cos(phase + angle * 2.0));
	}
	float rim = exp(-abs(d) / max(0.0016, px));
	return hue * light + mix(hue, vec3(1.0), 0.44) * rim * 2.6;
}

vec3 nova(vec2 p, float r, float u, float px) {
	float angle = -0.39 - act.z * 0.74 - 0.64 * portrait_amount() + 0.13 * sin(5.72 * u);
	vec2 q = turn(-angle) * p;
	vec2 n = q / max(r, 0.001);
	float front = nova_radius(u);
	float glow = smoothstep(0.0, 0.117, u) * (1.0 - smoothstep(0.273, 1.0, u));
	float gust = turbulence(n * 5.19 + p * 4.7 + u);
	float threads = turbulence(n * 71.0 + vec2(gust * 3.16, r * 11.8 - 3.4 * u));
	float dist = r - front + (gust - 0.52) * (0.04 + 0.19 * u) + threads * 0.013;
	float wave = exp(-abs(dist) * 33.6) + 1.42 * exp(-abs(dist) / max(0.003, px));
	wave *= (0.072 + 6.94 * pow(threads, 3.0)) * (0.29 + 0.71 * sin(37.0 * gust) * sin(37.0 * gust));
	vec3 ring = mix(vec3(0.086, 0.514, 1.0), vec3(1.0, 0.236, 0.053), smoothstep(-0.41, 0.31, n.x * n.y));
	float reach = max(0.0, abs(q.x) - 0.091);
	float jet = q.y + 0.027 * sin(q.x * 14.3 - u * 5.74) * reach;
	float spine = exp(-abs(jet) / (0.002 + 0.087 * reach));
	float knot = 0.081 * reach * sin(28.7 * abs(q.x) - u * 12.78);
	float coil = exp(-abs(abs(jet) - abs(knot)) / (0.0017 + 0.016 * reach));
	float beam = (spine + 0.92 * coil) * (0.23 + 1.74 * threads * threads) * exp(-1.19 * reach);
	beam *= 1.0 - smoothstep(0.11, 0.79, reach - 0.71 * u);
	vec3 jet_color = mix(vec3(0.194, 0.72, 1.0), vec3(0.98, 0.408, 0.18), 0.5 + 0.5 * sign(q.x));
	return (ring * wave + jet_color * beam * 1.76) * glow * smoothstep(0.098, 0.137, r);
}

// Convert the accumulated light to straight alpha. White surfaces take pigment in the
// midtones and reserve the white of the page for specular highlights.
vec4 develop(vec3 light, float shadow, float z) {
	light = max(light, vec3(0.0));
	if (light_theme) {
		float power = max(max(light.r, light.g), light.b);
		vec3 pigment = light / max(0.0001, power);
		vec3 ink = pigment * vec3(0.86, 0.76, 0.75) + vec3(0.025, 0.02, 0.088);
		ink *= 1.0 - 0.29 * smoothstep(0.38, 1.78, power);
		ink = mix(ink, mix(vec3(1.0), pigment, 0.12), smoothstep(1.53, 4.65, power));
		vec3 pearl = mix(vec3(0.78, 0.86, 0.96), vec3(1.0, 0.994, 0.94), z);
		vec3 gem = mix(pearl, ink, 1.0 - exp(-power * 1.57));
		float alpha = max(0.91 * (1.0 - exp(-power * 1.91)), shadow * 0.94);
		return vec4(mix(ink, gem, shadow), alpha);
	}
	vec3 c = 1.0 - exp(-light);
	float alpha = max(max(max(c.r, c.g), c.b), 0.83 * shadow);
	return vec4(c / max(0.001, alpha), min(alpha, 0.97));
}

#include "res://agent/views/visuals/neural_aurora/AuroraPassages.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraGem.gdshaderinc"

// The reflected filaments come into focus only where the wings have
// assembled. The two moving fronts pick up a soft rim before they scatter.
vec3 illuminate_imprint(vec3 light, vec2 p) {
	vec2 times = imprint_times(p);
	float focus = smoothstep(-0.017, 0.052, voyage.y - times.x);
	focus *= 1.0 - smoothstep(-0.046, 0.032, voyage.y - times.y);
	if (focus <= 0.0) { return light; }
	vec3 color = recall(p);
	float value = peak(color);
	float silhouette = smoothstep(0.061, 0.376, value);
	float density = smoothstep(0.013, 0.146, peak(light));
	float veil = echo_weight * imprint_aperture(p);
	float silk = focus * veil;
	float edge = 4.0 * focus * (1.0 - focus);
	light *= 1.0 - silk * (0.417 - 0.24 * silhouette);
	light += color * (0.215 + 0.398 * silhouette + 0.28 * density) * silk / (1.0 + 0.415 * value);
	light += mix(color, daystar.rgb * value, 0.41) * edge * veil * 0.59 / (1.0 + 0.81 * value);
	return light;
}

void fragment() {
	vec2 world = (UV - 0.5) * extent;
	vec2 p = world - origin;
	float px = max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y);
	float t = flow_time;
	float r = length(p);
	float radius = heart_radius();
	float d = r - radius;
	float open = smoothstep(0.0, 0.42, age) * (1.0 - smoothstep(0.43, 0.59, completion));
	if (int(transition <= 0.5 ? act.x : next_act.x) >= PEACOCK) {
		open *= 1.0 - voyage.w * (1.0 - tool_presence);
	}
	if (gesture >= WAVE || (alternate && gesture <= RUSH)) {
		float middle = 1.0 - smoothstep(0.073, 0.351, abs(transition - 0.5));
		open *= 1.0 - middle * (1.0 - tool_presence);
	}
	float z = sqrt(max(0.0, 1.0 - (r * r) / (radius * radius)));
	vec3 light = starlight(SCREEN_UV, p, t, max(-0.65, log2(1.0 / (px * 760.0))));
	vec4 world_cue = int(act.x) == PLANET ? act : next_act;
	float planet = int(world_cue.x) == PLANET ? 1.0 - smoothstep(0.033, 0.429, int(act.x) == PLANET ? transition : 1.0 - transition) : 0.0;
	planet *= 1.0 - smoothstep(0.0, 0.49, completion);
	if (echo_kind == IMPRINT) {
		light = illuminate_imprint(light, world);
	}
	vec3 incident = light;
	if (d < 0.28 && open > 0.0 && planet < 1.0) {
		float angle = atan(p.y, p.x + 0.000001);
		vec2 n = p / max(r, 0.0001);
		float side = 0.5 + 0.5 * sin(angle + 1.04);
		vec3 iris = mix(rim_color(act, side), rim_color(next_act, side), passage());
		iris = mix(iris, success_color.rgb, sin(PI * success_pulse) * 0.95);
		iris = mix(iris, error_color.rgb, failure_pulse * (1.0 - failure_progress));
		if (d < px) {
			vec2 q = vec2(0.5) + (origin + turn(z * 1.28 + 0.26) * n * (0.15 + 0.6 * z)) / extent;
			// The three colours follow slightly different paths near the silhouette.
			vec2 dispersion = vec2(n.y, -n.x) * 0.011 * (1.0 - z) / extent;
			float blur = 1.3 + 2.74 * z;
			vec3 reflected = vec3(textureLod(strands, q + dispersion, blur).r,
				textureLod(strands, q, blur).g, textureLod(strands, q - dispersion, blur).b);
			vec3 glass = mix(reflected * 2.87, iris * 0.18, 0.2) * exp(-z * 1.72);
			float sheen = smoothstep(0.44, 0.93, cos(2.0 * angle - z * 1.26 - t * 0.58));
			glass += mix(iris, vec3(0.88, 0.95, 1.0), 0.28) * exp(-abs(z - 0.46) * 31.0) * sheen * 0.57;
			glass += iris * pow(min(1.0, r / radius), 6.0) * 0.34;
			float caustic = abs(z - 0.59 - 0.083 * sin(2.0 * angle + t * 0.43 + 1.3));
			vec3 fringe = mix(iris, iris.bgr, 0.47 + 0.44 * cos(angle * 3.0 + t * 0.29));
			glass += fringe * (1.0 - sheen) * (0.17 * exp(-caustic * 68.0) + 0.062 * exp(-caustic * 12.0));
			glass += galaxy(p, radius, t, 0.0) * (1.0 - tool_presence) * (0.48 + 0.52 * detail);
			light = mix(light, glass, (1.0 - smoothstep(-px, px, d)) * open);
		}
		light += corona(n, angle, d, px, t, iris) * open;
	}
	vec2 rim_star = radius * axis(3.9 + 0.55 * sin(t * 0.46));
	float room = 1.0 - (1.0 - smoothstep(0.06, 0.115, r)) * tool_presence;
	vec3 rising = mix(rim_color(act, 0.0), rim_color(next_act, 0.0), passage());
	vec3 setting = mix(rim_color(act, 1.0), rim_color(next_act, 1.0), passage());
	light += (flare(p - rim_star, 1.38, rising) + flare(p + rim_star, 0.71, setting)) * open * room;
	if (planet > 0.0 && d < 0.56) {
		light = mix(light, planet_light(world_cue, p, radius, z, px, incident), planet);
	}
	vec4 landscape = int(act.x) == HORIZON ? act : next_act;
	if (int(landscape.x) == HORIZON) {
		float travel = int(act.x) == HORIZON ? transition : 1.0 - transition;
		float tide = (1.0 - smoothstep(0.12, 0.45, travel)) * (1.0 - smoothstep(0.0, 0.41, completion));
		tide *= 1.0 - tool_presence * (1.0 - smoothstep(0.104, 0.17, r));
		if (tide > 0.0) {
			light = mix(light, moonrise(landscape, world, radius, z, px, incident), tide);
		}
	}
	if (lake() && voyage.w > 0.0 && world.y > shoreline() - px) {
		float depth = world.y - shoreline();
		float reflectance = smoothstep(-px, px, depth) * voyage.w;
		reflectance *= 1.0 - tool_presence * (1.0 - smoothstep(0.11, 0.18, r));
		light = mix(light, lake_color(world, depth, px), reflectance);
	}
	if (echo_kind == GEM) {
		light = crystal_window(light, world, voyage.x, px);
	}
	// Two depth planes drift at different rates. Deflection is strongest near the rim.
	vec2 parallax = vec2(sin(age * 0.071), cos(age * 0.093)) * 0.013;
	vec2 sky = turn(0.014 * t) * (origin + turn(0.68 * exp(-r * 7.9)) * p);
	float stars_far = stars((sky + parallax) * 14.0, age) * 0.62 + stars((world + parallax * 0.22) * 38.0, age) * 0.35;
	light += vec3(0.65, 0.8, 1.0) * stars_far * smoothstep(0.0, 0.14, d) * open;
	float head = max(tool_pulse, success_pulse);
	if (head > 0.0) {
		float glint = 1.25 + 0.18 * sin(age * 6.0);
		light += flare(p - comet(head), glint, comet_color()) * smoothstep(0.0, 0.06, head);
	}
	if (failure_pulse > 0.0) {
		float flash_at_rim = exp(-abs(d) * 23.0 - failure_progress * 3.2);
		light += error_color.rgb * flash_at_rim * (1.0 - failure_progress);
	}
	float burst = nova_time();
	if (burst > 0.0 && burst < 1.0) {
		light += nova(p, r, burst, px) * (1.0 - smoothstep(0.0, 0.31, completion));
	}
	// The two rim lights meet for one last diffraction glint before the embers coast away.
	float flash = exp(-abs(completion - 0.56) * 21.0);
	light += flare(p, 2.4, vec3(1.0, 0.65, 0.36)) * flash;
	if (completion > 0.5 && r < release_scale()) {
		float release = smoothstep(0.51, 0.62, completion) * (1.0 - smoothstep(0.62, 0.87, completion));
		light += galaxy(p, release_scale(), t, 1.0) * release * 0.61;
	}
	float shadow = (1.0 - smoothstep(-px, 0.008, d)) * open;
	// A subtle film curve keeps coloured shadows saturated against a grey page.
	float black = min(light.r, min(light.b, light.g));
	light = max(vec3(0.0), light - 0.43 * black * voyage.w * (1.0 - smoothstep(0.4, 2.1, black)));
	COLOR = develop(light, shadow, z);
	COLOR.a *= 1.0 - smoothstep(0.81, 1.0, completion);
	if (portal > 0) {
		COLOR = crossing_light(COLOR, world, px);
	}
}
