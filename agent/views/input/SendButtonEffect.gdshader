shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

uniform vec2 button_size;
uniform vec2 flight_bounds;
uniform vec4 launch_controls;

const vec2 NOSE = vec2(0.49, -0.54);
const vec2 UPPER_FOLD = vec2(-0.235, 0.076);
const vec2 LOWER_FOLD = vec2(-0.09, 0.19);
const float TAKEOFF = 0.064;
const float EXIT_MARGIN = 1.6;
const float TRAIL_HALF_WIDTH = 5.6;

varying vec3 launch_pose;
varying vec2 heading;
varying float exit_distance;
varying float rim;

uniform vec4 accent : source_color = vec4(0.0, 0.84, 0.68, 1.0);
uniform vec4 stop_color : source_color = vec4(0.85, 0.30, 0.30, 1.0);
uniform float disc_radius = 0.47;
// Ready, running and stop weights. The empty composer leaves all three at zero.
uniform vec3 pose = vec3(0.0);
uniform vec2 pointer = vec2(0.0);
uniform float hover = 0.0;
uniform float press = 0.0;
uniform float travel = 1.0;
uniform float after_exit = 1.0;
uniform float dissolve = 1.0;
uniform float elapsed = 0.0;
uniform float speech = 0.0;
uniform float greeting = 0.0;
uniform bool light_theme = false;

float cover(float d, float aa) {
	return 1.0 - smoothstep(-aa, aa, d);
}

float rounded_box(vec2 p, vec2 half_size, float radius) {
	vec2 d = abs(p) - half_size + radius;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - radius;
}

// A broad overhead reflection and a narrow strip of light reflected up from the lower lip.
vec3 enamel(vec2 p, vec3 base, float aa) {
	float r = length(p);
	vec2 light = p - pointer * 0.13;
	float top = clamp(0.51 - 0.45 * light.y - 0.22 * light.x, 0.0, 1.0);
	vec3 cool = mix(base.brg, base.gbr, pose.z);
	vec3 shade = mix(base, cool, 0.32) * 0.44 + vec3(0.016, 0.008, 0.06);
	vec3 body = mix(shade, base, top);
	body *= 0.69 + 0.31 * smoothstep(0.28, 0.97, r);
	body += 0.19 * mix(cool, base, 0.65) * smoothstep(0.70, 1.0, r);
	float bounce = length((light - vec2(0.26, 0.92)) * vec2(1.0, 1.8));
	body += mix(base, vec3(1.0), 0.36) * 0.55 * exp(-3.5 * bounce);
	float sky = -light.y - light.x * 0.32;
	body = mix(body, mix(vec3(1.0), base, 0.35), 0.29 * smoothstep(0.59, 1.14, sky));
	body += 0.39 * exp(-length((light + vec2(0.34, 0.72)) * vec2(2.4, 6.0)));
	float arc = abs(length(light - vec2(0.06, 0.16)) - 1.015);
	body += 0.5 * cover(arc - 0.013, aa) * smoothstep(0.68, 0.96, top);
	body = mix(body, mix(base, vec3(1.0), 0.28), cover(0.957 - r, aa) * (0.39 + 0.27 * sin(5.0 * p.y)));
	if (light_theme) {
		// Give even a white accent a silhouette on a white composer.
		body *= 1.0 - 0.35 * smoothstep(1.0 - 2.2 * aa, 1.0, r);
	}
	return body;
}

float side(vec2 p, vec2 a, vec2 b) {
	vec2 v = b - a;
	return length(p - a - v * clamp(dot(p - a, v) / dot(v, v), 0.0, 1.0));
}

float line(vec2 p, vec2 a, vec2 b) {
	vec2 n = normalize(b - a);
	return dot(p - a, vec2(-n.y, n.x));
}

float facet(vec2 p, vec2 a, vec2 b, vec2 c) {
	float d = max(max(line(p, a, b), line(p, b, c)), line(p, c, a));
	return min(min(side(p, a, b), side(p, b, c)), side(p, c, a)) * sign(d);
}

