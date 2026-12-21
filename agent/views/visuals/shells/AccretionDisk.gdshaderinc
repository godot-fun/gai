// Differential rotation stretches equatorial turbulence into streams.
// Hand off between two co-moving maps before the shear undersamples a
// filament. Using a unit direction keeps the texture continuous at ±π.
vec3 disk_parcel(vec2 azimuth, float r, float seconds, float height, float pixel, vec3 offset) {
	float omega = 4.85 / (r * sqrt(r));
	float spiral = 2.65 * log(r);
	float clock = seconds * 0.136;
	float turn = fract(clock) - 0.5;
	float other = fract(clock + 0.5) - 0.5;
	float blend = smoothstep(0.0, 0.5, abs(turn));
	vec2 flow = spin(azimuth, spiral - turn * (omega / 0.136));
	vec2 second = spin(azimuth, spiral - other * (omega / 0.136));
	float z = log(r) * 15.6 + 0.36 * seconds;
	vec3 q = vec3(flow * 3.92, z) + offset;
	vec3 s = vec3(second * 3.92, z) + offset + 8.15;
	q += vec3(2.34, -1.11, 0.36) * height;
	s += vec3(2.34, -1.11, 0.36) * height;
	float a = mix(cloud_sample(q), cloud_sample(s), blend) - 0.5;
	float footprint = pixel * 13.1;
	a *= 1.0 - smoothstep(0.33, 1.79, footprint);
	float b = mix(cloud_sample(q.zxy * 2.29 + 1.23 * a), cloud_sample(s.zxy * 2.29 + 1.23 * a), blend) - 0.5;
	b *= 1.0 - smoothstep(0.16, 0.84, footprint);
	float c = mix(cloud_sample(q.yzx * 5.41 + 1.43 * b + a), cloud_sample(s.yzx * 5.41 + 1.43 * b + a), blend) - 0.5;
	c *= 1.0 - smoothstep(0.063, 0.34, footprint);
	float d = mix(cloud_sample(q * 12.91 + 1.52 * c + 1.19 * b), cloud_sample(s * 12.91 + 1.52 * c + 1.19 * b), blend) - 0.5;
	d *= 1.0 - smoothstep(0.022, 0.126, footprint);
	float e = mix(cloud_sample(q.zxy * 31.17 + 2.11 * d + 1.48 * c), cloud_sample(s.zxy * 31.17 + 2.11 * d + 1.48 * c), blend) - 0.5;
	e *= 1.0 - smoothstep(0.009, 0.049, footprint);
	float f = a + 0.65 * b + 0.37 * c + 0.22 * d + 0.081 * e;
	float vein = bell((f - 0.13 - 0.16 * c) * 17.5) + 0.56 * bell((b + c * 0.49 + d * 0.27 - 0.16) * 32.6);
	float stream = 0.5 + 0.5 * sin(2.91 * z + 5.1 * f + 2.13 * a + 0.86 * c) * (1.0 - smoothstep(0.17, 0.83, footprint));
	vein = mix(vein, 0.13, smoothstep(0.036, 0.33, footprint));
	float grain = smoothstep(-0.46, 0.53, f + 0.36 * d);
	float fire = smoothstep(0.12, 0.58, f + 0.38 * e + 0.41 * c);
	float gaps = smoothstep(-0.46, 0.31, f - 0.54 * c + 0.11 * e);
	vec3 local = vec3(0.14 + 0.71 * grain + 0.41 * stream * stream + 0.36 * vein, fire * (1.13 + vein + 0.48 * d), gaps);
	return mix(local, vec3(0.70, 0.126, 0.7), smoothstep(0.19, 0.94, footprint));
}

// Redshift and orbital Doppler shift at each geodesic intersection.
// The innermost stable circular orbit is at three Schwarzschild radii.
float spectral_shift(float r, float angular_momentum) {
	float gravitational = sqrt(max(0.0, (1.0 - 1.5 / r) / (1.0 - 1.0 / horizon_path.y)));
	return gravitational / max(0.34, 1.0 + angular_momentum * inversesqrt(2.0 * r * r * r));
}

