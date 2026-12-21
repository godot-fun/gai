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

// Star time starts as its strand dissolves. One unit is half the trail fade.
// Finish the smile by 1.8, even when the star leaves the trail at 0.2.
const float STAR_LIFT = 0.06;
const float STAR_RETURN = 0.78;
const float STAR_LAND = STAR_LIFT + STAR_RETURN;
const float STAR_FADE_END = STAR_LAND + 0.05;
const float STAR_EYES_HOLD = 0.30;
const float SMILE_HOLD = 0.34;

varying vec3 launch_pose;
varying vec2 heading;
varying float exit_distance;
varying float rim;
varying float ripple;
varying vec2 star_position;
varying vec4 star_tail;
varying float star_time;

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
// Thinking, tool work and stretch. Reaction holds the pilot, smile, frown and blink.
uniform vec3 activity = vec3(0.0);
uniform vec4 reaction = vec4(0.0);
uniform float home = 1.0;
// Pointer position and filtered velocity in disc space.
uniform vec4 stir = vec4(-1000.0, -1000.0, 0.0, 0.0);
uniform vec2 star_path_points[16];
uniform int star_count = 0;
uniform bool star_visor = false;
uniform vec3 star_circle = vec3(0.0);

float cover(float d, float aa) {
	return 1.0 - smoothstep(-aa, aa, d);
}

float star_distance(vec2 p) {
	vec2 q = abs(p);
	return max(q.x, q.y) + 2.1 * min(q.x, q.y);
}

float rounded_box(vec2 p, vec2 half_size, float radius) {
	vec2 d = abs(p) - half_size + radius;
	return length(max(d, vec2(0.0))) + min(max(d.x, d.y), 0.0) - radius;
}

// A broad overhead reflection and a narrow strip of light reflected up from the lower lip.
vec3 glass_shell(vec2 p, vec3 base, float aa) {
	float r = length(p);
	vec2 light = p + pointer * 0.19;
	float top = clamp(0.51 - 0.45 * light.y - 0.22 * light.x, 0.0, 1.0);
	vec3 cool = mix(base.brg, base.gbr, pose.z);
	vec3 shade = mix(base, cool, 0.32) * 0.44 + vec3(0.016, 0.008, 0.06);
	vec3 body = mix(shade, base, top);
	// A darker core and two slightly separated caustics under the glass.
	float lens = sqrt(max(0.0, 1.0 - r * r));
	body *= 0.58 + 0.42 * (1.0 - lens);
	float refraction = r + 0.046 * light.x - 0.09 * light.y;
	float pool = smoothstep(0.04, 0.90, light.y - light.x * 0.33);
	body += mix(base, vec3(0.54, 0.74, 1.0), 0.32) * 0.64 * pool * exp(-11.0 * abs(refraction - 0.79));
	body += vec3(0.65, 0.36, 1.0) * 0.33 * pool * exp(-20.0 * abs(refraction - 0.855));
	body += 0.19 * mix(cool, base, 0.65) * smoothstep(0.70, 1.0, r);
	float bounce = length((light - vec2(0.26, 0.92)) * vec2(1.0, 1.8));
	body += mix(base, vec3(1.0), 0.36) * 0.55 * exp(-3.5 * bounce);
	float sky = -light.y - light.x * 0.32;
	body = mix(body, mix(vec3(1.0), base, 0.35), 0.29 * smoothstep(0.59, 1.14, sky));
	body += 0.39 * exp(-length((light + vec2(0.32, 0.67)) * vec2(2.4, 6.0)));
	float arc = abs(length(light - vec2(0.06, 0.16)) - 1.015);
	body += 0.56 * cover(arc - 0.016, aa) * smoothstep(0.68, 0.96, top);
	vec2 glint = (light + vec2(0.42, 0.64)) * vec2(1.0, 1.42);
	glint.y -= 0.64 * glint.x;
	body += 0.61 * cover(length(glint) - 0.094, aa);
	body += 0.32 * cover(length(glint + vec2(0.17, 0.023)) - 0.036, aa);
	body += 0.19 * (1.0 - lens) * (1.0 - lens);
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
	// The center crease stays fixed as the tips close under pressure, then spring open.
	float squeeze = mix(launch_controls.w, 1.0, smoothstep(0.0, 0.05, travel));
	float fold_load = dissolve < 1.0 ? squeeze * (1.0 - smoothstep(0.05, 0.21, travel)) : max(0.0, press);
	float spring = smoothstep(0.065, 0.23, travel) * (1.0 - smoothstep(0.23, 0.50, travel));
	float flex = 0.155 * fold_load - 0.119 * spring;
	flex += 0.025 * sin(travel * 24.0) * sin(PI * travel);
	vec2 upper_tip = vec2(-0.65 + 0.78 * flex, -0.10 + 0.89 * flex);
	vec2 lower_tip = vec2(0.36 - 1.02 * flex, 0.52 - 0.68 * flex);
	float upper = facet(p, upper_tip, a, nose);
	float fold = facet(p, a, b, nose);
	float tail = facet(p, b, vec2(0.13, 0.235), nose);
	float lower = facet(p, c, lower_tip, nose);
	float d = min(min(upper, fold), min(tail, lower));
	vec3 blue = mix(base * 0.86, vec3(1.0), 0.40);
	vec3 paper = mix(base * 0.33, blue, cover(line(p, b, c), aa));
	paper = mix(paper, vec3(1.0), cover(line(p, a, nose), aa));
	paper = mix(paper, mix(blue, vec3(1.0), 0.49 + 0.75 * p.x), cover(line(p, nose, c), aa));
	float sheen = abs(dot(p, vec2(0.71, -0.71)) - mix(-0.8, 0.9, smoothstep(0.16, 0.62, travel)));
	paper += vec3(0.62, 0.71, 0.75) * exp(-12.0 * sheen) * spring;
	float shadow = (light_theme ? 0.62 : 0.46) * cover(d - 0.025, 0.14);
	float shape = cover(d - 0.025, aa);
	return vec4(paper * shape, shape + shadow * (1.0 - shape));
}

