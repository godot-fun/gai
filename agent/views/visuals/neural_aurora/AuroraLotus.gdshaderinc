// A whorl opens from the outside in. Each blade is a cupped surface in a
// radial plane. The widening, pitch, curl and twist vary along its midrib.
vec3 lotus(vec4 cue, float part, vec2 uv, out vec3 hue, out float power) {
	float t = cue.y;
	float s = cue.z;
	float u = uv.x;
	float v = 2.0 * uv.y - 1.0;
	float row = floor(part / 12.0);
	float idx = mod(part, 12.0);
	float angle = idx * TAU / 12.0 + 0.235 * row + t * (0.127 - row * 0.088) + 5.5 * s;
	float bloom = 0.5 + 0.5 * cos(1.94 * t - row * 0.86 + 0.6 * sin(angle * 3.0));
	float opening = smoothstep(1.95 + 0.36 * row, 4.89 + 0.44 * row, t);
	float blade = pow(max(0.0, sin(PI * u)), 0.72);
	float len = (0.461 - 0.094 * row) * (0.85 + 0.15 * bloom) * (0.67 + 0.33 * opening);
	float ripple = 0.006 * cos(19.0 * u + 4.0 * v - 2.2 * t);
	float width = len * (0.193 + 0.041 * row) * blade * (1.07 - 0.21 * u);
	vec3 p = vec3(0.017 + u * len, width * v, width * (v * v - 0.27) * 0.43);
	p.y += (s - 0.55) * 0.15 * u * u + ripple * blade;
	p.z += 0.061 * blade + ripple + 0.019 * row;
	p.yz = turn(0.39 * sin(PI * u + 1.83 * t + angle * 2.0)) * p.yz;
	p.xz = turn(0.07 + 0.137 * row + 0.61 * (1.0 - bloom) + 0.54 * (1.0 - opening) - 0.29 * u * u) * p.xz;
	p.xy = turn(angle + 0.13 * u * sin(2.2 * t + s)) * p.xy;
	p.yz = turn(0.43 * sin(t * 0.78 + s * 3.0)) * p.yz;
	p.xz = turn(0.24 * cos(t * 0.69)) * p.xz;
	p.xy /= 1.0 - 0.43 * p.z;
	vec3 outer = mix(vec3(0.88, 0.036, 0.173), vec3(0.34, 0.042, 0.94), s);
	vec3 inner = mix(vec3(1.0, 0.38, 0.074), vec3(1.0, 0.06, 0.36), s);
	hue = mix(outer, inner, smoothstep(0.0, 1.0, row * 0.51 - u * 0.38 + 0.28 * v));
	hue = mix(hue, vec3(1.0, 0.69, 0.226), smoothstep(0.61, 1.0, u + row * 0.125));
	power = smoothstep(0.146, 0.53, u) * (0.52 + 0.31 * bloom + 0.46 * p.z);
	return p;
}

vec3 lotus_light(float part, vec2 uv, vec3 hue) {
	float u = uv.x;
	float v = abs(uv.y * 2.0 - 1.0);
	float vein = v + 0.116 * sin(5.3 * u + 0.075 * part) * (1.0 - v);
	float striation = noise(vec2(6.3 * u - flow_time * 0.7, 63.0 * vein));
	float field = turbulence(vec2(2.5 * u + part * 1.72, 5.5 * v - age * 0.29));
	float rim = 0.89 * line(1.0 - v, 0.036) + 0.27 * line(v - 0.86, 0.02);
	float ribs = 0.48 * line(v, 0.02) + 0.19 * line(0.61 - vein, 0.016);
	ribs += 0.27 * line(0.5 + 0.11 * sin(u * 4.5 + field) - v, 0.022);
	float silk = (0.026 + 0.108 * striation * striation) * exp(3.15 * (field - 0.49));
	float stamen = exp(-abs(u - 0.91) * 34.0 - v * 7.0);
	vec3 champagne = vec3(1.0, 0.625, 0.24);
	return hue * silk + mix(hue, champagne, 0.6 * field) * (rim + ribs) + champagne * stamen;
}
