shader_type canvas_item;
render_mode unshaded, blend_add;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"

uniform float span = 720.0;
uniform bool particles = false;
uniform bool surfaces = false;
uniform int first_patch = 0;
uniform bool comet_only = false;

#include "res://agent/views/visuals/neural_aurora/AuroraForms.gdshaderinc"
varying vec3 tint;
varying float strength;
varying flat float layer;

// Each side of a sheet unwinds from the eclipse. Rolling it in 3D before projecting
// makes different folds overtake each other. The dust uses the same surface coordinates.
vec2 stream(vec2 coord, float band, float t, out vec3 hue, out float power) {
	float u = coord.x;
	float v = coord.y;
	float dist = abs(u);
	float seed = int(act.x) == AURORA ? act.z : next_act.z;
	float phase = band * 1.84 + t * 0.39 + 0.63 * seed;
	float a = dist * 7.41 + t * 0.56 + band * 1.68;
	float curl = 0.45 + 0.45 * sin(-age * 0.217 + u * 0.35 - 0.73);
	float r = 0.122 + dist * dist * (0.93 - 0.47 * curl);
	float swing = 0.5 + 0.5 * cos(a + v * 2.4);
	float width = (0.17 + 0.34 * dist) * (0.78 + 0.22 * detail);
	float angle = -0.18 + 0.11 * sin(t * 0.37) - 6.12 * exp(-r * 5.9);
	angle += curl * (0.017 + dist * dist * 3.76) + 0.21 * sin(a + u * 1.47 + v * 4.0);
	angle += 0.34 * band + v * (1.33 - dist * 0.63) + 0.12 * cos(11.0 * dist + v * 6.0 + phase);

	vec3 p;
	p.x = (r + width * v * (0.54 + 0.47 * cos(a + v * 6.0))) * sign(u);
	p.y = width * v * (0.12 + swing) + 0.028 * sin(phase * 2.0 + u * 6.0);
	p.z = width * (0.45 * cos(phase + u * 7.0) + v * sin(a * 0.91 + v));
	p.z += 0.031 * sin(u * 16.0 + phase + v * 5.0 + sin(9.0 * u + v * 11.0 - 0.44 * t));
	p.xy = turn(-angle) * p.xy;
	p.yz = turn(0.52 + 0.235 * curl) * p.yz;
	float portrait = portrait_amount();
	p.xy = turn(-0.22 + 0.18 * sin(0.25 * t) + 0.293 * sin(5.7 * seed) - 0.5 * PI * portrait) * p.xy;
	p.xy /= 1.19 - p.z * 0.46;

	float sea = smoothstep(-0.52, 0.27, 0.18 * band + v - 0.35 * cos(a + u * 1.1));
	vec3 aqua = mix(vec3(0.006, 0.79, 0.99), accent_color.rgb, 0.4);
	aqua = mix(aqua, vec3(0.581, 0.102, 1.0), smoothstep(0.53, 1.0, seed));
	vec3 cold = mix(vec3(0.115, 0.065, 0.85), aqua, sea);
	vec3 hot = mix(vec3(1.0, 0.22, 0.082), vec3(1.0, 0.69, 0.24), smoothstep(-0.39, 0.22, v + 0.28 * cos(a)));
	hot = mix(hot, vec3(1.0, 0.138, 0.447), 0.83 * smoothstep(0.14, 0.84, seed));
	float gold = smoothstep(-0.34, 0.37, -0.63 * band - u * 0.44 + 0.09 * sin(t * 0.48 + u * 4.0) - 0.32 + 0.69 * v);
	hue = mix(cold, hot, gold);
	float violet = smoothstep(0.13, 0.78, 0.47 * cos(u * 5.0 + t * 0.41) + 0.26 * band - v);
	hue = mix(hue, vec3(0.48, 0.155, 1.0), 0.48 * violet);
	hue = mix(hue, vec3(0.8, 0.94, 1.0), 0.044 * smoothstep(0.41, 0.79, cos(a + v * 3.0)));

	// A reply lights up a travelling section of the actual folds, including their dust.
	float wave = sin(PI * output_pulse) * exp(-abs(dist - 1.0 + output_pulse) * 9.5);
	hue = mix(hue, vec3(1.0, 0.51, 0.13), wave * 0.92);
	// Results travel along these very same folds, so occluded sections vanish and
	// reappear with the motion of the surface.
	float echo = 0.0;
	if (success_pulse > 0.0) {
		float lag = 0.04 * band + 0.093 * sin(a + v * 6.0 + phase);
		echo = sin(PI * success_pulse) * exp(-abs(dist + lag - success_pulse * 0.94) * 6.2);
		hue = mix(hue, success_color.rgb, sqrt(max(0.0, echo)) * 0.95);
	}
	if (failure_pulse > 0.0) {
		float front = failure_progress * 1.09 + 0.043 * sin(phase + v * 4.1);
		echo = sin(PI * failure_progress) * exp(-abs(dist - front) * 11.1);
		hue = mix(hue, error_color.rgb, echo);
	}
	power = (0.84 + p.z * 0.59) * smoothstep(0.018, 0.21, dist) * (1.0 - smoothstep(0.52, 1.0, dist));
	power *= (0.4 + 0.6 * energy + 1.24 * wave + 0.92 * echo) * smoothstep(dist * 1.05, dist * 1.05 + 0.35, age);
	float size = 0.41 + 0.59 * smoothstep(0.0, 1.15, age);
	return turn(-wave * 0.04) * p.xy * size;
}

