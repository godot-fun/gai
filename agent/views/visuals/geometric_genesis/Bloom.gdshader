shader_type canvas_item;
render_mode unshaded, blend_disabled;
uniform sampler2D plane : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform vec2 span;
uniform float travel;
uniform float finish;
uniform float stroke_scale;
uniform vec3 dye : source_color;
uniform vec3 last_dye : source_color;

// Scatter the ink along rays from the compass. At the moment of contact
// the shafts inherit the actual silhouette, including its transparent gaps.
vec3 shafts(vec2 uv, float drive) {
	vec2 q = uv - vec2(0.5);
	float r = length(span*q);
	vec3 sum = vec3(0.0);
	if (drive > 0.001 && r > 0.13 && r < 1.49) {
		// Denser near the source, wider footprints in the distance. Match
		// the filter to the projected step to avoid concentric bands at 4K.
		vec2 delta = q*(0.23 + 0.12*drive);
		vec2 pixels = vec2(textureSize(plane,0));
		float stride = length(delta*pixels) / 24.0;
		float phase = fract(52.982*fract(dot(floor(uv*pixels), vec2(0.06711,0.00584))));
		for (int i = 0; i < 24; i++) {
			float pos = (float(i)+0.24+0.52*phase)/24.0;
			float t = pos*pos;
			float footprint = max(1.0, 1.41*pos*stride);
			float level = max(0.94 + 1.76*t, log2(footprint));
			vec3 source = textureLod(plane,uv-delta*t,level).rgb;
			float lit = max(source.r, max(source.g, source.b));
			sum += source * 2.0*pos * (1.42 - 0.85*t) * smoothstep(0.12,0.83,lit);
		}
		sum *= smoothstep(0.13, 0.37, r) * (1.0 - smoothstep(1.1, 1.49, r));
	}
	vec3 energy = sum * (0.054*drive);
	float peak = max(energy.r, max(energy.g, energy.b));
	vec3 hue = mix(last_dye, dye, smoothstep(0.07,0.24,travel));
	return energy * mix(vec3(1.0), hue, 0.48) / (1.0 + 0.74*peak);
}

// Accumulate local highlights on the transparent ink sheet. Composite.gdshader
// then protects the interface below both the strokes and their light.
void fragment() {
	vec4 raw = textureLod(plane, SCREEN_UV, 0.0);
	vec3 mid = textureLod(plane, SCREEN_UV, 2.25).rgb;
	vec3 wide = textureLod(plane, SCREEN_UV, 4.25).rgb;
	vec3 outer = textureLod(plane, SCREEN_UV, 5.85).rgb;
	vec3 mist = 0.28*mid*mid + 0.42*wide*wide + 0.46*outer*outer;
	vec3 light = mist * (1.0 - 0.76*raw.a);
	float cast = smoothstep(0.012,0.083,travel) * (1.0-smoothstep(0.083,0.176,travel));
	float trace = smoothstep(0.106,0.285,travel) * (1.0 - smoothstep(0.285,0.47,travel));
	float lock = smoothstep(0.51,0.661,travel) * (1.0 - smoothstep(0.661,0.84,travel));
	float drive = (0.80*cast + 1.04*trace + 0.94*lock) * stroke_scale * (1.0 - smoothstep(0.04,0.32,finish));
	vec3 rays = shafts(SCREEN_UV,drive);
	light += (rays + mist*drive*0.28)*(1.0 - raw.a*0.73);
	light = min(vec3(1.0),light);
	float alpha = max(light.r, max(light.g, light.b));
	COLOR = vec4(raw.rgb + light * (1.0 - raw.rgb), raw.a + alpha * (1.0 - raw.a));
}
