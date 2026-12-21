shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform vec4 state; // distance along the parent trajectory, exposure, burst, stream phase
uniform float drift;
varying vec4 streak;
varying vec4 seed;

// The train records earlier positions on the same arc. The children
// inherit position and speed at separation, then slow at different rates.
vec3 entry(float x) {
	return vec3(x, 1.062 - x * (0.155 + 0.25 * x), -0.21 * x);
}

void vertex() {
	vec4 key = INSTANCE_CUSTOM;
	float x = state.x;
	float tail = 0.56;
	float width = 0.065;
	float power = 1.0 - smoothstep(0.045, 0.168, x);
	vec3 shift = vec3(0.0);
	vec3 velocity = vec3(0.0);
	if (key.x > 0.75) {
		// A few independent grazers arrive before and after the fireball.
		x = x * (1.46 + key.z * 1.07) - 1.78 * (fract(key.y + state.w) - 0.5);
		tail *= 0.25 + 0.44 * key.y;
		width *= 0.058 + 0.15 * key.z;
		shift = vec3(0.0, -0.042 + 0.23 * key.w, -0.53 + 0.94 * key.z);
		velocity = vec3(0.0, -0.08 * key.y, 0.34 * (key.w - 0.5));
		shift += velocity * x;
		power = smoothstep(-0.64, -0.18, x) * (1.0 - smoothstep(0.12, 0.48, x)) * (0.34 + 0.61 * key.w);
	} else if (key.x > 0.1) {
		float large = 1.0 - step(0.46, key.x);
		float age = x - (-0.065 + 0.114 * key.z);
		float lifetime = 0.046 + 0.155 * key.y + large * 0.215;
		float v = 0.26 + 0.57 * key.z + 0.11 * large;
		float theta = TAU * (key.w + state.w);
		velocity = vec3(v - 1.0, 0.38 * sin(theta), 0.75 * cos(theta)) * (0.29 + key.y * key.y);
		velocity.y -= 0.017;
		power = smoothstep(0.0, 0.021, age) * (1.0 - smoothstep(lifetime * 0.51, lifetime, age));
		width *= (0.041 + 0.046 * key.w) + large * (0.155 + 0.156 * key.w);
		tail *= 0.016 + 0.055 * key.z + large * 0.20;
		power *= mix(0.86, 0.52, large);
	}
	float lag = (UV.y - 0.128) * tail;
	x -= lag;
	if (key.x > 0.1 && key.x < 0.75) {
		float age = max(0.0, x + 0.065 - 0.114 * key.z);
		shift = velocity * age;
		shift.y -= age * age * 0.28;
		power *= smoothstep(0.0, 0.018, age);
	}
	vec3 pos = entry(x) + shift;
	vec3 tangent = vec3(1.0, -0.155 - 0.5 * x, -0.21) + velocity;
	pos.x *= drift;
	tangent.x *= drift;
	vec3 eye = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * mat3(MODEL_MATRIX);
	eye /= dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	vec3 across = cross(eye - pos, tangent);
	VERTEX = pos + across * ((UV.x * 2.0 - 1.0) * width / max(length(across), 0.000001));
	streak = vec4(lag / width, lag / tail, x, power * state.y);
	seed = key;
}

void fragment() {
	float h = UV.x * 2.0 - 1.0;
	float r = length(vec2(streak.x, h));
	float age = max(0.0, streak.y);
	float body = smoothstep(-0.032, 0.015, streak.x);
	float decay = body * (1.0 - smoothstep(0.0, 0.87, age));
	float dist = abs(h);
	float footprint = max(1.0, fwidth(h) * 7.2);
	float core = exp(-dist * 21.0 / footprint) * decay / footprint;
	float light = exp(-dist * 5.9) * decay;
	float head = exp(-r * 9.1);
	vec3 hot = vec3(0.32, 0.74, 1.0);
	vec3 cold = vec3(1.0, 0.32, 0.061);
	if (seed.x < 0.1) {
		vec2 coord = vec2(streak.z * 3.4, h * 0.28 + state.w);
		float roll = texture(field, coord + vec2(0.0, age * 0.64)).r;
		float fine = texture(field, coord * 2.2 + 0.45 * roll + age).r;
		float plume = h + age * (0.44 * roll + 0.37 * fine - 0.405);
		float w = 0.025 + 0.47 * age;
		float gas = exp(-abs(plume) / w) * (0.16 + 1.96 * roll * fine);
		float envelope = exp(-abs(abs(plume) - w * 1.46) * 49.0);
		light = decay * (0.92 * gas + 0.48 * envelope) + exp(-r * 4.3) * 0.84;
		core = decay * (0.75 * exp(-abs(plume) * 52.0) + gas);
		head *= 2.6 + 1.86 * state.z;
		cold = vec3(1.0, 0.34, 0.10);
	} else if (seed.x < 0.75) {
		hot = mix(vec3(1.0, 0.39, 0.07), vec3(1.0, 0.89, 0.48), seed.w);
	} else {
		hot = mix(vec3(0.39, 1.0, 0.91), vec3(1.0, 0.69, 0.32), seed.z);
		cold = hot * 0.72;
	}
	vec3 wake = mix(hot, cold, smoothstep(0.04, 0.52, age));
	ALBEDO = wake * (core + 0.44 * light) + head * (0.58 + hot);
	// The parent viewport is transparent. Match coverage to emitted
	// light so dark portions of the mesh do not occlude the starfield.
	float coverage = clamp(max(ALBEDO.r, max(ALBEDO.g, ALBEDO.b)), 0.00001, 1.0);
	ALBEDO /= coverage;
	ALPHA = coverage * streak.w * (1.0 - smoothstep(0.74, 1.0, dist));
}
