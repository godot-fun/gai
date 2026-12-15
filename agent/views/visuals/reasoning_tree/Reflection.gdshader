shader_type canvas_item;
render_mode unshaded, blend_disabled;

// Read only the transparent tree viewport. The chat is never copied into the pool.
uniform sampler2D tree : hint_screen_texture, repeat_disable, filter_linear_mipmap;
#include "Canopy.gdshaderinc"

float hash(float v) {
	return fract(sin(v * 91.71) * 2359.34);
}

float water(vec2 p) {
	float row = floor(p.y);
	float jitter = mix(hash(row), hash(row + 1.0), smoothstep(0.0, 1.0, fract(p.y)));
	return 0.28 * sin(0.028 * p.x + 0.34 * p.y + seconds * 1.52)
			+ 0.42 * sin(0.013 * p.x - 0.23 * p.y - seconds * 1.83 + 2.1 * jitter)
			+ 0.22 * sin(0.041 * p.x + 0.84 * p.y - seconds * 2.53)
			+ 0.55 * (jitter - 0.5);
}

vec4 pool(vec2 p) {
	float shimmer = water(p);
	float depth = p.y / 186.0;
	vec2 mirror = vec2(p.x + (10.0 + 34.0 * depth) * shimmer, -4.7 * p.y + (21.0 + 88.0 * depth) * shimmer);
	vec2 at = (mirror + vec2(800.0, 812.0)) / vec2(1600.0, 1000.0);
	vec4 reflected = textureLod(tree, at, 1.10 + depth);
	reflected += textureLod(tree, at, 4.3) * 0.63;
	reflected *= (0.52 + 0.45 * abs(shimmer)) * (1.0 - smoothstep(0.20, 1.0, depth));
	return reflected;
}

vec4 ripples(vec2 p) {
	float d = length(p * vec2(1.0, 6.9));
	float wave = water(p) * 2.4;
	float s = d - seconds * 43.0 + wave;
	float crest = 0.5 + 0.5 * cos(s * 0.051);
	float rings = pow(crest, 133.0) * (0.40 + 0.32 * sin(0.017 * p.x + seconds + wave * 0.24));
	rings += pow(0.5 + 0.5 * cos(s * 0.051 + 0.71), 229.0) * 0.25;
	float light = bell(p.y * 0.245) * bell(p.x * 0.0029);
	float fade = (1.0 - smoothstep(82.0, 676.0, d)) * smoothstep(0.0, 0.33, growth);
	rings += 0.78 * bell((d - max(0.0, finish) * 510.0) * 0.035) * smoothstep(0.0, 0.15, finish);
	float glitter = pow(min(1.0, abs(wave) * 0.37), 6.0);
	float alpha = fade * (rings * (0.84 + 0.24 * wave) + light * 0.65 + glitter * 0.4);
	float wake = length((p - wind.xy) * vec2(1.0, 4.5));
	alpha += 0.62 * bell(wake / 110.0) * length(wind.zw) * pow(0.5 + 0.5 * cos(0.09 * wake - seconds * 6.0), 17.0);
	return vec4(mix(jade(0.86), gold(0.86), 0.5 + 0.5 * sin(0.009 * d + wave * 0.9 + seconds)) * alpha, alpha);
}

// A closing pendant releases a single drop. Its first crest is born exactly
// where the falling point disappears. Only the narrow strip needs these samples.
vec4 impacts(vec2 p) {
	vec4 light = vec4(0.0);
	for (int i = 0; i < 12; ++i) {
		vec4 event = calls[i];
		float t = event.z - DROP_TIME;
		if (t >= 0.0 && t < 1.20) {
			vec2 offset = vec2(p.x - event.w, p.y * 5.8);
			float d = length(offset);
			float r = 152.0 * (1.0 - exp(-t * 1.76));
			float crest = bell((d - r) * 0.28) + 0.45 * bell((d - r * 0.69) * 0.19);
			float alpha = (crest + exp2(-d * d * 0.002 - t * 6.0)) * (1.0 - smoothstep(0.0, 1.20, t));
			light += vec4(event.x > 2.5 ? ember() : gold(0.93), 1.0) * alpha;
		}
	}
	return light;
}

void fragment() {
	vec2 p = UV * vec2(1600.0, 1000.0) - vec2(800.0, 812.0);
	vec4 paint = textureLod(tree, UV, 0.0);
	vec4 soft = textureLod(tree, UV, 2.6) * 0.32 + textureLod(tree, UV, 4.7) * 0.28 + textureLod(tree, UV, 6.4) * 0.36;
	if (p.y > 0.0) {
		float amount = smoothstep(0.0, 8.0, p.y);
		paint = mix(paint, pool(p), amount);
		soft *= 1.0 - amount;
	}
	if (abs(p.y) < 106.0) {
		paint += ripples(p) * (1.0 - paint.a);
	}
	if (abs(p.y) < 29.0) {
		paint += impacts(p) * (1.0 - paint.a);
	}
	if (night) {
		paint.rgb += soft.rgb * (1.0 - 0.82 * paint.a) * (1.0 - paint.rgb);
		paint.rgb = min(paint.rgb, vec3(1.0));
		paint.a = max(max(paint.r, paint.g), max(paint.b, paint.a));
	} else {
		paint += soft * 0.10 * (1.0 - paint.a);
	}
	// This is the last pass in the viewport. Unpremultiply for the ordinary
	// CanvasItem fade inherited from VisualControl.
	float alpha = clamp(paint.a, 0.0, 1.0);
	vec3 rgb = paint.rgb / max(alpha, 0.001);
	vec2 margin = min(UV, 1.0 - UV);
	alpha *= smoothstep(0.0, 0.045, margin.x) * smoothstep(0.0, 0.024, margin.y);
	COLOR = vec4(rgb, alpha * (night ? 0.87 : 0.79));
}
