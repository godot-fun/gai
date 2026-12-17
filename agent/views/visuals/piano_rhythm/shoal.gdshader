shader_type canvas_item;
render_mode unshaded;

#include "nocturne.gdshaderinc"

// Stratified samples of the live 3D render are also the particle origins.
// There is no readback or per-frame CPU mesh update. Empty texels collapse
// before rasterisation. The same seeds drive the overture and the coda.
uniform sampler2D silhouette : filter_linear, repeat_disable;
uniform vec2 span;
uniform vec2 whale_frame;
uniform vec3 whale;
uniform float horizon;
varying float bright;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	vec4 skin = textureLod(silhouette, seed.xy, 0.0);
	vec2 offset = (seed.xy - 0.5) * whale_frame;
	vec2 start = whale.xy + offset * whale.z;
	float theta = seed.z * TAU + seed.w * 26.0;
	float unit = clamp(whale.z * 0.00124, 0.50, 2.46);
	bright = pow(0.5 + 0.5 * cos(3.69 * theta + 3.85 * clock), 4.0);
	vec2 pos;
	float opacity;
	float stretch = 0.0;
	float size = unit * (4.0 + 6.7 * seed.z + 5.6 * bright);
	float angle = 0.0;
	vec3 ink = mix(skin.rgb, vec3(0.76, 0.92, 1.0), 0.32 + 0.51 * bright);
	if (daylight) {
		ink = mix(vec3(0.077, 0.22, 0.56), lagoon, seed.w);
	}
	if (resolve > 0.0) {
		// Strings peel away at different instants, arc around the lunar
		// disc, and fall into unison at the middle of the keyboard.
		float release = 0.011 + 0.215 * seed.w + 0.079 * seed.x;
		float travel = smoothstep(release, 0.78 + 0.21 * seed.z, resolve);
		float arc = sin(travel * PI);
		float path = floor(seed.y * 8.0);
		float curl = theta + 1.81 * travel;
		float plume = 0.5 + 0.5 * sin(path * 11.23 + travel * 3.9);
		vec2 end = vec2(span.x * 0.5, 0.0);
		vec2 control = vec2(0.16 * sin(3.9 * travel + path * 0.32) + 0.078 * cos(curl), -0.089 * plume + 0.044 * sin(curl));
		pos = mix(start, end, travel) + span.y * arc * control;
		vec2 v = end - start + span.y * PI * cos(PI * travel) * control;
		angle = atan(v.y, v.x);
		stretch = arc * (0.63 + 1.3 * seed.z);
		opacity = smoothstep(0.0, 0.23, resolve) * (1.0 - smoothstep(0.61, 0.96, travel));
		vec3 fire = daylight ? finale : mix(finale, vec3(1.0, 0.98, 0.84), 0.18 + bright * 0.80);
		ink = mix(ink, fire, smoothstep(0.0, 0.27, resolve));
	} else {
		float t = smoothstep(0.06 + 0.20 * seed.w, 0.89 + 0.78 * seed.z, clock);
		float arc = sin(PI * t);
		vec2 water = vec2(start.x - 0.15 * whale.z, horizon * span.y);
		pos = mix(water, start, t) + arc * vec2(0.092 * cos(theta + t), -0.092 + 0.061 * sin(theta + t)) * whale.z;
		angle = -1.29 + 0.14 * cos(theta);
		stretch = 1.11 * arc;
		opacity = smoothstep(0.05, 0.28, t) * (1.0 - smoothstep(0.80, 1.0, t));
		ink = mix(ink, amber, (1.0 - t) * 0.81);
	}
	vec2 axis = vec2(cos(angle), sin(angle));
	vec2 beam = axis * VERTEX.x * (1.0 + stretch) + vec2(-axis.y, axis.x) * VERTEX.y;
	VERTEX = pos + beam * size * step(0.12, skin.a);
	opacity *= (0.37 + 0.52 * bright + 0.35 * seed.z) * skin.a;
	COLOR = vec4(ink, opacity);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float d2 = dot(p, p);
	float core = exp2(-24.0 * d2);
	float glow = exp2(-4.7 * d2);
	float flare = exp2(-32.0 * min(abs(p.x), abs(p.y))) * glow;
	COLOR.a *= min(1.0, 1.21 * core + 0.19 * glow + bright * flare * 0.61);
}
