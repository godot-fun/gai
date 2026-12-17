shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"
#include "particle.gdshaderinc"

uniform int rows;
uniform int columns;
uniform float span;
uniform bool vertical;
uniform float lifetime;
uniform float travel;
uniform float velocity;
uniform float intensity;
uniform sampler2D coast : filter_linear, repeat_enable;
uniform mat3 orientation;
uniform vec3 outcome_color : source_color;
uniform float whole_radius;
uniform float reveal;
uniform float finale;
uniform vec2 shutter;
uniform vec4 samples[8];

varying vec3 dye;
varying float opacity;
varying float softness;
varying float filament;

#include "formation.gdshaderinc"


// Sample history as traveling pulses, independently of the particle phase.
// A reversal can leave blue and amber wavefronts in the same current.
vec3 pulse_at(float u) {
	vec3 result = vec3(0.0);
	for (int i = 0; i < 8; i++) {
		vec4 sample_data = samples[i];
		float age = (elapsed - sample_data.x) / lifetime;
		float center = sample_data.z > 0.0 ? age : 1.0 - age;
		float pulse = bell((u - center) * 13.0) * sample_data.y;
		result += pulse * vec3(1.0, max(0.0, sample_data.z), bell((u - center) * 37.0));
	}
	return result;
}

// Two filaments wind around a moving core. They leave the near and far
// hemispheres on different tangents, then shed a wider fan of free sparks.
vec3 current_point(float u, float side, vec3 seed, float branch, float strand, float clock) {
	float curl = 7.2 * u - 1.05 * clock + 1.08 * side;
	float bend = sin(curl - 1.58) * 0.41 + 0.126 * sin(curl * 1.58 + 0.44 * clock);
	float fold = 1.226 * curl + 2.09 * branch + strand;
	float spread = smoothstep(0.0, 0.31, u);
	float plume = 0.24 + 0.76 * sin(PI * u);
	float spray = smoothstep(0.57, 1.0, seed.z);
	float width = plume * (0.029 + 0.217 * spray + 0.044 * abs(strand));
	float extent = (0.141 + 0.091 * branch + 0.16 * strand) * plume;
	float phase = fold + 0.32 * sin(1.92 * curl + 2.52 * strand);
	vec2 twist = vec2(sin(phase), cos(phase)) * extent;
	vec2 scatter = vec2(cos(seed.x * TAU + fold), sin(seed.x * TAU + fold)) * width * seed.y;
	float lat = mix(-0.29 * side + 0.17 * sin(curl), bend, spread);
	float y = lat + twist.x + scatter.x;
	float z = 0.39 * cos(0.88 * curl - 0.88) + 1.08 * twist.y + scatter.y;
	float radius = mix(1.015, span, u);
	float entry = branch == 1.0 ? -0.88 : 1.0;
	float angle = mix(entry + 0.18 * strand, z / radius, smoothstep(0.0, 0.30, u));
	float ring = sqrt(max(0.01, radius * radius - y * y));
	vec3 q = vec3(side * ring * cos(angle), y, ring * sin(angle));
	q += eddy(q + 0.21 * side, clock) * (0.026 + 0.081 * spray) * spread;
	if (vertical) {
		float tilt = (1.0 - smoothstep(0.14, 0.76, u)) * 0.42;
		q.xy = mat2(vec2(sin(tilt), -cos(tilt)), vec2(cos(tilt), sin(tilt))) * q.xy;
	}
	return q;
}

