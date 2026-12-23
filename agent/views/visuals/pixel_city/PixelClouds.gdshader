shader_type canvas_item;
render_mode unshaded;

uniform vec2 grid;
uniform float wind;
uniform float ridge_x;
uniform float rain;
uniform bool night;

float hash(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1., 0.)), f.x),
			mix(hash(i + vec2(0., 1.)), hash(i + 1.), f.x), f.y);
}

float ridge(float x, float layer) {
	vec2 p = vec2(x * 0.017, layer * 8.3);
	return noise(p) * 0.64 + noise(p * 2.3) * 0.21 + noise(p * 6.15) * 0.11 + noise(p * 13.0) * 0.04;
}

// Long level bases break into finer scallops and streaks at the windward edge.
float bank(vec2 p, float y, float cover) {
	vec2 a = vec2(p.x * 0.018, p.y * 0.037);
	a.x += a.y * 0.18;
	float cloud = noise(a) * 0.54 + noise(a * 2.29) * 0.25;
	cloud += noise(a * vec2(4.7, 6.8)) * 0.125 + noise(a * vec2(8.1, 13.7)) * 0.085;
	cloud += 0.085 * noise(p * vec2(0.08, 0.82));
	cloud += 0.16 * smoothstep(0.23, 0.38, y) + cover;
	return cloud - 0.38 * (1.0 - smoothstep(0.02, 0.19, y)) - 0.6 * smoothstep(0.392, 0.44, y);
}

void fragment() {
	vec2 p = floor(SCREEN_UV * grid);
	vec2 uv = (p + 0.5) / grid;
	float side = smoothstep(0.13, 0.58, abs(uv.x - 0.52));
	float y = uv.y;
	float x = p.x + ridge_x;
	vec4 c = vec4(0.);
	if (y > 0.285) {
		float far = 0.481 - ridge(x, 3.0) * 0.126 - side * 0.063;
		float mid = 0.512 - ridge(x + 0.5 * ridge_x, 7.0) * 0.127 - side * 0.058;
		float near = 0.541 - ridge(x + 0.8 * ridge_x, 13.0) * 0.107 - side * 0.045;
		if (y >= far) {
			c = vec4(night ? vec3(0.568, 0.369, 0.594) : vec3(0.684, 0.723, 0.761), 0.81);
		}
		if (y >= mid) {
			c = vec4(night ? vec3(0.339, 0.298, 0.532) : vec3(0.482, 0.639, 0.74), 0.96);
		}
		if (y >= near) {
			c = vec4(night ? vec3(0.236, 0.242, 0.459) : vec3(0.349, 0.563, 0.699), 1.);
		}
	}
	if (c.a < 0.1 && y < 0.45) {
		vec2 q = p + vec2(wind, 33.0);
		float coverage = side * 0.133 + rain * 0.210;
		float n = bank(q, y, coverage);
		float elevation = smoothstep(0.10, 0.39, y);
		float w = noise(q * vec2(0.021, 0.47));
		if (n > 0.697) {
			float below = bank(q + vec2(1.0, 2.0), y, coverage);
			float rim = (n < 0.725 || below < 0.684) ? 1.0 : 0.0;
			float shade = floor(clamp((n - 0.694) * 3.5, 0., 1.) * 4.) / 4.;
			if (night) {
				vec3 ink = mix(vec3(0.098, 0.126, 0.327), vec3(0.35, 0.253, 0.526), elevation);
				vec3 light = mix(vec3(0.31, 0.295, 0.59), vec3(1., 0.512, 0.625), elevation);
				c = vec4(mix(ink, light, (0.26 * (1. - shade) + 0.39 * rim) * (1. - rain)), 0.88);
			} else {
				vec3 light = mix(vec3(1., 0.983, 0.899), vec3(1., 0.821, 0.684), elevation);
				vec3 shadow = mix(vec3(0.558, 0.717, 0.891), vec3(0.68, 0.636, 0.777), elevation);
				float base = 0.19 * smoothstep(0.12, 0.26, y);
				float shade_step = clamp(shade + base + 0.58 * rain - rim * 0.27, 0., 1.);
				c = vec4(mix(light, shadow, shade_step), 0.98);
			}
		} else if (n + 0.116 * w > 0.722) {
			vec3 edge = night ? mix(vec3(0.48, 0.415, 0.72), vec3(1., 0.525, 0.624), elevation) : vec3(1., 0.955, 0.835);
			c = vec4(edge, 0.22 + 0.36 * elevation);
		}
	}
	COLOR = c;
}