vec2 dust_position(vec4 cue, vec2 seed, float phase, float speed, float side, float grit, out vec3 hue, out float power) {
	float t = flow_time * 0.62;
	float v = hash21(seed + 0.12) - 0.5;
	float k = hash21(seed + 26.0);
	if (int(cue.x) == AURORA) {
		float band = floor(k * 3.0) - 1.0;
		float u = fract(phase - t * (0.053 + 0.05 * speed));
		return stream(vec2(side * u, v * (0.2 + 0.88 * grit)), band, t, hue, power);
	}
	float part = floor(k * cue.w);
	if (int(cue.x) == BUTTERFLY && k < 0.94) {
		part = floor(k * (4.0 / 0.94));
	}
	if (int(cue.x) == KOI && k < 0.76) {
		part = mod(floor(k * 12.0), 5.0) + 1.0 + (side > 0.0 ? 12.0 : 0.0);
	}
	if (int(cue.x) == MEDUSA && k < 0.78) {
		part = floor(k * 26.0 / 0.78);
	}
	if (int(cue.x) == PHOENIX) {
		part = floor(k * 43.0);
	}
	if (int(cue.x) == DRAGON) {
		part = k < 0.54 ? 0.0 : 1.0;
		if (k > 0.677) {
			part = k < 0.834 ? 7.0 + floor(50.0 * (k - 0.677)) : 25.0 + floor(66.0 * (k - 0.834));
		}
	}
	if (int(cue.x) == HORIZON) {
		part = floor(k * 10.0);
	}
	float u = 0.5 + 0.49 * sin(phase * TAU + t * (0.32 + speed * 0.44));
	if (int(cue.x) == PLANET) {
		u = phase;
	}
	if (int(cue.x) == HORIZON) {
		u = phase;
		v = grit * grit - 0.5;
	}
	bool foliage = int(cue.x) == TREE && part < 38.0;
	if (foliage) {
		u = grit < 0.15 ? fract(phase + cue.y * 0.28) : 0.68 + 0.32 * sqrt(phase);
		v = (floor(5.0 * (v + 0.5)) + 0.4375) / 5.0 - 0.5;
	}
	vec3 p = surface(cue, part, vec2(u, v + 0.5), hue, power);
	if (foliage) {
		float lift = 0.031 + 0.092 * pow(grit, 3.0);
		vec2 offset = axis(hash21(seed + 11.0) * TAU + age * 0.62) * lift * hash21(seed + 16.9);
		float fall = max(0.0, cue.y - 5.38 - 3.73 * hash21(seed + 7.15));
		offset += vec2(sin(age * 1.5 + phase * 42.0) * 0.076, 0.053 * fall) * fall;
		p.xy += offset;
		power *= 1.33 * (1.0 - smoothstep(0.86, 2.54, fall));
		if (grit < 0.15) {
			power *= 5.7 * (1.0 - smoothstep(0.65, 1.0, u));
		}
	}
	if (int(cue.x) == HORIZON) {
		power *= 0.17;
	}
	illuminate(p.xy, hue, power);
	power *= 0.47 + 0.33 * u;
	return p.xy;
}

#include "res://agent/views/visuals/neural_aurora/AuroraCrossing.gdshaderinc"