// Offset and tilt use the same formula for the resting and departing plane.
vec3 plane_pose(vec2 cursor, float lift, float pressure) {
	vec2 offset = (0.050 * lift - 0.040 * pressure) * vec2(1.0, -1.0) + 0.048 * cursor;
	return vec3(offset, 0.12 * lift - 0.10 * cursor.x);
}

mat2 rotation(float angle) {
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
}

#include "res://agent/views/input/send/Pilot.gdshaderinc"

float strand_phase(float y, float head) {
	return (head - y) * 8.2 / clamp(exit_distance * 0.93, 11.0, 51.0) + ripple;
}

// The ribbons and the stars they shed share the same centerlines.
float strand_offset(float y, float head) {
	float age = (head - y) / (exit_distance + EXIT_MARGIN);
	float width = (0.165 + 0.54 * smoothstep(0.0, 0.42, age)) * smoothstep(0.0, 2.5, y - rim);
	return width * cos(strand_phase(y, head));
}

vec2 star_path(vec2 source, float t) {
	t = clamp(t, 0.0, 1.0);
	return mix(source, vec2(0.0, -0.72), t) - vec2(1.55, 1.73) * sin(PI * t);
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
	// Ease into a slow ripple during the hold without shortening either strand.
	ripple = 0.85 * (1.0 - exp(-5.0 * after_exit)) + 0.48 * after_exit;
	star_position = vec2(0.0, -1.0);
	star_tail = vec4(0.0);
	star_time = 2.0;
	if (pose.y > 0.0 && reaction.x == 0.0 && dissolve > 0.0 && dissolve < 1.0) {
		// Lift the star from the first section of trail as that section dissolves.
		float span = max(0.01, exit_distance - rim);
		float origin = min(0.20, 2.65 / span);
		star_time = 2.0 * dissolve - origin;
		float y = rim + span * origin;
		float x = strand_offset(y, exit_distance + EXIT_MARGIN);
		vec2 source = launch_pose.xy + heading * y + vec2(-heading.y, heading.x) * x;
		float t = (star_time - STAR_LIFT) / STAR_RETURN;
		star_position = star_path(source, t);
		star_tail = vec4(star_path(source, t - 0.095), star_path(source, t - 0.175));
	}
	if (dissolve < 1.0 || home < 1.0) {
		// Keep the extra pixels in a narrow strip along the flight path.
		float along = mix(-2.0, exit_distance + 2.8, UV.x);
		float across = (2.0 * UV.y - 1.0) * TRAIL_HALF_WIDTH;
		vec2 point = launch_pose.xy + heading * along + vec2(-heading.y, heading.x) * across;
		vec2 uv = 0.5 + point * disc_radius;
		VERTEX += (uv - UV) * button_size;
		UV = uv;
	}
}

#include "res://agent/views/input/send/Trail.gdshaderinc"
#include "res://agent/views/input/send/Stars.gdshaderinc"

// Approach on a shallow arc. The plane and the gold thread behind it
// sample exactly the same curve, even when the viewport changes size.
float home_bend(float y) {
	float u = clamp(y / max(exit_distance, 0.01), 0.0, 1.0);
	return -min(exit_distance * 0.14, 2.46) * sin(PI * u);
}

