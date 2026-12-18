shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "lens.gdshaderinc"

uniform vec2 view_span;
uniform float reveal;
uniform float body_scale;
uniform float closing;
uniform vec3 outcome_color : source_color;
uniform float finale;
uniform float departure;
uniform vec2 afterglow;
uniform int mark;

// A narrow pulse leaves the converging rim. Only the reflected component
// travels outwards. The last line collapses toward the optical center.
vec3 echo_light(vec2 p, float r, float phase, float blink) {
	float impact = bell((phase - 0.624) * 16.0);
	float release = smoothstep(0.49, 1.1, phase);
	float wave = length(p * vec2(0.92, 1.107)) - (0.48 + release * 2.63);
	float angle = atan(p.y, p.x);
	float shimmer = 0.66 + 0.34 * cos(angle * 6.0);
	if (mark < 0) {
		shimmer = smoothstep(0.24, 0.93, abs(sin(2.0 * angle)));
		wave = r - (0.48 + release * 2.63);
	} else if (mark == 0) {
		float stop = smoothstep(0.51, 0.753, phase) * (1.0 - smoothstep(0.772, 1.0, phase));
		wave = r - (0.48 + 0.82 * stop);
		shimmer = 0.27 + 0.73 * smoothstep(-0.08, 0.22, cos(4.0 * angle));
	}
	float stroke = bell(wave * 77.0) + 0.29 * bell((wave + 0.057) * 18.0);
	float falloff = smoothstep(0.46, 0.65, phase) * (1.0 - smoothstep(0.62, 0.97, phase));
	float fade = 1.0 - smoothstep(0.0, 0.68, blink);
	float flash = impact + bell((blink - 0.54) * 4.9);
	float flare = (bell(p.y * 133.0) + 0.13 * bell(p.y * 35.0)) * bell(p.x * (0.77 + blink * 0.42));
	if (mark < 0) {
		float ray = abs(p.x) - abs(p.y);
		float cross_light = (bell(ray * 65.0) + 0.13 * bell(ray * 12.0)) * bell(r * 1.16);
		flare = mix(flare, cross_light, 0.83 * (1.0 - smoothstep(0.7, 0.96, phase)));
	}
	float halo = bell((r - 0.43) * 4.74) * smoothstep(0.26, 0.61, phase);
	vec3 hue = mix(beam, outcome_color, 0.81);
	vec3 silver = mix(hue, vec3(1.0), light_theme ? 0.0 : 0.69);
	vec3 light = hue * (0.28 * halo * fade + 0.49 * falloff * shimmer * stroke);
	light += silver * (0.83 * flare + 0.65 * bell(r * 4.7)) * flash;
	light += hue * bell(p.y * 7.8) * bell(p.x * 0.9) * 0.18 * flash;
	return light;
}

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
	vec2 q = p / body_scale;
	float rho = length(q);
	float cloud = bell((r - body_scale) * 1.95);
	float opening = smoothstep(0.92, 1.29, rho);
	float dust = opening * (0.09 + 0.42 * cloud + 0.16 * energy);
	vec2 far = p * (0.92 + 0.08 / body_scale);
	vec3 light = motes(far, vec2(6.0, 6.0), 0.23, 4.3) * dust;
	light += motes(far, vec2(14.0, 9.0), 0.52, 1.4) * dust * 0.39;
	light += outer_glare(q) * (1.0 - smoothstep(0.0, 0.36, closing));
	light += cold * 0.046 * cloud * opening;
	if (reveal < 0.81) {
		// The very first glint is refracted along the tangent before
		// the direct sun clears the limb. Its halo stays outside the disc.
		vec2 source = normalize(solar_disc.xy);
		vec2 d = q - source;
		float spark = bell((reveal - 0.134) * 6.7);
		float alignment = dot(source, q) / max(0.001, rho);
		float arc = bell((1.0 - alignment) * 4.1);
		float air = exp(-max(0.0, rho - 1.0) * 15.0);
		vec3 warm = mix(sun_color(), vec3(1.0), 0.21);
		float ray = bell(d.y * 231.0) + 0.26 * bell(d.y * 54.0);
		light += warm * (spark * bell(length(d) * 4.8) * 0.83 + 0.41 * air * arc * (1.0 - smoothstep(0.3, 0.81, reveal)));
		light += mix(cold, warm, 0.75) * (0.78 * ray * bell(d.x * 1.94) + bell(length(d) * 22.0)) * spark;
	}
	float base = (1.0 - smoothstep(1.10, 1.97, rho)) * 0.74;
	base *= (0.33 + 0.67 * smoothstep(0.02, 0.63, reveal));
	if (finale >= 0.0) {
		light *= 1.0 - smoothstep(0.12, 0.83, finale) * 0.68;
		light += echo_light(p, r, finale, departure);
	}
	float strength = smoothstep(0.0, 0.13, reveal);
	vec4 particles = expose(light * (light_theme ? 0.77 : 1.0));
	vec3 surface = light_theme ? vec3(0.96, 0.98, 1.0) : vec3(0.008, 0.019, 0.047);
	vec4 backdrop = vec4(surface, 1.0) * base;
	vec4 field = (particles + backdrop * (1.0 - particles.a)) * strength;
	if (afterglow.y > 0.0) {
		float blink = clamp(4.0 * (afterglow.x - 1.0), 0.0, 1.0);
		vec3 trail = echo_light(p, r, min(afterglow.x, 1.0), blink);
		float rim = (rho - 1.0) * radius_px;
		trail += mix(outcome_color, beam, strength) * (bell(rim * 0.54) + 0.32 * bell(rim * 0.12));
		vec4 residual = expose(trail) * afterglow.y * (light_theme ? 0.77 : 1.0);
		field = residual + field * (1.0 - residual.a);
	}
	return field * edge;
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
