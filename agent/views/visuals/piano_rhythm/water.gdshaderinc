#include "nocturne.gdshaderinc"

uniform float sea_level;
uniform float moon_x;
uniform vec2 span;

// Perspective compresses the waves near the horizon. Sample the finished
// stage itself so keys, notes, moon and flukes all break up in the ripples.
vec4 water_light(vec2 uv, float bottom, out vec3 mirror) {
	float d = max(0.0, uv.y - sea_level) / max(0.001, bottom - sea_level);
	float aspect = span.x / span.y;
	float depth = 1.0 / (d + 0.52);
	vec2 surf = vec2((uv.x - 0.5) * 19.0 * aspect, 62.0) * depth;
	float t = 0.97 * motion;
	float long_wave = noise_at(surf * vec2(0.48, 0.55) + vec2(0.17, -0.78) * t);
	float short_wave = noise_at(surf * vec2(1.03, 1.24) + 1.79 * long_wave + vec2(0.38, 1.03) * t);
	float sparkle = noise_at(surf * vec2(2.73, 2.27) - vec2(1.02, 0.25) * t);
	float waves = 0.42 * long_wave + 0.36 * short_wave + 0.22 * sparkle;
	float slope = (waves - 0.5) * (0.067 + 0.223 * d);
	float ring = 0.0;
	float lane_glow = 0.0;
	for (int i = 0; i < 8; ++i) {
		vec4 hit = strikes[i];
		float age = clock - hit.y;
		if (hit.z <= 0.0 || age < 0.0 || age > 1.68) {
			continue;
		}
		float x = (uv.x - hit.x) * aspect;
		float y = d - 0.34 - 0.13 * sin(53.0 * hit.x);
		float lens = length(vec2(x, y * 0.92 + 0.29 * slope));
		float energy = hit.z * (1.0 - smoothstep(0.03, 1.65, age));
		float radius = 0.32 * age / (1.0 + 0.68 * age);
		float edge = (lens - radius) / (0.006 + age * 0.004);
		ring += energy * (bell(edge) + 0.42 * bell(edge + 3.1));
		lane_glow += bell(x / (0.025 + 0.078 * d)) * energy * bell(y * 2.4);
	}

	float fresnel = 1.0 - 0.78 * smoothstep(0.56, 1.10, d);
	float crest = smoothstep(0.42, 0.74, waves);
	float foam = smoothstep(0.53, 0.68, 0.71 * waves + 0.29 * sparkle);
	float trail = bell((uv.x - moon_x - 0.008 * (short_wave - 0.5)) * aspect / (0.064 + 0.153 * d));
	float glint = foam * (0.053 + 0.49 * trail + 0.40 * lane_glow) * (0.62 + 0.38 * fresnel);
	vec2 offset = vec2(0.042 * (short_wave - 0.5) * (0.27 + d) / aspect, slope + 0.015 * ring);
	float distance_y = d * (sea_level - 0.117);
	vec2 reflected = vec2(uv.x, sea_level - distance_y) + offset;
	reflected.y = clamp(reflected.y, 0.0, sea_level - 0.005);

	float beam = (0.26 * lane_glow + 0.74 * ring) * (0.47 + crest * 0.53);
	float rim = bell(d * 97.0) * (0.04 + 0.17 * long_wave + 0.19 * trail);
	vec3 gold = mix(amber, finale, resolve);
	vec3 cold = mix(vec3(0.10, 0.44, 0.95), lagoon, 0.46);
	vec3 light = mix(cold, gold, 0.83 * trail);
	float hazy = 0.093 * bell(d * 4.6) + 0.052 * crest + 0.071 * trail;
	vec3 color = light * (glint + hazy + rim) + cold * beam;
	color += vec3(0.73, 0.89, 1.0) * (glint * 0.88 + 0.30 * beam);
	if (daylight) {
		color = mix(vec3(0.22, 0.29, 0.54), gold, trail) * (glint + hazy + rim) + lagoon * beam;
	}
	float alpha = min(1.0, glint + hazy + rim + beam);
	float reveal = smoothstep(0.08, 0.91, clock) * (1.0 - smoothstep(0.66, 1.0, resolve));
	float fade = reveal * (0.24 + 0.76 * fresnel) * smoothstep(-0.004, 0.008, d);
	mirror = vec3(reflected, (0.27 + 0.55 * crest) * fade * (1.0 - 0.76 * smoothstep(0.70, 0.99, d)));
	return vec4(color, alpha) * fade;
}
