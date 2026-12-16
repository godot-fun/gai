shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"

uniform mat3 orientation;
uniform float flow;
uniform float visibility;

varying vec3 camera_point;
varying vec3 tint;
varying float progress;
varying float opacity;
varying float part;
varying float fade;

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
	float seed = hash21(INSTANCE_CUSTOM.xy);
	float height = 0.095 + 0.11 * span + 0.18 * seed;
	float speed = 0.26 + 0.17 * fract(13.1 * seed);
	progress = fract(flow * speed + seed * 3.5) * 1.35;
	part = floor(UV.x * 0.5);
	float t = part < 0.5 ? UV.x : (part < 1.5 ? 1.0 : min(1.0, progress));
	vec3 radial = cos(t * span) * start + sin(t * span) * along;
	float altitude = 1.004 + height * sin(t * PI);
	camera_point = orientation * (radial * altitude);
	float scale = clamp(radius_px / 194.0, 0.43, 1.9) * clamp(eye / (eye - camera_point.z), 0.76, 1.23);
	vec2 offset;
	if (part < 0.5) {
		vec3 derivative = radial * height * PI * cos(t * PI) + cross(axis, radial) * altitude * span;
		vec3 direction = orientation * derivative;
		vec2 tangent = direction.xy + camera_point.xy * direction.z / (eye - camera_point.z);
		offset = vec2(tangent.y, tangent.x) / max(0.0001, length(tangent)) * (UV.y - 0.5) * 11.0;
	} else {
		offset = vec2(UV.x - 2.0 * part, UV.y) - 0.5;
		offset *= part < 1.5 ? 27.0 : 25.0;
	}
	VERTEX = project_point(camera_point) * radius_px + offset * scale;
	bool warm = (INSTANCE_ID % 3) == 0;
	tint = warm ? signal_color : mix(beam, cold, seed * 0.6);
	float day = smoothstep(-0.11, 0.83, dot(camera_point, key_light));
	if (!light_theme) {
		tint = mix(tint, vec3(1.0), 0.15 * day);
	}
	opacity = (warm ? 1.0 : 0.79) * (0.77 + energy * 0.23);
	opacity *= 0.69 + 0.31 * smoothstep(25.0, 96.0, radius_px);
	fade = COLOR.a;
}

void fragment() {
	// Behind the limb, the horizon hides the arc before its position enters
	// the sphere's silhouette. Fade over one pixel to avoid popping.
	float side = globe_visibility(camera_point, project_point(camera_point), radius_px);
	float power = 0.0;
	float white = 0.0;
	if (part < 0.5) {
		float d = abs(UV.y - 0.5) * 11.0;
		float pulse = smoothstep(-0.014, 0.016, progress - UV.x) * exp(-max(0.0, progress - UV.x) * 7.0);
		power = (0.57 + 0.50 * pulse) * hair(d, 1.16) + (0.14 + pulse * 0.27) * bell(d / 2.55);
		white = pulse * 0.62;
	} else {
		vec2 local = vec2(UV.x - 2.0 * part, UV.y) - 0.5;
		float r = length(local) * (part < 1.5 ? 27.0 : 25.0);
		if (part < 1.5) {
			float arrival = bell((progress - 1.0) * 10.0);
			float ring = 4.4 + 7.0 * max(0.0, progress - 0.94) * 2.35;
			power = 0.95 * bell(r / 2.5) + (0.27 + arrival * 0.7) * bell(r / 6.0);
			power += hair(r - ring, 1.15) * (0.76 - smoothstep(1.0, 1.30, progress) * 0.76);
			white = 0.72 * bell(r / 1.85);
		} else {
			power = bell(r / 1.6) + 0.41 * bell(r / 4.25) + 0.13 * bell(r / 7.0);
			power *= smoothstep(0.0, 0.05, progress) * (1.0 - smoothstep(0.98, 1.04, progress));
			white = bell(r / 2.05);
		}
	}
	vec3 color = mix(tint, vec3(1.0), light_theme ? 0.0 : white);
	COLOR = expose(color * power) * opacity * side * visibility * fade;
}
