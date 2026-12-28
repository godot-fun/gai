// A successful run ends in one last wingbeat. Keep the old formation in
// motion and let each bird turn into its target at a slightly different time.
uniform bool completed;

vec4 ascend(vec3 a, vec3 b, vec3 c, float phase, inout vec2 pos, inout vec3 velocity, inout float depth, out float weight) {
	float age = motion.w;
	float delay = 0.019 + 0.185 * c.y + 0.059 * a.z;
	float duration = 0.332 + 0.101 * a.x;
	float q = clamp((age - delay) / duration, 0.0, 1.0);
	weight = q * q * (3.0 - 2.0 * q);
	float rate = 6.0 * q * (1.0 - q) / duration;
	if (age <= delay) {
		return vec4(0.0);
	}
	int segment;
	float serial;
	vec2 uv;
	vec3 rest;
	vec3 normal;
	vec3 move;
	vec3 p = fly_surface(24, 6, a, b, phase, segment, serial, uv, rest, normal, move);
	vec2 forward = normalize(poses[24].xy);
	vec2 across = vec2(-forward.y, forward.x);
	float span = abs(rest.y);
	float unit = canvas.z;
	float side = sign(rest.y);
	float flame = 0.5 + 0.5 * cos(phase + span * 8.4 - age * 15.3);
	float fall = smoothstep(0.693, 1.0, b.z);
	float sweep = 1.0 - smoothstep(0.21, 0.77, age);
	float plume = fall * (0.27 + 0.73 * smoothstep(0.02, 0.38, -rest.x));
	float embers = smoothstep(0.78 + 0.26 * c.y, 1.43, age);
	float drift = plume * (0.081 + 0.39 * fall + 0.28 * sweep) + embers * (0.66 + 0.61 * fall);
	vec2 away = forward * (-drift) + across * drift * (0.19 * sin(phase + age * 3.1) - side * 0.23);
	away += vec2(sin(phase), cos(phase)) * (0.0023 + 0.087 * drift) * (0.44 + a.z);
	p.xy += unit * away;
	vec2 approach = p.xy - pos;
	vec2 bend = vec2(-approach.y, approach.x) * (1.12 * side + 0.22 * sin(phase));
	pos += weight * (approach + (1.0 - weight) * bend);
	velocity.xy = mix(velocity.xy, move.xy + 0.087 * unit * forward, weight);
	velocity.xy += rate * (approach + (1.0 - 2.0 * weight) * bend);
	depth = mix(depth, clamp(0.59 + 0.72 * p.z / unit + (a.z - 0.5) * 0.31, 0.0, 1.0), weight);

	vec4 base = duet_light(segment, serial, uv, rest, normal, 1.0, phase);
	float heat = 0.51 + 0.21 * cos(serial * 2.74) + 0.27 * flame;
	float shaft = 1.0 - smoothstep(0.051, 0.34, abs(uv.y));
	float shine = smoothstep(0.72, 0.97, uv.x) + 0.62 * shaft;
	float front = 2.73 * (age - 0.53) + side * 0.106;
	float flare = 1.0 - smoothstep(0.0, 0.21, abs(span - front));
	float primary = float(segment == REMEX || segment == TAIL);
	float feather = primary * smoothstep(0.31, 0.78, uv.x);
	float spine = primary * shaft * smoothstep(0.27, 0.77, uv.x);
	float vane = 0.5 + 0.5 * cos(2.71 * serial + 0.31);
	vec3 copper = mix(sun_color.rgb * vec3(0.89, 0.20, 0.08), sun_color.rgb * vec3(1.19, 0.87, 0.49), 0.23 + 0.74 * heat);
	vec3 dusk = mix(shadow_color.rgb * vec3(0.28, 0.42, 0.81), plume_color.rgb, vane * 0.56 + 0.24 * flame);
	vec3 gold = mix(dusk, copper, smoothstep(-0.39, 0.34, front - span + 0.082 * flame));
	gold = mix(gold, base.rgb, 0.04 + 0.15 * shaft + 0.38 * flare);
	gold = mix(gold, sun_color.rgb, smoothstep(0.29, 1.14, 0.36 * shine + 0.31 * vane + 0.74 * flare));
	float light = clamp(0.41 * spine + 0.76 * shine * flare + 0.51 * pow(heat, 6.0) + plume, 0.0, 1.0);
	gold = mix(gold, ink ? pearl_color.rgb : vec3(1.0, 0.96, 0.76), light);
	float tips = smoothstep(0.78, 0.98, uv.x) * primary;
	float edge = tips * (0.56 + 0.44 * shaft) + 0.51 * spine * flare;
	gold = mix(gold, sun_color.rgb * (ink ? 0.88 : 1.38), min(1.0, edge));
	float alpha = base.a * (1.0 - 0.76 * fall) * (1.0 - 0.83 * embers);
	alpha *= mix(0.83, 0.20 + 1.11 * shaft + 0.39 * vane, feather) + 0.17 * flare + 0.4 * edge;
	if (segment == BODY || segment == BILL) {
		float throat = smoothstep(0.127, 0.21, rest.x);
		gold = mix(mix(dusk, base.rgb, 0.35), sun_color.rgb, throat);
		gold = mix(gold, pearl_color.rgb, 0.14 + 0.32 * flame + 0.44 * flare);
		alpha *= 1.21;
	}
	return vec4(gold, alpha);
}
