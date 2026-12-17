shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "lens.gdshaderinc"

uniform vec2 view_span;
uniform float strength;
uniform float surface_scan;
uniform float body_scale;
uniform float closing;
uniform vec3 outcome_color : source_color;
uniform float release;

// One drifting emitter per tile. Keep the kernel inside its tile so the
// moving layers are continuous without particle buffers or neighbor loops.
vec3 motes(vec2 p, vec2 cells, float speed, float seed) {
	// Distant specks circulate slowly behind the projected dust. Keep each
	// moving kernel inside its tile to avoid clipping the bright core.
	float t = speed * elapsed;
	float angle = t * 0.031;
	vec2 q = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * p;
	q = q * cells + vec2(seed + 0.27 * t, 0.16 * t);
	vec2 id = floor(q);
	float a = hash21(id);
	float b = hash21(id + 17.0);
	vec2 d = (fract(q) - 0.24 - vec2(a, b) * 0.52) / cells;
	float r = length(d);
	float light = bell(r * 242.0) + 0.21 * bell(r * 97.0);
	float phase = (a + b) * 42.0;
	float flicker = 0.58 + 0.42 * sin(elapsed * (0.64 + b) + phase);
	vec3 color = mix(cold, beam, b);
	if (b < 0.11) {
		color = signal_color;
	}
	return color * light * flicker * (0.27 + a * 0.85);
}

vec4 deck_field(vec2 p) {
	float r = length(p);
	float edge = 1.0 - smoothstep(2.34, 3.41, abs(p.x));
	edge *= 1.0 - smoothstep(1.6, 1.97, abs(p.y));
	float cloud = bell((r - 0.97) * 1.95);
	float silhouette = smoothstep(surface_scan - 0.10, surface_scan + 0.12, p.y);
	float sphere = 1.0 - smoothstep(body_scale * 0.94, body_scale * 1.44, r);
	float opening = 1.0 - sphere * silhouette;
	float dust = opening * (0.09 + 0.42 * cloud + 0.16 * energy);
	vec3 light = motes(p, vec2(6.0, 6.0), 0.23, 4.3) * dust;
	light += motes(p, vec2(14.0, 9.0), 0.52, 1.4) * dust * 0.39;
	if (surface_scan < 0.05 && closing < 0.36) {
		light += outer_glare(p / body_scale) * (1.0 - smoothstep(-1.10, -0.15, surface_scan)) * (1.0 - smoothstep(0.0, 0.36, closing));
	}
	light += cold * 0.046 * cloud * opening;
	float wave = r - 3.2 * release;
	light += (cold * bell(wave * 5.0) * 0.32 + beam * bell(wave * 56.0)) * (1.0 - release) * smoothstep(0.0, 0.14, release);
	if (closing > 0.0) {
		// The last return pulse converges at the center and scatters into sparks.
		float focus = bell((closing - 0.64) * 5.0);
		float flash = bell(r * 3.8) + bell(p.x * 1.1) * bell(p.y * 75.0);
		light += mix(beam, outcome_color, 0.64) * focus * flash * 1.3;
		float angle = atan(p.y, p.x) * 172.0 / TAU;
		float seed = hash21(vec2(floor(angle), 0.57));
		float flight = smoothstep(0.19, 1.0, closing);
		float front = mix(0.74, 2.34, seed) * flight;
		float line = bell((fract(angle) - 0.5) * 8.0 * r);
		float spark = bell((r - front) * 16.0) + 0.43 * bell((r - front + 0.09) * 7.0);
		light += mix(beam, outcome_color, seed) * line * spark * sin(PI * flight) * smoothstep(0.2, 0.54, r);
		light += outcome_color * bell((r - 0.58) * 27.0) * closing * 0.21;
		light += outcome_color * bell((r - 0.43) * 6.4) * 0.52 * closing;
	}
	// Confine the contrast mask to the globe and its radial scale.
	float instrument = 1.0 - smoothstep(1.10, 1.97, r);
	float base = max(sphere * 0.88, instrument * 0.74) * silhouette * (1.0 - release);
	base = max(base, 0.87 * (1.0 - smoothstep(0.43, 1.1, r)) * closing);
	vec4 particles = expose(light * (light_theme ? 0.77 : 1.0));
	vec3 surface = light_theme ? vec3(0.96, 0.98, 1.0) : vec3(0.008, 0.019, 0.047);
	vec4 backdrop = vec4(surface, 1.0) * base;
	return (particles + backdrop * (1.0 - particles.a)) * edge * strength;
}

void fragment() {
	vec2 p = (UV - 0.5) * view_span;
	vec4 light;
	if (flyby) {
		float edge = 1.0 - smoothstep(1.5, 1.95, abs(p.y));
		light = expose(outer_glare(p)) * edge;
	} else {
		light = deck_field(p);
	}
	COLOR = light * COLOR.a;
}
