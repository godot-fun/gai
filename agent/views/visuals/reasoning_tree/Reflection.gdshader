shader_type canvas_item;
render_mode unshaded, blend_disabled;

// The tree's viewport contains only this artwork. The monitor and underlying
// chat never enter the reflection or the optical effects in this pass.
uniform sampler2D tree : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 wakes[8]; // design position, start time, pressure
#include "Canopy.gdshaderinc"

vec2 surface_normal(vec2 p) {
	// Four oblique wave trains, with shorter capillary waves on the front faces.
	// Use the slope to move the reflection and the glints together.
	vec2 q = p * vec2(0.016, 0.23);
	float a = sin(q.x * 0.72 + q.y * 0.93 - seconds * 1.66);
	float b = cos(q.y * 1.61 - 0.43 * q.x + 0.34 * a + seconds * 1.31);
	float c = sin(q.y * 3.82 + q.x * 1.51 + 2.10 * b + 0.68 * a - seconds * 2.64);
	float d = cos(q.y * 6.43 - q.x * 2.75 + a * 2.59 - c * 0.82 + seconds * 2.04);
	return vec2(0.39 * a - 0.31 * b + 0.34 * c - 0.23 * d, 0.45 * a + 0.38 * b + 0.29 * c + 0.14 * d);
}

// A circular wave is projected into the shallow angle of the water plane.
// The leading crest and its smaller follower also refract the image beneath.
float wavelet(vec2 offset, float t, float size, float strength, inout vec2 slope) {
	vec2 q = offset * vec2(1.0, 5.7);
	float d = length(q);
	float r = size * (1.0 - exp(-t * 1.87));
	float v = (d - r) / (3.1 + t * 1.3);
	float rear = (d - 0.73 * r) / 5.6;
	float weight = strength * (1.0 - smoothstep(0.12, 1.32, t));
	float crest = bell(v);
	float echo = bell(rear);
	slope += q / max(d, 1.0) * weight * (v * crest + 0.47 * rear * echo);
	return weight * (crest + 0.44 * echo + 0.82 * exp2(-d * d * 0.002 - t * 6.0));
}

vec4 disturbances(vec2 p, inout vec2 slope) {
	vec4 glow = vec4(0.0);
	float seed_age = seconds - landing;
	if (seed_age >= 0.0 && seed_age < 1.32) {
		glow += vec4(gold(0.97), 1.0) * wavelet(p, seed_age, 376.0, 1.0, slope);
	}
	if (abs(p.y) < 34.0) {
		float dive = seconds - leap.x - leap_time;
		if (leap.w != 0.0 && dive >= 0.0 && dive < 1.32) {
			float splash = wavelet(p - vec2(leap.z, 0.0), dive, 190.0, 0.87, slope);
			glow += vec4(leap.w > 0.0 ? gold(0.99) : jade(0.96), 1.0) * splash * (1.0 - smoothstep(0.3, 0.85, finish));
		}
		for (int i = 0; i < 12; ++i) {
			vec4 event = calls[i];
			float t = event.z - drop_time;
			if (t >= 0.0 && t < 1.32) {
				float strength = wavelet(p - vec2(event.w, 0.0), t, 159.0, 1.0, slope);
				glow += vec4(event.x > 2.5 ? ember() : gold(0.96), 1.0) * strength;
			}
		}
	}
	for (int i = 0; i < 8; ++i) {
		vec4 wake = wakes[i];
		float age = seconds - wake.z;
		if (wake.w > 0.0 && age >= 0.0 && age < 1.32) {
			float alpha = wavelet(p - wake.xy, age, 138.0, wake.w, slope);
			glow += vec4(mix(jade(0.92), gold(0.96), 0.42), 1.0) * alpha;
		}
	}
	return glow;
}

vec4 pool(vec2 p, vec2 slope) {
	float depth = clamp(p.y / 188.0, 0.0, 1.0);
	vec2 mirror = vec2(p.x, -p.y * (5.65 - 1.00 * depth));
	mirror += vec2(6.3 + 24.0 * depth, 12.0 + 74.0 * depth) * slope;
	vec2 at = (mirror + vec2(800.0, 812.0)) / vec2(1600.0, 1000.0);
	float blur = 0.15 + depth * 1.52;
	vec4 reflected = textureLod(tree, at, blur);
	float stretch = 0.003 + 0.009 * depth;
	reflected += (textureLod(tree, at - vec2(stretch, 0.0), 2.8) + textureLod(tree, at + vec2(stretch, 0.0), 2.8)) * 0.21;
	reflected.rgb *= mix(vec3(0.89, 0.98, 1.00), vec3(0.56, 0.89, 0.94), depth);
	reflected *= (0.64 + 0.29 * abs(slope.y)) * (1.0 - smoothstep(0.45, 1.0, depth));

	// A broken column of reflected moonlight widens towards the viewer.
	float dx = p.x - moon_center().x + 28.0 * slope.x;
	float width = 36.0 + 86.0 * depth;
	float lane = bell(dx / width) * smoothstep(0.0, 0.37, depth);
	float facet = pow(min(1.0, abs(0.69 * slope.y - 0.72 * slope.x)), 6.0);
	float glitter = (0.074 + 0.86 * facet) * lane * smoothstep(0.12, 0.78, growth);
	glitter *= 1.0 - smoothstep(0.84, 1.0, depth);
	reflected += vec4(gold(0.94), 1.0) * glitter * (1.0 - min(1.0, reflected.a));
	return reflected;
}

