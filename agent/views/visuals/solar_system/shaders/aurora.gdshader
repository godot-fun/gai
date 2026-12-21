shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled;

uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform vec3 state; // seconds since arrival, substorm strength, magnetic offset
varying vec3 eye;
varying vec3 position;
varying vec3 antisolar;
const float TOP = 1.164;

void vertex() {
	eye = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * mat3(MODEL_MATRIX);
	eye /= dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz);
	antisolar = normalize(MODEL_MATRIX[3].xyz * mat3(MODEL_MATRIX));
	// Keep the near surface of the bounding shell below a descending camera.
	VERTEX *= min(TOP, length(eye) - 0.012);
	position = VERTEX;
}

// Sample the auroral oval at the base of the local field line. The magnetic
// axis is offset from the rotation axis and the three folds drift in longitude.
vec3 curtain(vec3 point, float altitude, float t) {
	vec3 n = normalize(point);
	vec2 foot = n.xz * (1.0 + 0.079 * altitude);
	vec2 uv = foot - sign(n.y) * vec2(0.036, -0.029);
	float angle = atan(uv.x, uv.y + 0.000001);
	float swirl = sin(5.0 * angle + t * 0.33) + 0.52 * sin(13.0 * angle - 0.43 * t);
	float bend = angle + 0.13 * swirl;
	float along = sin(7.0 * bend + t * 0.45);
	float drift = textureLod(field, uv * 0.69 + vec2(t * 0.013, -0.024 * t), 0.0).r;
	float d = length(uv) - 0.516 - 0.051 * swirl - 0.035 * along - 0.066 * (drift - 0.5);
	float lower = abs(d - 0.13 - 0.037 * sin(4.0 * angle - 0.32 * t));
	float upper = abs(d + 0.10 + 0.056 * cos(5.0 * angle + 0.21 * t));
	float arc = min(abs(d), min(lower * 1.28, upper * 1.21));
	float sheet = exp(-arc * 53.0) + 0.17 * exp(-arc * 16.0);
	float flare = textureLod(field, uv * 3.6 + drift * 0.046 + vec2(-0.023 * t, 0.015 * t), 0.0).r;
	float beams = textureLod(field, uv * 13.8 + vec2(0.05 * flare + t * 0.027, 0.04 * drift), 0.6).r;
	float front = 0.16 + smoothstep(0.32, 0.73, drift * 0.76 + flare * 0.32);
	float ray = 0.30 + 0.88 * smoothstep(0.32, 0.82, beams + (flare - 0.53) * 0.57);
	float dark = smoothstep(-0.074, 0.173, dot(antisolar, n));
	float h = altitude / (0.51 + 0.84 * drift + 0.13 * along);
	float light = smoothstep(0.0, 0.106, altitude) * (1.0 - smoothstep(0.52, 1.0, altitude));
	light *= exp(-3.13 * h) * (0.57 + ray) + 0.27 * exp(-abs(h - 0.12) * 19.0);
	vec3 mint = mix(vec3(0.14, 1.0, 0.47), vec3(0.03, 0.97, 0.85), smoothstep(0.13, 0.43, h + drift * 0.12));
	vec3 violet = mix(vec3(0.23, 0.36, 0.97), vec3(0.85, 0.12, 0.61), smoothstep(0.42, 0.74, h));
	vec3 hue = mix(mint, violet, smoothstep(0.25, 0.61, h));
	return hue * (light * sheet * front * dark);
}

void fragment() {
	// Integrate along the visible chord only. A ray grazing the limb can see
	// both walls of the curtain. The solid surface hides the far wall below it.
	vec3 ray = normalize(position - eye);
	vec3 tangent = eye - ray * dot(eye, ray);
	float b2 = dot(tangent, tangent);
	float span = sqrt(max(0.0, TOP * TOP - b2));
	float start = max(-span, dot(ray, eye));
	float end = b2 < 1.0 ? -sqrt(max(0.0, 1.0 - b2)) : span;
	const int STEPS = 32;
	float jitter = fract(52.982 * fract(dot(FRAGCOORD.xy, vec2(0.06711, 0.005837))));
	float step_size = (end - start) / float(STEPS);
	vec3 emission = vec3(0.0);
	for (int i = 0; i < STEPS; i++) {
		vec3 sample_point = tangent + ray * (start + step_size * (float(i) + jitter));
		float h = (length(sample_point) - 1.008) / (TOP - 1.008);
		emission += curtain(sample_point, h, state.x + state.z);
	}
	// Fine striations are coherent up a magnetic column. Resolve them
	// after integration so they don't alias into bands at the horizon.
	vec2 poleward = tangent.xz * 0.82 + eye.xz * 0.18;
	vec2 column = poleward / max(0.35, length(poleward));
	float thread = texture(field, column * 4.5 + 0.042 * state.x).r;
	float stripe = texture(field, column * 0.88 - 0.016 * state.x).r;
	float detail = 0.69 + 0.79 * smoothstep(0.32, 0.78, 0.55 * thread + 0.56 * stripe);
	vec3 color = 1.0 - exp(-emission * (step_size * 26.6 * detail));
	float alpha = max(0.001, max(color.r, max(color.g, color.b)));
	ALBEDO = color / alpha;
	ALPHA = alpha * state.y;
}
