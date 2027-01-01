// Two long-finned carp circle just below the paper boat. Unwrap the
// pool on an ellipse, so even the trailing ribbons follow the curve.
// Only the nearest of the two opposing fish can occupy a given ray.
vec3 lantern_koi(vec3 scene, vec2 floor_pos, float wave, float pool) {
	vec2 centre = vec2(0.18 * sin(clock * 0.54), 6.10 + 0.41 * sin(clock * 0.83));
	vec2 p = (floor_pos - centre) / vec2(1.52, 1.89);
	float radius = length(p);
	if (radius < 0.49 || radius > 1.58) {
		return scene;
	}
	float time = 0.69 * clock - 1.84 + 0.18 * sin(clock * 0.93);
	float angle = atan(p.y, p.x);
	float phase = mod(time - angle + 0.33, TAU);
	float blue = step(PI, phase);
	float x = (mod(phase, PI) - 0.33) * (1.57 + 0.14 * blue);
	float t = clock * 4.72 + 2.15 * blue;
	float y = (radius - 1.0) * 1.61 - 0.135 * sin(2.0 * angle + clock * 0.62);
	y += 0.026 * wave + 0.10 * sin(1.75 * clock + 2.09 * blue);
	float bend = sin(6.1 * x - t) * smoothstep(0.11, 1.21, x);
	y -= 0.092 * bend;
	float across = abs(y);
	vec3 sun = day ? vec3(0.97, 0.27, 0.041) : vec3(1.0, 0.39, 0.065);
	vec3 moon = day ? vec3(0.027, 0.29, 0.54) : vec3(0.028, 0.68, 0.85);
	vec3 light = mix(sun, moon, blue);
	vec3 edge = mix(vec3(1.0, 0.87, 0.47), vec3(0.50, 1.0, 0.94), blue);
	float fade = smoothstep(-0.47, -0.01, x) * (1.0 - smoothstep(1.1, 3.54, x));
	float glow = exp(-across * 5.7) * fade;
	float rays = sin(x * 6.72 - t * 1.08 + 0.84 * sin(t));
	float ribbon = abs(abs(y + 0.085 * rays) - 0.084 - 0.075 * sin(x * 3.25 - t * 0.56));
	float glimmer = exp(-ribbon * 96.0) * smoothstep(0.94, 1.37, x) * fade;
	float amount = pool * (1.0 - 0.81 * smoothstep(0.04, 0.36, takeoff.x));
	scene += light * (0.31 * glow + 0.61 * glimmer) * amount * (day ? 0.58 : 1.0);
	if (x < -0.046 || x > 1.64 || across > 0.43) {
		return scene;
	}

	float body = clamp(x / 0.93, 0.0, 1.0);
	float width = 0.191 * pow(max(0.0, sin(PI * pow(body, 0.72))), 0.57) * (1.0 - 0.47 * body);
	float tail = clamp((x - 0.76) / 0.81, 0.0, 1.0);
	float wing = clamp((x - 0.18) / 0.39, 0.0, 1.0);
	float flick = 0.53 + 0.47 * sin(t - 2.97 * tail);
	float fin = abs(across - (0.023 + tail * (0.148 + 0.073 * flick)));
	float silk = 0.108 * pow(sin(PI * 0.999 * tail), 0.76) * (1.0 - 0.42 * tail);
	float fan = abs(across - (0.119 + wing * (0.17 + 0.06 * sin(t))));
	float lobe = 0.075 * sin(PI * wing);
	float shape = min(max(fin - silk, max(0.76 - x, x - 1.57)), max(fan - lobe, max(0.18 - x, x - 0.57)));
	float tracer = pow(0.5 + 0.5 * sin(92.0 * (across - x * 0.23) + bend * 2.5), 3.0);
	float sail = (1.0 - smoothstep(-0.011, 0.013, shape)) * (0.41 + 0.29 * tracer);
	float shape_body = max(across - width, max(-x, x - 0.93));
	float cover = 1.0 - smoothstep(-0.009, 0.013, shape_body);
	float spot = noise_at(vec2(x, y) * 0.32 + blue);
	float pearl = smoothstep(0.46, 0.66, spot);
	float spine = exp(-across * 49.0);
	vec3 flank = mix(light, edge, pearl * 0.82 + 0.19 * spine);
	flank *= 0.79 + 0.19 * tracer * pearl + 0.16 * spine;
	float eye = length(vec2(x - 0.126, across - 0.089));
	flank *= 1.0 - 0.97 * (1.0 - smoothstep(0.015, 0.027, eye));
	scene = mix(scene, mix(light, edge, tracer), sail * amount);
	scene = mix(scene, flank, cover * amount * 0.89);
	scene += edge * amount * (0.14 * glow + 0.32 * exp(-abs(shape_body) * 105.0)) * (0.81 + 0.61 * activity.y);
	return scene;
}
