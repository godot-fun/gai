shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

// Jets start in the same active zones as the grains. Radiation pressure
// turns the outflow downwind while the heavy material falls behind.
uniform sampler2D field : repeat_enable, filter_linear_mipmap;
uniform bool grains;
uniform float seconds;
uniform float exposure;
varying float strength;
varying vec3 hue;
varying float offset;

void vertex() {
	vec4 key = INSTANCE_CUSTOM;
	float phase = floor(key.x * 9.0) / 9.0;
	float azimuth = TAU * phase + 0.23 * sin(seconds * 1.3 + 7.0 * phase);
	float scatter = grains ? 0.76 : 0.19;
	azimuth += (key.y - 0.5) * scatter;
	vec3 spoke = vec3(cos(azimuth), 0.0, sin(azimuth));
	vec3 vent = vec3(0.066 * cos(7.0 * phase), -0.044, 0.026 * sin(azimuth));
	float age = grains ? fract(4.7 * key.w + seconds * (0.22 + 0.28 * key.z)) : UV.y;
	float time = age * (grains ? 1.05 : 0.76);
	vec3 v = spoke * (0.27 + key.z * 0.43) + vec3(0.0, -0.11 - 0.28 * key.y, 0.0);
	vec3 force = vec3(0.14 + phase * phase * 0.46, 1.42 + 0.77 * key.z, 0.0);
	vec3 center = vent + (v + force * time) * time;
	vec3 eye = (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz) * mat3(MODEL_MATRIX);
	vec3 forward = normalize(v + 2.0 * force * time);
	vec3 side = normalize(cross(forward, eye - center));
	float span = 0.015 + time * (0.18 + 0.39 * key.w);
	if (grains) {
		vec3 up = normalize(cross(side, eye - center));
		float size = 0.00045 + 0.0019 * key.w * key.w * key.w;
		VERTEX = center + size * (side * VERTEX.x + up * VERTEX.y * (1.0 + age));
		span = smoothstep(0.018, 0.15, length(eye - center));
	} else {
		VERTEX = center + side * (2.0 * UV.x - 1.0) * span;
	}
	offset = 29.0 * key.x;
	hue = mix(vec3(0.21, 0.62, 1.0), vec3(1.0, 0.85, 0.62), smoothstep(0.43, 0.84, key.z));
	float pulse = 0.60 + 0.39 * sin(TAU * (phase + 0.47 * age) - 1.7 * seconds);
	strength = exposure * smoothstep(0.0, 0.13, age) * (1.0 - smoothstep(0.37, 1.0, age));
	strength *= grains ? span * (0.43 + 0.72 * key.w) : 0.24 * pulse;
}

void fragment() {
	vec2 point = UV * 2.0 - 1.0;
	float light;
	if (grains) {
		float d = dot(point, point);
		light = exp(-4.7 * d) + 0.23 * exp(-2.1 * d);
	} else {
		vec2 site = vec2(point.x * 0.73, UV.y * 1.45 - seconds * 0.37);
		float mist = texture(field, site + offset).r;
		float detail = texture(field, site * 2.64 + 0.21 * mist).r;
		float streak = point.x + (mist - 0.5) * 0.36;
		light = (0.23 + 0.75 * detail) * exp(-streak * streak * 7.35) * (1.0 - UV.y);
	}
	ALBEDO = hue;
	ALPHA = strength * light;
}
