// A star is opaque on human scales. This is a cutaway in motion, exposing
// the convection and then reducing the length scale toward the hot centre.
// All positions below are in stellar radii in the same rotating camera basis.
#include "res://agent/views/visuals/pillars/PillarsCore.gdshaderinc"

// Two buoyant columns curl back down the sides of each convection roll.
// The return current turns in the opposite direction to the rising plume.
vec2 overturn(vec2 d, vec2 centre, float scale, float turn) {
	vec2 local = d - centre;
	float strength = exp(-dot(local, local) / (scale * scale));
	return centre + spin(strength * turn) * local;
}

vec3 boil(vec3 p, float age) {
	vec3 q = p;
	q.xy = spin(2.31 * p.z + 0.47 * sin(age * 0.43 + p.z * 5.4)) * p.xy;
	q.xy = overturn(q.xy, vec2(-0.139, 0.081), 0.162, 2.4 + 0.91 * sin(0.91 * age + 6.7 * p.z));
	q.xy = overturn(q.xy, vec2(0.119, -0.056), 0.121, -2.31 + 1.46 * cos(0.77 * age - p.z * 8.0));
	float rise = 0.078 * cos(14.2 * q.x - 7.1 * q.y + age * 0.38);
	q.z += rise + 0.031 * age;
	q.x += 0.048 * sin(q.y * 12.2 + age * 0.72 + p.z * 3.6);
	return q;
}

// Compress a narrow incandescent front inside a thicker overturning current.
// Resolved in its own tangent plane, its smallest curls can be much finer
// than the distance between steps in the volume around it.
vec4 flame_front(vec3 p, float distance_to_eye, vec3 offset, float age, float index) {
	vec4 empty = vec4(0.0, 0.0, 0.0, 1.0);
	float depth = abs(p.z);
	float width = 0.035 + depth * 0.195;
	float weight = smoothstep(0.012, 0.47, distance_to_eye / width);
	if (weight <= 0.0) { return empty; }
	vec2 axis = vec2(-0.167, 0.039) * smoothstep(0.69, 1.01, depth);
	axis.y += 0.078 * exp(-165.0 * (depth - 0.51) * (depth - 0.51));
	axis.x -= 0.053 * exp(-399.0 * (depth - 0.83) * (depth - 0.83));
	vec2 v = (p.xy + sign(p.z) * axis) / width;
	float distance_sq = dot(v, v);
	if (distance_sq > 14.0) { return empty; }
	float direction = mod(floor(index), 2.0) < 1.0 ? 1.0 : -1.0;
	float tilt = 2.42 * index + 0.12 * age * direction + 0.47 * sin(index * 6.7);
	v = spin(tilt) * v;
	float crest = 0.77 + 0.17 * sin(index * 2.29 - 0.64 * age);
	vec3 noise_p = vec3(v * vec2(2.35, 2.67), 7.19 * index) + offset;
	noise_p.y -= age * 0.31;
	vec2 curl = vec2(fbm(noise_p), fbm(noise_p + 11.3));
	vec2 d = v + 0.38 * curl;
	d.x += 0.18 * sin(3.7 * v.y + 0.74 * age) + 0.086 * sin(6.51 * v.y - age * 0.39);
	d = overturn(d, vec2(-crest, 0.257), 0.64, 2.19 + 0.57 * sin(age * 1.21 + index));
	d = overturn(d, vec2(-crest - 0.03, -0.496), 0.48, -1.62 + 0.45 * cos(age + index * 2.42));
	d.y += 0.145 * cos(d.x * 5.17 - age * 0.64);
	vec3 q = vec3(d * vec2(1.84, 1.47), 4.91 * index + age * 0.18) + offset;
	vec3 rolling = vec3(fbm(q), fbm(q + 13.41), lattice_noise(q - 6.3));
	vec3 wav = mix(noise_p, q, 0.48) + rolling * 0.43;
	// Heat carried upward curls into the cooler downflow.
	float fold = fbm(wav * 1.87 + vec3(0.0, age * 0.29, 0.0));
	vec3 plume = vec3(wav.xy * vec2(3.7, 1.68), wav.z * 1.72) + 1.65 * fold;
	float fil = fbm(plume * 0.68);
	float lace = fbm(noise_p * 8.97 + 1.28 * fil + 1.71 * fold);
	float dust = fbm(noise_p * 35.0 + 2.24 * lace + 1.07 * fil);
	float edge = -d.x - crest + 0.28 * rolling.y + 0.24 * fold + 0.174 * fil + 0.072 * lace + 0.021 * dust;
	float wall = smoothstep(-0.12, 0.14, edge);
	float breath = max(0.0, 0.46 + rolling.x + 0.72 * fold + 0.94 * fil + 0.51 * lace + 0.34 * dust);
	float rim = exp(-abs(edge) * 12.7);
	float foam = exp(-abs(edge + 0.076 + 0.07 * lace) * 49.0);
	float shock = exp(-abs(edge + 0.009 - 0.021 * dust) * 132.0);
	float lava = exp(-abs(fil + 0.47 * lace + 0.21 * dust) * 11.0);
	float rich = smoothstep(-0.31, 0.74, lace + 0.89 * dust + 0.62 * fold - rolling.y);
	float glints = pow(rich, 4.0) * (0.39 + 1.23 * breath);
	float flame = exp(-abs(edge + 0.24 * fil - 0.11) * 3.82) * (0.04 + breath + lava);
	float salt = exp(-abs(rolling.x + fil * 0.49 + 0.22 * lace + 0.19 * dust) * 15.0);
	vec3 shade = vec3(0.012, 0.0011, 0.0048) + vec3(0.331, 0.013, 0.001) * breath * breath;
	vec3 red = vec3(0.89, 0.051, 0.006) + vec3(1.72, 0.75, 0.042) * glints;
	vec3 light = red * flame * (0.21 + 0.51 * salt + 0.72 * rim);
	light += vec3(2.1, 0.94, 0.23) * (foam + 0.74 * rim * lava + 0.58 * shock) * (0.17 + glints + breath);
	light += vec3(1.79, 1.42, 0.56) * glints * (shock + foam * 0.73 + 0.39 * salt * rim);
	float opacity = min(0.997, wall + 0.19 * rim + 0.21 * foam + 0.14 * flame);
	float cold = (1.0 - smoothstep(0.145, 0.415, depth)) * smoothstep(-0.57, 0.63, v.y + 0.29 * fold);
	light = mix(light, light.bgr * vec3(0.67, 1.24, 1.97), cold);
	weight *= 1.0 - smoothstep(6.0, 13.0, distance_sq);
	weight *= smoothstep(0.168, 0.314, depth);
	return vec4(weight * (shade * wall + light), 1.0 - weight * opacity);
}