// All four folds meet at one nose. Shade the creases separately from the outer silhouette.
vec4 plane(vec2 p, vec3 base, float aa) {
	vec2 nose = NOSE;
	vec2 a = UPPER_FOLD;
	vec2 b = vec2(-0.125, 0.50);
	vec2 c = LOWER_FOLD;
	float upper = facet(p, vec2(-0.65, -0.10), a, nose);
	float fold = facet(p, a, b, nose);
	float tail = facet(p, b, vec2(0.13, 0.235), nose);
	float lower = facet(p, c, vec2(0.36, 0.52), nose);
	float d = min(min(upper, fold), min(tail, lower));
	vec3 blue = mix(base * 0.86, vec3(1.0), 0.40);
	vec3 paper = mix(base * 0.33, blue, cover(line(p, b, c), aa));
	paper = mix(paper, vec3(1.0), cover(line(p, a, nose), aa));
	paper = mix(paper, mix(blue, vec3(1.0), 0.49 + 0.75 * p.x), cover(line(p, nose, c), aa));
	float shadow = (light_theme ? 0.62 : 0.46) * cover(d - 0.025, 0.14);
	float shape = cover(d - 0.025, aa);
	return vec4(paper * shape, shape + shadow * (1.0 - shape));
}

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
	gaze = mix(gaze, pointer * 0.15, hover * 0.80);
	// Watch the departing plane, then resume the normal glance cycle.
	float watch = smoothstep(0.21, 0.51, travel) * (1.0 - smoothstep(0.0, 0.58, after_exit));
	gaze = mix(gaze, heading * 0.18, watch);
	float smile = hover * (1.0 - press) * (1.0 - watch);
	p.y += 0.067 * breath - 0.040 + 0.032 * talk;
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
	p.x = abs(p.x);
	p.y += 0.02 + 0.055 * max(speech, smile);
	vec2 e = p - vec2(0.306 * reveal, 0.0);
	float open = (1.0 - shut) * reveal;
	float h = mix(0.040, 0.218 + 0.012 * breath, open);
	float eye = rounded_box(e, vec2(0.111, h), min(0.111, h));
	vec2 arc = vec2(abs(e.x), e.y - 0.076);
	float arch = arc.y > -0.30 * arc.x ? length(arc - vec2(0.126, -0.038)) : abs(length(arc) - 0.132);
	eye = mix(eye, arch - 0.059, smile * greeting * open);
	vec3 lamp = mix(base, vec3(1.0), 0.22);
	glass += lamp * 0.49 * exp(-max(eye, 0.0) * 8.5);
	glass = mix(glass, mix(lamp, vec3(1.0), clamp(0.47 - e.y * 1.82, 0.0, 1.0)), cover(eye, aa));

	float cheek = rounded_box(p - vec2(0.465, 0.226), vec2(0.090, 0.037), 0.037);
	glass = mix(glass, vec3(1.0, 0.52, 0.46), cover(cheek, aa) * smile);
	vec2 mouth = p - vec2(0.0, 0.238);
	mouth.y += 0.34 * min(mouth.x, 0.096);
	float lip = rounded_box(mouth, vec2(0.113 - 0.028 * talk, 0.042 + 0.064 * talk), 0.042);
	glass = mix(glass, mix(lamp, vec3(1.0), 0.63), cover(lip, aa) * max(speech, smile));
	return mix(bg, glass, cover(mask, aa));
}

// Offset and tilt use the same formula for the resting and departing plane.
vec3 plane_pose(vec2 cursor, float lift, float pressure) {
	vec2 offset = (0.050 * lift - 0.040 * pressure) * vec2(1.0, -1.0) + 0.048 * cursor;
	return vec3(offset, 0.12 * lift - 0.10 * cursor.x);
}

mat2 rotation(float angle) {
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
}

void vertex() {
	launch_pose = plane_pose(launch_controls.xy, launch_controls.z * (1.0 - launch_controls.w), launch_controls.w);
	// The center crease points from the midpoint of the folds to the nose.
	// Rotate the direction opposite to the sampling transform used to draw the plane.
	vec2 axis = normalize(NOSE - (UPPER_FOLD + LOWER_FOLD) * 0.5);
	heading = rotation(-launch_pose.z) * axis;
	rim = 1.0 - dot(launch_pose.xy, heading);
	vec2 to_edge = (flight_bounds - launch_pose.xy * vec2(1.0, -1.0)) / abs(heading);
	exit_distance = max(0.0, min(to_edge.x, to_edge.y));
	if (dissolve < 1.0) {
		// Keep the extra pixels in a narrow strip along the flight path.
		float along = mix(-2.0, exit_distance + 2.8, UV.x);
		float across = (2.0 * UV.y - 1.0) * TRAIL_HALF_WIDTH;
		vec2 point = launch_pose.xy + heading * along + vec2(-heading.y, heading.x) * across;
		vec2 uv = 0.5 + point * disc_radius;
		VERTEX += (uv - UV) * button_size;
		UV = uv;
	}
}