vec3 disk_color(float heat) {
	vec3 red = mix(vec3(0.69, 0.044, 0.011), vec3(1.29, 0.21, 0.032), smoothstep(0.0, 0.49, heat));
	vec3 gold = mix(red, vec3(1.46, 0.61, 0.14), smoothstep(0.39, 0.93, heat));
	vec3 white = mix(gold, vec3(1.48, 1.18, 0.85), smoothstep(0.89, 1.37, heat));
	return mix(white, vec3(0.51, 0.99, 1.64), smoothstep(1.18, 1.71, heat));
}

vec4 disk_layer(LightRay path, float angle, float height, float momentum, float order, vec3 offset) {
	if (angle < 0.0 || angle >= path.sweep) {
		return vec4(0.0);
	}
	float r = orbit_radius(path, angle);
	float pixel = min(1.0, fwidth(r) / max(r, 1.0));
	if (r <= 2.45 || r > 28.0) {
		return vec4(0.0);
	}
	vec2 azimuth = normalize(path.radial.xz * cos(angle) + path.tangent.xz * sin(angle));
	float seconds = horizon_path.x - 0.042 * angle - 0.006 * r;
	vec3 parcel = disk_parcel(azimuth, r, seconds, height, pixel, offset);
	float inner = smoothstep(2.48, 3.18, r + 0.14 * (parcel.x - 0.66));
	float body = 1.0 - smoothstep(4.25, 8.33, r);
	float outer = 1.0 - smoothstep(5.0, 28.0, r);
	float fade = inner * (body * 0.87 + outer * 0.074);
	float shift = spectral_shift(r, momentum);
	float thermal = pow(4.24 / r, 0.72) * smoothstep(2.13, 3.92, r);
	float beam = mix(0.24, 1.0, clamp(shift * shift * 0.74, 0.0, 1.0)) * (0.54 + 0.68 * shift);
	float heat = (0.09 + 0.81 * thermal + 0.31 * parcel.y + 0.15 * parcel.x) * shift;
	vec3 tint = disk_color(heat);
	float wrinkle = 0.36 + 0.73 * parcel.z;
	float energy = (0.053 + 1.41 * thermal) * beam;
	float edge = bell((r - 3.03 - 0.05 * parcel.x) * 12.4) + 0.37 * bell((r - 3.33) * 19.2);
	float volume = exp(-height * height * 2.13);
	float density = fade * volume * (0.11 + 1.16 * wrinkle);
	float opacity = 1.0 - exp(-density * (1.17 + 0.49 * order));
	float emission = (parcel.x * parcel.x * wrinkle + 0.81 * parcel.y + 0.11) * energy;
	vec3 light = tint * emission + vec3(2.21, 1.25, 0.49) * edge * (0.62 + parcel.y) * beam;
	light *= 1.0 + 0.59 * order;
	return vec4(light * opacity, opacity);
}

// A finite stack of shallow cones represents the two photospheres
// and midplane. Every additional half-orbit crosses the disk again,
// showing the back of the disk above the shadow and its underside below.
vec4 accretion_disk(LightRay path, vec3 offset, out float foreground) {
	foreground = 1.0;
	float amplitude = length(vec2(path.radial.y, path.tangent.y));
	float node = atan(path.radial.y, -path.tangent.y);
	float momentum = path.impact * (path.radial.x * path.tangent.z - path.radial.z * path.tangent.x);
	float clear = 1.0;
	vec3 light = vec3(0.0);
	for (int orbit = 0; orbit < 3; orbit++) {
		float order = float(orbit);
		float middle = node + order * PI;
		if (middle > path.sweep + 0.95 || clear < 0.008) {
			break;
		}
		for (int layer = 0; layer < 5; layer++) {
			float altitude = (2.0 - float(layer)) * 0.5;
			float angle = middle - asin(clamp(altitude * 0.031 / max(amplitude, 0.001), -0.99, 0.99));
			float height = orbit == 1 ? -altitude : altitude;
			vec4 slab = disk_layer(path, angle, height, momentum, order, offset);
			light += slab.rgb * clear;
			clear *= 1.0 - slab.a;
		}
		if (orbit == 0) {
			foreground = clear;
		}
	}
	return vec4(light, clear);
}
