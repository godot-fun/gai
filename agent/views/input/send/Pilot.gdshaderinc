// Short saccades with long holds, a double blink and a slower breathing cycle.
// Each periodic term joins continuously at the 12 second boundary.
float glance(float start, float end) {
	return smoothstep(start, start + 0.18, elapsed) - smoothstep(end, end + 0.24, elapsed);
}

float blink(float at) {
	return 1.0 - smoothstep(0.012, 0.108, abs(elapsed - at));
}

vec3 pilot(vec2 p, vec3 bg, vec3 base, float aa, float reveal) {
	float breath = sin(elapsed * TAU / 3.0);
	float talk = speech * (0.54 + 0.46 * sin(elapsed * TAU * 3.75));
	float shut = blink(2.30) + blink(5.76) + blink(6.05) + blink(10.50);
	float left = glance(0.74, 2.24) + glance(7.65, 9.10);
	float right = glance(4.12, 5.34);
	vec2 gaze = vec2(0.113 * (right - left), 0.047 * right - 0.064 * left);
	// Look up during reasoning. Read back and forth while a tool is working.
	float scan = sin(elapsed * TAU * 0.75);
	gaze = mix(gaze, vec2(0.115, -0.158), activity.x);
	gaze = mix(gaze, vec2(0.17 * scan, 0.067), activity.y);
	gaze = mix(gaze, pointer * 0.18, hover * 0.86);
	// Watch the departing plane.
	float watch = smoothstep(0.21, 0.51, travel) * (1.0 - smoothstep(0.0, 0.58, after_exit));
	if (home < 1.0) {
		watch = 1.0 - smoothstep(0.40, 0.66, home);
	}
	gaze = mix(gaze, heading * 0.18, watch);
	// Follow one loose star across the visor, catch its reflection, then grin.
	float eyes_time = star_time - STAR_LAND - 0.02;
	float smile_time = eyes_time - STAR_EYES_HOLD - 0.13;
	float follow = smoothstep(0.0, 0.12, star_time) * (1.0 - smoothstep(-0.11, 0.02, eyes_time));
	float catch_light = smoothstep(-0.08, 0.0, eyes_time) * (1.0 - smoothstep(STAR_EYES_HOLD, STAR_EYES_HOLD + 0.10, eyes_time));
	float delight = smoothstep(-0.09, 0.0, smile_time) * (1.0 - smoothstep(SMILE_HOLD, SMILE_HOLD + 0.16, smile_time));
	float landing = 1.0 - smoothstep(0.0, 0.11, abs(eyes_time));
	gaze = mix(gaze, normalize(star_position) * vec2(0.24, 0.17), follow);
	float acting = max(max(watch, follow), max(catch_light, delight));
	float quiet = (1.0 - acting) * (1.0 - reaction.x);
	float stretch = activity.z * quiet;
	float cheer = reaction.y;
	float puzzled = reaction.z;
	shut = max(shut, max(reaction.w, stretch * 0.96));
	gaze *= 1.0 - max(max(catch_light, delight), max(reaction.y, puzzled));
	float smile = max(max(delight, cheer), hover * (1.0 - press) * quiet);
	p = rotation(0.13 * quiet * activity.x + 0.27 * puzzled - 0.09 * stretch) * p;
	vec3 reflection = vec3(1.0, 0.66, 0.18) * landing * exp(-2.6 * length(p - star_position));
	bg = mix(bg, vec3(1.0, 0.85, 0.47), reflection.r);
	p.y += 0.067 * breath - 0.040 + 0.032 * talk + 0.05 * follow + 0.065 * delight;
	p.y += 0.13 * stretch + 0.135 * cheer - 0.12 * landing;
	p.x *= 1.0 + 0.065 * stretch - 0.044 * landing;
	p.y *= 1.0 - 0.08 * stretch + 0.065 * landing;
	p -= gaze * 0.42;
	p.x *= 1.0 + 0.08 * p.y;
	vec2 visor = mix(vec2(0.35, 0.24), vec2(0.804, 0.564), reveal);
	float mask = rounded_box(p, visor, min(visor.y, 0.44));
	vec3 glass = mix(vec3(0.024, 0.032, 0.081), base * 0.18, smoothstep(-0.03, 0.56, p.y));
	glass += vec3(0.20, 0.23, 0.26) * smoothstep(0.0, 0.65, -p.y - 0.27 * p.x);
	glass += base * 0.14 * exp(-abs(mask) * 15.0);
	glass += 0.48 * reflection;
	bg *= 1.0 - 0.42 * cover(mask - 0.04, 0.066);
	bg += 0.54 * exp(-abs(mask - 0.049) * 33.0) * smoothstep(-0.30, 0.72, p.y);

	// One mirrored pair of eyes. A blink narrows each light into a horizontal slit.
	p -= gaze * 0.58;
	float eye_side = sign(p.x);
	p.x = abs(p.x);
	p.y += 0.02 + 0.055 * max(speech, smile);
	vec2 e = p - vec2(0.306 * reveal, 0.0);
	float open = (1.0 - shut * (1.0 - max(catch_light, max(cheer, delight)))) * reveal;
	open *= 1.0 - quiet * activity.y * 0.36;
	open *= 1.0 - puzzled * (0.24 + eye_side * 0.23);
	float h = mix(0.040, 0.218 + 0.012 * breath, open);
	float eye = rounded_box(e, vec2(0.111, h), min(0.111, h));
	vec2 arc = vec2(abs(e.x), e.y - 0.076);
	float arch = arc.y > -0.30 * arc.x ? length(arc - vec2(0.126, -0.038)) : abs(length(arc) - 0.132);
	eye = mix(eye, arch - 0.059 - 0.007 * delight, max(max(cheer, delight), smile * greeting) * open);
	eye = mix(eye, star_distance(e * vec2(1.0, 0.82)) - 0.23 - 0.046 * landing, catch_light * open);
	vec3 lamp = mix(base, vec3(1.0), 0.22);
	float pulse = 1.0 + 0.095 * sin(23.0 * eyes_time);
	lamp = mix(lamp, vec3(1.0, 0.68, 0.15) * pulse, catch_light);
	lamp = mix(lamp, vec3(1.0, 0.77, 0.49), puzzled);
	glass += lamp * 0.49 * exp(-max(eye, 0.0) * 8.5);
	glass = mix(glass, mix(lamp, vec3(1.0), clamp(0.47 - e.y * 1.82, 0.0, 1.0)), cover(eye, aa));

	float cheek = rounded_box(p - vec2(0.465, 0.226), vec2(0.090, 0.037), 0.037);
	glass = mix(glass, vec3(1.0, 0.52, 0.46), cover(cheek, aa) * smile);
	vec2 mouth = p - vec2(0.0, 0.238);
	mouth.y += mix(0.34, -0.52, puzzled) * min(mouth.x, 0.096);
	float lip = rounded_box(mouth, vec2(0.113 - 0.028 * talk, 0.042 + 0.064 * talk), 0.042);
	glass = mix(glass, mix(lamp, vec3(1.0), 0.63), cover(lip, aa) * max(max(speech, smile), puzzled));
	return mix(bg, glass, cover(mask, aa));
}
