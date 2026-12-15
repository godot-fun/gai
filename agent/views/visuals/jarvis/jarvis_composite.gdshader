shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

uniform sampler2D near_glow : filter_linear, repeat_disable;
uniform sampler2D far_glow : filter_linear, repeat_disable;
uniform bool light_theme;
uniform float exposure = 0.87;
// Projected radius, impulsive light, adapted exposure and deployment.
uniform vec4 lens;

varying vec4 tint;

void vertex() {
	COLOR.rgb *= COLOR.a;
	tint = COLOR;
}

void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p);
	float weight = 1.0 - smoothstep(0.447, 0.498, r);
	if (weight > 0.0 && exposure > 0.0) {
		vec3 near_light = texture(near_glow, UV).rgb;
		vec3 wide_light = texture(far_glow, UV).rgb;
		float gain = exposure * (1.0 - 0.29 * lens.z) * weight;
		vec3 halo = (0.67 * near_light + 1.17 * wide_light) * gain;

		// The lens is optically active for a fraction of a second on ignition,
		// data return and convergence. Only refract the immediate neighborhood.
		if (lens.y > 0.016 && r < lens.x * 2.38) {
			float x = r / max(lens.x, 0.001);
			float bend = smoothstep(0.74, 1.12, x) * (1.0 - smoothstep(1.12, 2.38, x));
			vec2 d = p * (bend * 0.017 * lens.y);
			vec4 ray = texture(TEXTURE, UV + d);
			float red = texture(TEXTURE, UV + 1.15 * d).r;
			float blue = texture(TEXTURE, UV + 0.85 * d).b;
			COLOR = vec4(red, ray.g, blue, ray.a) * tint;
			vec2 beam = p * vec2(4.72, 227.0);
			float flare = exp2(-dot(beam, beam)) * lens.y * (1.0 - smoothstep(1.4, 2.38, x));
			halo += vec3(0.54, 0.74, 1.0) * flare;
		}

		// Retain the full coverage of solids and a dark legible edge on white.
		float brightness = max(halo.r, max(halo.g, halo.b));
		float surface = smoothstep(0.962, 1.0, COLOR.a);
		if (light_theme) {
			float a = min(0.34, 0.49 * brightness) * (1.0 - COLOR.a);
			COLOR.rgb += halo * (a * 0.55 / max(brightness, 0.0001));
			COLOR.a += a;
			COLOR.rgb += halo * surface * 0.092 * (1.0 - COLOR.rgb);
		} else {
			vec3 light = min(halo, vec3(0.87)) * (1.0 - 0.83 * surface);
			COLOR.rgb += light * (1.0 - COLOR.rgb);
			COLOR.a = max(COLOR.a, max(COLOR.r, max(COLOR.g, COLOR.b)));
		}
	}

	// The gas layer leaves an alpha gap for the highlight pass to tell
	// it apart from metal. Close it here so text beneath the dial never
	// bleeds into its dark field. Retain premultiplication at the edge.
	if (COLOR.a > 0.0) {
		COLOR *= min(1.0 / 0.956, tint.a / COLOR.a);
	}
}
