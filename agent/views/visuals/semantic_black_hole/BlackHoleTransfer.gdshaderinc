// The satellite, the stream and its returning light share a single point in sky space.
vec3 satellite(vec2 q, vec3 hue, float px) {
	float r = length(q);
	float radius = 0.040 * gate_open;
	vec2 dir = q / max(r, 0.00001);
	vec2 spun = rotate_by(dir, -age * 2.23 - r * 53.0);
	float grain = textureLod(grains, spun * 0.139 + r * 2.1, 0.0).b;
	float arc = 0.52 + 0.48 * cos(dot(spun, vec2(5.0, 3.0)) + grain * 1.57);
	float d = r - radius;
	float edge = bell(d / max(0.0013, px)) * 2.6;
	float storm = bell((d + (grain - 0.45) * 0.005) * 138.0) * (0.17 + 1.4 * arc);
	float filament = bell((d - 0.009 - 0.004 * spun.x) / max(px, 0.00097));
	float core = bell((d + 0.009) / max(0.0009, px)) * 0.64;
	float glow = exp(-abs(d) * 72.0);
	vec3 light = hue * (edge + storm + glow * 0.54 + core);
	light += mix(hue, vec3(1.0), 0.44) * (filament * arc + edge * 0.29);
	return light * gate_open;
}

vec3 transfer(vec2 p, float r, float px) {
	float distance_to_gate = length(p - gate);
	float orbit = length(gate);
	vec3 hue = gate_color.rgb;
	vec3 light = vec3(0.0);
	if (distance_to_gate < 0.142 && gate_open > 0.002) {
		light = satellite(p - gate, hue, px);
	}
	if (r > horizon && r < orbit) {
		// Invert the radius along the spiral to obtain the same path as the moving packet.
		float t = (orbit - r) / max(orbit - horizon, 0.001);
		vec2 n = path_direction(gate, t);
		vec2 q = p - r * n;
		if (length(q) < 0.07) {
			float phase = age * 4.4 + t * 21.0;
			float width = sin(PI * t);
			float x = dot(q, perpendicular(n));
			float wire = 0.011 * width * sin(phase);
			float cable = bell((x - wire) / max(0.0011, px)) + 0.62 * bell((x + wire) / max(0.0013, px));
			float pulses = pow(0.5 + 0.5 * cos(t * 31.0 + age * 6.8), 8.0);
			float profile = (0.20 + 0.66 * pulses) * cable + 0.24 * exp(-abs(x) * 120.0);
			float ends = smoothstep(0.024, 0.058, distance_to_gate) * smoothstep(0.0, 0.025, r - horizon);
			light += hue * profile * ends * (gate_open + success_return * 0.35);
		}
	}
	if (success_return > 0.001) {
		vec2 packet = p - transfer_point(gate, return_progress);
		float pulse = exp(-length(packet) * 54.0) * 1.8;
		float arrival = smoothstep(0.92, 1.0, return_progress);
		light += success_return * hue * (pulse + 1.86 * arrival * exp(-abs(r - horizon) * 82.0));
	}
	return light;
}

vec3 fracture(vec2 p, float r, vec3 gas, float px) {
	float travel = 1.0 - failure_shock;
	vec2 dir = p / max(r, 0.00001);
	float fracture_noise = textureLod(grains, dir * 0.21 + age * 0.064, 0.0).r;
	float d = r - horizon - travel * 0.59 + 0.036 * travel * (fracture_noise - 0.5);
	float front = bell(d / max(0.0027, px)) + 0.41 * exp(-abs(d) * 52.0);
	float shock = front * (0.34 + 1.57 * fracture_noise) + peak(gas) * bell(d * 9.0);
	return error_color.rgb * shock * failure_shock;
}