vec4 ripples(vec2 p, inout vec2 slope) {
	vec2 q = p * vec2(1.0, 6.8);
	float d = length(q);
	float phase = d - seconds * 48.0 + slope.y * 4.5;
	float s = phase * 0.048;
	float crest = 0.5 + 0.5 * cos(s);
	float rings = pow(crest, 115.0) * (0.41 + 0.32 * sin(0.017 * p.x + seconds + slope.y));
	rings += pow(0.5 + 0.5 * cos(s + 0.61), 174.0) * 0.29;
	float light = bell(p.y * 0.26) * bell(p.x * 0.0029);
	float fade = (1.0 - smoothstep(112.0, 676.0, d)) * smoothstep(0.0, 0.33, growth);
	float swell = bell((d - max(0.0, finish) * 530.0) * 0.042) * smoothstep(0.0, 0.12, finish);
	swell += bell((d - max(0.0, finish - 1.63) * 562.0) * 0.061) * smoothstep(1.63, 1.90, finish);
	slope += q / max(d, 1.0) * (0.41 * rings + 0.7 * swell);
	float alpha = fade * (rings * (0.84 + 0.32 * slope.y) + light * 0.65 + 0.84 * swell);
	vec3 ink = mix(jade(0.88), gold(0.94), 0.5 + 0.5 * sin(0.009 * d + slope.y * 1.6 + seconds));
	return vec4(ink, 1.0) * alpha;
}

// Integrate the light reaching this point through the actual branches. The
// filtered samples are taken from the same buffer as the reflection, before
// text is composited. Near the water the light disperses into a cooler haze.
vec4 shafts(vec2 p) {
	vec2 source = moon_center();
	vec2 ray = p - source;
	float radius = length(ray);
	vec2 dir = ray / max(1.0, radius);
	float cone = smoothstep(0.36, 0.92, dot(dir, vec2(-0.72, 0.694)));
	float decay = smoothstep(74.0, 170.0, radius) * (1.0 - smoothstep(240.0, 1090.0, radius));
	decay *= smoothstep(0.0, 73.0, -p.y) * (1.0 - smoothstep(620.0, 790.0, abs(p.x)));
	decay *= smoothstep(0.16, 0.83, growth) * (1.0 - smoothstep(2.89, 3.47, finish));
	if (decay * cone < 0.005) {
		return vec4(0.0);
	}
	float angle = atan(dir.y, -dir.x);
	float line = 0.57 + 0.31 * sin(angle * 17.2 + seconds * 0.25) + 0.12 * sin(angle * 57.6 - seconds * 0.44);
	float veil = 0.12 + 1.30 * line * line + 0.27 * pow(0.5 + 0.5 * cos(angle * 122.0 + seconds * 0.31), 3.0);
	vec2 from = source + dir * 126.0;
	float transmission = 1.0;
	float scatter = 0.0;
	for (int i = 0; i < 6; ++i) {
		float u = (float(i) + 0.5) / 6.0;
		vec2 at = (mix(from, p, u) + vec2(800.0, 812.0)) / vec2(1600.0, 1000.0);
		float obstruction = textureLod(tree, at, 2.65 + u * 0.78).a;
		transmission *= 1.0 - 0.74 * obstruction;
		scatter += transmission;
	}
	veil *= (0.17 + 0.139 * scatter) * cone * decay;
	vec3 tint = mix(gold(0.92), jade(0.94), smoothstep(213.0, 970.0, radius) * 0.67);
	return vec4(tint, 1.0) * veil * (night ? 0.154 : 0.101);
}

void fragment() {
	vec2 p = UV * vec2(1600.0, 1000.0) - vec2(800.0, 812.0);
	vec4 paint = textureLod(tree, UV, 0.0);
	vec4 soft = textureLod(tree, UV, 2.6) * 0.32 + textureLod(tree, UV, 4.7) * 0.28 + textureLod(tree, UV, 6.4) * 0.36;
	if (p.y < 0.0) {
		paint += shafts(p) * (1.0 - paint.a);
	}
	if (p.y > -112.0) {
		vec2 slope = surface_normal(p);
		vec4 light = disturbances(p, slope);
		if (p.y < 108.0) {
			light += ripples(p, slope);
		}
		if (p.y > 0.0) {
			float amount = smoothstep(0.0, 7.0, p.y);
			paint = mix(paint, pool(p, slope), amount);
			soft *= 1.0 - amount;
		}
		paint += light * (1.0 - min(1.0, paint.a) * 0.79);
	}
	if (night) {
		paint.rgb += soft.rgb * (1.0 - 0.82 * paint.a) * (1.0 - paint.rgb);
		paint.rgb = min(paint.rgb, vec3(1.0));
		paint.a = max(max(paint.r, paint.g), max(paint.b, paint.a));
	} else {
		paint += soft * 0.10 * (1.0 - paint.a);
	}
	// This is the last pass in the viewport. Unpremultiply for the ordinary
	// CanvasItem fade inherited from VisualControl.
	float alpha = clamp(paint.a, 0.0, 1.0);
	vec3 rgb = paint.rgb / max(alpha, 0.001);
	vec2 margin = min(UV, 1.0 - UV);
	alpha *= smoothstep(0.0, 0.045, margin.x) * smoothstep(0.0, 0.024, margin.y);
	COLOR = vec4(rgb, alpha * (night ? 0.87 : 0.79));
}
