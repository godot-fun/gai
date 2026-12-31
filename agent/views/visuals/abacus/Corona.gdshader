shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Solar.gdshaderinc"

// Open three different lengths of engraved sun blade per spindle.
// The central blade leads, then the two side blades swing out on pivots.
vec3 sun_blades(float r, float a, float t, float pixel) {
	if (r < 3.4 || r > 8.8 || t <= 0.0) { return vec3(0.0); }
	float turn = 1.0 - exp(-4.4 * t);
	float angle = polarity * (a - bearing) + 0.68 * (turn - 1.0) - 0.046 * (r - 4.1);
	float count = angle * 27.0 / TAU;
	float sector = round(count);
	float local = (count - sector) * TAU / 27.0;
	float center = 1.0 - abs(mod(sector + 1.0, 3.0) - 1.0);
	float step_out = max(0.0, t - 0.047 * (1.0 - center) - 0.046);
	float reach = (1.0 - exp(-9.8 * step_out)) * (1.0 + 0.268 * sin(step_out * 12.1) * exp(-3.35 * step_out));
	float height = (1.75 + 1.46 * center) * reach;
	float x = (r - 3.62) / max(0.01, height);
	if (x < 0.0 || x > 1.0) { return vec3(0.0); }
	float v = local * r;
	float edge = pow(max(0.0, sin(PI * x)), 0.75);
	float width = (0.236 + 0.216 * center) * edge * (1.31 - 0.87 * x) * smoothstep(0.0, 0.91, reach);
	float y = abs(v);
	float shape = y - width;
	float metal = 1.0 - smoothstep(-pixel, pixel, shape);
	float spine = line(v, 0.008, pixel);
	float bevel = line(shape, 0.017, pixel) + 0.57 * line(shape + 0.051 * edge, 0.007, pixel);
	float ridge = line(y - 0.54 * width * sin(x * PI), 0.006, pixel);
	float etch = (0.4 + 0.6 * sin(79.0 * x + y * 19.0)) * metal;
	float fire = pow(0.5 + 0.5 * sin(9.0 * a - x * 6.0 + 7.3 * t), 5.0);
	float spec = exp(-18.0 * abs(x - (3.6 * t - 0.53)));
	vec3 jade = mix(vec3(0.005, 0.148, 0.24), MOON, 0.13 + 0.16 * fire);
	vec3 light = mix(FIRE, WHITE, 0.34 + 0.53 * fire);
	vec3 enamel = jade * metal * (0.21 + 0.16 * etch + 0.14 * center);
	vec3 fillet = light * (0.41 * bevel + 0.25 * ridge + 0.43 * spine * metal) * (0.63 + fire + spec);
	float drop = length(vec2(y * 1.92, (x - 0.47) * height));
	fillet += SUN * line(drop - 0.104, 0.013, pixel) * center;
	fillet += vec3(1.0, 0.09, 0.016) * exp(-13.2 * drop) * center;
	return (enamel + fillet) * smoothstep(0.0, 0.14, t) * (1.0 - smoothstep(0.69, 1.51, t));
}

// Cirrus curls around a low-pressure eye. Warp Cartesian coordinates
// before sampling so the turbulence has no break across the polar seam.
vec3 vortex(vec2 p, float r, float a, float age, float pull, float burst) {
	vec2 unit = p / max(r, 0.001);
	float rush = 1.0 - exp(-age * 7.14);
	float spin = polarity * (0.36 * r - 0.92 * time - 1.26 * rush);
	vec2 curl = rot(spin) * unit;
	vec2 flow = curl * (r * 0.92 + 2.31 + pull * 1.64 - rush * 1.23);
	float f = smoke(flow + vec2(13.1, -2.74));
	float g = smoke(flow * 1.87 + 2.77 * f + 3.81);
	float ripple = 0.41 * sin(spin * 3.42 + 1.7 + 4.0 * g);
	float arc = polarity * a + 0.35 * r + 0.39 * f - time * 1.63 - rush * 1.63;
	float roll = 0.5 + 0.5 * cos(2.0 * arc + 0.28 * ripple);
	float ink = smoke(flow * 2.36 + vec2(2.4 * f, 2.3 * g) + ripple);
	float billow = 0.52 * f + 0.31 * g + 0.17 * ink;
	float seam = smoothstep(0.33, 0.83, billow + ripple * 0.08);
	float brush = exp(-9.21 * abs(seam - 0.543)) * (0.23 + 0.77 * ink);
	float brush2 = exp(-25.1 * abs(ink + 0.76 * f - 0.92)) * g;
	float radius = 3.21 + 0.64 * pull + 2.97 * rush;
	float edge = r - radius + 2.36 * (billow - 0.53) + ripple + 0.77 * roll;
	float cloud = (0.31 + 0.63 * seam + 0.42 * brush + 0.53 * brush2);
	float wall = exp(-abs(edge) * 0.93);
	float wake = smoothstep(2.21, 4.14, r) * exp(-0.22 * max(0.0, r - 4.41));
	float lobe = 0.5 + 0.5 * sin(arc + 0.84 + 0.125 * g);
	vec3 ember = mix(ICE * vec3(0.38, 0.76, 0.81), FIRE, smoothstep(0.23, 0.77, lobe));
	vec3 jewel = mix(MOON, SUN, smoothstep(0.16, 0.84, lobe));
	vec3 haze = ember * cloud * (0.22 + 0.78 * roll);
	haze += jewel * (0.18 * brush + 0.21 * brush2 + 0.31 * seam * seam);
	vec3 flare = jewel * exp(-abs(edge) * 4.67) * (0.31 * brush + 0.42 * brush2);
	return (haze * wall + flare + wake * haze * (0.19 + 0.28 * seam)) * (0.47 * pull + 1.51 * burst);
}

