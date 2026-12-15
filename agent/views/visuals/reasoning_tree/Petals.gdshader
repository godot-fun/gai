shader_type canvas_item;
render_mode unshaded;
#include "Canopy.gdshaderinc"
#include "Flight.gdshaderinc"
#include "Seasons.gdshaderinc"

// The vertex style matches Motif in ReasoningTreeGeometry.gd.
const int LEAF = 0;
const int SPARK = 1;
const int HAZE = 2;
const int PETAL = 3;
const int BUD = 4;
const int MOTE = 5;
const int GEM = 6;
const int SHOWER = 7;
const int POLLEN = 8;
const int BEACON = 9;
const int DROP = 10;
const int TRAIL = 11;
const int SPLASH = 12;
const int FLURRY = 13;
const int WISTERIA = 14;
const int FIREFLY = 15;

uniform vec2 flights[12]; // signed launch time and target mark on the moon

varying flat int kind;
varying flat vec3 dye;
varying flat vec4 event;
varying flat float seed;
varying flat float opacity;
varying flat float light;
varying flat vec2 incidence;
varying flat vec4 form; // blossom, maple, ice, variation

void vertex() {
	kind = int(COLOR.r * 255.0 + 0.5);
	incidence = vec2(0.0);
	seed = COLOR.b;
	float tint = COLOR.g;
	float size = CUSTOM0.x;
	float angle = CUSTOM0.y;
	float birth = CUSTOM0.z;
	int limb = int(CUSTOM0.w);
	event = limb < 0 ? vec4(-1.0) : calls[max(0, limb)];
	float phase = seed * TAU;
	float age = seconds * (0.90 + seed * 0.67);
	float wave = sin(age + phase + VERTEX.x * 0.018);
	float open = smoothstep(0.0, 0.17, growth - birth);
	light = signal_at(birth, event);
	float draft = length(wind.zw) * influence(VERTEX);
	light += draft * 0.85;
	float warmth = smoothstep(0.68, 0.85, tint + activity.z * 0.11);
	if (finish > 0.0) {
		warmth = mix(warmth, 1.0, smoothstep(0.0, 0.44, finish - birth * 0.54));
	}
	// A successful branch keeps a warm edge after the pulse. Its buds open in
	// sequence. Failed branches shed a few vermilion petals instead.
	float bloom = event.x == 2.0 ? smoothstep(0.06, 0.74, event.z + seed * 0.17) : 0.0;
	warmth = mix(warmth, 1.0, 0.49 * bloom * smoothstep(0.27, 0.78, tint));
	float tone = 0.04 + 0.57 * seed + 0.36 * tint + 0.095 * wave + 0.26 * light + 0.07 * bloom;
	dye = mix(jade(tone), gold(tone), warmth);
	opacity = COLOR.a * open;
	vec2 point = VERTEX + breeze(VERTEX);
	vec2 extent = vec2(size);
	float variation = fract(seed * 14.26 + dot(VERTEX, vec2(0.0523, 0.0431)));
	vec4 cycle = seasons(season_delay(VERTEX) + (variation - 0.5) * 0.21);
	// Keep the complementary colors of neighboring leaves distinct. Let each
	// leaf cross the transition quickly while the whole crown takes its time.
	if (kind == LEAF || kind == BUD || kind == PETAL) {
		cycle = smoothstep(vec4(0.31), vec4(0.69), cycle);
	}
	cycle *= 1.0 - smoothstep(0.04, 0.59, finish - birth * 0.25);
	form = vec4(0.0, 0.0, 0.0, variation);

	if (kind == LEAF || kind == PETAL || kind == SHOWER) {
		// The two faces of a leaf alternate in the wind. Foreshortening is strongest
		// on the loose petals, which also accelerate downward in the closing gust.
		angle += 0.32 * wave + draft * sin(phase + seconds * 4.0);
		extent *= open * (0.67 + activity.z * 0.26 + activity.y * 0.10 + bloom * 0.055);
		extent.y *= 0.12 + 0.42 * abs(sin(phase + seconds * 0.98 + point.x * 0.019));
		if (kind == LEAF) {
			// Thin laminae take a cold sky reflection and amber rim light. The
			// gradient belongs to the whole spray, the twist to this leaf alone.
			vec2 gradient = abs(UV) - 2.0;
			UV = sign(UV);
			float relief = floor(COLOR.a * 255.0 + 0.5);
			float z = floor(relief / 32.0) / 7.0;
			float shadow = mod(relief, 32.0) / 31.0 * (1.0 - z * 0.54);
			float roll = sin(phase + seconds * 0.98 + point.x * 0.019);
			vec2 axis = vec2(cos(angle), sin(angle));
			vec2 slope = gradient + vec2(-axis.y, axis.x) * roll * 0.68 + axis * (seed - 0.51);
			vec3 normal = normalize(vec3(slope, 0.75));
			vec3 lamp = normalize(vec3(moon_center() - point, 362.0));
			vec3 half_ray = normalize(lamp + vec3(0.0, 0.0, 1.0));
			float sun = max(0.0, dot(normal, lamp));
			float flash = pow(max(0.0, dot(normal, half_ray)), 34.0);
			float key = 0.058 + 0.26 * z + 0.31 * seed + 0.23 * tint + 0.29 * sun - shadow * 0.40;
			key += 0.19 * light + 0.07 * bloom + 0.05 * wave;
			incidence = vec2(dot(axis, lamp.xy), (0.29 + 0.71 * sun) * (1.0 - 0.73 * shadow));
			dye = mix(jade(key), gold(key + 0.11), warmth);
			float flower = cycle.x * smoothstep(0.18, 0.42, variation + 0.12 * z);
			float fan = cycle.z * smoothstep(0.24, 0.65, variation + 0.12 * tint);
			form.xyz = vec3(flower, fan, cycle.w);
			float sunward = 0.13 * gradient.x - 0.18 * gradient.y;
			vec3 pink = plum(key + sunward + 0.055);
			dye = mix(dye, pink, flower);
			dye = mix(dye, maple(key * 0.85 + 0.31 * tint + sunward - 0.02), cycle.z);
			dye = mix(dye, frost(key + sunward + 0.055), cycle.w);
			dye = mix(dye, gold(0.99), flash * (0.80 - 0.43 * shadow));
			opacity = open * (0.60 + 0.28 * z + 0.09 * sun);
			extent *= 0.80 + 0.44 * z;
			float broad = flower + fan;
			extent.y = mix(extent.y, extent.x * (0.60 + 0.39 * abs(roll)), broad);
			extent *= 1.0 - 0.14 * flower + 0.25 * fan;
			// Only a few frosted leaves hang on through the winter.
			float shed = cycle.w * (1.0 - smoothstep(0.53, 0.82, variation - 0.1 * gradient.y));
			extent *= 1.0 - 0.95 * shed;
			opacity *= 1.0 - shed;
			angle += flower * (seed - 0.5) * 1.38 + fan * (0.58 + 0.24 * wave);
			point += (z - 0.44) * (vec2(9.0 * wave + 5.0 * sin(point.x * 0.023 + seconds), 4.9 * roll) - gaze * vec2(12.0, 6.0));
		}
		if (kind == LEAF && finish > 0.43) {
			// The crown is drawn into the wings. A few leaves stay on their shafts
			// until the power stroke, then drift away in its wake.
			float ticket = fract(seed * 27.71 + birth * 4.08 + VERTEX.x * 0.007);
			float turn_at = 0.43 + 0.31 * seed + 0.10 * birth;
			float gather = smoothstep(0.0, 0.62, finish - turn_at);
			float release = 1.22 + ticket * 1.78;
			vec4 traits = vec4(floor(CUSTOM1.z), CUSTOM1.w, sign(CUSTOM1.x), 2.0 * fract(CUSTOM1.z));
			vec2 perch = project_plume(CUSTOM1.xy, traits, min(finish, release)).xy;
			vec2 eddy = vec2(155.0 * sign(point.x) * sin(2.7 * gather + ticket), -82.0 + 84.0 * sin(phase + gather * 5.2));
			point = mix(point, perch, gather) + sin(gather * PI) * eddy;
			angle += gather * (4.6 + 2.0 * seed);
			extent *= 1.0 - 0.57 * gather;
			dye = mix(dye, gold(0.74 + 0.24 * seed), gather);
			if (seed < 0.88) {
				opacity *= 1.0 - smoothstep(0.52, 0.99, gather);
			} else {
				float drift = max(0.0, finish - release);
				point += vec2(154.0 * sin(ticket * 83.0 + drift * 1.84), -34.0 + 202.0 * drift) * drift;
				angle += 6.2 * drift;
				opacity *= smoothstep(0.0, 28.0, -point.y) * (1.0 - smoothstep(0.46, 1.57, drift));
			}
		} else if (kind == PETAL) {
			float t = fract(seconds * (0.087 + seed * 0.13) + seed * 19.0 + VERTEX.x * 0.005);
			point += vec2(132.0 * t + 28.0 * sin(phase + t * 12.0), t * -point.y);
			angle += t * 9.6;
			opacity *= smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.89, 1.0, t));
			form.y = cycle.z;
			extent *= 1.0 + cycle.z * 0.98 + cycle.x * 0.53;
			extent.y = mix(extent.y, extent.x * (0.58 + 0.32 * wave), cycle.z);
			dye = mix(mix(dye, gold(0.96), 0.64), plum(0.77 + 0.23 * seed), cycle.x);
			dye = mix(dye, maple(0.45 + 0.46 * seed), cycle.z);
			dye = mix(dye, frost(0.85), cycle.w);
			if (event.x > 2.5) {
				dye = ember();
			}
		} else if (kind == SHOWER) {
			float t = max(0.0, finish - seed * 0.43 - birth * 0.24);
			opacity = smoothstep(0.0, 0.20, t);
			point += vec2((angle - PI) * 54.0 * t + 84.0 * t, (350.0 * t - 197.0) * t);
			opacity *= smoothstep(0.0, 20.0, -point.y);
			angle += 6.2 * t;
			vec4 last = seasons(season_delay(VERTEX));
			dye = gold(0.75 + 0.25 * seed);
			dye = mix(dye, plum(0.56 + 0.41 * seed), last.x);
			dye = mix(dye, maple(0.54 + 0.46 * seed), last.z);
			dye = mix(dye, frost(0.61 + 0.37 * seed), last.w);
			form.y = last.z;
			extent.y *= 1.0 + last.z * 0.96;
		}
	} else if (kind == BUD) {
		float opening = max(bloom, smoothstep(0.16, 0.78, finish));
		form.x = cycle.x;
		dye = mix(dye, plum(0.55 + 0.51 * seed), cycle.x);
		dye = mix(dye, maple(0.51 + 0.45 * seed), cycle.z);
		dye = mix(dye, frost(0.72 + 0.27 * seed), cycle.w);
		float tilt = 0.58 + 0.41 * abs(cos(phase + wave * 0.26));
		angle = phase * 2.76 + 0.27 * wave;
		extent *= vec2(1.0, tilt) * (0.68 + 0.61 * seed + opening * 0.45);
		dye = mix(dye, gold(0.70 + 0.28 * seed), opening);
		opacity *= (0.61 + 0.17 * wave + 0.19 * seed) * (1.0 - 0.69 * cycle.w);
	} else if (kind == WISTERIA) {
		float t = abs(angle);
		float show = smoothstep(0.29 * t, 0.42 + 0.58 * t, cycle.y);
		angle = -sign(angle) * (0.26 + 0.61 * seed) + 0.19 * wave;
		extent *= vec2(1.08, 0.94 + 0.08 * wave) * show * open;
		float shade = 0.53 * seed + 0.40 * tint + 0.19 * (1.0 - t) + 0.19 * light;
		vec3 violet = night ? vec3(0.125, 0.139, 0.48) : vec3(0.19, 0.08, 0.41);
		vec3 silk = night ? vec3(0.82, 0.78, 1.0) : vec3(0.66, 0.46, 0.94);
		dye = mix(violet, silk, smoothstep(0.06, 0.99, shade));
		opacity *= show * (0.68 + 0.29 * tint);
	} else if (kind == FIREFLY) {
		float pulse = pow(0.5 + 0.5 * sin(age * 2.32 + angle), 4.0);
		float t = seconds * 0.63 + angle;
		point += vec2(52.0 * sin(t + phase) + 13.0 * cos(2.74 * t), 31.0 * cos(age * 0.64) + 8.0 * sin(4.9 * t));
		point += wind.zw * 82.0 * influence(point);
		angle = 0.0;
		dye = night ? mix(vec3(0.55, 1.0, 0.50), gold(0.98), tint) : jade(0.54);
		opacity *= (0.13 + 0.97 * pulse) * cycle.y * smoothstep(0.0, 23.0, -point.y);
		extent *= cycle.y * (0.68 + 0.52 * pulse);
	} else if (kind == MOTE) {
		// Near dust lags behind the eye and softens into out-of-focus discs.
		float near_lens = smoothstep(0.89, 0.99, seed);
		point += gaze * vec2(1.0, 0.56) * (14.0 - 34.0 * seed - 21.0 * near_lens);
		extent *= 1.0 + 1.94 * near_lens;
		point += 0.85 * draft * vec2(point.y - wind.y, wind.x - point.x);
		float gust = smoothstep(1.1, 1.93, finish) - smoothstep(2.23, 3.47, finish);
		point += gust * vec2(102.0 * sin(point.y * 0.012 + phase), -69.0 + 24.0 * sin(phase));
		point += vec2(21.0 * sin(age * 0.71 + angle), 30.0 * cos(phase + seconds * 0.58));
		opacity *= (0.15 + 0.84 * pow(0.5 + 0.5 * wave, 3.0)) * smoothstep(-12.0, 37.0, -point.y);
		angle = 0.0;
		opacity *= 1.0 - 0.71 * cycle.w;
	} else if (kind == FLURRY) {
		float depth = COLOR.a;
		float speed = 42.0 + depth * 71.0 + seed * 12.0;
		float y = mod(810.0 + VERTEX.y + seconds * speed, 810.0) - 810.0;
		float flutter = sin(y * 0.012 + phase + seconds * 0.34);
		point = vec2(VERTEX.x + 49.0 * flutter + 22.0 * sin(phase + seconds * 0.83), y);
		point -= gaze * depth * depth * vec2(69.0, 29.0);
		point += wind.zw * 76.0 * influence(point);
		angle += seconds * (0.51 + 0.68 * tint);
		dye = frost(0.74 + 0.26 * seed);
		form.z = depth;
		opacity = open * cycle.w * (0.16 + 0.68 * depth) * smoothstep(0.0, 36.0, -point.y);
		opacity *= smoothstep(-806.0, -735.0, point.y);
		if (opacity < 0.001) {
			extent = vec2(0.0);
		}
	} else if (kind == GEM) {
		float hanging = smoothstep(0.32, 0.51, event.y);
		float quiet = smoothstep(0.12, 1.47, event.z);
		point.x += swing(CUSTOM0.w);
		extent *= hanging * open * mix(1.10, 0.59, quiet);
		extent.x /= max(0.7, aspect_scale);
		opacity *= step(0.5, event.x) * hanging;
	} else if (kind == POLLEN) {
		float t = event.z;
		float radius = (1.0 - exp(-t * 3.8)) * (21.0 + 65.0 * seed);
		point += vec2(cos(angle), sin(angle)) * radius;
		point.y += 94.0 * t * t - 46.0 * t;
		point.x += swing(CUSTOM0.w) + 18.0 * t;
		dye = event.x > 2.5 ? ember() : gold(0.97);
		opacity *= smoothstep(0.0, 0.13, t) * (1.0 - smoothstep(0.25, 0.92, t));
		extent *= opacity;
	} else if (kind == DROP) {
		float t = smoothstep(0.08, drop_time, event.z);
		float fall = clamp((event.z - 0.08) / (drop_time - 0.08), 0.0, 1.0);
		point.y *= 1.0 - fall * fall;
		point.x = mix(point.x + swing(CUSTOM0.w), event.w, t);
		extent *= vec2(0.60, 0.64 + 0.54 * t);
		opacity *= smoothstep(0.0, 0.14, t) * (1.0 - step(drop_time, event.z));
		dye = event.x > 2.5 ? ember() : gold(1.0);
	} else if (kind == SPLASH) {
		float t = limb < 0 ? seconds - landing : event.z - drop_time;
		float speed = (111.0 + 148.0 * seed) * (limb < 0 ? 1.34 : 1.0);
		float airborne = speed / 542.0;
		if (t < 0.0 || t > airborne) {
			extent = vec2(0.0);
		} else {
			point += vec2(angle * t, (542.0 * t - speed) * t);
			angle = atan(1084.0 * t - speed, angle);
			extent.y *= 0.57;
			opacity = 1.0 - smoothstep(0.61, 1.0, t / airborne);
			dye = event.x > 2.5 ? ember() : gold(0.96);
		}
	} else if (kind == TRAIL) {
		// A retiring pendant releases a comet. All points follow the same curve,
		// delayed along its tail. The leading point lands as the inlay appears.
		vec2 flight = flights[max(0, limb)];
		float t = (seconds + 1.0 - abs(flight.x)) / FLIGHT_TIME - angle * 0.15;
		if (flight.x == 0.0 || t < 0.0 || t > 1.08) {
			extent = vec2(0.0);
		} else {
			bool outer = flight.y >= 60.0;
			float a = flight.y * TAU / (outer ? -60.0 : 60.0);
			float r = (outer ? OUTER_RING : INNER_RING) / moon_scale();
			vec2 target = moon_center() + vec2(sin(a) / aspect_scale, -cos(a)) * r;
			point.x += swing(CUSTOM0.w);
			float u = smoothstep(0.0, 1.0, t);
			vec2 bend = (point + target) * 0.5 + vec2(184.0, 230.0);
			vec2 tangent = mix(bend - point, target - bend, u);
			point = mix(mix(point, bend, u), mix(bend, target, u), u);
			dye = flight.x < 0.0 ? ember() : gold(1.0 - 0.34 * angle);
			opacity *= (1.0 - smoothstep(0.98, 1.08, t)) * (angle == 0.0 ? 1.7 : 0.77);
			extent *= angle == 0.0 ? vec2(1.0) : vec2(1.65, 0.61);
			angle = angle == 0.0 ? 0.0 : atan(tangent.y, tangent.x);
		}
	} else if (kind == BEACON) {
		float twinkle = pow(0.5 + 0.5 * wave, 12.0);
		float peak = min(light, 1.0);
		opacity *= 0.49 * twinkle + 1.02 * peak * (0.38 + seed);
		extent *= 0.39 + 0.58 * peak + 0.26 * twinkle;
		dye = gold(0.97);
		angle = 0.0;
	} else if (kind == SPARK || kind == HAZE) {
		opacity *= 0.83 + 0.17 * wave;
		if (kind == HAZE) {
			dye = mix(dye, plum(tone), cycle.x);
			dye = mix(dye, maple(tone), cycle.z);
			dye = mix(dye, frost(tone), cycle.w);
			opacity *= 1.0 - 0.51 * cycle.w;
		}
		if (kind == SPARK && finish > 2.28) {
			float t = smoothstep(2.28 + seed * 0.52, 3.58 + seed * 0.28, finish);
			vec2 center = vec2(0.0, -374.0);
			vec2 orbit = turn(t * (2.6 + seed)) * (point - center);
			point = mix(center, MOON_CENTER, t) + orbit * (1.0 - t * (0.54 + seed * 0.28));
			opacity *= 1.0 - smoothstep(0.92, 1.0, t);
		}
	}
	if (kind != LEAF && kind != MOTE && kind != SHOWER && kind != SPARK) {
		opacity *= 1.0 - smoothstep(0.50, 1.10, finish - seed * 0.12);
	}
	VERTEX = point + mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * (UV * extent);
}

