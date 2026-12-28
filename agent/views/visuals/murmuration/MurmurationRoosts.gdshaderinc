// Split one group in 23 off for each additional site. Both passes sample
// the same curved approach. XY is normalized, Z is progress, W is its rate.
uniform bool has_sites;
uniform vec4 sites[12];

vec4 circle_site(int group, vec3 seed, float phase, float lane, inout vec2 pos, inout vec3 velocity, inout float depth) {
	vec4 site = sites[group];
	float delay = 0.31 * seed.z;
	float u = clamp((site.z - delay) / (1.0 - delay), 0.0, 1.0);
	float turn = u * u * (3.0 - 2.0 * u);
	if (turn <= 0.0) {
		return vec4(0.0);
	}
	float rate = 6.0 * u * (1.0 - u) * site.w / (1.0 - delay);
	float side = 1.0 - 2.0 * float(group % 2);
	float angle = side * (7.19 * seed.x + motion.x * 2.38) + float(group) * 2.4;
	float coil = 3.0 * angle - 2.4 * motion.x + 0.67 * lane;
	float radius = 0.074 + 0.092 * seed.x + 0.012 * lane + 0.019 * cos(coil);
	float reach = canvas.z * radius;
	vec2 tangent = vec2(-sin(angle), cos(angle));
	vec2 radial = vec2(cos(angle), sin(angle));
	float roll = 0.49 * sin(float(group) + 0.86 * motion.x);
	mat2 tilt = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll)));
	tilt[1] *= 0.73 + 0.09 * sin(phase);
	vec2 target = site.xy * canvas.xy + tilt * radial * reach;
	vec2 spin = tilt * tangent * reach * 2.38 * side;
	spin -= tilt * radial * canvas.z * 0.019 * sin(coil) * (7.14 * side - 2.4);
	float falloff = smoothstep(0.86, 1.0, seed.y);
	float gain = 1.0 - falloff * (0.71 + 0.19 * sin(phase + motion.x));
	float q = turn * gain;
	vec2 approach = target - pos;
	vec2 bank = vec2(-approach.y, approach.x) * side * 1.26;
	pos += q * (approach + (1.0 - q) * bank);
	velocity.xy = mix(velocity.xy, spin, q) + rate * gain * (approach + (1.0 - 2.0 * q) * bank);
	depth = mix(depth, 0.56 + 0.27 * sin(angle) + 0.071 * lane, q);
	float seam = smoothstep(0.16, 0.93, cos(coil));
	float gilt = smoothstep(0.41, 0.95, sin(angle - 0.61 * motion.x) * 0.62 + 0.53 * seed.x + 0.37 * seam);
	vec3 color = mix(shadow_color.rgb, plume_color.rgb, 0.39 + 0.55 * seam);
	color = mix(color, sun_color.rgb, gilt);
	return vec4(mix(color, pearl_color.rgb, 0.59 * seam * seam), q);
}
