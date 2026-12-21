shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform float totality;
uniform vec4 state; // time, energy, flare, solar portrait
varying vec3 flow;

// An arch leaves and re-enters the photosphere. Depth testing hides its far
// footpoint at the limb. Both ends stay planted throughout the eruption.
vec3 arch(float t, float span, float lift, float twist) {
	float u = -cos(PI * t);
	float v = sin(PI * t);
	float x = span * u * (1.0 + 0.61 * v) + lift * 0.27 * v * cos(twist);
	float z = span * v * sin(4.0 * t + twist) * 0.70;
	float y = sqrt(max(0.0, 0.981 - x * x - z * z)) + lift * v;
	return vec3(x, y, z);
}

void vertex() {
	float t = UV.y;
	float time = state.x;
	vec4 key = INSTANCE_CUSTOM;
	float age = fract(key.x + time * (0.054 + 0.055 * key.w));
	float strength = sin(PI * age);
	float span = 0.045 + key.y * 0.118;
	float lift = (0.07 + 0.24 * key.z) * (0.42 + 0.76 * age) * (1.0 + 0.20 * state.y);
	float twist = time * 0.36 + key.w * TAU;
	vec3 path = arch(t, span, lift, twist);
	vec3 tangent = arch(t + 0.002, span, lift, twist) - arch(t - 0.002, span, lift, twist);
	vec3 eye = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * mat3(MODEL_MATRIX);
	eye /= dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	vec3 view = normalize(eye - path);
	vec3 crossway = cross(view, tangent);
	float width = (0.052 + 0.086 * key.y) * (0.76 + 0.24 * sin(t * PI));
	VERTEX = path + (UV.x - 0.5) * width * crossway / max(length(crossway), 0.00001);
	float limb = 1.0 - smoothstep(0.14, 0.56, abs(dot(view, normalize(path))));
	flow = vec3(key.x, strength * smoothstep(0.076, 0.24, distance(eye, path)), limb);
}

void fragment() {
	float along = UV.y * 2.4 - state.x * 0.32;
	float advect = texture(field, vec2(along * 0.53, flow.x * 4.7)).r;
	float x = UV.x - 0.5 + 0.22 * (advect - 0.5);
	float silk = texture(field, vec2(along * 1.52, x * 2.43 + 0.71 * advect)).r;
	float strand = x + (silk - 0.5) * 0.17;
	float sharpness = mix(0.50, 1.0, state.w);
	float thread = exp(-abs(strand) * 25.0 * sharpness);
	thread += 0.43 * exp(-abs(strand - 0.09 - 0.065 * sin(along * 6.0)) * 39.0 * sharpness);
	float glow = exp(-x * x * 19.0) * (0.2 + 0.83 * silk);
	float light = (glow + 0.56 * thread) * flow.y * (0.68 + 0.22 * state.y + 0.23 * state.z);
	ALBEDO = mix(vec3(1.0, 0.20, 0.018), vec3(1.0, 0.92, 0.49), clamp(thread + silk * 0.39, 0.0, 1.0));
	ALBEDO = mix(ALBEDO, vec3(1.0, 0.074, 0.28), totality);
	ALPHA = min(light, 0.96) * mix(0.045, 1.0, flow.z) * (1.0 - smoothstep(0.37, 0.5, abs(UV.x - 0.5)));
}
