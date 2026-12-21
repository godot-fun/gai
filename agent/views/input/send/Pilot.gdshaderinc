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
	// The first break in the mist draws the pilot's eye. Let active tools,
	// thought and the end-of-run expressions take priority over this glance.
	float available = pose.y * (1.0 - reaction.x) * (1.0 - max(activity.x, activity.y));
	float follow = smoothstep(0.01, 0.10, dissolve) * (1.0 - smoothstep(0.14, 0.23, dissolve)) * available;
	vec2 look = heading;
	if (bird_opacity.x > 0.0) {
		look = mix(look, normalize(birds[0].xy), bird_opacity.x);
	}
	gaze = mix(gaze, look * 0.21, follow);
	float delight = smoothstep(0.123, 0.228, dissolve) * (1.0 - smoothstep(0.365, 0.455, dissolve)) * available;
	float quiet = (1.0 - max(watch, max(follow, delight))) * (1.0 - reaction.x);
	float stretch = activity.z * quiet;
	float cheer = max(reaction.y, delight);
	float puzzled = reaction.z;
	shut = max(shut, max(reaction.w, stretch * 0.96));
	gaze *= 1.0 - max(cheer, puzzled);
	float smile = max(cheer, hover * (1.0 - press) * quiet);
	p = rotation(0.13 * quiet * activity.x + 0.27 * puzzled - 0.09 * stretch) * p;
	p.y += 0.067 * breath - 0.040 + 0.032 * talk + 0.05 * follow + 0.13 * stretch + 0.135 * cheer;
	p.x *= 1.0 + 0.065 * stretch;
	p.y *= 1.0 - 0.08 * stretch;
	p -= gaze * 0.42;
	p.x *= 1.0 + 0.08 * p.y;
	vec2 visor = mix(vec2(0.35, 0.24), vec2(0.804, 0.564), reveal);
	float mask = rounded_box(p, visor, min(visor.y, 0.44));
	vec3 glass = mix(vec3(0.024, 0.032, 0.081), base * 0.18, smoothstep(-0.03, 0.56, p.y));
	glass += vec3(0.20, 0.23, 0.26) * smoothstep(0.0, 0.65, -p.y - 0.27 * p.x);
	glass += base * 0.14 * exp(-abs(mask) * 15.0);
	bg *= 1.0 - 0.42 * cover(mask - 0.04, 0.066);
	bg += 0.54 * exp(-abs(mask - 0.049) * 33.0) * smoothstep(-0.30, 0.72, p.y);

	// One mirrored pair of eyes. A blink narrows each light into a horizontal slit.
	p -= gaze * 0.58;
	float eye_side = sign(p.x);
	p.x = abs(p.x);
	p.y += 0.02 + 0.055 * max(speech, smile);
	vec2 e = p - vec2(0.306 * reveal, 0.0);
	float open = (1.0 - shut * (1.0 - cheer)) * reveal;
	open *= 1.0 - quiet * activity.y * 0.36;
	open *= 1.0 - puzzled * (0.24 + eye_side * 0.23);
	float h = mix(0.040, 0.218 + 0.012 * breath, open);
	float eye = rounded_box(e, vec2(0.111, h), min(0.111, h));
	vec2 arc = vec2(abs(e.x), e.y - 0.076);
	float arch = arc.y > -0.30 * arc.x ? length(arc - vec2(0.126, -0.038)) : abs(length(arc) - 0.132);
	eye = mix(eye, arch - 0.059 - 0.007 * delight, max(cheer, smile * greeting) * open);
	vec3 lamp = mix(base, vec3(1.0), 0.22);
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
