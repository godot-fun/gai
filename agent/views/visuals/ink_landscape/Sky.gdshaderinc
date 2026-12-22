// Pool the light in the valleys, leaving the upper paper and the open
// channel between the two banks untouched. This also silhouettes the pine.
float valley_light(vec2 p, float cloud) {
	float height = 0.52 + 0.062 * sin(3.1 * p.x) + 0.18 * (0.5 - cloud);
	float width = 0.235 + 0.136 * smoothstep(0.1, 0.44, abs(p.x - 0.47));
	float band = 1.0 - smoothstep(0.0, width, abs(p.y - height));
	float bank = smoothstep(0.05, 0.49, abs(p.x - 0.48));
	float light = band * (0.47 + 0.45 * bank) * (0.43 + cloud * 0.73);
	return light * (1.0 - smoothstep(0.67, 0.83, p.y));
}

// The sky clears over the old bank before another sun emerges from the mist.
float skylight() {
	return outgoing ? 1.0 - smoothstep(0.26, 0.472, passage) : smoothstep(0.494, 0.718, passage);
}

vec4 sky(vec2 p, float aspect, float fibre, float cloud, float age) {
	vec2 q = (p - sun) * vec2(aspect, 1.0);
	float radius = sun_radius;
	float d = length(q) / radius;
	float veil = smoothstep(0.51, 0.77, cloud) * smoothstep(-0.3, 0.8, q.y / radius);
	float haze = smoothstep(0.57, 0.87, cloud) * (1.0 - smoothstep(0.03, 0.21, abs(p.y - 0.26)));
	float light = smoothstep(-0.21, 0.43, age) * skylight();
	vec4 ground = glaze(vec4(0.0), night ? vec3(0.66, 0.76, 0.80) : vec3(0.33, 0.39, 0.43), haze * 0.10 * light);
	if (d < 2.6) {
		float tone = wash_noise(q * 78.0);
		float rim = d + (1.0 - smoothstep(-0.25, 0.46, age)) * (0.69 + 0.19 * tone);
		rim += (tone - 0.5) * 0.030 + (fibre - 0.5) * 0.02;
		float feather = 1.7 / (radius * extent.y);
		float disc = 1.0 - smoothstep(1.0 - feather, 1.0 + feather, rim);
		float corona = (1.0 - smoothstep(0.89, 2.6, rim)) * (night ? 0.088 : 0.037);
		float density = 0.85 + 0.14 * tone + 0.08 * (fibre - 0.5) - 0.55 * veil;
		vec3 colour = night ? MOON : mix(CINNABAR, vec3(0.91, 0.366, 0.194), tone);
		if (season == SPRING) {
			colour = night ? vec3(0.95, 0.956, 0.85) : vec3(0.876, 0.414, 0.31);
			density *= 0.72 - 0.23 * veil;
		} else if (season == AUTUMN && !night) {
			colour = mix(CINNABAR, vec3(1.0, 0.615, 0.208), clamp(0.42 - 0.49 * q.y / radius, 0.0, 1.0));
		} else if (season == WINTER) {
			colour = night ? vec3(0.857, 0.937, 1.0) : vec3(0.74, 0.285, 0.244);
			density *= 0.78;
		}
		ground = glaze(ground, colour, (disc * density + corona) * light);
	}
	return ground;
}