// Each point fades in turn, from the button rim to the screen edge. Overlap
// adjacent sections so the receding tail has a soft, feathered end.
float dissolve_at(float y) {
	float along_path = clamp((y - rim) / max(0.01, exit_distance - rim), 0.0, 1.0);
	return clamp(2.0 * dissolve - along_path, 0.0, 1.0);
}

// The ribbons and the stars they shed share the same centerlines.
float strand_offset(float y, float head, float ripple) {
	float age = (head - y) / (exit_distance + EXIT_MARGIN);
	float width = (0.165 + 0.54 * smoothstep(0.0, 0.42, age)) * smoothstep(0.0, 2.5, y - rim);
	float phase = (head - y) / clamp(exit_distance * 0.93, 11.0, 51.0);
	return width * cos(phase * 8.2 + ripple);
}

// Different phases and tempos let individual stars pulse as they drift away.
float scintillation(float t, vec3 seed) {
	float phase = fract(7.3 * seed.x + 3.8 * seed.y);
	return 0.5 + 0.5 * sin(TAU * (phase + (2.25 + 1.25 * seed.z) * t));
}

// Follow each strand separately. Bend the sampling grid forward with the
// spreading stars so only four nearby cells need to be evaluated per strand.
vec2 scatter(vec2 p, float head, float ripple, float aa, float wing) {
	float pitch = clamp((exit_distance - rim) / 68.0, 0.24, 0.46);
	float cell = floor((p.y - rim - 0.24 * abs(p.x)) / pitch);
	vec2 lights = vec2(0.0);
	for (int i = -2; i <= 1; i++) {
		float index = cell + float(i);
		vec3 seed = fract((index + 1.0) * vec3(0.81917, 0.67104, 0.54970) + wing * vec3(0.17, 0.31, 0.23));
		// Keep spawn points evenly spaced but break up parallel rows in the drift.
		seed.y = fract(seed.y + seed.x * seed.z * 17.83);
		float y = rim + (index + 0.18 + 0.64 * seed.x) * pitch;
		float release = dissolve_at(y);
		if (y < rim || y > exit_distance || release <= 0.0 || release >= 1.0) {
			continue;
		}
		float t = clamp((release - 0.08 * seed.z) / (0.82 + 0.10 * seed.x), 0.0, 1.0);
		float life = smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.46, 1.0, t));
		float drift = (seed.y * 2.0 - 1.0) * t * (6.7 - 2.4 * t) + wing * 0.29 * sin(TAU * t * (0.65 + 0.55 * seed.x));
		float x = wing * strand_offset(y, head, ripple) + drift;
		float forward = 0.24 * abs(drift) + pitch * t * (0.28 + 0.47 * seed.z);
		vec2 q = p - vec2(x, y + forward);
		float pulse = scintillation(t, seed);
		float glint = step(0.63, seed.z) * smoothstep(0.57, 1.0, pulse) * sqrt(life);
		float size = max(1.2 * aa, 0.032 + 0.043 * seed.z) * mix(0.42, 1.0, life) * (0.76 + 0.33 * pulse);
		float core = cover(length(q) - size, aa);
		vec2 s = abs(vec2(q.x - q.y, q.x + q.y)) * 0.7071;
		float star = cover(max(s.x, s.y) + 2.65 * min(s.x, s.y) - 0.33 * glint, aa);
		float light = max(core, star * glint) + (0.36 + 0.64 * glint) * exp(-10.0 * length(q));
		lights += (seed.x > 0.67 ? vec2(0.0, 1.0) : vec2(1.0, 0.0)) * light * life * (0.25 + 0.75 * pulse);
	}
	return lights;
}

