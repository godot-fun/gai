// The two cameras share a single, stationary UI mask. Refraction and
// magnification only ever address the off-screen views.
uniform sampler2D ocean : repeat_disable, filter_linear;
uniform vec3 tide; // seconds since entry, aperture, surfacing
uniform vec4 gate; // centre in ray space, radius and sampling scale
uniform vec3 visitor; // pointer and age of a pressure wave

vec3 below(vec2 uv) {
	if (visitor.z >= 1.0) {
		return textureLod(ocean, uv, 0.0).rgb;
	}
	vec2 axis = vec2(lens.w, 1.0);
	vec2 p = (uv - visitor.xy) * axis;
	float r = length(p);
	float current = noise_at(p * 1.04 + visitor.xy - tide.x * 0.036);
	float d = r - visitor.z * 0.72 + (current - 0.5) * min(0.048, r * 0.34);
	float pressure = exp(-322.0 * d*d) * smoothstep(0.0, 0.038, visitor.z) * (1.0 - smoothstep(0.0, 0.78, visitor.z));
	float crest = sin(124.0 * d);
	vec2 bend = 0.0052 * pressure * crest * p / (max(r, 0.001) * axis);
	vec3 light = mix(vec3(0.33, 1.0, 0.92), brass_light(), smoothstep(-0.045, 0.015, d));
	return textureLod(ocean, uv + bend, 0.0).rgb + light * pressure * (0.051 + 0.28 * current * pow(max(crest, 0.0), 5.0));
}

// Sample the same lens on the reflected ray, then let the bow wave and
// the rippled water in the foreground wash over its image.
vec3 reflected_gate(vec3 scene, vec2 view, vec2 scale) {
	vec2 delta = vec2(view.x, -view.y) - gate.xy;
	float d = length(delta) / gate.z;
	float strength = smoothstep(0.0, 0.052, tide.y) * (1.0 - smoothstep(0.31, 0.68, tide.y));
	if (d < 1.6) {
		vec2 uv = 0.5 + delta / scale * gate.w;
		vec3 sea = textureLod(ocean, uv, 0.0).rgb;
		scene = mix(scene, sea, strength * (1.0 - smoothstep(0.89, 1.02, d)));
		scene += mix(vec3(0.21, 0.90, 1.0), brass_light(), smoothstep(-0.65, 0.65, delta.x / gate.z)) * strength * exp(-abs(d - 1.0) * 9.5);
	}
	return scene;
}
