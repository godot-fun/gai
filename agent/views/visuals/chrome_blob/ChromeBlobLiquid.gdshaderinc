// Four pairs of waves share the same folded coordinate system. Each vector
// holds the coefficients of one coordinate for all four phases.
const vec4 SX = vec4(3.85, -1.7, 2.1, -2.75);
const vec4 SY = vec4(0.9, 3.5, 6.8, 0.0);
const vec4 SZ = vec4(0.0, 0.0, 0.0, 6.3);
const vec4 CX = vec4(0.0, 0.0, 5.2, 6.9);
const vec4 CY = vec4(3.6, 1.6, 0.0, -1.22);
const vec4 CZ = vec4(0.0, 4.1, 3.5, 0.0);

// The radial profile and its slope travel together so even narrow
// reflections follow a pressure wave without changing at mesh edges.
vec4 capillary(vec3 delta, float age) {
	float radius = sqrt(dot(delta, delta) + 0.0025);
	float crest = radius - 1.42 * age;
	float envelope = smoothstep(0.0, 0.07, age) * (1.0 - smoothstep(0.07, 0.89, age));
	float dip = 0.044 * exp2(-21.0 * radius * radius - 7.0 * age);
	float strength = 0.024 * exp2(-13.0 * crest * crest);
	float ring = strength * cos(13.2 * crest);
	float slope = log(2.0) * (42.0 * radius * dip + 26.0 * crest * ring);
	slope += 13.2 * strength * sin(13.2 * crest);
	return vec4(slope * (delta / radius), -dip - ring) * envelope;
}

// Return the radius and its exact derivative. Both geometry and mirror
// rays use the same function, even between vertices in a deep fold.
vec4 sampled_skin(vec3 d, vec4 state, vec4 recoil, vec4 touch, out vec3 stream) {
	float t = state.x;
	// Slide neighbouring latitudes past one another. Carry the derivative
	// of the turn back to the skin along with the three internal twists.
	vec3 pole = flow_axis;
	float latitude = dot(pole, d);
	float curl = state.z;
	float drift = state.w;
	float phi = curl * (latitude * latitude - 0.28) + drift * latitude;
	float ct = cos(phi);
	float st = sin(phi);
	stream = d * ct + cross(pole, d) * st + pole * (latitude * (1.0 - ct));
	mat2 xy = rotate(1.12 * stream.z + 0.47 * sin(0.41 * t + 1.0));
	mat2 yz = rotate(0.77 * stream.x - 0.45 * cos(0.42 * t));
	vec3 a = vec3(xy * stream.xy, stream.z);
	vec3 b = vec3(a.x, yz * a.yz);
	mat2 xz = rotate(0.54 * b.y + 0.27 * sin(0.58 * t));
	vec3 q = b;
	q.xz = xz * b.xz;
	vec4 u = q.x * SX + q.y * SY + q.z * SZ + t * vec4(0.68, 0.49, 0.86, 0.57);
	vec4 v = q.x * CX + q.y * CY + q.z * CZ + t * vec4(-0.47, -0.61, 0.52, -0.31);
	vec4 amplitude = vec4(0.251, 0.166, 0.082, 0.054);
	vec4 weight = amplitude * sin(u);
	float wave = dot(weight, cos(v));
	float tame = inversesqrt(1.0 + 2.7 * wave * wave);
	vec4 du = amplitude * cos(u) * cos(v);
	vec4 dv = -weight * sin(v);
	vec3 g = vec3(dot(du, SX) + dot(dv, CX), dot(du, SY) + dot(dv, CY), dot(du, SZ) + dot(dv, CZ));

	// Propagate the slopes back through the three twists in reverse order.
	g.y += 0.54 * dot(g.xz, vec2(-q.z, q.x));
	g.xz = transpose(xz) * g.xz;
	float twist = 0.77 * dot(g.yz, vec2(-b.z, b.y));
	g.yz = transpose(yz) * g.yz;
	g.z += 1.12 * dot(g.xy, vec2(-a.y, a.x));
	g.xy = transpose(xy) * g.xy;
	g.x += twist;
	float height = blob_radius - 0.066 + state.y + wave * tame;
	g *= tame * tame * tame;
	// A drag stays on the parcel of liquid under the original press.
	// Carry the ripple's gradient through the same shear as the skin.
	if (touch.w < 1.0) {
		vec4 ripple_field = capillary(stream - touch.xyz, touch.w);
		g += ripple_field.xyz;
		height += ripple_field.w;
	}
	float torque = (2.0 * curl * latitude + drift) * dot(g, cross(pole, stream));
	g = g * ct + cross(g, pole) * st + pole * (dot(pole, g) * (1.0 - ct) + torque);

	// Recoil stays centred on the departing bead and can coexist with a drag.
	vec4 field = vec4(g, height);
	if (recoil.w > 0.0 && recoil.w < 1.0) {
		field += (0.29 * smoothstep(0.58, 0.85, separation)) * capillary(d - recoil.xyz, recoil.w);
	}
	return field;
}

