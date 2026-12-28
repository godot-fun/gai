shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float presence;
uniform float lamp_time;
uniform float aspect;
uniform int blob_count;
// Centers and radii use the height of the overlay as the unit of length.
uniform vec4 blobs[32]; // center, radius, stretch
uniform vec4 blob_fx[32]; // tint (-1 - tint for tools), heat, error, glow
uniform bool light_mode;
uniform vec4 accent_color : source_color;
uniform vec4 error_color : source_color;
uniform vec4 background_color : source_color;

float luma(vec3 rgb) {
	return dot(rgb, vec3(0.2126, 0.7152, 0.0722));
}

// The coarse screen levels find text blocks, the finer levels preserve glyphs
// and widget borders. Smooth falloff avoids tracing a dark outline around letters.
float legibility(vec3 source, vec2 uv, vec2 pixel_size) {
	float base = luma(background_color.rgb);
	vec2 span = pixel_size * 16.0;
	vec3 area = textureLod(screen_texture, uv + span, 4.6).rgb + textureLod(screen_texture, uv - span, 4.6).rgb;
	span.x *= -1.0;
	area += textureLod(screen_texture, uv + span, 4.6).rgb + textureLod(screen_texture, uv - span, 4.6).rgb;
	float block = abs(luma(area * 0.25) - base);
	float line = abs(luma(textureLod(screen_texture, uv, 3.0).rgb) - base);
	float pixel = abs(luma(source) - base);
	float mask = 1.0 - 0.78 * smoothstep(0.002, 0.066, block);
	mask *= 1.0 - 0.49 * smoothstep(0.016, 0.16, line);
	return mask * (1.0 - smoothstep(0.05, 0.4, pixel));
}

// Studio lighting in linear radiance. Long rectangular lights read as moving
// ribbons across the convex lobes and fold over the saddles when they merge.
float band(float x, float width) {
	float d = x / width;
	return 1.0 / (1.0 + d * d);
}

// Convolve narrow highlights with the pixel footprint, preserving their energy.
float ribbon(float x, float width, float footprint) {
	float blur = sqrt(width * width + footprint * footprint);
	return (width / blur) * band(x, blur);
}

vec3 film(vec3 light) {
	return pow(max(vec3(0.0), 1.0 - exp(-light)), vec3(0.65));
}

vec3 pigment(float f) {
	vec3 c = mix(vec3(0.006, 0.07, 0.25), vec3(0.008, 0.066, 1.55), smoothstep(-0.28, 0.12, f));
	c = mix(c, vec3(0.32, 0.002, 0.96), smoothstep(0.08, 0.36, f));
	c = mix(c, vec3(2.6, 0.005, 0.23), smoothstep(0.25, 0.58, f));
	c = mix(c, vec3(4.0, 0.16, 0.004), smoothstep(0.52, 0.82, f));
	return mix(c, vec3(5.6, 2.4, 0.23), smoothstep(0.77, 1.12, f));
}

vec3 studio(vec3 n, float heat, float aa) {
	vec3 ray = reflect(vec3(0.0, 0.0, -1.0), n);
	float a = ray.y + 0.55 + 0.22 * ray.x;
	float b = ray.x - 0.81 + 0.09 * ray.y;
	float left = smoothstep(-0.35, 0.65, -ray.x);
	float strip = ribbon(a, 0.026, aa) * left + ribbon(a + 0.09, 0.011, aa) * left * 0.48;
	float window = ribbon(b, 0.042, aa) * smoothstep(-0.6, 0.65, -ray.y);
	float back = ray.x + 0.58 - ray.y * 0.36;
	float edge = smoothstep(0.22, 0.89, -ray.z) * smoothstep(-0.26, 0.32, ray.y);
	float key = max(dot(n, normalize(vec3(-0.47, -0.64, 0.6))), 0.0);
	vec3 cyan = vec3(0.12, 0.86, 2.1);
	vec3 gold = vec3(1.8, 0.39, 0.08);
	vec3 c = mix(cyan, gold, heat) * (strip * 1.55 + band(a, 0.26) * left * 0.24);
	c += mix(gold, cyan, heat) * window * 0.85;
	c += vec3(0.41, 1.1, 1.6) * ribbon(back, 0.055, aa) * edge;
	c += vec3(1.7, 0.36, 0.12) * ribbon(back + 0.085, 0.023, aa) * edge;
	c += vec3(1.4, 1.1, 1.05) * (pow(key, 34.0) * 0.31 + pow(key, 540.0) * 5.6);
	return c;
}

