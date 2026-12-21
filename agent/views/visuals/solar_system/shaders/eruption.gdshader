shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform vec4 state; // phase, seconds, intensity, twist
uniform float drift;
varying vec4 strand;
varying float ejected;

// Two feet remain rooted on the rotating sphere. The outer arcade opens
// first, the smaller loops below it fill after the impulse and drain back.
vec3 flux_rope(float u, vec4 key, float high, float pulse) {
	float a = PI * u;
	float s = sin(a);
	float c = cos(a);
	float twist = TAU * (key.w + u * (1.09 + 0.41 * state.w)) + state.y * 0.68;
	float wing = mix(0.11, 0.235, high) + (key.y - 0.5) * 0.062;
	float x = -wing * c * (1.0 + 1.05 * s) + pulse * s * s * (0.17 + 0.061 * state.w);
	float z = -0.051 * c + 0.074 * s * sin(a * 2.4 + state.y * 0.48);
	float lift = mix(0.19 + 0.13 * key.w, 0.62 + 0.19 * key.z, high) * pulse;
	float y = 0.986 - 0.5 * wing * wing + s * lift * (1.0 - 0.21 * c);
	float spread = (0.028 + 0.093 * s) * (key.y + 0.15) * (0.35 + high * 0.65);
	vec2 normal = vec2(c, -s);
	vec3 wrap = vec3(normal * sin(twist), cos(twist));
	float ripple = sin(19.0 * a + key.y * 12.0 - state.y * 2.4) * 0.004 * s;
	return vec3(x, y, z) + wrap * (spread + ripple) + vec3(0.0, ripple, 0.0);
}

void vertex() {
	vec4 key = INSTANCE_CUSTOM;
	float time = state.x;
	float u = UV.y;
	vec3 path;
	vec3 tangent;
	float width;
	float strength;
	ejected = step(0.5, key.x);
	if (ejected > 0.5) {
		// Compact knots of plasma leave one foot and fall toward the other.
		// The two ends of each short streak use the same ballistic trajectory.
		float age = (time - 0.283 - 0.205 * key.w) / (0.21 + 0.25 * key.y);
		float t = clamp(age - 0.014 * u * (0.3 + key.z), 0.0, 1.0);
		float v = 1.26 + key.y * 2.14;
		vec3 speed = vec3(0.92 * (key.z - 0.24) + 0.51 * key.w, v, 0.7 * (key.y - key.w));
		path = vec3(-0.18 + 0.08 * key.w, 0.982, 0.035) + speed * t;
		path.y -= v * t * t;
		tangent = speed - vec3(0.0, v * 2.0 * t, 0.0);
		width = 0.003 + 0.020 * key.w * key.w;
		strength = smoothstep(0.0, 0.11, age) * (1.0 - smoothstep(0.48, 0.98, age));
	} else {
		float high = 1.0 - step(0.29, key.x);
		float delay = key.z * 0.059 + (1.0 - high) * 0.09;
		float rise = smoothstep(0.208, 0.441, time - delay);
		float decay = smoothstep(0.51, 0.83, time - delay);
		float pulse = (0.11 + rise * 0.89) * (1.0 - 0.82 * decay);
		path = flux_rope(u, key, high, pulse);
		// Face each strand to the lens along the smooth underlying loop.
		// Differentiating the small turbulent offsets would fold a wide
		// ribbon back on itself and produce spikes at the loop apex.
		float arc = u * PI;
		tangent = vec3(mix(0.19, 0.38, high) * sin(arc), mix(0.25, 0.68, high) * pulse * cos(arc), 0.0);
		width = (0.105 + 0.21 * key.y) * (0.58 + 0.52 * sin(PI * u));
		strength = (0.32 + 0.46 * rise) * (0.52 + key.z * 0.54) * (1.0 - decay * 0.63);
	}
	path.x *= drift;
	tangent.x *= drift;
	vec3 eye = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * mat3(MODEL_MATRIX);
	eye /= dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	vec3 crossway = cross(eye - path, tangent);
	VERTEX = path + crossway * ((UV.x - 0.5) * width / max(length(crossway), 0.000001));
	strand = vec4(key.y, key.z, key.w, strength * state.z);
}

void fragment() {
	float x = UV.x - 0.5;
	float u = UV.y;
	if (ejected > 0.5) {
		ALBEDO = vec3(1.0, 0.28 + 0.48 * strand.y, 0.14);
		ALPHA = strand.w * sin(u * PI) * exp(-abs(x) * 9.3);
	} else {
		float cooling = state.x - 0.52;
		float along = u * 1.73 + 3.87 * sqrt(cooling * cooling + 0.006);
		float knots = texture(field, vec2(along * 0.59, strand.x * 3.1 + x * 0.52)).r;
		float fine = texture(field, vec2(along * 1.71 + strand.z, x * 1.27 + 0.25 * knots)).r;
		float braid = x + 0.24 * (knots - 0.5) + 0.16 * (fine - 0.5);
		float thread = exp(-abs(braid) * 54.0);
		thread += 0.54 * exp(-abs(braid - 0.055 * sin(11.0 * u + 5.0 * strand.x)) * 46.0);
		float cloud = exp(-x * x * 23.0) * (0.16 + 0.54 * knots * fine);
		float light = (0.38 * cloud + 0.65 * thread) * (0.23 + 0.79 * fine);
		float heat = clamp(thread * 0.62 + 0.11 * knots, 0.0, 1.0);
		ALBEDO = mix(vec3(1.0, 0.106, 0.008), vec3(1.0, 0.82, 0.32), heat);
		ALPHA = strand.w * light * (1.0 - smoothstep(0.33, 0.50, abs(x)));
	}
}