// Advection is evaluated in space. A strand is visible through the flame
// until the optical depth of all the hot gas in front of it reaches unity.
vec4 convection(vec3 eye, vec3 ray, vec3 offset, float age, float side, float opening_light) {
	vec4 sum = vec4(0.0, 0.0, 0.0, 1.0);
	const int COUNT = 88;
	float z = side < 0.0 ? -1.21 : 0.149;
	float travel_per_z = 1.0 / ray.z;
	for (int i = 0; i < COUNT; i++) {
		float x = (float(i) + 1.0) / float(COUNT);
		if (side < 0.0) { x = 1.0 - x; }
		float next = side * (0.149 + x * (0.429 + x * 0.632));
		float lower = max(z, eye.z);
		z = next;
		if (lower >= z) { continue; }
		if (sum.a < 0.004) { break; }
		float depth = 0.5 * (lower + z);
		float path = (z - lower) * travel_per_z;
		float t = (depth - eye.z) * travel_per_z;
		vec3 p = eye + ray * t;
		float r = length(p);
		if (r > 1.23) {
			if (depth > 0.0) { break; }
			continue;
		}
		if ((i % 8) == 4 && (i > 8 || side > 0.0)) {
			vec4 crest = flame_front(p, t, offset, age, float(i / 8) + 0.81 * side);
			sum.rgb += sum.a * crest.rgb;
			sum.a *= crest.a;
		}
		float a = abs(depth);
		float width = 0.020 + 0.241 * a;
		vec2 axis = vec2(-0.28, 0.083) * smoothstep(0.612, 0.991, a);
		axis.x += 0.033 * sin(depth * 12.8 + 0.34 * age) * a;
		axis.y += 0.046 * sin(depth * 9.41 - 0.31 * age) * a;
		vec2 uv = (p.xy - axis * (-side)) / width;
		uv = spin(depth * 5.21 + 0.19 * age) * uv;
		float edge = length(uv * vec2(0.84, 1.19));
		vec3 q = boil(p, age) * vec3(9.7, 10.3, 7.3) + offset;
		vec3 fold = vec3(lattice_noise(q), lattice_noise(q + 8.24), lattice_noise(q - 12.3));
		vec3 current = q + fold * 0.96;
		float plume = lattice_noise(current * 1.91) + 0.49 * lattice_noise(current * 4.02);
		float upper = smoothstep(0.74, 1.0, a);
		float photosphere = r - 0.972 + 0.09 * plume + 0.039 * fold.z;
		float skin = exp(-abs(photosphere) * 21.0);
		if (side < 0.0) {
			skin *= smoothstep(0.37, 0.89, edge + plume * 0.31);
		} else {
			skin *= 0.046;
		}
		float heat = smoothstep(1.16, 1.30, 2.32 - r);
		if (heat <= 0.0) { continue; }
		float billow = edge - 1.29 + 1.51 * plume + 1.15 * fold.y + 0.27 * sin(5.1 * uv.x + 7.7 * depth);
		billow += skin * 1.08 - opening_light * 0.41;
		float falloff = heat * path / width;
		float haze = max(0.0, 0.48 + plume + fold.x) * 0.014;
		sum.rgb += sum.a * falloff * vec3(0.78, 0.045, 0.014) * haze;
		if (billow < -0.56 && skin < 0.009) { continue; }
		float lace = lattice_noise(current * 6.9 + 1.42 * plume) + 0.52 * lattice_noise(current * 13.1 + 1.71 * plume);
		float grain = lattice_noise(current * 25.1 + lace + plume);
		float d = billow + 0.47 * lace + 0.18 * grain;
		float opacity = smoothstep(-0.28, 0.46, d);
		float cooling = smoothstep(0.015, 0.97, d + 0.33 * fold.z);
		float rim = exp(-abs(d) * 4.6);
		float film = exp(-abs(d - 0.034) * 21.0);
		float fire = max(0.0, 0.57 + 1.12 * plume + 1.07 * lace + 0.68 * grain);
		float eddies = exp(-abs(lace + 0.91 * grain + 0.54 * plume - 0.12) * 10.0);
		float vein = max(0.0, 0.47 + 0.94 * fold.z - 0.56 * plume + lace + grain * 0.37);
		float flux = 0.95 + 0.53 * echo(r * 1.7) + 0.21 * activity + flare * 0.42;
		float alpha = exp(-falloff * (opacity * 7.7 + 0.31 * rim + 1.2 * skin));
		float yellow = smoothstep(0.12, 1.31, fire + 0.41 * vein);
		vec3 coals = vec3(0.019, 0.0014, 0.006) + vec3(0.22, 0.005, 0.001) * fire * fire;
		vec3 hot = mix(vec3(1.0, 0.015, 0.002), vec3(2.25, 0.57, 0.08), yellow * yellow);
		vec3 molten = hot * (0.47 + 1.68 * vein) * (1.0 + eddies * 1.39);
		vec3 surface = mix(molten, coals, 0.92 * cooling);
		float incandescent = (rim * 0.67 + 0.65 * film) * flux;
		vec3 light = molten * incandescent * (0.17 + 0.88 * fire);
		light += mix(vec3(1.62, 0.13, 0.003), vec3(2.76, 1.78, 0.43), yellow) * skin * (1.1 + 2.6 * fire);
		float cold = (1.0 - smoothstep(0.149, 0.38, a)) * smoothstep(0.02, 0.69, 0.44 - fold.x + 0.71 * lace);
		vec3 violet = vec3(0.039, 0.071, 0.53) * vein + vec3(0.14, 0.55, 1.19) * eddies;
		light = mix(light, violet * (rim + film) * 1.41, cold);
		sum.rgb += sum.a * (surface * (1.0 - alpha) * (0.10 + upper * 0.20) + light * falloff * (0.18 + 0.86 * upper));
		sum.a *= alpha;
	}
	return sum;
}

