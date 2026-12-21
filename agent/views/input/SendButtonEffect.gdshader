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
const float PRESS_DEPTH = 0.068;
const float HOVER_ZOOM = 0.052;
// At 1.38 radii the folded tail and the next draft's nose no longer overlap.
const float WING_CLEARANCE = 0.38;
const float TRAIL_HALF_WIDTH = 5.6;
const float MAX_HOME_BEND = 2.46;

varying vec3 launch_pose;
// Distance along the crease, scale, wing flex and spring highlight.
varying vec4 departure;
varying vec3 home_pose;
varying vec2 heading;
varying float exit_distance;
varying float rim;
varying flat float ink_scale;
varying flat float ink_width;

uniform vec4 accent : source_color = vec4(0.0, 0.84, 0.68, 1.0);
uniform vec4 mineral : source_color;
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
uniform float flight_time = 0.0;
uniform bool show_birds = false;
uniform float elapsed = 0.0;
uniform float speech = 0.0;
uniform float greeting = 0.0;
uniform bool light_theme = false;
// Thinking, tool work and stretch. Reaction holds the pilot, smile, frown and blink.
uniform vec3 activity = vec3(0.0);
uniform vec4 reaction = vec4(0.0);
uniform float home = 1.0;
// Pointer position and filtered velocity in disc space.
uniform vec4 stir = vec4(0.0);

float cover(float d, float aa) {
	return 1.0 - smoothstep(-aa, aa, d);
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
vec4 plane(vec2 p, float aa, bool airborne) {
	vec3 base = accent.rgb;
	vec2 nose = NOSE;
	vec2 a = UPPER_FOLD;
	vec2 b = vec2(-0.125, 0.50);
	vec2 c = LOWER_FOLD;
	// A new draft follows the current press even while the previous trail fades.
	float flex = airborne ? departure.z : 0.155 * max(0.0, press);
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
	if (airborne && departure.w > 0.0) {
		float sheen = abs(dot(p, vec2(0.71, -0.71)) - mix(-0.8, 0.9, smoothstep(0.16, 0.62, travel)));
		paper += vec3(0.62, 0.71, 0.75) * exp(-12.0 * sheen) * departure.w;
	}
	float shadow = (light_theme ? 0.62 : 0.46) * cover(d - 0.025, 0.14);
	float shape = cover(d - 0.025, aa);
	return vec4(paper * shape, shape + shadow * (1.0 - shape));
}

// Offset, tilt and size use the same controls at rest and at takeoff.
vec3 plane_pose(vec2 cursor, float lift, float pressure) {
	vec2 offset = (0.050 * lift - 0.040 * pressure) * vec2(1.0, -1.0) + 0.048 * cursor;
	return vec3(offset, 0.12 * lift - 0.10 * cursor.x);
}

// Distance and scale are shared by the whole flight. Releasing the button
// or moving the cursor after launch must not resize the plane in midair.
vec4 takeoff(float span, float lift) {
	if (travel >= 1.0) {
		return vec4(span, 0.0, 0.0, 0.0);
	}
	float t = max(0.0, (travel - TAKEOFF) / (1.0 - TAKEOFF));
	float ramp = 1.0 - t;
	float progress = t * (1.0 - 0.82 * ramp * ramp);
	float head = mix(-0.17 * smoothstep(0.0, TAKEOFF, travel), span, progress);
	float initial = (1.0 - PRESS_DEPTH * launch_controls.w) * (1.0 + HOVER_ZOOM * lift);
	float scale = mix(initial, 1.44 - 0.38 * progress, smoothstep(0.0, 0.24, t));
	float squeeze = mix(launch_controls.w, 1.0, smoothstep(0.0, 0.05, travel));
	float spring = smoothstep(0.065, 0.23, travel) * (1.0 - smoothstep(0.23, 0.50, travel));
	float flex = 0.155 * squeeze * (1.0 - smoothstep(0.05, 0.21, travel)) - 0.119 * spring;
	flex += 0.025 * sin(travel * 24.0) * sin(PI * travel);
	return vec4(head, scale, flex, spring);
}

mat2 rotation(float angle) {
	return mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle)));
}

#include "res://agent/views/input/send/Trail.gdshaderinc"
#include "res://agent/views/input/send/Flock.gdshaderinc"
#include "res://agent/views/input/send/Pilot.gdshaderinc"