// Seeds live in the instance index. No per-frame buffers and no random jumps at wrap:
// both ends of the stream have zero intensity.
void vertex() {
	float t = flow_time * 0.62;
	if (particles) {
		float i = float(INSTANCE_ID);
		vec2 seed = vec2(mod(i, 113.0), floor(i / 113.0));
		float h = hash21(seed + 3.0);
		float j = hash21(seed + 5.0);
		float phase = hash21(seed + 13.7);
		float v = hash21(seed + 0.12) - 0.5;
		float grit = hash21(seed + 12.0);
		float side = h > 0.5 ? 1.0 : -1.0;
		vec3 hue;
		float power;
		vec2 point = dust_position(act, seed, phase, j, side, grit, hue, power);
		vec2 scatter = vec2(hash21(seed + 8.1), hash21(seed + 13.32)) - 0.5;
		vec2 streak_velocity = vec2(0.0);
		if (transition > 0.0) {
			float stagger = gesture == WHIRL ? 0.38 : (alternate && gesture >= HELIX ? 0.087 : 0.157);
			float delay = stagger * hash21(seed + 17.2);
			float mix_t = smoothstep(delay, 1.0 - stagger + delay, transition);
			vec3 destination;
			float weight;
			vec2 b = dust_position(next_act, seed, phase, j, side, grit, destination, weight);
			vec2 dust_origin = point;
			point = crossing(dust_origin, b, h, phase, mix_t, transition);
			hue = mix(hue, destination, mix_t);
			float flight = max(0.0, sin(PI * mix_t));
			streak_velocity = (crossing(dust_origin, b, h, phase, mix_t + 0.01, transition + 0.006) - point) * flight;
			power = mix(power, weight, mix_t);
			float light = 0.205 + 0.38 * j;
			if (gesture >= HELIX) {
				float focus = smoothstep(0.54, 0.931, flight);
				vec3 cold = mix(COLD, vec3(0.52, 0.17, 1.0), next_act.z);
				vec3 filament = mix(cold, vec3(1.0, 0.48, 0.116), smoothstep(0.33, 0.68, phase));
				if (gesture == SNOWFLAKE) {
					filament = mix(vec3(0.031, 0.55, 1.0), vec3(0.55, 0.91, 1.0), phase);
				}
				if (alternate) {
					filament = figure_color(h, phase);
					light += 0.173 * focus;
				}
				hue = mix(hue, filament, 0.87 * focus);
				power = mix(power, 0.24, focus);
				light += focus * (0.186 + 0.44 * pow(0.5 + 0.5 * cos(19.2 * h - age * 3.4), 5.0));
			} else if (gesture == RUSH) {
				light += 0.91 * flight;
				streak_velocity *= 2.54;
			}
			power += flight * light;
		}
		float burst = nova_time();
		if (burst > 0.0 && burst < 1.0 && j > 0.51) {
			float intensity = smoothstep(0.0, 0.13, burst) * (1.0 - smoothstep(0.32, 1.0, burst));
			float angle = phase * TAU + 0.069 * cos(52.0 * phase + 3.8 * burst);
			float radius = nova_radius(burst) * (0.65 + 0.39 * h) + 0.154 * grit * grit * burst;
			vec2 ray = axis(angle);
			// Extinguish the outgoing grains before returning them to the stream.
			float launch = smoothstep(0.0, 0.13, burst) * (1.0 - smoothstep(0.743, 0.793, burst));
			point = mix(point, ray * radius, launch);
			hue = mix(hue, mix(COLD, WARM, smoothstep(-0.61, 0.65, sin(2.0 * angle + 7.13 * act.z))), intensity);
			power = mix(power, 0.57 + 0.81 * pow(h, 4.0), launch);
			power *= 1.0 - smoothstep(0.31, 0.729, burst) + smoothstep(0.794, 1.0, burst);
			streak_velocity = ray * intensity * 0.057 * (1.0 - burst);
		}
		float spray = gesture < HELIX ? 1.0 : mix(alternate ? 0.129 : 0.53, 1.0, smoothstep(0.08, 0.21, abs(transition - 0.5)));
		point += scatter * spray * (0.009 + 0.34 * pow(grit, 5.0)) * (0.55 + phase);
		// Collapse after the handoff so stopping mid-flight also gathers the
		// bridge. Collapse before event overrides so failure sparks can escape.
		point = fold_away(point, closing());
		power *= 1.0 - smoothstep(0.18, 0.5, completion);
		float defocus = smoothstep(0.9, 1.0, grit);
		float size = 0.27 + 1.48 * pow(j, 8.0);
		float radius = max(1.4, span * 0.0036 * size) + span * 0.0055 * defocus;
		float flicker = 0.61 + 0.39 * sin(age * (0.84 + h * 1.86) + phase * 365.5);
		power *= (0.16 + 0.66 * size) * flicker * (1.0 - defocus * 0.85) * (0.41 + 0.59 * detail);
		hue = mix(hue, vec3(1.0, 0.98, 0.91), 0.41 * j);

		vec2 offset = (UV - 0.5) * radius * 2.0;
		if (length(streak_velocity) > 0.00001) {
			vec2 tangent = normalize(streak_velocity);
			float stretch = min(gesture == RUSH ? 16.0 : 4.4, length(streak_velocity) * 88.0) * (1.0 - defocus);
			offset += tangent * dot(offset, tangent) * stretch;
			power /= 1.0 + stretch * 0.67;
		}
		float head = max(tool_pulse, success_pulse);
		if (head > 0.0 && h < 0.041) {
			float along = max(0.0, head - 0.52 * phase);
			point = comet(along) + scatter * (0.012 + 0.086 * phase);
			hue = mix(comet_color(), vec3(1.0), j * 0.42);
			power = smoothstep(0.0, 0.15, along) * (1.0 - phase) * flicker;
		}
		if (failure_pulse > 0.0 && h < 0.17) {
			// Clumps of sparks leave on different tangents. Their trails shorten as they slow.
			float speed = 0.21 + 1.23 * pow(hash21(seed + 19.3), 1.8);
			float flight = pow(failure_progress, 0.71);
			float angle = phase * TAU + 0.089 * sin(11.0 * phase * TAU) + 0.47 * flight * speed;
			point = axis(angle) * (heart_radius() + flight * speed);
			float streak = 1.0 + 9.0 * speed * (1.0 - flight) * (1.0 - defocus);
			offset = turn(angle + 0.41 * flight * speed) * (offset * vec2(streak, 0.81));
			hue = mix(error_color.rgb, vec3(1.0, 0.55, 0.18), j * j * 0.6);
			power = sin(PI * failure_progress) * flicker * (0.18 + j * 0.82) * (1.0 - defocus * 0.8);
		}
		if (completion > 0.5) {
			// Inverse of galaxy() in the lens pass, with a growing velocity dispersion.
			float flight = smoothstep(0.5, 1.0, completion);
			float orbit = 1.28 * pow(phase, 1.12);
			float angle = -spiral_angle(orbit, flow_time) + 0.59 * flight;
			float spread = 0.03 + 0.32 * grit * grit + flight * (0.075 + 0.66 * grit);
			point = axis(angle) * orbit * side + scatter * spread * (0.35 + orbit);
			point.y /= galaxy_aspect(flow_time);
			point = turn(-galaxy_tilt(flow_time)) * point * release_scale();
			hue = mix(COLD, vec3(1.0, 0.46, 0.14), smoothstep(-0.41, 0.41, side * orbit + v * 0.6));
			hue = mix(hue, vec3(1.0, 0.97, 0.91), 0.39 * j * j);
			float light = smoothstep(0.51, 0.67, completion) * (1.0 - flight);
			power = 1.87 * j * j * flicker * light * (1.0 - defocus * 0.81) * (1.0 - smoothstep(0.67, 1.29, orbit));
		}
		// Only bright, in-focus grains produce a short diffraction cross. Enlarge
		// their bounds without enlarging the spot itself.
		float glitter = smoothstep(0.955, 1.0, j) * smoothstep(0.914, 1.0, cos(age * 1.58 + h * 264.3));
		glitter *= (1.0 - defocus) * (1.0 - failure_pulse);
		VERTEX = point * span + offset * (1.0 + 2.95 * glitter);
		tint = hue * power * (1.0 + 1.31 * glitter);
		strength = defocus;
		layer = glitter;
	} else if (surfaces) {
		layer = float(INSTANCE_ID + first_patch);
		bool arrive = layer >= act.w;
		vec4 cue = arrive ? next_act : act;
		float travel = arrive ? transition - 1.0 : transition;
		float part = arrive ? layer - act.w : layer;
		vec3 hue;
		float power;
		vec2 p = surface(cue, part, UV, hue, power).xy;
		illuminate(p, hue, power);
		p = dissolve(p, UV.x, travel);
		VERTEX = fold_away(p, closing()) * span;
		tint = hue;
		strength = power * skin_visibility(UV.x, travel) * (1.0 - smoothstep(0.18, 0.55, completion));
	} else if (comet_only || INSTANCE_ID == 3) {
		// A fourth sheet carries the tool's outbound comet and the returning light.
		float head = max(tool_pulse, success_pulse);
		float along = UV.x * head;
		vec2 point = comet(along);
		vec2 tangent = normalize(comet(along + 0.001) - point);
		VERTEX = (point + vec2(-tangent.y, tangent.x) * (UV.y - 0.5) * 0.074) * span;
		tint = comet_color();
		strength = smoothstep(0.0, 0.09, head);
		layer = 2.0;
	} else {
		vec3 hue;
		float power;
		float band = float(INSTANCE_ID) - 1.0;
		bool here = int(act.x) == AURORA;
		float travel = here ? transition : transition - 1.0;
		float u = UV.x * 2.0 - 1.0;
		vec2 p = stream(vec2(u, UV.y - 0.5), band, t, hue, power);
		VERTEX = fold_away(dissolve(p, abs(u), travel), closing()) * span;
		tint = hue;
		strength = power * skin_visibility(abs(u), travel) * (1.0 - smoothstep(0.18, 0.55, completion));
		layer = band;
	}
	VERTEX += origin * span;
}