// The front and rear volumes meet the hot centre at fixed planes. Radiance
// is accumulated front-to-back, so a near roll obscures all deeper layers.
vec3 stellar_plunge(vec3 eye, vec3 ray, vec3 offset, float spot_light) {
	float age = phase * loop_seconds - 17.0;
	vec4 gas = vec4(0.0, 0.0, 0.0, 1.0);
	if (eye.z < -0.149) {
		gas = convection(eye, ray, offset, age, -1.0, spot_light);
	}
	if (eye.z < 0.149 && gas.a > 0.004) {
		vec4 centre = fusion_field(eye, ray, offset, age, spot_light);
		gas.rgb += gas.a * centre.rgb;
		gas.a *= centre.a;
	}
	// The spreading shock hides the far convection until it breaks open.
	// Avoid an entire hemisphere of density lookups while it is occluded.
	if (eye.z > 0.016 && gas.a > 0.004) {
		vec4 back = convection(eye, ray, offset, age, 1.0, spot_light);
		back.rgb *= smoothstep(0.016, 0.36, eye.z);
		gas.rgb += gas.a * back.rgb;
		gas.a *= mix(1.0, back.a, smoothstep(0.016, 0.36, eye.z));
	}
	if (core_time > 0.0) {
		gas.rgb = breakout(eye, ray, offset, gas.rgb);
		float cool = smoothstep(0.096, 0.395, eye.z);
		float energy = gas.r + 0.47 * gas.b;
		vec3 ionised = vec3(0.017, 0.167, 0.51) * energy + vec3(0.037, 0.54, 0.64) * gas.g;
		ionised += vec3(0.42, 0.37, 0.31) * max(0.0, gas.g - 0.94);
		gas.rgb = mix(gas.rgb, ionised, cool);
	}
	float shock = exp(-length(eye) * 1402.0);
	vec3 afterglow = vec3(0.003, 0.014, 0.031);
	return gas.rgb + gas.a * afterglow + vec3(1.71, 2.12, 2.42) * shock;
}