// One local cell per spark, with a second, finer layer between the large stars.
float stardust(vec2 p, float head, float span, float lane, float aa) {
	float pitch = 2.88 / lane;
	float index = floor(p.y / pitch);
	float seed = fract((index + lane) * 0.618034);
	float y = (index + 0.49 + 0.29 * (seed - 0.5)) * pitch;
	float age = (head - y) / span;
	float life = smoothstep(0.0, 0.20, age) * (1.0 - 0.67 * smoothstep(0.24, 0.96, age));
	// Sample at the spark's center so it drifts and fades as one piece.
	float release = dissolve_at(y);
	life *= 1.0 - smoothstep(0.16 + 0.20 * seed, 0.88 + 0.12 * seed, release);
	float drift = 0.29 + 0.78 * fract(seed * 3.7) + 0.78 * age + 0.10 * after_exit + 0.56 * release;
	drift *= sign(seed - 0.5);
	vec2 q = abs(p - vec2(drift, y));
	float d = lane > 1.0 ? length(q) : max(q.x, q.y) + 2.1 * min(q.x, q.y);
	float size = (0.21 + seed * 0.16) * life / lane;
	return life * (cover(d - size, aa * 1.5) + 0.29 * exp(-7.0 * length(q)));
}

// Two wingtip streams open out, twist around one another and disperse into stars.
vec4 wake(vec2 p, float head, float aa) {
	vec4 vapor = vec4(0.0);
	float behind = head - p.y;
	if (behind > -1.0 && abs(p.x) < (dissolve > 0.0 ? TRAIL_HALF_WIDTH : 3.0) && p.y > rim - 0.15) {
		// Both strands meet the rim. Distance softens their light but never
		// erases the start of a long flight, even on very wide windows.
		float span = exit_distance + EXIT_MARGIN;
		float age = behind / span;
		float from_rim = p.y - rim;
		float fade = smoothstep(0.0, 0.27, behind) * (1.0 - 0.42 * smoothstep(0.04, 0.93, age));
		fade *= 1.0 - smoothstep(0.0, 0.365, dissolve_at(p.y));
		// Ease into a slow ripple during the hold without shortening either strand.
		float ripple = 0.85 * (1.0 - exp(-5.0 * after_exit)) + 0.48 * after_exit;
		float twist = strand_offset(p.y, head, ripple);
		vec2 d = abs(vec2(p.x - twist, p.x + twist));
		vec2 rays = vec2(cover(d.x - 0.054 * fade, aa), cover(d.y - 0.043 * fade, aa));
		vec2 glow = exp(-d * 4.4) * 0.51;
		vec2 ribbons = (rays * 0.77 + glow) * fade;
		vec3 ice = mix(accent.rgb, vec3(0.54, 0.44, 1.0), 0.78);
		vec3 hue = mix(accent.rgb, ice, smoothstep(0.10, 0.65, age));
		vec3 color = hue * ribbons.x + ice * ribbons.y;
		color += vec3(0.53) * (rays.x + rays.y) * fade;
		float stars = stardust(p, head, span, 1.0, aa);
		float dust = stardust(p, head, span, 2.57, aa);
		if (dissolve > 0.0) {
			vec2 shed = scatter(p, head, ripple, aa, 1.0) + scatter(p, head, ripple, aa, -1.0);
			stars += shed.x;
			dust += shed.y;
		}
		color += mix(hue, vec3(1.0), 0.75) * stars + vec3(1.0, 0.76, 0.39) * dust;
		float intensity = ribbons.x + ribbons.y + stars + dust;
		if (light_theme) {
			// Keep overlapping sparks legible against the light surface.
			color = mix(color, (hue * (ribbons.x + stars) + ice * ribbons.y + vec3(0.96, 0.48, 0.10) * dust) * 0.74, 0.82);
			color /= max(1.0, intensity);
		}
		// Start the wake at the rim so it never shines across the pilot's eyes.
		vapor = vec4(color, min(1.0, intensity)) * smoothstep(-0.15, 0.08, from_rim);
	}
	// A momentary lens star marks takeoff and another skims the edge as the nose exits.
	float along = travel < 0.5 ? 1.24 : exit_distance;
	float flash = travel < 0.5 ? 1.0 - smoothstep(0.0, 0.15, abs(travel - 0.25))
			: smoothstep(0.93, 1.0, travel) * (1.0 - smoothstep(0.0, 0.36, after_exit));
	vec2 delta = abs(p - vec2(0.0, along));
	if (flash > 0.0 && delta.y < 2.0) {
		float crosslight = exp(-delta.x * 1.12 - delta.y * 17.0) + exp(-delta.x * 15.0 - delta.y * 1.98);
		float flare = min(1.0, crosslight + 0.58 * exp(-2.6 * length(delta))) * flash;
		vec3 light = light_theme ? accent.rgb : mix(accent.rgb, vec3(1.0), 0.62);
		vapor = vapor * (1.0 - flare) + vec4(light, 1.0) * flare;
	}
	return vapor;
}

