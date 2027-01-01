// Per-plane motion samples, packed event lanes and their light envelopes.
// The clock and event ids come from TimeLayers. No history textures.
uniform vec4 states[16];
uniform vec4 tracks[48];
uniform vec2 layers[16];

struct SignalLight {
	vec2 refract_uv;
	vec3 color;
	float frost;
	float split;
};

float fissure(vec2 v, float span, float px, float seed) {
	float t = v.x;
	float jitter = abs(fract(t * 7.0 + seed) - 0.5) - abs(fract(seed) - 0.5);
	jitter += 0.38 * (abs(fract(t * 18.0) - 0.5) - 0.5);
	float cut = v.y - jitter * 0.056;
	float split = abs(cut - (t - 0.153) * 0.54);
	float branch = line(split * px, 0.38) * smoothstep(0.15, 0.17, t) * (1.0 - smoothstep(0.23, 0.33, t));
	return (line(cut * px, 0.51) + 0.33 * exp2(-80.0 * abs(cut)) + branch) * step(0.0, t) * (1.0 - smoothstep(0.0, span, t));
}

SignalLight signal_light(Pane face, vec3 tint) {
	SignalLight result = SignalLight(vec2(0.0), vec3(0.0), 0.0, 0.0);
	vec2 p = face.pos;
	float px = max(face.size, 2.0);
	float rim = max(abs(p.x), abs(p.y));
	for (int n = 0; n < 3; n++) {
		vec4 ray = tracks[face.slot * 3 + n];
		if (ray.x == 0.0) {
			break;
		}
		int id = int(abs(ray.x));
		float gain = ray.w;
		float t = ray.x < 0.0 ? 1.0 - ray.y : ray.y;
		vec2 dir = vec2(cos(ray.z), sin(ray.z));
		vec2 cross_dir = vec2(-dir.y, dir.x);
		vec2 axis = vec2(dot(p, dir), dot(p, cross_dir));
		vec2 origin = 0.92 * dir / max(abs(dir.x), abs(dir.y));
		vec3 hue = mix(tint, aqua.rgb, 0.72);
		float light = 0.0;
		if (id == 1) {
			// Read: a moving line of focused light with a broad trailing scan.
			float scan = p.y + (0.09 + 0.27 * dir.x) * p.x - mix(-1.25, 1.25, t);
			light = line(scan * px, 0.8) + 0.43 * exp2(-16.0 * abs(scan));
			light += 0.4 * line((scan + 0.048) * px, 0.36);
			light += 0.16 * smoothstep(-0.56, -0.04, scan) * (1.0 - smoothstep(-0.04, 0.0, scan));
			result.refract_uv += vec2(0.0, 0.011 * gain * exp2(-13.0 * abs(scan)));
		} else if (id == 2) {
			// Search: three probes open into a fan, then meet again.
			float fan = 0.03 + 0.56 * sin(PI * t);
			float d = abs(axis.y + (0.55 - t) * axis.x);
			float path = min(d, abs(d - fan * abs(axis.x - 0.76)));
			light = (line(path * px, 0.62) + 0.32 * exp2(-40.0 * path)) * (0.37 + 0.63 * smoothstep(0.0, 0.38, 1.0 - axis.x));
			light += exp2(-30.0 * length(vec2(axis.x - 0.76, d)));
			float probes = exp2(-sq(32.0 * (axis.x - 0.78 + 1.94 * t)) - sq(path * 18.0));
			light += probes * 1.4 + 0.08 * (1.0 - smoothstep(0.0, 0.20, path));
			hue = mix(indigo.rgb, aqua.rgb, 0.42);
		} else if (id == 3) {
			// Write: a new frosted rim crystallizes, then clears to glass.
			float wall = rim - mix(0.53, 0.965, smoothstep(0.02, 0.88, t));
			float fill = smoothstep(-0.16, 0.0, wall) * (1.0 - smoothstep(0.0, 0.05, wall));
			vec2 lattice = abs(fract(13.0 * (vec2(1.0, -1.0) * axis.x + 0.54 * axis.y)) - 0.5);
			float crystal = min(lattice.x, lattice.y);
			result.frost = max(result.frost, gain * fill);
			light = line(wall * px, 0.94) + fill * (0.26 + 0.46 * exp2(-crystal * 19.0));
			hue = mix(amber.rgb, aqua.rgb, 0.23);
		} else if (id == 4) {
			// Edit: split the reflected desktop along a seam and slide it back.
			float seam = axis.y + 0.20 * sin(PI * axis.x) + 0.18 - 0.42 * t;
			float shift = sin(PI * t) * gain;
			result.refract_uv += sign(seam) * dir * 0.051 * shift;
			float edge = abs(seam) - shift * 0.043;
			result.split = max(result.split, gain * (1.0 - smoothstep(-0.83, 0.83, edge * px)));
			light = line(edge * px, 0.81) + 0.54 * exp2(-abs(edge) * 31.0);
			light += 0.35 * line((edge - shift * 0.021) * px, 0.51);
			hue = mix(amber.rgb, indigo.rgb, smoothstep(-0.05, 0.05, seam));
		} else if (id == 5) {
			// Execute: a compression front drives the image and the bevel.
			float front = length(p) - (1.56 - 1.32 * t);
			float field = exp2(-abs(front) * 13.0);
			light = 0.52 * field + line(front * px, 1.17) + 0.48 * line((front - 0.072) * px, 0.62);
			result.refract_uv += p * 0.045 * field * gain;
			hue = mix(aqua.rgb, amber.rgb, 0.6);
		} else if (id == 7) {
			// A failure starts at one impact point. The three cracks stay
			// attached to that pane until it closes over them.
			vec2 hit = origin - p;
			vec2 v = vec2(dot(hit, dir), dot(hit, cross_dir));
			float span = 0.56 * smoothstep(0.0, 0.23, t) * (1.0 - smoothstep(0.55, 1.0, t));
			span = max(span, 0.001);
			light = fissure(v, span, px, 0.0);
			light += fissure(vec2(v.y, v.x - 0.36 * v.y), span, px, 0.28);
			light += fissure(vec2(-v.y, v.x + 0.23 * v.y), span, px, 0.68);
			float hot = exp2(-length(hit) * 7.5);
			light += 0.92 * hot + 0.26 * exp2(-abs(1.0 - rim) * 11.0);
			result.refract_uv += cross_dir * sign(v.y) * 0.063 * gain * hot;
			hue = fault_color.rgb;
		} else if (id == 9) {
			// The same pair of specular fronts crosses each successive pane.
			// Only the historical clock changes between copies.
			float sweep = axis.x + 0.16 * axis.y * axis.y - mix(-1.37, 1.41, t);
			float flash = exp2(-sq(sweep * 6.2));
			float twin = sweep + 0.094;
			light = 0.81 * line(sweep * px, 0.84) + 0.47 * flash;
			light += 0.49 * line(twin * px, 0.51) + 0.23 * exp2(-sq(3.4 * twin));
			result.refract_uv += 0.029 * dir * gain * flash;
			hue = mix(aqua.rgb, amber.rgb, smoothstep(-0.092, 0.03, sweep));
		} else {
			float a = atan(p.y, p.x + 0.0001) - ray.z - t * 3.6;
			float sweep = exp2(-44.0 * (1.0 - cos(a)));
			light = (0.09 + 0.9 * sweep) * exp2(-16.0 * abs(rim - 0.935));
			if (id == 8) {
				light *= 0.53 * pow(max(0.0, cos(a * 66.0)), 3.0);
			}
		}
		if (ray.x < 0.0) {
			hue = mix(hue, aqua.rgb, 0.59);
			light *= 0.69;
		}
		vec3 beam = night ? mix(hue, vec3(1.0), 0.26 * min(light, 1.0)) : hue - vec3(0.98);
		result.color += beam * (light * gain * (night ? 0.84 : 0.60));
	}
	return result;
}

// A specular point travels along the actual rim of each mirror. Its angle
// is evaluated on the same delayed clock as the action inside the glass.
vec3 running_light(Pane face) {
	vec2 local = normalize(face.pos + vec2(0.00001));
	vec3 total = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		vec4 event = tracks[face.slot * 3 + i];
		if (event.x == 0.0) {
			break;
		}
		float a = event.z + sign(event.x) * event.y * 5.64;
		float d = 1.0 - dot(local, vec2(cos(a), sin(a)));
		float peak = 0.54 * exp2(-32.0 * d) + exp2(-388.0 * d);
		float id = abs(event.x);
		vec3 hue = id == 7.0 ? fault_color.rgb : (id == 3.0 || id == 5.0 ? amber.rgb : aqua.rgb);
		total += (night ? mix(hue, vec3(1.0), 0.71) : hue - vec3(0.97)) * (peak * event.w * (id == 8.0 ? 0.44 : 1.0));
	}
	return total;
}
