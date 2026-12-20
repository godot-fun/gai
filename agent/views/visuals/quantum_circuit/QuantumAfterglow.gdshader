shader_type canvas_item;
render_mode unshaded;

// Coordinates relative to the last socket, in units of its open radius.
uniform vec2 span;
uniform vec2 origin;
uniform float age;
uniform float lead;
uniform float contraction;
uniform float glimmer;
uniform vec4 result : source_color;
uniform vec4 glint : source_color;
uniform vec4 accent : source_color;
uniform vec4 spectral : source_color;
uniform bool light_mode;

#include "res://agent/views/visuals/quantum_circuit/QuantumLens.gdshaderinc"

// Wrap the impact around the circumference from the point of contact.
// On narrow panels the pulse has farther to travel in units of the ring.
float illuminate(float angle) {
	float local = age + lead - (lead + 0.018) * abs(angle) / PI;
	return smoothstep(-0.016, 0.024, local) * (1.0 + 0.88 * beam(local - 0.015, 0.018));
}

// The bright edge is seen through two displaced folds of glass. Their
// highlights overtake one another as the circumference shrinks.
vec3 aperture(float r, float angle, float radius, float px) {
	float travel = 3.8 * age + 1.77 * contraction;
	float a = angle - travel;
	float b = angle + 0.73 * travel;
	float edge = r - radius;
	float rim = beam(edge, max(px, 0.010));
	float skirt = beam(edge, 0.074) + 0.38 * beam(edge, 0.19);
	float caustic = pow(0.5 + 0.5 * cos(a * 2.0 + 0.94), 5.0);
	float flare = pow(0.5 + 0.5 * cos(b * 3.0 - 0.58), 12.0);
	float curl = 0.52 + 0.48 * sin(a * 2.0 + 4.6 * edge);
	float inner = edge + radius * (0.022 + 0.16 * curl);
	float outer = edge - radius * (0.018 + 0.19 * (0.5 + 0.5 * cos(2.0 * b + 1.23)));
	float near = beam(inner, max(0.76 * px, 0.0075)) * (0.64 + 0.36 * cos(a));
	float far = beam(outer, max(0.83 * px, 0.008)) * (0.52 + 0.48 * sin(b));
	float depth = -edge / max(radius, px);
	float glass = exp(-max(0.0, depth) * 5.8) * smoothstep(-px, px, -edge);
	float fold = depth - (0.047 + 0.27 * (0.5 + 0.5 * sin(a + depth * 4.1 + 0.24)));
	float crescent = beam(fold, max(0.015, px)) * pow(0.5 + 0.5 * sin(b * 2.0 + 1.14), 3.0);
	float sheen = beam(fold, 0.13) * glass * (0.45 + 0.45 * cos(a * 3.0 - 0.63));
	float soft = skirt * (0.20 + 0.37 * caustic + 0.17 * flare) + 0.16 * glass + 0.24 * sheen;
	float cool = 0.44 * far + 0.25 * near + skirt * (0.11 + 0.26 * flare) + 0.43 * sheen;
	float light = rim * (0.33 + 1.65 * caustic + 1.03 * flare) + near * (0.16 + 0.77 * caustic);
	light += far * (0.14 + 0.67 * flare) + 0.47 * crescent + 0.20 * sheen;
	float pupil = smoothstep(0.0, 0.63 * radius, r);
	return vec3(soft, cool, light) * smoothstep(0.0, 0.15, radius) * illuminate(angle) * pupil;
}

// A last fine thread unwinds from the bus. The tail goes dark first.
vec3 strand(vec2 p, float px) {
	float t = smoothstep(0.044, 0.75, age);
	float run = 5.7 * (1.0 - t);
	float x = max(0.0, p.x);
	float phase = 2.8 * x + age * 10.5 + 0.37 * sin(2.15 * x - 2.5 * age);
	float bend = x * 0.115 * sin(phase) * (1.0 - t);
	bend += 0.063 * x * sin(phase * 0.67 - 1.14) * smoothstep(0.27, 0.39, age);
	float d = p.y - bend;
	float wire = beam(d, max(px * 0.77, 0.006));
	float veil = beam(d, 0.076);
	float life = smoothstep(-0.01, 0.16, age) * (1.0 - smoothstep(0.26, 0.73, age));
	life *= smoothstep(0.0, 0.36, x) * (1.0 - smoothstep(0.22 * run, run + 0.1, x));
	float glinting = beam(x - run * 0.55, 0.24);
	float fold = beam(p.y + bend * 0.61, max(px * 0.84, 0.008)) * smoothstep(0.19, 0.38, age);
	return vec3(0.13 * veil, 0.39 * wire + 0.23 * fold, (0.14 + 0.61 * glinting) * wire + 0.16 * fold) * life;
}

void fragment() {
	vec2 p = UV * span - origin;
	float px = clamp(fwidth(p.x) * 0.83, 0.004, 0.067);
	float r = length(p);
	float radius = 1.0 - contraction;
	vec3 light = lens_focus(p, r, radius, px, age, glimmer);
	if (radius > 0.0 && r < 2.5) {
		float angle = atan(p.y, p.x + 0.00001);
		vec3 ring = aperture(r, angle, radius, px) + lens_grains(r, angle, radius, px, age, contraction);
		light += ring * (1.0 - smoothstep(1.85, 2.50, r));
	}
	if (age > -0.01 && age < 0.73) {
		light += strand(p, px);
	}
	float energy = dot(light, vec3(1.0));
	vec3 cold = mix(accent.rgb, spectral.rgb, 0.84);
	vec3 tint = mix(result.rgb, cold, min(0.87, light.y * 1.21 / max(0.0001, energy)));
	vec3 white = light_mode ? mix(result.rgb, glint.rgb, 0.68) : mix(glint.rgb, vec3(1.0), 0.94);
	vec3 color = mix(tint, white, 1.0 - exp(-1.56 * light.z));
	vec2 pad = min(UV, vec2(1.0) - UV) * span;
	float clip = smoothstep(0.0, 0.66, min(pad.x, pad.y));
	float alpha = 1.0 - exp(-energy * (light_mode ? 0.62 : 1.22));
	COLOR = vec4(color, alpha * clip * COLOR.a);
}