// Circulating layers of dye seen through the curved front face.
vec4 pigment_layers(vec2 p, vec3 n, float z) {
	float t = lamp_time;
	vec3 path = refract(vec3(0.0, 0.0, -1.0), n, 0.69);
	vec2 q = (p + path.xy * z * 1.8) * 5.1;
	q.y += 0.26 * t;
	q += 0.8 * sin(q.yx * 1.48 + vec2(0.42, -0.37) * t);
	q += 0.26 * sin(q.yx * 3.7 - vec2(0.44, 0.28) * t);
	q += 0.068 * sin(9.2 * q.yx + t * vec2(0.27, -0.32));
	float vein = q.y + 0.44 * sin(q.x * 2.7 + 0.27 * t);
	vec2 vortex = (p - path.xy * z * 1.26) * 7.3;
	vortex += 0.75 * sin(vortex.yx * 1.7 + q * 0.8 + vec2(-0.38, 0.23) * t);
	vortex += 0.35 * sin(vortex.yx * 3.6 + q * 0.78);
	float swirl = dot(vortex, vec2(0.96, 0.64)) + 0.16 * sin(vortex.y * 6.2 + t * 0.28);
	// Evaluate derivatives before branching on surface coverage.
	return vec4(vein, swirl, fwidth(vein), fwidth(swirl));
}

vec3 molten(vec2 p, vec3 n, float z, vec4 state, float tool, float aa, vec4 layers) {
	float heat = state.y;
	float flow = 0.5 + 0.5 * sin(layers.x * 3.6);
	float cloud = 0.5 + 0.5 * sin(layers.y * 2.3);
	float hot = clamp(heat * 0.51 + 0.19 * p.y + 0.145 + 0.31 * n.y + 0.245 * (flow - 0.5) + 0.098 * (cloud - 0.5), 0.0, 1.0);
	vec3 body = pigment(hot);
	vec3 dye = mix(accent_color.rgb, accent_color.brg, state.x);
	body = mix(body, dye * dye * 1.8, tool);
	body = mix(body, error_color.rgb * error_color.rgb * 2.5, state.z);
	float fresnel = pow(1.0 - n.z, 6.0);

	float incidence = dot(n.xy, vec2(0.45, 0.89));
	float trans = pow(max(0.0, incidence), 2.0);
	vec3 sun = mix(vec3(0.012, 1.47, 3.6), vec3(4.9, 1.63, 0.075), smoothstep(0.14, 0.78, hot));
	vec3 c = body * (0.027 + 0.39 * flow + trans * 0.57 + 0.19 * cloud) * (0.14 + 0.86 * n.z);
	c += sun * (0.6 * trans + 0.068) * band(n.z - 0.41 - 0.08 * flow, 0.084);
	// Heat striations run at different depths in the transmitted light.
	float foot = max(aa, 0.38 * layers.z);
	float thread = ribbon(sin(layers.x * 1.8), 0.043, foot * 1.8);
	float filament = ribbon(sin(layers.x * 3.6 + 0.36), 0.022, foot * 3.6);
	c += sun * (thread * 0.45 + filament * 0.29) * n.z;
	float deep_thread = ribbon(sin(layers.y * 1.18), 0.045, max(aa, layers.w * 0.6));
	c += mix(sun, body, 0.48) * deep_thread * 0.16 * n.z * smoothstep(0.015, 0.16, z);
	c += vec3(0.54, 0.21, 0.035) * cloud * pow(flow, 4.0) * n.z;
	float inner = n.z - 0.28 + 0.048 * sin(p.x * 5.0 - lamp_time * 0.36);
	c += body * ribbon(inner, 0.049, aa) * 0.29;
	c += sun * ribbon(inner + 0.062, 0.016, aa) * 1.6 * smoothstep(-0.6, 0.85, -n.x);
	vec3 spectrum = vec3(ribbon(inner - 0.31, 0.04, aa),
		ribbon(inner - 0.28, 0.032, aa), ribbon(inner - 0.25, 0.036, aa));
	c += spectrum * 1.35 * pow(max(dot(n.xy, vec2(-0.65, 0.76)), 0.0), 4.0);
	c += studio(n, heat, aa);
	c += (sun * 0.32 + vec3(0.5, 0.35, 0.54)) * fresnel * 1.84;
	return film(c + state.w * (0.12 + body));
}

