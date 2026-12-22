shader_type canvas_item;
render_mode unshaded;

varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	vec4 base = texture(TEXTURE, UV);
	if (base.a > 0.0) {
		// Reconstruct high-contrast subpixel features without blurring the alpha edge.
		vec2 x = vec2(TEXTURE_PIXEL_SIZE.x, 0.0);
		vec2 y = vec2(0.0, TEXTURE_PIXEL_SIZE.y);
		vec4 a = texture(TEXTURE, UV + x);
		vec4 b = texture(TEXTURE, UV - x);
		vec4 c = texture(TEXTURE, UV + y);
		vec4 d = texture(TEXTURE, UV - y);
		vec3 mean = 0.25 * (a.rgb + b.rgb + c.rgb + d.rgb);
		float opaque = min(min(a.a, b.a), min(c.a, d.a));
		float contrast = abs(dot(base.rgb - mean, vec3(0.25, 0.60, 0.15)));
		base.rgb = mix(base.rgb, mean, opaque * 0.41 * smoothstep(0.14, 0.58, contrast));
		// Resolve a small diffusion circle in linear light. The near samples
		// carry thin highlights, the diagonal pairs spread the brightest
		// glints over the adjacent facet. Never borrow the page underneath.
		vec2 r = 1.45 * TEXTURE_PIXEL_SIZE;
		vec3 nw = texture(TEXTURE, UV + r).rgb;
		vec3 se = texture(TEXTURE, UV - r).rgb;
		r.x = -r.x;
		vec3 sw = texture(TEXTURE, UV + r).rgb;
		vec3 ne = texture(TEXTURE, UV - r).rgb;
		vec3 inner = 0.25 * (a.rgb * a.rgb + b.rgb * b.rgb + c.rgb * c.rgb + d.rgb * d.rgb);
		vec3 ring = 0.25 * (nw * nw + se * se + sw * sw + ne * ne);
		vec3 flare = 0.57 * inner + 0.43 * ring;
		float peak = max(flare.r, max(flare.g, flare.b));
		float spill = smoothstep(0.026, 0.187, peak);
		vec3 density = base.rgb * base.rgb;
		base.rgb = sqrt(mix(density, flare, 0.135 * spill * opaque));
		// Roll the highlights together to retain the tint of the stock.
		float crest = max(base.r, max(base.g, base.b));
		base.rgb = 0.011 + base.rgb * (1.0 - 0.094 * smoothstep(0.69, 1.35, crest));
	}
	if (base.a < 0.999) {
		// Project only the resolved silhouette onto the surface behind the cube.
		// Sources outside the viewport are transparent. The same kernel works
		// on the open frame, the small cutouts and the closing outer shell.
		float phase = 6.283185 * fract(52.982 * fract(dot(floor(UV / TEXTURE_PIXEL_SIZE), vec2(0.06711, 0.00584))));
		vec2 ray = vec2(cos(phase), sin(phase));
		mat2 spiral = mat2(vec2(-0.73737, 0.67549), vec2(-0.67549, -0.73737));
		float shade = 0.0;
		for (int i = 0; i < 24; i++) {
			float t = (float(i) + 0.5) / 24.0;
			vec2 offset = ray * (0.002 + 0.036 * t) + vec2(0.004, 0.015) * (0.35 + t);
			shade += texture(TEXTURE, UV - offset).a;
			ray = spiral * ray;
		}
		vec2 edge = min(UV, vec2(1.0) - UV);
		shade *= (0.34 / 24.0) * smoothstep(0.0, 0.025, min(edge.x, edge.y)) * (1.0 - base.a);
		base.rgb = (base.rgb * base.a + vec3(0.01, 0.018, 0.032) * shade) / max(base.a + shade, 0.00001);
		base.a += shade;
	}
	COLOR = base * tint;
}