void vertex() {
	softness = 0.0;
	filament = 0.0;
	if (finale >= 0.1 || reveal < 0.91) {
		vec3 point_tint;
		float strength;
		VERTEX = orbit_point(INSTANCE_ID, UV, point_tint, strength);
		opacity = COLOR.a * strength * (0.21 + 0.79 * smoothstep(26.0, 98.0, whole_radius));
		dye = point_tint;
	} else {
		float id = float(INSTANCE_ID);
		float side = INSTANCE_ID < rows * columns ? -1.0 : 1.0;
		float column = float(INSTANCE_ID % columns);
		float row = float((INSTANCE_ID / columns) % rows);
		vec3 seed = vec3(hash21(vec2(id, 6.7)), hash21(vec2(29.5, id)), hash21(vec2(id, 0.84)));
		float lane = row * 3.0 / float(rows);
		float branch = floor(lane);
		float band = fract(lane);
		bool thread = band < 0.25;
		float strand = (band - 0.53) * (0.32 + 1.32 * seed.z * seed.z);
		float speed = 0.16 + 0.077 * seed.z + 0.079 * band;
		float u = fract((column + seed.x) / float(columns) + travel * speed);
		if (thread) {
			// Consecutive quads evaluate the same edge at the joint.
			u = (column + UV.x) / float(columns);
			strand = band < 0.1 ? -0.024 : 0.157;
			seed = vec3(0.0);
			filament = band < 0.1 ? 1.0 : 0.53;
		}
		vec3 pulse = pulse_at(u);
		vec3 q = current_point(u, side, seed, branch, strand, travel);
		vec2 p = project_point(q);
		float near_field = smoothstep(-0.79, 0.83, q.z);
		float spark = smoothstep(0.84, 1.0, seed.z);
		float hot = pulse.y / max(0.46, pulse.x);
		float scale = clamp(radius_px / 230.0, 0.52, 2.20);
		float focus = eye / (eye - q.z);
		float sun = sun_visibility(q);
		float power = (0.64 + 0.36 * near_field) * (0.66 + 0.34 * sun);
		if (thread) {
			vec3 next = current_point(u + 0.0007, side, seed, branch, strand, travel);
			vec2 tangent = project_point(next) - p;
			vec2 normal = vec2(-tangent.y, tangent.x) / max(length(tangent), 0.00001);
			float width = mix(35.0, 10.6, step(0.8, filament)) * (0.93 + 0.39 * pulse.x) * scale * focus;
			VERTEX = p * radius_px + normal * ((UV.y - 0.5) * width);
			power *= (0.48 + 0.59 * pulse.x + 0.82 * pulse.z) * filament * (0.81 - 0.09 * branch);
		} else {
			float previous = velocity * SHUTTER;
			vec3 last = current_point(u - previous * speed, side, seed, branch, strand, travel - previous);
			float size = (0.55 + 0.32 * seed.x + 0.22 * pulse.x + 0.49 * spark) * scale * focus;
			vec2 motion = (p - project_point(last)) * radius_px;
			float stretch;
			vec2 quad = swept_quad(UV, motion, 7.0 * size, 8.8 * scale, stretch);
			VERTEX = p * radius_px + quad;
			power *= (0.32 + 0.82 * pulse.x + 0.47 * pulse.z) * (0.39 + 0.53 * seed.y);
			power *= inversesqrt(1.0 + 0.19 * stretch / size) * (1.0 - 0.25 * spark);
			softness = (1.0 - near_field) * 0.39 + spark * 0.42;
		}
		float fade = smoothstep(0.0, 0.072, u) * (1.0 - smoothstep(0.62, 0.98, u));
		fade *= globe_visibility(q, p, radius_px);
		fade *= 1.0 - smoothstep(0.76, 1.0, abs(vertical ? p.y : p.x) / span);
		float envelope = smoothstep(0.91, 1.0, reveal) * (1.0 - smoothstep(0.0, 0.1, finale));
		opacity = COLOR.a * intensity * envelope * fade * min(1.0, power);
		opacity *= 0.29 + 0.71 * smoothstep(28.0, 98.0, radius_px);
		if (light_theme) {
			opacity *= 0.76;
		}
		dye = mix(cold, beam, 0.19 + 0.48 * near_field + 0.27 * band);
		vec3 ember = mix(signal_color * vec3(1.0, 0.73, 0.58), signal_color, near_field);
		dye = mix(dye, ember, clamp(hot + spark * sun * 0.78, 0.0, 1.0));
		if (!light_theme) {
			dye = mix(dye, vec3(1.0), min(0.76, pulse.z * (0.54 + 0.41 * spark) + 0.16 * filament));
		}
	}
}

void fragment() {
	float dist = filament > 0.0 ? abs(UV.y - 0.5) : length(UV - 0.5);
	float light = bell(dist * (8.4 - 2.6 * softness)) + 0.24 * bell(dist * 3.9);
	if (filament > 0.0) {
		float width = filament > 0.8 ? 15.2 : 54.0;
		light = bell(dist * width) + 0.29 * bell(dist * 5.1) + 0.17 * bell(dist * width * 0.30);
	}
	COLOR = expose(dye * light) * opacity;
}
