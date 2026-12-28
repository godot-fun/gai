shader_type canvas_item;
render_mode unshaded, blend_disabled;

// The source contains ONLY premultiplied bird silhouettes. Mips measure local
// density at three physical scales and give the light a finite, soft footprint.
uniform sampler2D flock : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float lens_scale;
uniform bool ink;
uniform float glide;
uniform float paired;
uniform vec4 lights; // main and secondary light centres, in UV
uniform vec2 radiance; // contribution of each centre

float peak(vec3 c) {
	return max(c.r, max(c.g, c.b));
}

// Accumulate shafts from the real silhouette. Sampling towards a turning
// centre projects bright vanes outwards while keeping the opening hollow.
vec3 shafts(vec2 uv, vec2 centre, float gain, float lod) {
	if (gain < 0.001) {
		return vec3(0.0);
	}
	vec2 pixels = vec2(textureSize(flock, 0));
	vec2 ray = uv - centre;
	float distance_px = length(ray * pixels);
	float radius = distance_px / min(pixels.x, pixels.y);
	float reach_limit = mix(1.02, 0.58, paired);
	if (radius > reach_limit || radius < 0.033) {
		return vec3(0.0);
	}
	float jitter = fract(dot(floor(uv * pixels), vec2(0.75487766, 0.56984029))) - 0.5;
	vec3 sum = vec3(0.0);
	float reach = mix(0.342, 0.228, glide);
	for (int i = 0; i < 16; i++) {
		float a = (float(i) + 0.48 + jitter * 0.64) / 16.0;
		float step_length = reach * a * a;
		float bias = max(0.65 + lod, log2(max(1.0, distance_px * reach * a * 0.081)));
		vec3 source = textureLod(flock, uv - step_length * ray, bias).rgb;
		sum += source * smoothstep(0.14, 0.61, peak(source)) * (1.0 - 0.57 * a);
	}
	float edge = smoothstep(0.036, 0.168, radius) * (1.0 - smoothstep(reach_limit * 0.66, reach_limit, radius));
	return (gain * edge / 16.0) * sum;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	float lod = log2(max(0.5, lens_scale));
	vec4 raw = textureLod(flock, uv, 0.0);
	vec4 group = textureLod(flock, uv, 2.2 + lod);
	vec4 cloud = textureLod(flock, uv, 4.15 + lod);
	vec4 air = textureLod(flock, uv, 5.84 + lod);
	// Denser folds eclipse one another. Preserve a dark core beneath each rim.
	float density = smoothstep(0.13, 0.72, cloud.a);
	float crease = clamp(2.2 * (group.a - cloud.a), 0.0, 1.0);
	float cover = (1.0 - 0.31 * density) * (1.0 + 0.22 * crease);
	vec3 surface = min(vec3(raw.a), raw.rgb * cover);
	vec3 diffuse = group.rgb * 0.23 + cloud.rgb * 0.60 + air.rgb * 0.40;
	vec3 light = diffuse * (0.32 + 0.94 * diffuse) * (1.0 - 0.55 * density);
	light *= (1.10 + 0.31 * glide) * (1.0 - raw.a * 0.75);
	float alpha = raw.a;
	if (ink) {
		// A restrained edge bleed on paper, with no white emission.
		float bleed = (0.10 * group.a + 0.059 * cloud.a) * (1.0 - raw.a);
		surface += bleed * (cloud.rgb / max(0.003, cloud.a));
		alpha += bleed;
	} else {
		vec2 weight = radiance;
		if (paired > 0.0) {
			vec2 aspect = vec2(textureSize(flock, 0));
			float a = length((uv - lights.xy) * aspect);
			float b = length((uv - lights.zw) * aspect);
			float region = smoothstep(0.29, 0.71, a / max(1.0, a + b));
			weight *= mix(vec2(1.0), vec2(1.0 - region, region), paired);
		}
		vec3 beams = shafts(uv, lights.xy, weight.x, lod);
		beams += shafts(uv, lights.zw, weight.y, lod);
		light += (1.0 - 0.53 * raw.a) * beams;
		light = min(vec3(1.0), light);
		surface += light * (1.0 - surface);
		alpha += peak(light) * (1.0 - alpha);
	}
	COLOR = vec4(surface, alpha);
}