vec3 hash3(vec2 cell) {
	vec3 v = fract(cell.xyx * vec3(0.1031, 0.11369, 0.13787));
	v += dot(v, v.yzx + 19.19);
	return fract((v.xxy + v.yzz) * v.zyx);
}

// Air suspended in the liquid. Each layer has its own parallax and rise speed.
vec3 air(vec2 p, float density, float speed, float size, float focus) {
	p.y += speed * lamp_time;
	p.x += 0.023 * sin(5.0 * p.y + lamp_time * 0.45);
	vec2 cell = p * density;
	vec3 seed = hash3(floor(cell));
	vec2 local = fract(cell) - 0.5 - 0.6 * (seed.xy - 0.5);
	float radius = size * (0.19 + 0.81 * pow(seed.z, 4.0));
	vec2 q = local / radius;
	float d = length(q);
	float blur = max(0.08, focus / radius);
	float ring = band(d - 0.85, blur);
	float dot_light = band(length(q + vec2(0.28, 0.48)), 0.22 + blur);
	float bottom = band(length(q - vec2(0.14, 0.69)), 0.18 + blur);
	return (1.0 - smoothstep(0.14, 0.2, length(local))) * smoothstep(0.43, 0.96, seed.z) * (ring * 0.24 + dot_light + bottom * 0.78) * vec3(0.93, 0.88, 1.0);
}

vec3 atmosphere(vec3 source, vec2 uv, float aura, float warmth, float height) {
	float halo = 1.0 - exp(-aura * 1.65);
	float warm = warmth / max(0.001, aura);
	vec3 ambient = mix(vec3(0.024, 0.034, 0.57), vec3(0.86, 0.022, 0.021), warm);
	float distance_to_wax = sqrt(max(0.0, -height) + 0.01) - 0.1;
	float scatter = exp(-distance_to_wax * 24.0);
	vec3 edge_light = mix(vec3(0.08, 0.35, 1.0), vec3(1.0, 0.34, 0.04), warm);
	vec3 dust = air(uv, 7.6, 0.023, 0.071, 0.008) + air(uv, 19.0, 0.018, 0.065, 0.023) * 0.34;
	vec3 result = light_mode ? mix(source, film(ambient), halo * 0.19) : source + film(ambient) * halo * 0.29;
	if (!light_mode) {
		result += edge_light * scatter * 0.17 * halo;
	}
	result += dust * (smoothstep(0.0, 0.3, halo) * 0.19 + halo * 0.6) * mix(vec3(0.6, 0.78, 1.0), vec3(1.0, 0.8, 0.48), warm);
	return result;
}