float line(float d, float width, float aa) {
	return 1.0 - smoothstep(width, width + aa, abs(d));
}

float glint(vec2 p) {
	float d = length(p);
	return 0.62 * exp2(-d * d * 9.0) + exp2(-d * d * 102.0)
			+ 0.45 * exp2(-45.0 * min(abs(p.x), abs(p.y)) - d * 3.8);
}

// Each petal opens about the calyx. A shared radius keeps the gold rim
// at least one pixel wide once the completed pendant recedes.
vec4 lotus_petal(vec2 p, float inclination, float height, float width, float aa) {
	vec2 q = transpose(turn(inclination)) * p;
	float t = clamp(-q.y / height, 0.0, 1.0);
	float span = width * pow(max(0.0, sin(PI * t)), 0.78);
	float contour = max(abs(q.x) - span, max(q.y, -q.y - height));
	float edge = smoothstep(-0.063 - aa, 0.01, contour);
	float vein = bell(q.x * 28.0) * (1.0 - t);
	vec3 silk = gold(0.59 + 0.21 * t + 0.10 * cos(q.x * 23.0 + 1.57));
	silk = mix(silk, gold(1.0), min(1.0, edge + vein * 0.87));
	return vec4(silk, 1.0 - smoothstep(-aa, aa, contour));
}

