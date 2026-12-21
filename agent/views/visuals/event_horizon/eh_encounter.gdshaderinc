// An inclined inspiral in shadow-radius units. Radius is exponential in
// swept angle, so every point on the wake can recover the earlier orbit
// analytically. This keeps the tail continuous when the frame rate changes.
uniform float u_encounter = 0.0;
uniform float u_shadow_r = 0.14;

float orbit_radius(float arc) {
	return 0.48 + 6.5 * exp(-0.35 * arc);
}

vec3 encounter(vec2 offset, float occlusion) {
	float t = u_encounter;
	float arc = t * (3.05 + 6.88 * t * t);
	float angle = 3.98 - arc;
	vec2 dir = vec2(cos(angle), sin(angle));
	float radius = orbit_radius(arc);
	float tear = smoothstep(0.18, 0.81, t);
	float light = smoothstep(0.0, 0.075, t) * (1.0 - smoothstep(0.76, 1.0, t));
	// The receding half of the inclined orbit passes behind the near disk.
	// Rotate the long axis towards the tall dimension on portrait stages.
	float tilt = mix(-1.49, 0.272, smoothstep(0.68, 1.38, u_aspect));
	vec2 axis = vec2(cos(tilt), -sin(tilt));
	mat2 to_orbit = mat2(axis, vec2(-axis.y, axis.x));
	vec2 p = to_orbit * offset;
	vec2 plane = p / vec2(1.0, 0.61);
	float r = length(plane);
	float behind = 1.0 - smoothstep(-0.16, 0.16, plane.y);
	float transmission = 1.0 - occlusion * behind;
	vec2 center = radius * dir * vec2(1.0, 0.61);
	vec2 delta = p - center;
	float distance_to_star = length(delta);
	float extent = 0.40 * (1.0 - 0.89 * tear);
	float lag = mod(atan(plane.y, plane.x + 1e-6) - angle + 0.18, EH_TAU) - 0.18;
	float orbit = orbit_radius(arc - lag);
	float spread = 0.055 + 0.28 * smoothstep(0.0, 1.5, lag) + 0.22 * extent;
	float lane = (r - orbit) / spread;
	float tail = smoothstep(-0.12, 0.0, lag) * (1.0 - smoothstep(1.0 + tear, 2.4 + 3.3 * tear, lag));
	vec3 col = vec3(0.0);
	if (tail > 0.0 && abs(lane) < 4.0) {
		vec2 flow = vec2(lag * 0.4 - 4.1 * t, lane * 0.23);
		float turbulence = textureLod(noise_tex, flow, 1.0).r - 0.5;
		float strand = lane + 1.8 * turbulence + 0.28 * sin(9.0 * lag + t * 15.0);
		float gas = textureLod(noise_tex, flow * vec2(2.7, 1.9) + 0.25 * turbulence, 0.8).g;
		float wisps = exp(-strand * strand) * (0.045 + 3.8 * gas * gas);
		float spine = exp(-abs(strand) * 5.0);
		float fuel = tail * exp(-lag * (1.6 - 1.1 * tear)) * (0.3 + 1.6 * tear);
		// Dense knots shear into individual falling embers on the outskirts.
		vec2 grains = vec2(64.0 * (lag - 0.65 * arc), lane * 8.0);
		vec2 seed = eh_hash22(floor(grains));
		vec2 dust = fract(grains) - 0.2 - seed * 0.6;
		float knot = exp(-dot(dust, dust) * 25.0) * pow(seed.x, 5.0);
		float sparks = knot * exp(-abs(lane) * 0.7) * tear * smoothstep(28.0, 90.0, u_shadow_r * u_res_y);
		col += fuel * (vec3(1.0, 0.135, 0.022) * wisps + vec3(1.0, 0.52, 0.12) * (spine + 2.7 * sparks));
	}
	if (distance_to_star < 3.0) {
		vec2 tangent = normalize(vec2(dir.y, -dir.x) * vec2(1.0, 0.61) - 0.3 * dir);
		vec2 q = vec2(dot(delta, tangent), dot(delta, vec2(tangent.y, -tangent.x))) / extent;
		q.x /= 1.0 + 3.4 * tear * tear;
		float d = length(q);
		float z = sqrt(max(0.0, 1.0 - d * d));
		vec2 surface = q / (1.0 + z) + vec2(-t * 1.4, t * 0.4);
		float plasma = textureLod(noise_tex, surface, 1.0).r;
		float pores = textureLod(noise_tex, surface * 2.3, 1.0).g;
		float fire = smoothstep(0.33, 0.82, plasma * 0.82 + pores * 0.62);
		float limb = 1.0 - smoothstep(0.94, 1.03, d + 0.07 * (pores - 0.4));
		vec3 hot = mix(vec3(1.0, 0.045, 0.003), vec3(1.0, 0.78, 0.39), fire * z);
		col += hot * limb * (0.23 + fire * fire * 3.4);
		col += vec3(1.0, 0.22, 0.025) * exp(-abs(d - 1.0) * 3.6) * (0.08 + pores * pores);
		vec2 sensor = delta * to_orbit;
		float spike = exp(-abs(sensor.y) * 95.0 - abs(sensor.x) * 2.1);
		float halo = exp(-distance_to_star * 2.8);
		col += vec3(1.0, 0.27, 0.04) * (spike * 0.59 + halo * 0.31) * (1.0 - tear);
	}
	return col * transmission * light;
}