void fragment() {
	vec2 p = (UV - 0.5) / disc_radius;
	float aa = 0.58 * fwidth(p.x);
	float radius = length(p);
	float arrival = smoothstep(0.17, 0.38, travel);
	float ready = max(max(pose.x, pose.y + pose.z), max(hover, 1.0 - arrival));
	float disc = 1.0 - 0.068 * press;
	float coverage = cover(radius - disc, aa);
	vec4 result = vec4(0.0);
	if (coverage > 0.0) {
		vec2 q = p / disc;
		vec3 base = mix(accent.rgb, stop_color.rgb, pose.z);
		base.b += 0.18 * sin(PI * pose.z);
		vec3 body = enamel(q, base, aa);
		vec3 muted = mix(vec3(dot(body, vec3(0.3, 0.59, 0.11))), body, 0.54);
		body = mix(muted * 0.75, body, ready);
		body *= 1.0 + 0.10 * hover - 0.13 * press;

		float face = pose.y * arrival;
		if (face > 0.0) {
			body = mix(body, pilot(q, body, base, aa, face), smoothstep(0.18, 0.82, face));
		}
		float stopping = smoothstep(0.34, 0.93, pose.z);
		if (stopping > 0.0) {
			float size = 0.354 * (0.47 + 0.53 * stopping + 0.061 * hover);
			float stop = rounded_box(q, vec2(size), 0.106 - 0.025 * hover);
			body *= 1.0 - 0.31 * cover(stop - 0.03, 0.13) * stopping;
			body = mix(body, vec3(1.0), cover(stop, aa) * stopping);
		}
		result = vec4(body * coverage, coverage);
	}

	float lift = hover * (1.0 - press);
	vec3 icon = plane_pose(pointer, lift, press);
	float scale = disc * (0.81 + 0.19 * ready + 0.052 * lift);
	float amount = 1.0 - smoothstep(0.12, 0.64, pose.y + pose.z);
	if (dissolve < 1.0) {
		// Stop advancing the wake once the plane is completely off screen.
		float t = max(0.0, (travel - TAKEOFF) / (1.0 - TAKEOFF));
		float ramp = 1.0 - t;
		float progress = t * (1.0 - 0.82 * ramp * ramp);
		float head = mix(-0.17 * smoothstep(0.0, TAKEOFF, travel), exit_distance + EXIT_MARGIN, progress);
		// The two coordinates follow the wing span and the forward axis respectively.
		vec2 relative = p - launch_pose.xy;
		vec2 trail = vec2(dot(relative, vec2(-heading.y, heading.x)), dot(relative, heading));
		vec4 vapor = wake(trail, head, aa);
		result = result * (1.0 - vapor.a) + vapor;
		// Once the entire plane has cleared the disc, the composer can show a new
		// draft immediately, even while the previous message is still in flight.
		if (t < 1.0 && (head < 2.55 || coverage == 0.0)) {
			icon = launch_pose;
			icon.xy += heading * head;
			scale = mix(scale, 1.44 - 0.38 * progress, smoothstep(0.0, 0.24, t));
			amount = 1.0;
		} else {
			amount *= max(smoothstep(2.55, 4.8, head), smoothstep(0.90, 1.0, travel));
		}
	}
	if (amount > 0.0 && distance(p, icon.xy) < 1.34) {
		vec2 q = rotation(icon.z) * (p - icon.xy);
		scale *= 0.67 + 0.33 * amount;
		vec4 paper = plane(q / scale, accent.rgb, aa / scale);
		result = result * (1.0 - paper.a * amount) + paper * amount;
	}
	COLOR = result * COLOR.a;
}