vec4 flower(vec2 p) {
	float d = length(p);
	float a = atan(p.y, p.x + 0.0001);
	float aa = max(0.66 * fwidth(d), 0.009);
	float age = event.z;
	float opened = smoothstep(0.0, 0.45, age);
	float shape = glint(p * 1.48) * 0.71;
	vec3 tint = gold(0.94);
	if (event.x == 1.0) {
		// Two beads chase one another while the tool is running.
		float orbit = a - seconds * 3.93;
		float arc = pow(0.5 + 0.5 * cos(orbit * 2.0), 3.0);
		float ring = line(d - 0.43, 0.007, aa) * (0.24 + arc);
		float beads = bell(sin(orbit) * 8.7) * bell((d - 0.43) * 14.0);
		shape += ring + 1.1 * beads + 0.66 * line(d - 0.34, 0.003, aa) * (1.0 - arc);
		shape += line(abs(p.x) + abs(p.y) * 0.65 - 0.18, 0.008, aa);
		tint = mix(jade(0.93), gold(0.99), min(1.0, 1.31 * beads + 0.71 * shape * bell(d * 2.9)));
	} else if (event.x == 3.0) {
		vec2 q = p - vec2(0.0, 0.06 * opened);
		float facet = abs(q.x) * 1.35 + abs(q.y);
		float gem = 1.0 - smoothstep(0.42 - aa, 0.42 + aa, facet);
		shape += line(facet - 0.55, 0.016, aa) + 0.50 * gem;
		float crossbar = line(abs(q.x) - abs(q.y), 0.028, aa) * (1.0 - smoothstep(0.16, 0.24, length(q)));
		shape += crossbar + 0.72 * line(facet - 0.41, 0.007, aa);
		tint = mix(ember() * (0.69 + 0.31 * smoothstep(-0.2, 0.3, q.x)), gold(1.0), crossbar * 0.84);
	} else {
		vec2 q = vec2(abs(p.x), p.y - 0.21);
		float spread = 0.21 + 0.79 * opened;
		float pulse = 0.026 * sin(seconds * 1.62 + seed * TAU);
		vec4 base = lotus_petal(q, spread * (1.32 + pulse), 0.64, 0.127, aa);
		vec4 side = lotus_petal(q, spread * (0.69 + pulse), 0.70, 0.158, aa);
		vec4 bud = lotus_petal(q, 0.0, 0.75, 0.155, aa);
		vec3 silk = mix(mix(base.rgb, side.rgb, side.a), bud.rgb, bud.a);
		float petals = max(max(base.a, side.a), bud.a);
		float drop = abs(p.x) * 1.54 + abs(p.y - 0.45);
		float jewel = 1.0 - smoothstep(0.115 - aa, 0.115 + aa, drop);
		float arc = line(d - 0.59, 0.003, aa) * smoothstep(-0.16, 0.46, p.y);
		float core = glint(vec2(p.x, p.y - 0.18) * 2.38);
		shape += petals + jewel + core + 0.45 * arc;
		shape += 0.64 * (1.0 - opened) * line(d - 0.93 * opened, 0.012, aa);
		tint = mix(tint, silk, petals);
		tint = mix(tint, gold(1.0), min(1.0, core + jewel * 0.74));
	}
	return vec4(tint, min(1.0, shape));
}