// Conserve the line's area as it narrows below a pixel at a grazing angle.
float line_profile(float y, float width, float footprint) {
	float w = max(width, footprint);
	return exp(-abs(y) / w) * width / w;
}

void fragment() {
	if (particles) {
		vec2 p = (UV * 2.0 - 1.0) * (1.0 + 2.95 * layer);
		float r = dot(p, p);
		float light = exp(-r * mix(13.0, 5.0, strength)) + 0.32 * exp(-sqrt(r) * 4.0);
		if (layer > 0.0) {
			vec2 beam = abs(p);
			light += layer * (exp(-beam.y * 12.0 - beam.x * 0.91) + 0.57 * exp(-beam.x * 13.0 - beam.y * 1.56));
		}
		COLOR = vec4(tint * light, 1.0);
	} else if (surfaces) {
		bool arrive = layer >= act.w;
		vec4 cue = arrive ? next_act : act;
		float part = arrive ? layer - act.w : layer;
		COLOR = vec4(illumination(cue, part, UV, tint) * strength, 1.0);
	} else if (layer > 1.5) {
		float y = UV.y - 0.5;
		float wave = sin(19.0 * UV.x - age * 4.2) * (1.0 - UV.x) * 0.14;
		float trail = line_profile(y, 0.024, fwidth(y)) + 0.39 * exp(-abs(y) * 9.0);
		trail += 0.65 * line_profile(abs(y) - abs(wave), 0.014, fwidth(y));
		COLOR = vec4(tint * trail * strength * (0.25 + 0.58 * UV.x), 1.0);
	} else {
		float t = flow_time * 0.62;
		float x = UV.x * 23.0 - t * 0.85;
		float y = UV.y - 0.5;
		float folds = turbulence(vec2(x * 0.31 + layer, y * 8.1 + t * 0.15));
		y += 0.129 * (folds - 0.5);
		float strands = noise(vec2(x * 0.63 - layer, y * 98.0 + t * 0.38));
		float ribs = noise(vec2(x * 17.0 + 6.0 * folds, y * 2.0));
		float grazing = (length(dFdx(UV)) + length(dFdy(UV))) * span * 0.1;
		float px = fwidth(y);
		float thread = 0.5 + 0.5 * sin(484.0 * y + t + strands);
		float light = 0.081 + smoothstep(0.55, 1.0, strands) * 0.3;
		light += detail * 0.1 * pow(thread, 5.0) * (1.0 - smoothstep(0.002, 0.011, px));
		light *= exp(-abs(y) * 8.0 + 2.6 * (folds - 0.5));
		light += ribs * ribs * exp(-abs(y) * 5.3 + 5.0 * (folds - 0.57)) * 0.35;
		light += 0.93 * line_profile(y, 0.004, px) + 0.44 * line_profile(y - 0.092, 0.002, px);
		light += 0.14 * line_profile(y + 0.16, 0.0075, px);
		float sweep = sin(25.0 * y + 1.84 * folds + x * 0.31);
		light += 0.22 * exp(-abs(sweep) * 11.0 - abs(y) * 3.0) * smoothstep(0.35, 0.7, folds);
		vec3 hue = mix(tint, vec3(0.87, 0.92, 1.0), clamp(light * 0.27, 0.0, 1.0));
		float falloff = 1.0 - smoothstep(0.36, 0.5, abs(y));
		COLOR = vec4(hue * light * (1.15 + min(grazing, 1.5)) * strength * falloff, 1.0);
	}
}
