shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "Light.gdshaderinc"
#include "Ocean.gdshaderinc"

uniform vec3 source;

varying flat vec3 pigment;
varying flat float bubble;
varying flat float focus;

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 rng = sea_random(id + 0.013);
	vec3 h = sea_random(id + 34.19);
	float t = dive_time;
	float age = t * (0.78 + 0.52 * h.z);
	float column = mod(id, 4.0);
	bool burst = INSTANCE_ID < 90;
	bubble = float(INSTANCE_ID < 261);
	float life = 1.0;
	vec3 p = (rng - 0.5) * vec3(33.0, 21.0, 22.0) - vec3(0.0, 0.0, 14.0);
	float radius = 0.041 + h.x * h.x * 0.11;
	if (burst) {
		float release = max(0.0, visitor.z * 2.0 - rng.x * 0.19);
		float spread = (1.0 - exp(-release * 3.1)) * (0.19 + 1.17 * rng.z);
		life = smoothstep(0.0, 0.127, release) * (1.0 - smoothstep(0.46, 1.79, release));
		vec3 jet = vec3(cos(TAU * rng.y), sin(TAU * rng.y), h.y - 0.5);
		p = source + jet * spread;
		p.y += (0.71 + 0.79 * h.z) * release * release;
		radius = (0.028 + 0.126 * pow(h.x, 2.7)) * life;
		bubble = step(0.39, h.y);
	} else if (bubble > 0.5) {
		float side = column < 2.0 ? 1.0 : -1.0;
		float y = mod((rng.y * 18.0 + age * 1.26), 18.0) - 10.0;
		float jet = 0.27 * y + column * 1.97 + t * 0.95;
		p.x = side * (4.3 + 3.32 * mod(column, 2.0)) + 0.76 * sin(jet) + 1.31 * (rng.x - 0.5);
		p.y = y;
		p.z = -6.4 - 2.44 * column - 2.4 * rng.z;
		radius = (0.03 + h.x * h.x * 0.103) * (1.11 + 0.13 * sin(age * 2.71));
	} else {
		p.y += 0.27 * t + 0.22 * sin(rng.x * 5.9 + t * 0.6);
	}
	p.x += 0.105 * cos(age * 3.4 + h.y * 51.0);
	p.z += 0.25 * sin(t * 1.75 + h.y * 47.0);
	vec3 view = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	float depth = -view.z;
	float gate = smoothstep(1.4, 4.0, depth);
	focus = 1.0 - smoothstep(3.4, 9.6, depth);
	vec2 offset = VERTEX.xy * radius;
	offset *= 1.0 + focus * (bubble > 0.5 ? 0.55 : 2.3);
	view.xy += offset;
	POSITION = PROJECTION_MATRIX * vec4(view, 1.0);
	vec3 light = mix(vec3(0.25, 0.85, 1.0), vec3(1.0, 0.79, 0.33), pow(h.z, 4.1));
	float flash = 0.5 + 0.5 * cos(age * 2.67 + h.x * 89.2);
	float radiance = gate * (0.27 + 0.45 * flash + 0.23 * activity.x);
	pigment = light * radiance * exp(-0.076 * abs(depth - 8.0)) * (1.0 - 0.61 * focus);
	if (burst) {
		pigment *= life * 2.61;
	}
}

void fragment() {
	vec2 q = (UV - 0.5) * 2.0;
	float r = length(q);
	float light;
	if (bubble > 0.5) {
		float width = 0.125 + 0.29 * focus;
		float rim = 1.0 - smoothstep(0.02, width, abs(r - 0.72));
		float shine = exp(-length(q - vec2(-0.29, -0.48)) * 5.7);
		float base = exp(-length(q - vec2(0.16, 0.57)) * 6.5);
		light = 2.34 * shine + base + rim * (0.45 + abs(q.y) * 0.48);
	} else {
		light = exp(-r*r * (38.0 - 31.0 * focus)) + 0.18 * exp(-r*r * 5.3);
	}
	ALBEDO = pigment * light;
	ALPHA = 1.0 - smoothstep(0.79, 1.0, r);
}
