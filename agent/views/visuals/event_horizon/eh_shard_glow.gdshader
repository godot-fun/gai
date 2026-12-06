// Additive glow pass for torn page shards: burning edges, heat rim and body.
shader_type canvas_item;
render_mode blend_add, unshaded;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying vec4 v_color;
varying vec2 v_uv;

void vertex() {
	v_color = COLOR;
	v_uv = UV;
}

void fragment() {
	vec4 tex = texture(TEXTURE, v_uv);
	float n = texture(noise_tex, v_uv * 3.7 + vec2(v_color.z * 0.37, v_color.y * 0.21)).r * 0.65
		+ texture(noise_tex, v_uv * 13.0).b * 0.35;
	float burn = v_color.w;
	float heat = clamp(v_color.y, 0.0, 1.5);
	float front = n - burn * 1.08;
	float lum = max(tex.r, max(tex.g, tex.b));
	float cover = smoothstep(0.14, 0.3, lum);
	float keep = smoothstep(0.0, 0.035, front) * cover;
	float rim = (1.0 - smoothstep(0.0, 0.09, front)) * step(-0.03, front) * step(0.002, burn);
	float g = clamp(v_color.z, 0.05, 1.0);
	vec3 red = vec3(1.0, g * g, g * g * g * g);
	float dim = mix(0.08, 1.0, g * g);
	vec3 hot = mix(vec3(1.0, 0.36, 0.08), vec3(1.0, 0.82, 0.55), clamp(heat * 0.6, 0.0, 1.0));
	float body = tex.a * keep;
	// Only a thin burning rim and a faint self-illumination — the piece itself keeps the
	// page's own colour instead of being repainted by the heat value.
	vec3 glow = hot * (rim * 5.0 * max(tex.a, 0.2) + body * heat * heat * 0.14);
	glow += tex.rgb * keep * heat * 0.12;
	COLOR = vec4(glow * red * dim * v_color.x, 1.0);
}