void fragment() {
	vec2 p = UV;
	float d = length(p);
	vec4 paint = vec4(dye, 1.0);
	if (kind == LEAF || kind == PETAL || kind == SHOWER) {
		float midrib = p.y + 0.28 * (1.0 - p.x * p.x);
		float leaf = abs(midrib) + pow(abs(p.x), 1.47);
		float aa = max(0.035, fwidth(leaf) * 0.55);
		paint.a = (1.0 - smoothstep(0.92 - aa, 0.92 + aa, leaf)) * (0.82 + 0.18 * p.x);
		float ridge = line(midrib, 0.025, aa);
		float lip = smoothstep(0.55, 0.88, leaf) * max(0.0, 0.32 + p.x * incidence.x);
		paint.rgb = dye * (0.78 + 0.23 * smoothstep(-aa, aa, midrib));
		paint.rgb = mix(paint.rgb, jade(0.95), 0.11 * smoothstep(0.0, aa, midrib));
		float glint = incidence.y * (0.44 * lip + 0.09 * ridge);
		paint.rgb = mix(paint.rgb, gold(1.0), min(0.9, glint + 0.075 * ridge + 0.23 * light));
		if (form.x > 0.001) {
			paint = mix(paint, plum_blossom(p, dye, form.w), form.x);
		}
		if (form.y > 0.001) {
			paint = mix(paint, maple_leaf(p, dye, form.w), form.y);
		}
	} else if (kind == WISTERIA) {
		paint = wisteria(p, dye);
	} else if (kind == FIREFLY) {
		paint.a = 1.78 * bell(d * 9.0) + 0.26 * bell(d * 2.41);
		paint.rgb = mix(dye, gold(1.0), 0.61 * bell(d * 6.4));
	} else if (kind == HAZE) {
		paint.a = 0.38 * exp2(-d * d * 6.4);
	} else if (kind == FLURRY) {
		paint.a = snow_crystal(p, form.z);
	} else if (kind == GEM) {
		paint = flower(p);
	} else {
		float flash = pow(0.5 + 0.5 * sin(3.0 * seconds + seed * 91.0), 8.0);
		paint.a = glint(p) * (0.6 + 0.55 * flash + 0.32 * light);
		paint.rgb = mix(dye, gold(1.0), 0.45 + 0.45 * flash);
		if (kind == MOTE && seed > 0.89) {
			float soft = 0.14 * bell(d * 2.2) + 0.04 * bell((d - 0.48) * 11.0);
			paint.a = mix(paint.a, soft, smoothstep(0.89, 0.99, seed));
		} else if (kind == BUD && (event.x == 2.0 || finish >= 0.0)) {
			float angle = atan(p.y, p.x + 0.001);
			float petal = 0.5 + 0.5 * cos(5.0 * angle + seed * TAU);
			float open = smoothstep(0.04, 0.76, max(event.z, finish) - 0.16 * seed);
			float outline = (0.11 + 0.25 * pow(petal, 0.47)) * open;
			float edge = 1.0 - smoothstep(outline, outline + max(0.041, fwidth(d) * 0.58), d);
			paint.a = mix(paint.a, 0.72 * edge + 0.41 * glint(p), open);
			paint.rgb = mix(dye, gold(1.0), 0.79 * edge + 0.21 * flash);
			paint.rgb = mix(paint.rgb, gold(0.56), open * bell(d * 7.6));
		} else if (kind == BEACON) {
			paint.a += 0.56 * exp2(-d * d * 39.0) + 0.21 * exp2(-d * d * 5.0);
		}
		if (kind == BUD && form.x > 0.0) {
			paint = mix(paint, plum_blossom(p, dye, form.w), form.x);
		}
		if (kind == TRAIL || kind == SPLASH) {
			paint.rgb = dye;
		} else if ((kind == POLLEN || kind == DROP) && event.x > 2.5) {
			paint.rgb = ember();
		}
	}
	COLOR = vec4(paint.rgb, clamp(paint.a * opacity, 0.0, 1.0));
}
