shader_type spatial;
render_mode unshaded, cull_back, blend_mix, depth_draw_never, shadows_disabled;

uniform sampler3D vapor : repeat_enable, filter_linear;
uniform vec4 state; // phase, seconds, atmospheric exposure, wind offset
uniform float side;

varying float thickness;
varying vec3 local;
varying vec3 eye;
varying vec3 to_sun;

void vertex() {
	thickness = 0.082 * mix(0.037, 1.0, state.z * state.z);
	VERTEX *= 1.0 + thickness;
	local = VERTEX;
	mat3 spin = mat3(MODEL_MATRIX);
	eye = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * spin / dot(spin[0], spin[0]);
	to_sun = -MODEL_MATRIX[3].xyz * spin / dot(spin[0], spin[0]);
}

// The camera and the sun sample the same three-dimensional density field.
// Wind shears the smaller eddies along the upper surface of each bank.
float volume(vec3 p) {
	return textureLod(vapor, p, 0.0).r;
}

float billow(vec3 p) {
	vec3 q = p * 1.45 + vec3(state.w - 0.0083 * state.y, state.w * 0.79, 0.12);
	float roll = volume(q);
	float tower = volume(2.28 * q + 0.16 * roll);
	return 0.71 * roll + 0.55 * tower - 0.068;
}

float cloud(vec3 p, float h) {
	vec3 q = p * 9.16 + vec3(state.w - 0.062 * state.y, 0.89, -0.43);
	float ridge = 1.0 - abs(2.0 * volume(q) - 1.0);
	float foam = volume(q * 2.86 + ridge * 0.18);
	float billows = billow(p) + 0.29 * (ridge - 0.82) + 0.21 * (foam - 0.58);
	float a = smoothstep(-0.081, 0.19, billows - h);
	return a * (1.0 - smoothstep(0.74, 0.994, h));
}

float shade(vec3 p) {
	float h = (length(p) - 1.0) / thickness;
	return smoothstep(-0.126, 0.26, billow(p) - h);
}

// A pair of imagined, widely separated intracloud discharges. Light
// travels through the intervening vapour before it reaches the observer.
float channel(vec2 uv, bool early) {
	if (early) {
		uv = mat2(vec2(0.84, 0.54), vec2(0.54, -0.84)) * uv;
	}
	float x = uv.x;
	float seed = state.w + (early ? 0.47 : 0.0);
	float x1 = 0.022 * (volume(vec3(x * 8.41, seed, 0.4)) - 0.5);
	x1 += 0.009 * (volume(vec3(x * 38.6, 0.27, 0.77 + seed)) - 0.5);
	x1 += 0.003 * (volume(vec3(x * 118.0, 0.45 + seed, 0.3)) - 0.5);
	float gap = abs(uv.y - x1 - 0.22 * x);
	float fork = abs(uv.y - x1 + 0.57 * x) + max(0.0, -x);
	float fork2 = abs(uv.y + 0.64 * x1 + 0.49 * x + 0.025) + max(0.0, x + 0.034);
	float d = min(gap, 1.57 * min(fork, fork2));
	return (1.0 - smoothstep(0.016, 0.114, abs(x))) * (exp(-d * 931.0) + 0.16 * exp(-d * 112.0));
}

