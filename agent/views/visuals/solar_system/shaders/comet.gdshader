shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform bool plasma;
uniform float pursuit;
uniform bool light_theme;
uniform vec4 state; // time, activity, relative heating, stream energy
uniform sampler2D noise_map : repeat_enable, filter_linear_mipmap;

// A light ion stream points downwind. Slower grains retain orbital momentum and
// spread over an increasingly wide fan as radiation pressure separates them.
void vertex() {
	float t = UV.y;
	float strength = 0.55 + 0.45 * state.z + 0.08 * state.w;
	float wind = sin(t * 14.0 - state.x * 2.2) * t * 0.025;
	float back = plasma ? wind : 1.96 * t * (0.47 + 0.53 * t);
	float height = plasma ? 4.05 : 2.56;
	vec3 center = vec3(back, height * t, 0.0) * strength;
	vec3 tangent = vec3(plasma ? 0.0 : 1.96 * (0.47 + 1.06 * t), height, 0.0);
	vec3 eye = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * mat3(MODEL_MATRIX);
	vec3 side = cross(tangent, eye - center);
	side /= max(0.0001, length(side));
	float spread = plasma ? 0.145 + 0.33 * t : 0.18 + 0.75 * t;
	VERTEX = center + side * (UV.x * 2.0 - 1.0) * spread * strength;
}

void fragment() {
	// On a partially covered MSAA pixel the centre can lie beyond the last vertex.
	// Keep the fractional falloff real and let it reach zero before the mesh edge.
	float t = clamp(UV.y, 0.0, 1.0);
	float x = UV.x * 2.0 - 1.0;
	float phase = t - state.x * (plasma ? 0.34 : 0.12);
	float eddy = texture(noise_map, vec2(x * 0.63, phase * 0.72)).r;
	float strands = texture(noise_map, vec2(x * 3.5 + eddy * 0.29, phase)).r;
	float falloff = pow(1.0 - t, plasma ? 1.22 : 1.15) * (1.0 - smoothstep(0.86, 1.0, t));
	float lane = x + (eddy - 0.5) * (plasma ? 0.42 : 0.12);
	falloff *= 1.0 - smoothstep(0.78, 1.0, abs(x));
	float profile = exp(-lane * lane * (plasma ? 8.0 : 4.8));
	float light = profile * (0.48 + strands * 0.77 + eddy * 0.21);
	if (plasma) {
		float braid = lane - 0.36 * sin(t * 6.0 - state.x * 0.81) * sqrt(t);
		light += exp(-lane * lane * 115.0) * 0.41 + exp(-braid * braid * 68.0) * 0.27;
		ALBEDO = light_theme ? vec3(0.04, 0.32, 0.73) : mix(vec3(0.14, 0.55, 1.0), vec3(0.73, 1.0, 1.0), profile);
	} else {
		ALBEDO = light_theme ? vec3(0.67, 0.34, 0.14) : mix(vec3(1.0, 0.59, 0.26), vec3(1.0, 0.91, 0.72), profile);
	}
	light *= 1.0 - 0.32 * pursuit;
	ALPHA = min(1.0, light * falloff * state.y * (plasma ? 0.94 : 0.95)) * smoothstep(0.0, 0.034, t);
}
