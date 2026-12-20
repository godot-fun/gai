shader_type canvas_item;
render_mode unshaded;

uniform vec2 rect_size;
uniform float radius;
uniform vec4 base : source_color;
uniform vec4 ink : source_color;
uniform float hover : hint_range(0.0, 1.0) = 0.0;
uniform bool pressed = false;

void fragment() {
	vec2 half_size = rect_size * 0.5;
	vec2 p = abs((UV - 0.5) * rect_size) - half_size + radius;
	float d = length(max(p, 0.0)) + min(max(p.x, p.y), 0.0) - radius;
	float mask = 1.0 - smoothstep(-1.0, 0.0, d);

	// Anchor the fan to the trailing edge and limit its reach on very wide sidebars.
	float aspect = rect_size.x / max(rect_size.y, 1.0);
	float x = 1.0 - (1.0 - UV.x) * max(1.0, aspect / 5.6);
	float fade = smoothstep(0.54, 0.82, x);
	vec3 shade = base.rgb * 0.35;
	vec3 tint = mix(base.rgb, base.brg, 0.32);
	vec3 fill = mix(base.rgb, tint, smoothstep(0.38, 1.0, x));
	float wash = 0.24 * (1.0 - UV.x) + hover * 0.09 + 0.06 * (1.0 - UV.y);
	fill = mix(fill, vec3(1.0) - ink.rgb, wash);

	// Each tilted ellipse casts a soft shadow on the previous sheet of glass.
	for (int i = 0; i < 8; i++) {
		float t = float(i) / 7.0;
		vec2 pos = vec2((x - 0.67 - t * 0.47) * 5.6, UV.y - 1.08 + 0.54 * t);
		float a = -0.53 - 0.63 * t + hover * 0.32;
		mat2 tilt = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
		vec2 q = (tilt * pos) * vec2(1.64 - t * 0.42, 0.79);
		float edge = length(q) - 0.79;
		float pixel = max(fwidth(edge), 0.008);
		float cover = 1.0 - smoothstep(-pixel, pixel, edge);
		float shine = exp(-abs(edge) / max(0.023, pixel));
		float light = clamp(0.41 - dot(q, vec2(0.10, 0.55)), 0.0, 1.0);
		vec3 glass = mix(shade, tint, min(1.0, 0.37 + light));
		glass = mix(glass, vec3(1.0), light * light * 0.54);
		fill = mix(fill, shade, fade * (1.0 - cover) * exp(-abs(edge) * 6.0) * 0.28);
		fill = mix(fill, glass, fade * cover * 0.75);
		fill = mix(fill, vec3(1.0), fade * shine * 0.7);
	}

	fill = mix(fill, ink.rgb, 0.16 * smoothstep(-1.4, -0.3, d));
	if (pressed) {
		fill = mix(fill, ink.rgb, 0.08);
	}
	COLOR = vec4(fill, mask * COLOR.a);
}
