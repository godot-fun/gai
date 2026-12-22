// One design unit is one pixel at the boat's reference scale. The two rays
// share the live studio texture, including the hands, pole and swaying lantern.
// ship_at.xy is the keel in page space. zw is the pitch of a design unit.
uniform sampler2D ship : filter_linear, repeat_disable;
uniform vec4 ship_at;
uniform float ship_strength = 0.0;

vec4 studio_ink(vec2 p) {
	vec2 uv = (p + vec2(96.0, 106.0)) / vec2(192.0, 120.0);
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) {
		return vec4(0.0);
	}
	vec4 colour = textureLod(ship, uv, 0.0);
	// The transparent SubViewport stores premultiplied colour.
	return vec4(colour.rgb / max(0.001, colour.a), colour.a);
}

vec4 hull(vec4 ground, vec2 screen, float fibre) {
	if (ship_strength < 0.001) {
		return ground;
	}
	vec2 q = (screen - ship_at.xy) / ship_at.zw;
	if (q.x < -99.0 || q.x > 171.0 || q.y < -106.0 || q.y > 72.0) {
		return ground;
	}
	bool ferry = season == SPRING || season == MOON_RIVER;
	bool sailing = season == AUTUMN || season == JADE;
	float gust = breeze(screen);
	vec3 dark = night ? vec3(0.65, 0.759, 0.764) : vec3(0.127, 0.201, 0.199);
	vec3 shine = night ? vec3(0.84, 0.85, 0.751) : vec3(0.992, 0.983, 0.931);
	float heave = sin(0.115 * q.x + current * 2.81) * 0.31;
	float bow = q.x + 51.0;
	float astern = q.x - 38.0;
	float swell = noise(vec2(q.x * 0.082, q.y * 0.527 - current * 1.78));
	float rip = noise(vec2(q.x * 0.037, q.y * 0.913 + current * 1.177));
	float face = smoothstep(0.26, 0.84, swell);
	float trail = 0.0;
	if ((ferry || sailing) && bow > 0.0) {
		float from_hull = abs(q.y + heave) - 0.086 * bow - 0.93 * (swell - 0.5);
		float taper = smoothstep(0.0, 11.0, bow) * (1.0 - smoothstep(61.0, 193.0, bow));
		float rim = 1.0 - smoothstep(0.12, 1.68, abs(from_hull));
		rim += 0.57 * (1.0 - smoothstep(0.03, 1.15, abs(from_hull + 2.4)));
		float distance = abs(q.y - heave) - astern * 0.093;
		float stern = smoothstep(-7.4, 12.0, astern) * (1.0 - smoothstep(37.0, 129.0, astern));
		float surge = sin(astern * 0.241 - current * 3.56 + 2.58 * (rip - 0.5));
		float foam = (1.0 - smoothstep(0.12, 1.42, abs(distance + surge * 0.77))) * stern;
		trail = (rim * taper + foam) * (0.27 + 0.67 * smoothstep(0.13, 0.73, rip));
	}
	if (q.y > heave && q.x < 106.0) {
		float depth = max(0.0, q.y - heave);
		float breakup = (0.41 + depth * (0.33 + 0.26 * gust)) * (1.0 + trail);
		vec2 slope = vec2(swell - 0.5, rip - 0.5);
		vec2 ray = vec2(q.x, -1.47 * depth) + slope * vec2(1.47, 2.69) * breakup;
		vec4 reflection = studio_ink(ray);
		float darkness = 1.0 - smoothstep(0.0, sailing ? 73.0 : 42.0, depth);
		float body = darkness * reflection.a * (0.29 + 0.45 * face) * (1.0 - 0.47 * trail);
		vec3 tint = mix(reflection.rgb, dark, night ? 0.249 : 0.124);
		ground = glaze(ground, tint, body * ship_strength);
		if (night) {
			float lamp_path = abs(ray.x + 10.0 + 1.6 * gust) / (3.0 + 0.077 * depth);
			float beam = 1.0 - smoothstep(0.0, 1.37, lamp_path);
			float sparkle = smoothstep(0.52, 0.93, rip + 0.27 * (swell - 0.5));
			ground = glaze(ground, vec3(1.0, 0.591, 0.17), sparkle * beam * darkness * ship_strength);
		}
	}
	float waterline = (1.0 - smoothstep(32.0, 56.0, abs(q.x))) * (1.0 - smoothstep(0.0, 1.44, abs(q.y - heave)));
	ground = glaze(ground, dark, (waterline * 0.56 + 0.47 * trail) * ship_strength);
	ground = glaze(ground, shine, trail * smoothstep(0.41, 0.87, swell) * ship_strength);
	if (ferry && q.x > 18.0 && q.x < 126.0 && abs(q.y) < 16.0) {
		// The pole leaves a ring at its aft-most point. Droplets trail
		// its return. Time wraps only once the previous mark has dried.
		float beat = mod(current * 1.46 - 1.57, 6.283185);
		float age = beat / 3.71;
		vec2 from_oar = (q - vec2(62.0 + age * 17.0, 2.0)) * vec2(1.0, 4.29);
		float d = length(from_oar) - 0.51 * heave;
		float ring = 1.0 - smoothstep(0.12, 2.17, abs(d - 2.0 - age * 24.0));
		ring += 0.37 * (1.0 - smoothstep(0.0, 1.61, abs(d - age * 17.6)));
		float splash = ring * (1.0 - smoothstep(0.12, 1.0, age)) * (0.315 + face * 0.39);
		for (int i = 0; i < 3; i++) {
			float delay = 0.16 + float(i) * 0.33;
			float flight = clamp((beat - delay) * 2.1, 0.0, 1.0);
			float start = 2.0 - 9.0 * sin(delay);
			vec2 drop_uv = vec2(45.0 + 17.0 * cos(delay) + flight, mix(start, 2.0, flight * flight));
			splash += (1.0 - smoothstep(0.18, 1.06, length(q - drop_uv))) * sin(3.14159 * flight);
		}
		ground = glaze(ground, dark, splash * ship_strength);
	}
	if (q.y <= 14.0) {
		vec4 top = studio_ink(q);
		float grainy = (0.94 + 0.06 * fibre);
		ground = glaze(ground, top.rgb, ship_strength * top.a * grainy);
	}
	return ground;
}