void vertex() {
	float lift = launch_controls.z * (1.0 - launch_controls.w);
	launch_pose = plane_pose(launch_controls.xy, lift, launch_controls.w);
	// The center crease points from the midpoint of the folds to the nose.
	// Rotate the direction opposite to the sampling transform used to draw the plane.
	vec2 axis = normalize(NOSE - (UPPER_FOLD + LOWER_FOLD) * 0.5);
	heading = rotation(-launch_pose.z) * axis;
	rim = 1.0 - dot(launch_pose.xy, heading);
	vec2 to_edge = (flight_bounds - launch_pose.xy * vec2(1.0, -1.0)) / abs(heading);
	exit_distance = max(0.0, min(to_edge.x, to_edge.y));
	float span = exit_distance + EXIT_MARGIN;
	departure = takeoff(span, lift);
	vec2 normal = vec2(-heading.y, heading.x);
	float room = max(0.0, exit_distance - rim);
	// Reserve extra space for drifting mist only as the stroke opens up.
	ink_scale = mix(0.30, 1.0, smoothstep(0.0, 12.0, room));
	ink_width = ink_scale * mix(3.4, TRAIL_HALF_WIDTH, smoothstep(0.0, 0.16, dissolve));
	bird_opacity = vec3(0.0);
	if (show_birds && dissolve > 0.0 && dissolve < 0.88 && pose.y > 0.0) {
		float visibility = pose.y * smoothstep(7.5, 10.0, room);
		for (int k = 0; k < BIRD_COUNT; k++) {
			float i = float(k);
			float t = clamp((dissolve - 0.004 - 0.052 * i) / (0.70 + 0.031 * i), 0.0, 1.0);
			birds[k] = bird_pose(i, t, room, normal);
			bird_bank[k] = 0.17 * sin(1.21 * flight_time + 0.98 + 1.93 * i) - 0.18;
			float fade = smoothstep(0.0, 0.21, t) * (1.0 - smoothstep(0.77, 1.0, t));
			bird_opacity[k] = visibility * fade * (0.91 - 0.055 * i);
		}
	}
	home_pose = vec3(0.0);
	if (dissolve < 1.0 || home < 1.0) {
		vec2 origin = launch_pose.xy;
		float width = max(2.3, ink_width);
		vec2 low = vec2(-2.0, -width);
		vec2 high = vec2(max(3.4, departure.x + EXIT_MARGIN), width);
		if (home < 1.0) {
			// Enter from beyond the edge. Use the negative half turn so the nose
			// keeps banking in the same direction as it settles into the icon.
			float u = 1.0 - smoothstep(0.0, 0.89, home);
			float bend = min(span * 0.14, MAX_HOME_BEND);
			vec2 offset = vec2(span * u, -bend * sin(PI * u));
			float slope = -PI * bend * cos(PI * u) / span;
			home_pose = vec3(heading * offset.x + normal * offset.y, -PI + launch_pose.z - atan(slope));
			origin = vec2(0.0);
			low = min(offset, origin) - 1.6;
			high = max(offset, origin) + 1.6;
		}
		vec2 local = mix(low, high, UV);
		vec2 point = origin + heading * local.x + normal * local.y;
		vec2 uv = 0.5 + point * disc_radius;
		VERTEX += (uv - UV) * button_size;
		UV = uv;
	}
}

void fragment() {
	vec2 p = (UV - 0.5) / disc_radius;
	float aa = 0.58 * fwidth(p.x);
	float radius = length(p);
	// Near an edge the plane covers the button longer. Wait for its wings
	// to clear the visor, but always put the stop action in front.
	float clearance = departure.x - rim;
	float arrival = travel < 1.0 ? min(smoothstep(0.17, 0.38, travel), smoothstep(-0.30, 0.96, clearance)) : 1.0;
	float face = max(pose.y * arrival, reaction.x);
	float stopping = smoothstep(0.34, 0.93, pose.z);
	float ready = max(max(pose.x, face + pose.z), max(hover, 1.0 - arrival));
	float disc = 1.0 - PRESS_DEPTH * press;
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

		if (face > 0.18) {
			// Fade the smile as a whole instead of squeezing the eyes shut on landing.
			float reveal = home < 1.0 ? 1.0 : face;
			body = mix(body, pilot(q, body, base, aa, reveal), smoothstep(0.18, 0.82, face));
		}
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
	float scale = disc * (0.81 + 0.19 * ready + HOVER_ZOOM * lift);
	float amount = 1.0 - smoothstep(0.12, 0.64, max(pose.y, reaction.x) + pose.z);
	// Split at the midpoint between planes so both can be visible without
	// drawing a second copy of the folded paper at every pixel.
	bool airborne = travel < 1.0 && (clearance < WING_CLEARANCE || dot(p, heading) > 0.5 * (1.0 + clearance));
	if (dissolve < 1.0) {
		// The two coordinates follow the wing span and the forward axis respectively.
		vec2 relative = p - launch_pose.xy;
		vec2 trail = vec2(dot(relative, vec2(-heading.y, heading.x)), dot(relative, heading));
		if (travel > 0.09 && travel < 0.52 && radius < 4.0) {
			vec4 rush = breeze(trail, aa);
			result = over(rush, result);
		}
		// Keep the stop control legible even when opened during takeoff.
		float visible = 1.0 - smoothstep(0.10, 0.54, pose.z) * coverage;
		vec4 vapor = wake(trail, p, aa);
		if (any(greaterThan(bird_opacity, vec3(0.0)))) {
			vapor = over(flock(p, aa), vapor);
		}
		result = over(vapor * visible, result);
		if (airborne) {
			icon = launch_pose;
			icon.xy += heading * departure.x;
			scale = departure.y;
			amount = visible;
		} else if (travel < 1.0) {
			amount *= smoothstep(WING_CLEARANCE, 1.04, clearance);
		}
	}
	if (home < 1.0) {
		float settle = smoothstep(0.70, 1.0, home);
		icon.xy = home_pose.xy + icon.xy * settle;
		icon.z = mix(home_pose.z, icon.z, settle);
		scale = mix(0.68 + 0.47 * smoothstep(0.0, 0.66, home), scale, settle);
		amount = 1.0;
	}
	if (amount > 0.0 && distance(p, icon.xy) < 1.34) {
		vec2 q = rotation(icon.z) * (p - icon.xy);
		if (!airborne) {
			scale *= 0.67 + 0.33 * amount;
		}
		vec4 paper = plane(q / scale, aa / scale, airborne);
		result = over(paper * amount, result);
	}
	COLOR = result * COLOR.a;
}
