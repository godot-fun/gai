// A sphere centred on the axle expands past the camera. At tangency,
// the sine of the angle of a viewing ray equals radius / eye distance.
// The visible arc therefore accelerates out of the frame, even in portrait.
uniform vec2 optics;
uniform vec4 wavefront; // radius, strength, polarity, dolly
uniform sampler2D vapour : filter_linear, repeat_enable;

float swirl(vec2 p) {
	return textureLod(vapour, (p + 0.5) / 256.0, 0.0).r;
}

float crest(float d, float scale) {
	float u = d * scale;
	return exp(-u * u);
}

vec2 cross_front(vec2 ray, float pixel, out vec3 light, out float compression, out float dispersion) {
	light = vec3(0.0);
	compression = 0.0;
	dispersion = 0.0;
	float t = wavefront.x;
	if (t <= 0.082 || t >= 1.69) { return vec2(0.0); }
	float r = length(ray);
	vec2 radial = ray / max(0.0001, r);
	vec2 tangent = vec2(-radial.y, radial.x);
	float f = optics.x - optics.y * wavefront.w;
	float inv = inversesqrt(r * r + f * f);
	float q = r * inv;
	float d = q - t;
	float w = smoothstep(0.082, 0.38, t) * wavefront.y;
	float spin = wavefront.z;
	float a = atan(ray.y, ray.x + 0.00001);
	float lobe = sin(a * 9.0 + spin * (0.69 - t));
	float grain = swirl(12.4 * radial + 5.63 * d + spin * vec2(-1.48, 2.51) * t);
	float eddy = swirl(32.1 * radial + vec2(28.4, -31.8) * d + grain * 3.92);
	float fibre = swirl(117.0 * radial + d * 33.11 + 3.74 * eddy);
	float curl = 0.021 * (grain - 0.49) + 0.012 * (eddy - 0.5) + 0.004 * lobe;
	float u = d + curl;
	// Two refractive gradients with opposing signs. The second returns
	// the magnified image through its original size as the shell passes.
	float bow = crest(u - 0.002, 14.7);
	float wake = crest(u + 0.089, 15.4);
	float dent = crest(d + 0.027, 7.1);
	float push = 0.114 * bow - 0.041 * wake + 0.026 * dent;
	float wind = (bow - 0.66 * wake) * (0.018 + 0.017 * (eddy - 0.5));
	vec2 warp = (ray * -push + tangent * r * wind * spin);
	float lift = 0.33 + 0.67 * smoothstep(0.011, 0.181, r);
	dispersion = w * lift * (0.0078 * bow + 0.0031 * wake + 0.0055 * crest(u, 49.0));
	compression = w * (0.34 * wake + 0.22 * crest(d - 0.056, 16.1));
	if (abs(d) < 0.256) {
		// The dense rim drops bright filaments into its low-pressure wake.
		float fold = u + (fibre - 0.5) * 0.009;
		float film = pixel * f * f * inv * inv * inv;
		float edge = crest(fold, 1.0 / max(0.0029, film));
		float line = crest(fold + 0.012 + 0.014 * grain, 367.0);
		float fire = exp(-abs(fold) * 52.1);
		float air = 0.51 * exp(-abs(u) * 17.0) + 0.31 * exp(-abs(u - 0.042 * fibre) * 49.0);
		float stream = pow(clamp(0.11 + 0.46 * eddy + 0.61 * fibre, 0.0, 1.0), 4.0);
		float veins = stream * (1.24 * bow + 0.61 * crest(d + 0.048, 8.18));
		float color_mix = smoothstep(-0.67, 0.67, spin * sin(a * 2.0 - spin * 0.67) + 1.43 * (grain - 0.5));
		vec3 firelight = vec3(1.0, 0.314, 0.024);
		vec3 frost = vec3(0.029, 0.719, 1.0);
		vec3 hue = mix(firelight, frost, color_mix);
		vec3 hot = mix(vec3(1.0, 0.815, 0.413), vec3(0.52, 1.0, 1.0), color_mix);
		vec3 radiance = hue * (0.97 * air + 0.98 * fire + 0.736 * veins);
		radiance += hot * (0.45 * fire + 0.83 * line + 0.29 * veins);
		radiance += vec3(1.0, 0.997, 0.94) * (1.49 * edge + 0.45 * fire * fibre);
		light += (vec3(1.0) - exp(-radiance)) * w * lift;
	}
	// The tangent has gone past the rim. For one beat we are inside
	// the shell: a broad annular reflection sweeps off the lens coating.
	float sheet = t - 0.934 - 0.066 * q;
	float skim = crest(sheet, 10.1) * q * q;
	float ring = crest(sheet - 0.051 - 0.041 * q, 23.0);
	float haze = (skim + 0.37 * ring * q) * (0.62 + 0.76 * grain);
	light += mix(vec3(1.0, 0.65, 0.18), vec3(0.17, 0.91, 1.0), 0.5 + spin * 0.5 * sin(a * 2.0)) * haze * w * 0.74;
	dispersion += 0.011 * skim * w;
	float recoil = 0.093 * skim - 0.033 * ring;
	warp += (-ray * recoil + tangent * spin * 0.016 * q * ring);
	return w * warp;
}