vec4 liquid_field(vec3 d) {
	vec3 stream;
	return sampled_skin(d, liquid_state, wake, ripple, stream);
}

vec4 previous_field(vec3 d) {
	vec3 stream;
	return sampled_skin(d, previous_liquid, previous_wake, previous_ripple, stream);
}

vec3 radial_normal(vec3 d, vec4 field) {
	return (field.w + dot(d, field.xyz)) * d - field.xyz;
}

// A mirror ray near the horizon can strike the opposite wall of a fold
// before it reaches the studio. Trace in the rotating body's coordinates.
vec4 fold_hit(vec3 origin, vec3 ray, float spread, float slope, out vec3 contact) {
	contact = vec3(0.0);
	vec3 dir = transpose(body_frame) * ray;
	float along = dot(normalize(origin), dir);
	if (along > 0.52 || slope > 1.5) {
		return vec4(0.0);
	}
	float last = 0.0;
	float previous_gap = max(slope, 0.002);
	float entry = -1.0;
	float coverage = 0.0;
	if (bead > 0.5) {
		previous_gap = max(0.001, length(origin) - liquid_field(normalize(origin)).w);
	}
	// Progressively widen the steps across the hollow. Stop once the
	// ray has left the bounding sphere or is fully inside the liquid.
	for (int i = 0; i < 6; i++) {
		float k = float(i);
		float travel = 0.14 + k * (0.095 + 0.046 * k);
		vec3 p = origin + dir * travel;
		float r = max(length(p), 0.001);
		if (r > 1.80) {
			break;
		}
		float gap = r - liquid_field(p / r).w;
		// The primary ray starts on the surface. Divide out the root at
		// zero so the first bracket refers to the opposite side of the fold.
		if (bead < 0.5) {
			gap /= travel;
		}
		if (gap < 0.0) {
			if (entry < 0.0) {
				entry = mix(last, travel, previous_gap / max(0.00001, previous_gap - gap));
			}
			float softness = bead > 0.5 ? 0.028 + travel * spread : 0.085 + spread * 2.8;
			coverage = max(coverage, smoothstep(0.0, softness, -gap));
			if (coverage > 0.99) {
				break;
			}
		} else if (entry >= 0.0) {
			break;
		}
		previous_gap = gap;
		last = travel;
	}
	if (entry < 0.001) {
		return vec4(0.0);
	}
	// One Newton step removes the change in slope at the probe intervals.
	vec3 trial = origin + dir * entry;
	float r = max(length(trial), 0.001);
	vec3 p = trial / r;
	vec4 field = liquid_field(p);
	vec3 grad = (r + dot(p, field.xyz)) * p - field.xyz;
	float delta = (r - field.w) * r / max(-dot(grad, dir), 0.14);
	vec3 point = origin + dir * (entry + clamp(delta, -0.12, 0.12));
	contact = body_frame * point;
	p = normalize(point);
	vec3 n = normalize(radial_normal(p, liquid_field(p)));
	coverage *= bead > 0.5 ? smoothstep(0.0, 0.09, entry) : smoothstep(0.04, 0.28, entry);
	coverage *= smoothstep(0.0, 0.53, -dot(n, dir));
	coverage *= (1.0 - smoothstep(0.31, 0.52, along)) * (1.0 - smoothstep(1.1, 1.5, slope));
	return vec4(body_frame * n, coverage);
}

// Reproject a camera ray into the preceding liquid surface. One step
// along the ray corrects for the moving silhouette before evaluating
// its old normal. Only the path of the highlight is interpolated.
vec3 reflected_travel(vec3 d, vec3 eye, out vec3 local_travel) {
	vec4 field = liquid_field(d);
	vec3 view = normalize(eye - d * field.w);
	vec3 normal = normalize(radial_normal(d, field));
	vec3 bounce = reflect(-view, normal);
	vec3 old_d = to_previous * d;
	vec3 old_view = to_previous * view;
	vec4 probe = previous_field(old_d);
	float slope = dot(radial_normal(old_d, probe), old_view) / probe.w;
	// Limit the correction near a tangent, where the point may have
	// been hidden behind another fold in the previous pose.
	float distance = (probe.w - field.w) / max(0.20, slope);
	old_d = normalize(old_d * field.w + old_view * clamp(distance, -0.10, 0.10));
	vec4 last = previous_field(old_d);
	vec3 last_normal = normalize(radial_normal(old_d, last));
	vec3 previous = reflect(-old_view, last_normal);
	vec3 travel = studio_frame * body_frame * bounce - previous_studio * previous;
	float amount = min(shutter, 0.11 / max(length(travel), 0.0001)) * smoothstep(0.75, 1.0, form_weights[0]);
	local_travel = amount * (bounce - transpose(to_previous) * previous);
	return amount * travel;
}
