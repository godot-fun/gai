shader_type spatial;
render_mode unshaded, depth_draw_opaque, cull_back;

#include "jarvis_field.gdshaderinc"

uniform int result;
varying vec3 shell;

void vertex() {
	shell = NORMAL;
	VERTEX *= smoothstep(0.0, 0.32, deployment);
	VERTEX *= 1.0 + 0.021 * sin(motion.y * 3.0) + 0.06 * exp2(-5.0 * wave.w);
}

// Trace the view ray through the ball. The twisting torus emits light along
// the magnetic folds. Their different depths are resolved front to back.
vec3 plasma(vec3 mid, vec3 ray, float half_chord, float t) {
	vec3 light = vec3(0.0);
	float transmittance = 1.0;
	float step_size = half_chord * (2.0 / 14.0);
	vec3 p = mid - ray * (half_chord - step_size * 0.5);
	for (int i = 0; i < 14; i++) {
		float radius = length(p.xy);
		float angle = atan(p.y, p.x + 0.00001);
		float spin = angle * 3.0 + 5.8 * radius + 0.82 * p.z - t;
		float pitch = sin(spin) * 0.157 + cos(spin * 2.0 - t * 0.31) * 0.04;
		float r = radius - (0.615 + 0.115 * cos(spin + p.z * 1.65));
		float z = p.z - pitch;
		float ring = exp2(-16.0 * r * r - 7.5 * z * z);
		float w = spin + 1.4 * sin(spin + z * 3.2) + t * 0.42;
		float phase = 10.4 * r + w + 1.2 * sin(4.0 * z - spin);
		// Integrate subpixel threads over the pixel footprint, preserving their energy.
		vec2 cyclic = vec2(sin(phase), cos(phase));
		vec2 footprint = fwidth(cyclic);
		float width = sqrt(0.036 + 0.24 * dot(footprint, footprint));
		float fire = exp2(-sq(cyclic.x / width)) * 0.19 / width;
		float density = ring * (0.64 + 8.2 * fire);
		float alpha = 1.0 - exp2(-density * step_size);
		vec3 tint = mix(secondary.rgb, primary.rgb, 0.5 + 0.5 * cos(spin - r * 4.0));
		light += transmittance * alpha * (tint * (0.52 + 1.1 * fire) + vec3(0.48 * sq(fire)));
		transmittance *= 1.0 - alpha;
		p += ray * step_size;
	}
	return light;
}

float draw_segment(vec2 p, vec2 begin, vec2 end, float progress) {
	vec2 span = end - begin;
	float u = dot(p - begin, span) / dot(span, span);
	return length(p - begin - span * clamp(u, 0.0, clamp(progress, 0.0, 1.0)));
}

// The iris opens briefly to trace the outcome with the same light as the vortex.
// Interruptions leave the iris unmarked, even when the rings come to rest.
vec3 trace_result(vec3 plasma_color, vec2 p) {
	float u = smoothstep(0.13, 0.76, form.w);
	float r = length(p);
	float d;
	if (result > 0) {
		vec2 elbow = vec2(-0.135, -0.345);
		float first = draw_segment(p, vec2(-0.48, 0.0), elbow, u / 0.35);
		float last = draw_segment(p, elbow, vec2(0.49, 0.32), (u - 0.35) / 0.65);
		d = u < 0.35 ? first : min(first, last);
	} else {
		float first = draw_segment(p, vec2(-0.35, 0.35), vec2(0.35, -0.35), u / 0.58);
		float last = draw_segment(p, vec2(0.35, 0.35), vec2(-0.35, -0.35), (u - 0.42) / 0.58);
		d = u < 0.42 ? first : min(first, last);
	}
	float aa = max(0.002, fwidth(d) * 0.60);
	float line = 1.0 - smoothstep(0.059 - aa, 0.059 + aa, d);
	float rim = exp2(-1100.0 * sq(r - 0.7));
	float open = smoothstep(0.03, 0.40, form.w) * smoothstep(0.19, 0.57, deployment);
	vec3 under = plasma_color * (0.13 + 0.87 * smoothstep(0.55, 0.82, r));
	under += primary.rgb * (0.45 * rim + 0.68 * exp2(-11.0 * d));
	under += line * (vec3(1.0) + 0.45 * primary.rgb);
	return mix(plasma_color, under, open);
}

void fragment() {
	vec3 skin = normalize(shell);
	vec3 ray = -VIEW;
	float chord = clamp(-dot(skin, ray), 0.0, 1.0);
	vec3 mid = skin + ray * chord;
	float t = motion.y * 1.52;
	vec3 axis = normalize(vec3(0.76, 0.53, 0.0));
	float tilt = 0.27 * sin(t * 0.26) + 0.41 * form.z;
	vec3 light = plasma(spin_about(mid, axis, tilt), spin_about(ray, axis, tilt), chord, t);
	vec2 eye = mid.xy - activity.xy * 0.11;
	float r = length(eye);
	float a = atan(eye.y, eye.x + 0.00001);
	float beat = exp2(-6.0 * wave.w);
	float spiral = r * 4.9 + a - 0.28 * t;
	float folds = 0.5 + 0.5 * sin(spiral * 7.0 + 2.1 * sin(a * 3.0 + t - 5.0 * r));
	float iris = exp2(-610.0 * sq(r - 0.37 - 0.033 * folds));
	float hot = exp2(-58.0 * sq(r));
	float edge = exp2(-6.0 * chord);
	float rim = exp2(-245.0 * sq(chord - 0.32));
	vec3 blue = mix(secondary.rgb, primary.rgb, 0.22);
	vec3 color = blue * 0.046 + light * (0.67 + 0.56 * folds) * smoothstep(0.23, 0.52, r);
	color += (vec3(1.0) + primary.rgb) * hot * (1.28 + beat);
	color += primary.rgb * (0.36 * exp2(-6.0 * r) + 0.44 * iris + 0.52 * rim + 1.62 * edge);
	color += vec3(0.78 * edge + 0.35 * iris + 0.14 * rim);
	color += mix(primary.rgb, vec3(1.0), 0.45) * exp2(-65.0 * abs(eye.y) - 3.0 * abs(eye.x));
	color *= 1.0 + 0.42 * beat + 0.11 * activity.w;
	if (result != 0 && form.w > 0.0) {
		color = trace_result(color, mid.xy);
	}
	ALBEDO = color;
}
