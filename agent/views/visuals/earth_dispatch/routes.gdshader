shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"

uniform mat3 orientation;
uniform float flow;
uniform float visibility;

varying vec3 camera_point;
varying vec2 screen_point;
varying vec3 tint;
varying float progress;
varying float opacity;
varying float part;
varying float fade;
varying float elevation;
varying float facing;

vec3 site(vec2 ll) {
	return vec3(sin(ll.x) * cos(ll.y), sin(ll.y), cos(ll.x) * cos(ll.y));
}

// Each multimesh instance carries two longitude/latitude pairs. The ribbon
// follows the great circle with a sinusoidal lift. Its tail, pin and moving
// head are projected with the same parameters, including at the horizon.
void vertex() {
	vec3 start = site(INSTANCE_CUSTOM.xy);
	vec3 finish = site(INSTANCE_CUSTOM.zw);
	float span = acos(clamp(dot(start, finish), -0.9999, 0.9999));
	vec3 axis = normalize(cross(start, finish));
	vec3 along = cross(axis, start);
	float seed = hash21(INSTANCE_CUSTOM.xy + INSTANCE_CUSTOM.zw * 1.83);
	float height = 0.095 + 0.11 * span + 0.18 * seed;
	float speed = 0.24 + 0.14 * fract(13.1 * seed);
	// Keep the pulse clear of both ends when the clock wraps. Launch
	// gently, accelerate through the apex, and brake at the far city.
	float phase = fract(flow * speed + seed * 3.5) * 1.55 - 0.14;
	progress = phase - 0.061 * sin(TAU * clamp(phase, 0.0, 1.0));
	part = floor(UV.x * 0.5);
	float t = part < 0.5 ? UV.x : (part < 1.5 ? 1.0 : clamp(progress, 0.0, 1.0));
	if (part > 2.5) {
		t = 0.0;
	}
	vec3 radial = cos(t * span) * start + sin(t * span) * along;
	elevation = sin(t * PI);
	float altitude = 1.004 + height * elevation;
	camera_point = orientation * (radial * altitude);
	float depth = eye - camera_point.z;
	float scale = clamp(radius_px / 224.0, 0.54, 2.6) * clamp(eye / depth, 0.76, 1.23);
	vec3 view = normalize(vec3(0.0, 0.0, eye) - camera_point);
	facing = max(0.0, dot(view, camera_point) / altitude);
	vec3 derivative = radial * height * PI * cos(t * PI) + cross(axis, radial) * altitude * span;
	vec3 direction = orientation * derivative;
	vec2 tangent = (direction.xy + camera_point.xy * direction.z / depth) * vec2(1.0, -1.0);
	tangent /= max(0.0001, length(tangent));
	vec2 normal = vec2(-tangent.y, tangent.x);
	vec2 local = vec2(UV.x - 2.0 * part, UV.y) - 0.5;
	vec2 offset;
	if (part < 0.5) {
		offset = normal * local.y * 14.0;
	} else if (part > 1.5 && part < 2.5) {
		offset = (tangent * local.x + normal * local.y) * 28.0;
	} else {
		offset = local * 36.0;
	}
	VERTEX = project_point(camera_point) * radius_px + offset * scale;
	screen_point = VERTEX / radius_px;
	bool warm = (INSTANCE_ID % 3) == 0;
	tint = warm ? signal_color : mix(beam, cold, seed * 0.6);
	float day = smoothstep(-0.11, 0.83, dot(camera_point, key_light));
	if (!light_theme) {
		tint = mix(tint, vec3(1.0), 0.11 * day);
	}
	opacity = (warm ? 1.0 : 0.85) * (0.77 + energy * 0.23);
	opacity *= 0.76 + 0.24 * sun_visibility(camera_point);
	opacity *= 0.69 + 0.31 * smoothstep(25.0, 96.0, radius_px);
	fade = COLOR.a;
}

void fragment() {
	// Behind the limb, the horizon hides the arc before its position enters
	// the sphere's silhouette. Fade over one pixel to avoid popping.
	float side = globe_visibility(camera_point, screen_point, radius_px);
	float power;
	float white;
	if (part < 0.5) {
		float d = abs(UV.y - 0.5) * 14.0;
		float age = progress - UV.x;
		float pulse = smoothstep(-0.015, 0.014, age) * exp(-max(0.0, age) * 7.8);
		pulse *= 1.0 - smoothstep(1.05, 1.36, progress);
		float wire = (0.27 + 0.24 * elevation) * (0.73 + 0.27 * facing);
		power = (wire + 0.88 * pulse) * hair(d, 1.05 + 0.45 * pulse);
		power += (0.22 * wire + 0.37 * pulse) * bell(d / 2.65);
		white = pulse * 0.79;
	} else {
		vec2 local = vec2(UV.x - 2.0 * part, UV.y) - 0.5;
		if (part > 1.5 && part < 2.5) {
			vec2 q = local * 28.0;
			float r = length(q);
			float tail = bell((q.x + 3.1) / 5.2) * bell(q.y / 1.06);
			power = 1.51 * bell(r / 1.44) + 0.55 * bell(r / 3.33) + 0.13 * bell(r / 6.8) + 0.47 * tail;
			power *= smoothstep(0.0, 0.06, progress) * (1.0 - smoothstep(0.98, 1.055, progress));
			white = 0.93 * bell(r / 2.52) + 0.31 * tail;
		} else {
			// The footprint narrows towards the horizon while the pin and
			// its bloom remain circular in the lens.
			vec2 q = local * 36.0;
			vec2 ray = project_point(camera_point);
			ray /= max(length(ray), 0.001);
			float r = length(q);
			float ground = length(q + ray * dot(q, ray) * (1.0 - facing) * 1.26);
			bool landing = part < 1.5;
			float t = landing ? progress - 1.0 : progress;
			float burst = bell(t * 12.0);
			float ring = 3.8 + 10.5 * smoothstep(0.0, 0.35, t);
			float ripple = hair(ground - ring, 1.22) * smoothstep(-0.06, 0.02, t) * (1.0 - smoothstep(0.02, 0.35, t));
			power = 0.87 * ripple + (1.22 * bell(r / 2.62) + 0.57 * bell(r / 7.7)) * burst;
			if (landing) {
				power += 0.92 * bell(r / 1.92) + 0.28 * bell(r / 4.95);
				power += 0.37 * hair(ground - 4.22, 1.0);
			}
			white = 0.82 * bell(r / 1.64) + 0.33 * burst;
		}
	}
	vec3 color = mix(tint, vec3(1.0), light_theme ? 0.0 : min(1.0, white));
	COLOR = expose(color * power) * opacity * side * visibility * fade;
}
