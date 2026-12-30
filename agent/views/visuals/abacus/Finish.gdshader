shader_type canvas_item;
render_mode unshaded;

uniform bool daylight;
varying float visibility;

void vertex() {
	visibility = COLOR.a;
}

// The transparent viewport contains premultiplied edges. Use its silhouette
// for soft contact shadows and bloom without tinting the rest of the window.
void fragment() {
	vec4 src = texture(TEXTURE, UV);
	vec3 bloom = vec3(0.0);
	float shadow = 0.0;
	for (int i = 0; i < 12; i++) {
		float t = float(i) + 0.5;
		vec2 offset = vec2(cos(2.4*t), sin(2.4*t)) * sqrt(t / 12.0) * vec2(0.011, 0.0147);
		vec4 light = texture(TEXTURE, UV + offset);
		bloom += light.rgb * smoothstep(0.62, 0.98, light.g);
		shadow += texture(TEXTURE, UV + 0.62 * offset - vec2(0.003, 0.009)).a;
	}
	float glow = daylight ? 0.0 : 0.022;
	float shade = shadow * (daylight ? 0.016 : 0.048);
	float alpha = src.a + (1.0 - src.a) * max(shade, glow * length(bloom));
	vec3 rgb = src.rgb + bloom * mix(glow, 0.006, src.a);
	COLOR = vec4(rgb / max(0.001, alpha), visibility * alpha);
}
