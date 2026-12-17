shader_type canvas_item;
render_mode unshaded;

#include "nocturne.gdshaderinc"

// Each event owns one ellipse on the projecting water plane and a spray of
// droplets. The analytic flight returns to precisely the original sea level.
uniform vec2 span;
uniform float surface_y;
uniform vec4 splashes[8];
uniform int droplets;
varying flat int shape;
varying float life;
varying float luminance;
varying vec2 local;

void vertex() {
	int index = INSTANCE_ID / droplets;
	shape = INSTANCE_ID % droplets;
	vec4 hit = splashes[index];
	float t = max(0.0, clock - hit.y);
	float scale = clamp(min(span.x / 1280.0, span.y / 490.0), 0.52, 2.62);
	vec2 anchor = vec2(hit.x * span.x, span.y * surface_y);
	vec2 uv = UV * 2.0 - 1.0;
	float weight = 0.72 + 0.38 * hit.z;
	float opacity = hit.z > 0.0 ? 1.0 : 0.0;
	float lamp = 0.0;
	if (shape == 0) {
		life = min(1.0, t / 1.28);
		float extent = 14.0 + weight * 139.0 * (1.0 - pow(1.0 - life, 2.6));
		local = uv * 1.58;
		VERTEX = anchor + local * vec2(1.0, 0.166) * extent * scale;
		opacity *= 1.0 - smoothstep(0.01, 1.0, life);
		luminance = 0.55;
	} else {
		vec3 seed = fract((float(shape) + hit.w * 61.0) * vec3(0.1031, 0.317, 0.229));
		seed += dot(seed, seed.yzx + 19.19);
		seed = fract((seed.xxy + seed.yxx) * seed.zyx);
		float a = seed.x * TAU;
		float duration = (0.23 + 0.48 * seed.y) * weight;
		life = clamp((t - seed.z * 0.074) / duration, 0.0, 1.0);
		float distance_x = (20.0 + 79.0 * seed.z) * weight;
		float height = 246.0 * duration * duration * (1.0 - 0.44 * seed.z);
		vec2 radial = vec2(cos(a), 0.166 * sin(a)) * distance_x;
		vec2 up = vec2(0.0, -height);
		vec2 point = radial * (0.08 + 0.92 * life) + up * (4.0 * life * (1.0 - life));
		vec2 axis = normalize(0.92 * radial + 4.0 * up * (1.0 - 2.0 * life));
		float radius = (2.2 + 2.7 * seed.z) * (1.0 - 0.28 * life);
		lamp = 0.5 + 0.5 * cos(t * 17.0 + seed.z * 51.0);
		vec2 trail = axis * uv.x * (1.0 + 1.4 * abs(life * 2.0 - 1.0)) + vec2(-axis.y, axis.x) * uv.y;
		VERTEX = anchor + scale * (point + trail * radius);
		local = uv;
		opacity *= smoothstep(0.0, 0.09, life) * (1.0 - smoothstep(0.53, 1.0, life));
		luminance = seed.z;
	}
	vec3 blue = daylight ? lagoon : mix(vec3(0.18, 0.66, 1.0), lagoon, 0.42);
	vec3 ink = mix(blue, amber, 0.26 + 0.25 * cos(hit.w * TAU));
	ink = mix(ink, finale, resolve);
	if (!daylight) {
		ink = mix(ink, vec3(1.0, 0.98, 0.95), lamp * 0.66);
	}
	COLOR = vec4(ink, opacity * (1.0 - smoothstep(0.0, 0.39, resolve)));
	if (COLOR.a < 0.001) {
		VERTEX = anchor;
	}
}

void fragment() {
	float strength = 0.0;
	if (shape == 0) {
		float d = length(local);
		float wave = d - 1.0 + 0.021 * sin(38.0 * local.x + 6.0 * life);
		float aa = max(fwidth(d) * 0.59, 0.007);
		float arc = bell(wave / (0.012 + aa)) + 0.39 * bell((wave + 0.23) / (0.018 + aa));
		float caustic = 0.57 + 0.43 * cos(16.0 * local.x - 14.0 * life + 3.2 * local.y);
		float flash = (1.0 - smoothstep(0.0, 0.26, life));
		strength = arc * (0.29 + 0.53 * caustic) + 0.21 * bell(wave * 5.0);
		strength += 0.85 * flash * bell(d * 1.39);
	} else {
		float dd = dot(local, local);
		strength = exp2(-dd * 17.0) * (0.92 + 0.51 * luminance) + 0.22 * exp2(-dd * 3.8);
	}
	COLOR.a *= min(0.94, strength * (daylight ? 1.04 : 0.88));
}
