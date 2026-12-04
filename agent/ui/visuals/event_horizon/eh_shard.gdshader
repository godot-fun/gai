// A torn piece of the app page. Geometry is batched per frame; COLOR carries
// (alpha, heat, seed, burn) and UV points into the page snapshot.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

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
	float front = n - burn * 1.08;
	// The page snapshot is opaque; keying its dark background out lets the observatory
	// show through exactly like the DOM page sitting above the WebGL canvas.
	float lum = max(tex.r, max(tex.g, tex.b));
	float cover = smoothstep(0.14, 0.3, lum);
	float keep = smoothstep(0.0, 0.035, front) * cover;
	// Keep the page's own colours untouched: the shard is a piece of the app, not a
	// heat map. Gravity only changes where it is and how much of it survives.
	float m = v_color.x * keep;
	COLOR = vec4(tex.rgb * m, tex.a * m);
}