void fragment() {
	vec2 p = (UV - 0.5) * field - core;
	float pixel = max(fwidth(p.x), fwidth(p.y));
	float r = length(p);
	vec2 unit = p / max(0.001, r);
	float a = atan(p.y, p.x + 0.00001);
	float t = max(0.0, time);
	float pull = smoothstep(-1.16, -0.227, time) * (1.0 - smoothstep(0.0, 0.267, t));
	float burst = smoothstep(-0.025, 0.081, time) * exp(-max(0.0, t - 0.192) * 1.52);
	float eclipse = 0.86 * pull + 0.58 * burst;
	float collapse = smoothstep(-0.721, -0.041, time) * (1.0 - smoothstep(0.0, 0.13, t));
	float iris = 10.12 - 6.41 * collapse;
	float shutter = 1.0 - smoothstep(0.0, 0.72, abs(r - iris));
	vec3 ink = vec3(0.003, 0.013, 0.039);
	vec3 light = vortex(p, r, a, t, pull, burst) * (1.0 - 0.42 * collapse);
	float speed = 1.0 - exp(-t * 5.6);
	vec2 rays = rot(polarity * (-0.79 * speed + 0.09 * r + 0.63 * pull)) * unit;
	float cloud = noise_at(rays * 34.63 + 2.42);
	float fine = noise_at(rays * 153.18);
	float dust = pow(cloud * 0.53 + fine * 0.47, 4.2);
	float distance_to_rim = r - 3.97;
	float rays_long = exp(-0.31 * abs(distance_to_rim));
	float glow = exp(-1.91 * abs(distance_to_rim));
	float gate = smoothstep(-1.16, -0.04, distance_to_rim);
	vec3 warm = mix(polarity > 0.0 ? SUN : MOON, WHITE, 0.28 + 0.31 * fine);
	light += warm * rays_long * (0.26 + 2.91 * burst) * dust * (0.29 * pull + 1.28 * burst) * gate;
	light += MOON * shutter * (0.18 + dust) * collapse;
	light += warm * glow * (0.14 * pull + 0.91 * burst);
	light += sun_blades(r, a, t, pixel);
	// A lingering band of light still frames the dial after the wave leaves.
	float burn = 0.49 * exp(-abs(distance_to_rim) * 6.2) + 0.136 * glow;
	light += mix(MOON, SUN, 0.5 + 0.5 * sin(a * 2.0 + t * 4.53)) * burn * burst;
	if (daylight) {
		// Let night spread across the scroll like a wet brush. A uniform
		// fade would wash the ivory paper and the blue sky to grey.
		float night = smoothstep(-1.232, -0.37, time) * (1.0 - smoothstep(0.31, 1.31, t));
		float cloud_line = smoke(rot(0.21 * r - 0.28 * time) * p * 1.26 + vec2(6.18, 0.7 * time));
		float curl = smoke(2.53 * p + 4.5 * cloud_line - time);
		float contour = r + 2.14 * (cloud_line - 0.5) + 0.86 * (curl - 0.5);
		contour += 0.77 * sin(a * 2.0 + 0.8 * r - time * 2.9);
		float d = contour - mix(-2.45, 0.5 * length(field) + 2.96, night);
		float edge = 1.0 - smoothstep(-0.64, 0.61, d);
		eclipse = 1.0 - (1.0 - edge) * (1.0 - 0.52 * exp(-1.36 * abs(d)));
		ink += vec3(0.016, 0.092, 0.132) * (0.18 + cloud_line * 0.65);
		ink += vec3(0.067, 0.17, 0.22) * exp(-1.07 * abs(d)) * curl;
		light *= 0.128 + 0.872 * smoothstep(0.0, 0.79, eclipse);
		light += SUN * (0.41 * line(d, 0.017, 2.4 * pixel) + 0.56 * exp(-5.0 * abs(d))) * smoothstep(0.0, 0.25, night);
	}
	vec4 plume = emission(light);
	float alpha = plume.a + (1.0 - plume.a) * eclipse;
	vec3 result = mix(ink, plume.rgb, plume.a / max(0.001, alpha));
	COLOR = vec4(result, COLOR.a * alpha);
}