void fragment() {
	vec3 ray = normalize(local - eye);
	vec3 star = normalize(to_sun - eye);
	float approach = -dot(eye, ray);
	vec3 tangent = eye + ray * approach;
	float r2 = dot(tangent, tangent);
	float top = 1.0 + thickness;
	float half_chord = sqrt(max(0.0, top * top - r2));
	float start = max(0.0, approach - half_chord);
	float path = half_chord + min(half_chord, 0.174);
	float width = min(path / 84.0, 0.0081);
	float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	float through = 1.0;
	vec3 radiance = vec3(0.0);
	float forward = pow(max(0.0, dot(star, ray)), 6.0);
	bool early = state.x < 0.39;
	float seconds = (state.x - (early ? 0.346 : 0.438)) * 18.0;
	float surge = exp(-seconds * seconds * 53.0) + 0.26 * exp(-abs(seconds - 0.23) * 6.4);
	float angle = early ? 2.003 : 1.932;
	float lateral = early ? 0.163 * side + state.w * 0.078 : -0.037 * side + state.w * 0.029;
	vec3 source = vec3(cos(angle), 0.0, sin(angle)) * sqrt(1.049 * 1.049 - lateral * lateral);
	source.y = lateral;
	// Intersect the discharge altitude once. Sampling the fine forks
	// separately in every slice would produce multiple parallel images.
	float thread = 0.0;
	float layer = 1.054;
	if (surge > 0.002 && r2 < layer * layer) {
		vec3 offset = tangent - ray * sqrt(layer * layer - r2) - source;
		vec2 uv = vec2(offset.y, dot(offset.xz, vec2(sin(angle), -cos(angle))));
		thread = channel(uv, early) * smoothstep(0.0, 0.009, layer * layer - r2);
	}
	for (int i = 0; i < 84; i++) {
		float dist = start + (float(i) + 0.46 + jitter * 0.08) * width;
		vec3 p = eye + dist * ray;
		float altitude = (length(p) - 1.0) / thickness;
		if (altitude < -0.11) {
			break;
		}
		float density = cloud(p, altitude);
		if (density < 0.013) {
			continue;
		}
		// Compare two samples along the solar ray with the height of the
		// local cloud. Thick banks shade the following bank at sunrise.
		vec3 direction = normalize(to_sun - p);
		float occlusion = shade(p + direction * 0.014) + 0.91 * shade(p + direction * 0.054);
		float day = smoothstep(-0.56, 0.13, dot(p, direction));
		float direct = exp(-1.97 * occlusion) * (0.24 + altitude * 1.13);
		float silver = smoothstep(0.1, 0.94, altitude) * (1.0 - density);
		vec3 ambient = mix(vec3(0.089, 0.049, 0.117), vec3(0.64, 0.25, 0.092), day);
		vec3 dye = mix(vec3(1.0, 0.25, 0.041), vec3(1.0, 0.83, 0.51), day);
		vec3 light = ambient * (0.28 + 0.86 * altitude);
		light += dye * (direct * (0.47 + 1.22 * day) + 0.34 * silver) * (1.0 + 0.66 * forward);
		float haze = smoothstep(0.05, 0.67, dist) * (0.21 + 0.54 * forward);
		light = mix(light, vec3(1.0, 0.39, 0.12) * (0.24 + 0.96 * day), haze);
		if (surge > 0.002) {
			vec3 offset = p - source;
			float d2 = dot(offset, offset);
			float bloom = exp(-d2 * (early ? 157.0 : 332.0));
			float spill = 0.35 + 0.65 * volume(16.0 * p);
			vec3 plasma = vec3(0.28, 0.28, 0.92) * bloom * spill;
			plasma += vec3(0.94, 0.91, 1.0) * 1.58 * thread * exp(-d2 * 39.0);
			light += plasma * surge * (1.18 + altitude);
		}
		float opacity = 1.0 - exp(-density * width * 7.97 / thickness);
		radiance += light * (opacity * through);
		through *= 1.0 - opacity;
		if (through < 0.012) {
			break;
		}
	}
	float air = exp(-max(0.0, sqrt(r2) - 1.0 - thickness * 0.55) * 72.0);
	air *= smoothstep(0.0, 0.31, path) * (0.32 + 0.60 * forward);
	radiance += vec3(1.0, 0.44, 0.15) * (through * air);
	float cover = 1.0 - through * (1.0 - air);
	vec3 color = radiance / max(0.001, cover);
	vec3 high = max(color - 0.59, vec3(0.0));
	ALBEDO = min(color, vec3(0.59)) + 0.41 * (1.0 - exp(-high / 0.41));
	ALPHA = cover * smoothstep(0.0, 0.51, state.z);
}
