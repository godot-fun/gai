shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled, blend_add, depth_draw_never;

#include "LatticeSurface.gdshaderinc"
#include "LatticeLight.gdshaderinc"

// Only the brush strokes, tassels and stamens need separate stitches.
// The body of the cloth weaves the threads in its own fragment shader.
uniform float fringe_segments;
uniform float fringe_start;
uniform float fringe_rows;
uniform float stamen_start;
uniform float stamen_steps;
uniform float stitches_per_source;

varying vec3 radiance;

vec3 pigment(vec3 rgb) {
	if (night) {
		return rgb;
	}
	// Thin inks should retain hue when they accumulate on light paper.
	float value = max(max(rgb.r, rgb.g), max(rgb.b, 0.01));
	return 1.0 - rgb * mix(1.0, 0.94 / value, 0.76);
}

vec3 seeds(float id) {
	vec3 p = fract(vec3(id) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

// A small brush follows the pointer. Tool calls paint a tapered stroke at
// their anchor, even when that anchor falls outside the main fabric.
vec2 gesture_vertex(float id, vec2 uv, out vec3 light) {
	int slot = int(id / stitches_per_source);
	float unit = min(resolution.x, resolution.y);
	float stitch = mod(id, stitches_per_source);
	float steps = stitches_per_source / 16.0;
	float row = floor(stitch / steps);
	float v = (row + 0.5) / 8.0 - 1.0;
	float u = (mod(stitch, steps) + uv.x) / steps;
	float x = 2.0 * u - 1.0;
	float taper = max(0.0, sin(PI * u));
	vec2 center;
	vec2 axis;
	float extent;
	vec3 tint;
	float gain;
	float bend;
	if (slot == 0) {
		vec2 movement = (pointer.xy - pointer.zw) * resolution / unit;
		float speed = min(1.0, length(movement) / 0.16);
		axis = movement + vec2(0.0001, 0.0);
		center = mix(pointer.zw, pointer.xy, 0.55) * resolution;
		float length_uv = min(0.56, length(movement) + 0.05);
		extent = 0.5 * length_uv;
		bend = (0.012 * sin(5.1 * u + flow) + 0.018 * v * cos(3.7 * u)) * taper;
		tint = mix(base_tint, silk_tint, u);
		gain = pointer_strength * speed * 0.34;
	} else {
		vec4 wave = pulses[slot - 1];
		if (wave.w == 0.0) {
			light = vec3(0.0);
			return vec2(-2.0);
		}
		float age = wave.z;
		axis = vec2(1.0, wave.w < 0.0 ? 0.32 : -0.26);
		center = wave.xy * resolution;
		extent = 0.184 * (1.0 - pow(1.0 - age, 3.0));
		float arc = 3.9 * u - 4.3 * age;
		float curl = 0.071 * sin(arc) + v * 0.064 * cos(3.2 * u + 0.77 - age);
		bend = (curl + 0.008 * sin(8.3 * v + 3.6 * u)) * taper - 0.072 * age;
		tint = wave.w < 0.0 ? error_tint : (wave.w > 0.9 ? silk_tint : base_tint);
		tint = mix(tint, glint_tint, 0.37 * pow(abs(v), 4.0));
		gain = abs(wave.w) * smoothstep(0.0, 0.11, age) * (1.0 - smoothstep(0.14, 0.84, age));
	}
	axis /= max(length(axis), 0.00001);
	vec2 normal = vec2(-axis.y, axis.x);
	float width = max(unit * 0.00275, 1.5) * (0.56 + 0.44 * taper);
	light = pigment(tint) * gain * sqrt(taper) * (0.35 + 0.18 * v + 0.15 * sin(5.6 * v + u)) * (1.0 - release);
	return center + axis * (unit * x * extent) + normal * (bend * unit + (2.0 * uv.y - 1.0) * width);
}

// Loose filaments follow the same folded hem as the silk underneath.
// Their free tips trail behind with a little more lateral displacement.
vec3 fringe(float u, float v, float hand) {
	vec3 p = loose_end(u, v, hand);
	float ripple = sin(TAU * u + 0.8 * flow + v);
	p.y += u * (0.045 * sin(14.0 * u - 0.82 * flow + v) + 0.061 * ripple);
	p.xy *= strip_extent(resolution / min(resolution.x, resolution.y));
	return carry_fold(p);
}

vec2 fringe_vertex(float id, vec2 uv, out vec3 light) {
	float segments = fringe_segments;
	float row = floor(id / segments);
	vec3 seed = seeds(row + 616.0);
	float hand = row < fringe_rows ? -1.0 : 1.0;
	float v = (mod(row, 2.0) - 0.5) * (1.58 + 1.5 * seed.x);
	float start = mod(id, segments) / segments;
	float u = start + uv.x / segments;
	vec2 pulse;
	vec2 a = project(fringe(start, v, hand), pulse);
	vec2 b = project(fringe(start + 1.0 / segments, v, hand), pulse);
	vec2 pos = mix(a, b, uv.x);
	vec2 axis = b - a;
	vec2 normal = vec2(-axis.y, axis.x) / max(length(axis), 0.001);
	float width = max(1.32, min(resolution.x, resolution.y) * (0.0017 + seed.z * 0.00135));
	float move = 2.8 * flow - 12.0 * u + 3.1 * v + hand;
	float wave = 0.5 + 0.5 * sin(move);
	float fade = smoothstep(0.04, 0.44, u) * (1.0 - smoothstep(0.65 + 0.18 * seed.y, 1.0, u));
	fade *= smoothstep(0.24, 0.92, forms.z + forms.w) * (1.0 - unravel(u));
	fade *= 1.0 - smoothstep(0.0, 0.31, forms.x);
	float strand = (0.028 + 0.18 * pow(seed.z, 3.0) + 0.14 * pow(wave, 5.0));
	float gold = smoothstep(1.19, 1.35, abs(v) + 0.23 * sin(move * 0.3));
	vec3 tint = mix(cool_tint, base_tint, 0.5 + 0.31 * v);
	tint = mix(tint, mix(petal_tint, iris_tint, 0.5 + 0.31 * v), forms.w * 0.58);
	tint = mix(tint, silk_tint, gold);
	light = 0.78 * pigment(tint) * fade * strand * (0.54 + 0.67 * wave);
	return pos + normal * (width * (uv.y * 2.0 - 1.0));
}

// The flower's centre is another set of short, curved stitches. Their
// thicker tips turn with the petals and open after the first tier lifts.
vec3 stamen(float u, float row, vec3 seed) {
	float t = flow * 0.65;
	float turn = TAU * mod(row, 7.0) / 7.0 + flower_turn();
	float angle = turn + 1.43 * seed.y + sin(2.0 * u + t + seed.z) * 0.37 + 0.6 * u;
	float height = u * (0.062 + 0.083 * seed.z);
	float reach = (0.017 + 0.072 * seed.x) * (0.27 + 0.73 * opening);
	float radius = 0.009 + reach * u * (1.15 - 0.15 * u);
	vec3 p = blossom_tilt(vec3(radius * cos(angle), radius * sin(angle), height));
	float spread = 4.0 * forms.x * (1.0 - forms.x);
	p.xy = spin(p.xy + vec2(0.0, spread * 0.258), 0.23 * spread * sin(1.53 * flow));
	p.xy *= tied_extent(resolution / min(resolution.x, resolution.y));
	return carry_fold(p);
}

vec2 stamen_vertex(float id, vec2 uv, out vec3 light) {
	float row = floor(id / stamen_steps);
	vec3 seed = seeds(row + 416.0);
	float start = mod(id, stamen_steps) / stamen_steps;
	float u = start + uv.x / stamen_steps;
	vec2 pulse;
	vec2 a = project(stamen(start, row, seed), pulse);
	vec2 b = project(stamen(start + 1.0 / stamen_steps, row, seed), pulse);
	vec2 axis = b - a;
	vec2 normal = vec2(-axis.y, axis.x) / max(length(axis), 0.001);
	float tip = bell((u - 0.917) * 22.0);
	float lightness = 0.27 + 0.57 * sin(1.85 * flow + seed.y * 12.5);
	vec3 tint = mix(silk_tint, vec3(1.0, 0.88, 0.47), (night ? 0.45 : 0.04) + max(0.0, lightness) * 0.51);
	float gain = 0.11 + u * 0.26 + tip * (0.95 + 0.46 * lightness);
	float width = max(1.15, min(resolution.x, resolution.y) * 0.0016) * (0.85 + 2.01 * tip);
	float show = smoothstep(0.89, 1.0, forms.w) * (1.0 - smoothstep(0.0, 0.48, release));
	light = pigment(tint) * gain * show;
	return mix(a, b, uv.x) + normal * (width * (uv.y * 2.0 - 1.0));
}

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 light;
	float z = 0.63;
	vec2 pos;
	if (id < fringe_start) {
		pos = gesture_vertex(id, UV, light);
	} else if (id < stamen_start) {
		z = -0.747;
		pos = fringe_vertex(id - fringe_start, UV, light);
	} else {
		pos = stamen_vertex(id - stamen_start, UV, light);
	}
	POSITION = clip_point(pos / resolution, z);
	radiance = light;
}

void fragment() {
	float distance_to_thread = 2.0 * UV.y - 1.0;
	ALBEDO = radiance * exp(-6.4 * distance_to_thread * distance_to_thread);
	ALPHA = 1.0;
}