void fragment() {
	float t = lamp_time;
	vec2 uv = UV * vec2(aspect, 1.0);
	vec2 wave1 = uv.yx * vec2(7.5, 6.8) + vec2(-0.4, 0.38) * t;
	vec2 p = uv + vec2(0.045, 0.037) * sin(wave1);
	vec2 wave2 = p.yx * vec2(15.0, 13.0) + vec2(0.72, -0.61) * t;
	p += 0.012 * sin(wave2);

	// Orthographic sphere intersection: squared half-thickness is r*r - dot(xy, xy).
	// A smooth union in this space gives both the silhouette and the optical path.
	float h = -100.0;
	vec2 slope = vec2(0.0);
	vec4 fx = vec4(0.0);
	float tool = 0.0;
	vec3 flare = vec3(0.0);
	float aura = 0.0;
	float warmth = 0.0;
	for (int i = 0; i < blob_count; i++) {
		vec4 b = blobs[i];
		vec2 shape = vec2(b.w, 1.0 / b.w);
		vec2 d = (p - b.xy) * shape;
		float r2 = b.z * b.z;
		float ds = dot(d, d);
		float cap = r2 - ds;
		// Beyond the halo and the union's support this lobe has exactly zero weight.
		float join = 3.05 * r2;
		if (ds >= 4.5 * r2 && h - cap >= join) {
			continue;
		}
		vec4 data = blob_fx[i];
		float glow = max(0.0, 1.0 - ds / (4.5 * r2));
		glow *= glow;
		if (data.x < 0.0) {
			vec3 dye = mix(accent_color.rgb, accent_color.brg, -data.x - 1.0);
			flare += mix(dye, error_color.rgb, data.z) * glow * (0.18 + 0.46 * data.w + 0.42 * data.z);
		}
		aura += glow;
		warmth += glow * data.y;
		// Integrate smoothstep to get a C2-continuous union. Its derivative
		// supplies the same weights for the surface normal and mixed pigment.
		float f = clamp(0.5 + 0.5 * (cap - h) / join, 0.0, 1.0);
		float w = f * f * (3.0 - 2.0 * f);
		float k = min(f, 1.0 - f);
		h = max(h, cap) + join * (2.0 - k) * k * k * k;
		slope = mix(slope, d * shape, w);
		tool = mix(tool, data.x < 0.0 ? 1.0 : 0.0, w);
		data.x = data.x < 0.0 ? -1.0 - data.x : data.x;
		fx = mix(fx, data, w);
	}

	// Apply the two flow Jacobians in reverse to transport the gradient.
	vec2 bend1 = vec2(0.045, 0.037) * vec2(7.5, 6.8) * cos(wave1);
	vec2 bend2 = 0.012 * vec2(15.0, 13.0) * cos(wave2);
	vec2 gradient = slope + slope.yx * bend2.yx;
	gradient += gradient.yx * bend1.yx;
	float z = sqrt(max(h, 0.0));
	vec3 n = normalize(vec3(gradient, z + 0.00012));
	vec4 layers = pigment_layers(uv, n, z);
	float aa = 0.54 * length(fwidth(n));
	float width = max(fwidth(h), 1e-7);
	float coverage = smoothstep(-0.55 * width, 0.55 * width, h);
	vec3 result = vec3(0.0);
	float opacity = 0.0;

	if (aura > 0.0001 || coverage > 0.0) {
		vec3 source = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
		result = atmosphere(source, uv, aura, warmth, h);
		if (coverage > 0.0) {
			vec3 surface = molten(uv, n, z, fx, tool, aa, layers);
			surface += air(uv - n.xy * 0.036, 18.0, 0.025, 0.087, 0.012) * 0.37;
			surface += air(uv - n.xy * 0.084, 40.0, 0.037, 0.072, 0.018) * 0.14 * n.z;
			if (light_mode) {
				surface = mix(surface, sqrt(surface) * vec3(1.05, 0.96, 1.06), 0.49);
			}
			vec3 lens = textureLod(screen_texture, SCREEN_UV - n.xy * SCREEN_PIXEL_SIZE * 2.0, 0.0).rgb;
			result = mix(result, mix(mix(source, lens, 0.24), surface, light_mode ? 0.75 : 0.96), coverage);
		}
		result += flare * (light_mode ? 0.32 : 0.68);
		opacity = presence * legibility(source, SCREEN_UV, SCREEN_PIXEL_SIZE);
	}
	COLOR = vec4(result, opacity * COLOR.a);
}
