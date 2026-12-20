// Three views of each accretion disk. The far side reappears above and
// below the shadow. All three sample one differentially rotating spiral.
vec3 accretion(vec2 q, float t, vec3 hue, float offset) {
	float d = length(q);
	float r = max(1.0, d);
	float phase = 1.47 * t / pow(r, 1.47) + offset;
	vec2 point = turn(phase + 3.51 * log(r)) * q;
	float threads = turbulence(point * 3.6 + vec2(t * 0.34, 0.0));
	float a = bearing(point);
	float density = noise(vec2(7.31 * r + 2.1 * threads, 1.73 * sin(a)));
	float filaments = noise(vec2(63.17 * r + 5.1 * threads, 2.7 * cos(a)));
	float heat = 0.071 + 1.113 * square(density) + 0.713 * square(filaments);
	float orbit = 0.21 + 0.726 * exp(-abs(r - 1.661) * 1.166);
	float tau = smoothstep(1.057, 1.47, d) * (1.0 - smoothstep(2.873, 5.48, d));
	float shift = 0.74 + 0.44 * q.x / r;
	vec3 plasma = mix(hue, vec3(1.0, 0.939, 0.79), 0.398 * orbit * shift);
	return plasma * tau * heat * orbit * shift;
}

vec4 singularity(vec2 p, float radius, float tilt, float t, float px, vec3 hue, float j) {
	vec2 q = turn(tilt) * p / radius;
	float aa = px / radius;
	float r = length(q);
	float d = r - 1.0;
	float angle = bearing(q);
	float thickness = 0.087 + 0.13 * square(sin(0.674 * t + j));
	float y = q.y / thickness;
	vec2 plane = vec2(q.x, y);
	float bend = exp(-0.236 * square(q.x));
	vec3 light = vec3(0.0);
	float mist = exp(-abs(d) * 2.71);
	float rim = filament(d - 0.016, 0.013, aa);
	float halo = exp(-abs(d - 0.039) * 21.91);
	float sparks = turbulence(q * 8.41 + 0.71 * t);
	float flash = square(0.5 + 0.5 * sin(3.0 * angle - 2.17 * t));
	light += hue * (0.173 * mist + 0.48 * halo) * (0.36 + 0.641 * sparks);
	light += mix(hue, IVORY, 0.43) * rim * (0.76 + 0.63 * flash);
	float arc = (q.y + 1.18 * bend) / (0.079 + 0.439 * thickness);
	vec2 lens = vec2(q.x, arc);
	if (length(lens) < 5.49) {
		float lens_r = 1.0 + 0.68 * abs(d);
		light += accretion(lens, t, hue, j) * 0.84 / lens_r;
	}
	vec2 echo = vec2(-q.x, (q.y - 1.047 * bend) / (0.067 + 0.14 * thickness));
	if (length(echo) < 5.49) {
		light += accretion(echo, t, hue, j) * 0.396;
	}
	float disk = cover(d, aa);
	light *= 1.0 - disk;
	light += hue * 0.083 * exp(-abs(r - 0.933) * 56.74);
	if (abs(q.y) < 1.36 && r < 5.83) {
		vec3 front = accretion(plane, t, hue, j);
		front *= smoothstep(-0.74, 0.01, q.y) * (0.53 + 0.47 * smoothstep(-0.031, 0.17, q.y));
		light += front;
		float ray = exp(-abs(q.y - 0.119) * 13.71 - abs(q.x) * 0.87);
		light += mix(hue, IVORY, 0.391) * ray * (0.31 + 1.06 * sparks);
	}
	vec2 bead = vec2(1.09, 0.164);
	light += point_light(q - bead, 0.33);
	light += hue * 0.21 * exp(-6.47 * abs(q.y) - 0.49 * abs(q.x));
	return vec4(light, max(disk, clamp(peak(light) * 0.73, 0.0, 1.0)));
}

vec4 binary_system(vec2 world, float px) {
	float t = voyage.x;
	float seed = voyage.z;
	float f = voyage.y;
	float turn_speed = 0.71 * t + seed * TAU + 1.47 * smoothstep(0.43, 1.0, f);
	bool merge = variant_id == 2 || variant_id == 5 || variant_id == 0;
	float fold = merge ? smoothstep(0.41, 0.91, f) : 0.0;
	float span_x = (0.314 - 0.30 * fold) * min(1.0, 0.74 * extent.x);
	vec3 orbital = vec3(axis(turn_speed) * span_x, 0.0);
	orbital.yz = turn(0.939 + 0.17 * sin(t * 0.316)) * orbital.yz;
	orbital.xy = turn(-0.27 + 0.24 * cos(0.61 * t)) * orbital.xy;
	vec2 primary = orbital.xy * 0.883;
	vec2 secondary = -orbital.xy * 1.276;
	float s = 0.91 + 0.11 * sin(t * 0.93);
	float r1 = (0.115 + 0.061 * fold) * s;
	float r2 = (0.091 - 0.031 * fold) * s;
	vec3 blue = mix(vec3(0.043, 0.319, 1.0), air.rgb, 0.321);
	vec3 amber = mix(BRONZE, daystar.rgb, 0.41);
	vec4 hole1 = singularity(world - primary, r1, -0.186 + 0.247 * sin(t * 0.67), t, px, amber, 0.0);
	vec4 hole2 = singularity(world - secondary, r2, 0.673 + 0.29 * cos(t * 0.51), t + 2.17, px, blue, 0.967);
	hole2 *= 1.0 - smoothstep(0.76, 1.0, fold);
	vec4 light = orbital.z > 0.0 ? over(hole1, hole2) : over(hole2, hole1);
	float r = length(world);
	float a = bearing(world);
	float gas = turbulence(turn(turn_speed - 2.71 * log(r + 0.017)) * world * 7.17 + seed * 12.41);
	float bend = sin(2.0 * a - 1.84 * turn_speed + 8.46 * r + 1.76 * gas);
	float arm = exp(-abs(bend) * 5.1);
	vec3 pigment = mix(blue, amber, 0.5 + 0.5 * sin(a - turn_speed + r * 5.13));
	light.rgb += pigment * 0.271 * arm * gas * (1.0 - light.a) * exp(-abs(r - 0.319) * 5.4);
	if (merge) {
		float pulse = clamp((f - 0.739) / 0.369, 0.0, 1.0);
		float wave = r - 0.161 - 0.64 * pulse - 0.021 * gas;
		light.rgb += mix(blue, amber, gas) * exp(-abs(wave) * 71.39) * sin(PI * pulse);
	}
	return light;
}