// Intersect an oblique, magnetically cooled patch of the photosphere.
// In the penumbra the hot strands run radially into the rising columns.
// Only rays through the break see the interior before the actual crossing.
vec3 sunspot(vec3 eye, vec3 ray, vec3 offset, vec3 outside, vec3 inside) {
	float t = sphere_distance(eye, ray, 1.0);
	if (t > 5.0) { return outside; }
	vec3 p = eye + t * ray;
	vec3 pole = normalize(vec3(-0.278, 0.083, -0.957));
	vec3 u = normalize(cross(pole, vec3(0.0, 1.0, 0.0)));
	vec2 v = vec2(dot(p, u), dot(p, cross(u, pole))) / 0.112;
	float r = length(v);
	float altitude = length(eye) - 1.0;
	float crossing = 1.0 - smoothstep(0.003, 0.061, altitude);
	if (r > 3.4) { return mix(outside, inside, crossing); }
	float age = phase * loop_seconds - 17.0;
	vec3 q = vec3(v * 2.44, age * 0.35) + offset;
	vec2 flow = vec2(fbm(q), fbm(q + 4.79));
	vec2 d = spin(0.21 * r + age * 0.22 + flow.y * 0.077) * (v + flow * 0.159);
	vec2 axis = d / max(length(d), 0.001);
	float ropes = fbm(vec3(axis * 10.4, 1.36 * r + 0.84 * age) + offset);
	float cells = fbm(q * 5.48 + 1.17 * ropes);
	float flame = fbm(vec3(axis * 27.1, 1.74 * r + 2.1 * age) + offset + 0.74 * ropes + 0.42 * cells);
	float dust = fbm(q * 23.0 + flame + cells);
	float edge = r - 0.84 + 0.62 * flow.x + 0.34 * ropes + 0.113 * flame + 0.073 * cells;
	float throat = 1.0 - smoothstep(-0.17, 0.061, edge);
	float umbra = 1.0 - smoothstep(0.18, 1.41, edge);
	float rim = exp(-abs(edge + 0.081) * 11.63);
	float fine = exp(-abs(cells + 0.74 * dust + 0.31 * ropes) * 11.7);
	float heat = max(0.0, 0.53 + ropes * 0.79 + flame * 0.86 + cells * 0.74 + dust * 0.62 + flow.x * 0.27);
	vec3 gas = vec3(0.083, 0.002, 0.003) + vec3(2.1, 0.12, 0.002) * heat * heat;
	gas += vec3(2.46, 1.03, 0.24) * (heat * heat * heat + fine * heat * 0.5);
	vec3 hot = mix(outside, gas, umbra);
	hot = mix(hot, inside, throat);
	hot += vec3(1.93, 0.71, 0.104) * rim * (0.17 + heat + fine);
	float reveal = 1.0 - smoothstep(0.31, 0.647, altitude);
	return mix(mix(outside, hot, reveal), inside, crossing);
}