vec4 home_trail(vec2 p, float distance_home, float aa) {
	float back = p.y - distance_home;
	// Scale the thread to the flight path. Let the far end fade first as the plane banks.
	float retreat = 0.58 * smoothstep(0.63, 0.95, home);
	float tail = 1.0 - smoothstep(0.08, 1.0, back / max(exit_distance, 0.1) + retreat);
	float light = smoothstep(0.04, 0.25, home) * (1.0 - smoothstep(0.74, 0.96, home));
	float x = p.x - home_bend(p.y);
	float d = abs(x);
	float strand = cover(d - 0.048 * tail, aa) * 0.87 + 0.47 * exp(-4.8 * d);
	float index = floor(p.y / 1.58);
	float seed = fract((index + 1.0) * 0.618);
	vec2 s = vec2(x + (seed - 0.5) * 1.54, p.y - (index + 0.5) * 1.58);
	float spark = cover(star_distance(s) - 0.24 * tail, aa);
	float trail = (strand + spark) * tail * light * smoothstep(0.0, 0.50, back);
	trail *= smoothstep(0.86, 1.16, p.y);
	vec2 delta = vec2(x, back);
	float flare = exp(-2.7 * length(delta)) + cover(star_distance(delta) - 0.50, aa);
	flare *= smoothstep(0.0, 0.08, home) * (1.0 - smoothstep(0.10, 0.23, home));
	vec3 gold = light_theme ? vec3(0.95, 0.48, 0.06) : vec3(1.0, 0.76, 0.27);
	gold = mix(gold, vec3(1.0, 1.0, 0.84), min(1.0, flare + 0.32 * spark));
	return vec4(gold, 1.0) * min(1.0, trail + flare);
}

void fragment() {
	vec2 p = (UV - 0.5) / disc_radius;
	float aa = 0.58 * fwidth(p.x);
	float radius = length(p);
	float arrival = smoothstep(0.17, 0.38, travel);
	float face = max(pose.y * arrival, reaction.x);
	float ready = max(max(pose.x, face + pose.z), max(hover, 1.0 - arrival));
	float disc = 1.0 - 0.068 * press;
	float coverage = cover(radius - disc, aa);
	vec4 result = vec4(0.0);
	if (coverage > 0.0) {
		vec2 q = p / disc;
		vec3 base = mix(accent.rgb, stop_color.rgb, pose.z);
		base.b += 0.18 * sin(PI * pose.z);
		vec3 body = glass_shell(q, base, aa);
		vec3 muted = mix(vec3(dot(body, vec3(0.3, 0.59, 0.11))), body, 0.54);
		body = mix(muted * 0.75, body, ready);
		body *= 1.0 + 0.10 * hover - 0.13 * press;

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
	float amount = 1.0 - smoothstep(0.12, 0.64, max(pose.y, reaction.x) + pose.z);
	if (dissolve < 1.0) {
		// Stop advancing the wake once the plane is completely off screen.
		float t = max(0.0, (travel - TAKEOFF) / (1.0 - TAKEOFF));
		float ramp = 1.0 - t;
		float progress = t * (1.0 - 0.82 * ramp * ramp);
		float head = mix(-0.17 * smoothstep(0.0, TAKEOFF, travel), exit_distance + EXIT_MARGIN, progress);
		// The two coordinates follow the wing span and the forward axis respectively.
		vec2 relative = p - launch_pose.xy;
		vec2 trail = vec2(dot(relative, vec2(-heading.y, heading.x)), dot(relative, heading));
		if (travel > 0.09 && travel < 0.52) {
			vec4 rush = breeze(trail, aa);
			result = result * (1.0 - rush.a) + rush;
		}
		vec4 vapor = wake(trail, head, aa);
		result = result * (1.0 - vapor.a) + vapor;
		if (star_time > 0.0 && star_time < STAR_FADE_END && distance(p, star_position) < 2.0) {
			vec4 spark = falling_star(p, aa);
			result = result * (1.0 - spark.a) + spark;
		}
		if (star_count > 0 && dissolve > 0.49 && dissolve < 0.95 && exit_distance > 8.0) {
			vec4 outline = chart(p, aa);
			result = result * (1.0 - outline.a) + outline;
		}
		if (star_time > STAR_LAND - 0.02 && star_time < STAR_LAND + 0.48 && radius < 3.4) {
			vec4 sparks = crown(p, aa);
			result = result * (1.0 - sparks.a) + sparks;
		}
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
	if (home < 1.0) {
		vec2 across = vec2(-heading.y, heading.x);
		float along = exit_distance * (1.0 - smoothstep(0.045, 0.89, home));
		vec2 track = vec2(dot(p, across), dot(p, heading));
		vec4 thread = home_trail(track, along, aa);
		result = result * (1.0 - thread.a) + thread;
		float slope = (home_bend(along + 0.05) - home_bend(along - 0.05)) * 10.0;
		float settle = smoothstep(0.68, 0.96, home);
		icon.xy = heading * along + across * home_bend(along) + icon.xy * settle;
		icon.z = mix(PI + launch_pose.z - atan(slope), icon.z, settle);
		scale = mix(0.17 + 1.13 * smoothstep(0.04, 0.62, home), scale, settle);
		amount = smoothstep(0.065, 0.20, home);
	}
	if (amount > 0.0 && distance(p, icon.xy) < 1.34) {
		vec2 q = rotation(icon.z) * (p - icon.xy);
		scale *= 0.67 + 0.33 * amount;
		float gold = home < 1.0 ? 1.0 - smoothstep(0.72, 0.96, home) : 0.0;
		vec4 paper = plane(q / scale, mix(accent.rgb, vec3(1.0, 0.63, 0.10), gold), aa / scale);
		result = result * (1.0 - paper.a * amount) + paper * amount;
	}
	COLOR = result * COLOR.a;
}
