shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/semantic_black_hole/BlackHoleCommon.gdshaderinc"

uniform sampler2D rays : filter_linear, repeat_disable;
uniform sampler2D grains : filter_linear_mipmap, repeat_enable;

#include "res://agent/views/visuals/semantic_black_hole/BlackHoleTransfer.gdshaderinc"

// A material point turns faster near the hole. Crossfade two finite shearing
// intervals so that a run can last hours without winding the texture into noise.
vec3 streams(float azimuth, float lr, float speed, float cycle, float lod) {
	float time = (fract(cycle) - 0.5) * 5.4;
	float turn = azimuth - time * speed;
	vec2 v = vec2(cos(turn), sin(turn));
	vec2 uv = vec2(turn / TAU, lr + time * 0.031) + fract(floor(cycle) * vec2(0.73, 0.41));
	vec2 warp = textureLod(grains, uv.y * vec2(0.084, 0.14) + v * 0.022, 0.0).xy - 0.5;
	float swirl = 0.064 * warp.x + 0.047 * warp.y + 0.025 * sin(turn * 3.0 + lr * 9.0);
	uv.y += swirl;
	float gas = textureLod(grains, v * 0.041 + uv.y * vec2(0.18, 0.39), lod - 1.5).r;
	vec2 eddies = textureLod(grains, uv * vec2(1.0, 0.62), lod - 0.4).gb;
	uv.y += 0.017 * (gas + eddies.x - 1.0);
	float thread = textureLod(grains, uv * vec2(1.0, 2.4), lod + 1.1).r;
	float detail = textureLod(grains, uv * vec2(3.0, 5.3), lod + 2.4).a;
	float fibers = sin(uv.y * 287.0 + thread * 4.2 + eddies.y * 2.3);
	float fine = (detail - 0.5) * 0.58 + fibers * 0.135 * (1.0 - smoothstep(-1.1, 0.4, lod));
	return vec3(gas * 0.53 + eddies.x * 0.47, thread + fine, eddies.y);
}

// Match the variance of the pixel footprint with a Gaussian. Integrated
// brightness stays constant when a caustic is narrower than one pixel.
float lane_light(float distance_to_lane, float sharpness, float width) {
	float extent_in_lane = width * sharpness;
	float weight = inversesqrt(1.0 + extent_in_lane * extent_in_lane / 6.0);
	return weight * bell(distance_to_lane * sharpness * weight);
}

// Evaluate the same plasma at each successive disk crossing. Rays at the back
// of the hole reach us as an arch, with a fainter inverted image below the shadow.
vec4 disk_crossing(vec2 lookup, vec2 footprint, float phi, float order) {
	vec2 texel = 1.0 / vec2(textureSize(rays, 0));
	vec2 uv = lookup + vec2(0.0, order * (1.0 - texel.y) / 3.0);
	float inverse_r = textureLod(rays, uv, 0.0).r;
	float r = 0.38490018 / max(inverse_r, 0.028);
	if (r < 0.73 || r > 7.5) {
		return vec4(0.0);
	}
	// Differentiate the table in its own texels. Screen-space differences of the
	// filtered value produce a crawling 2x2 pattern across the thin lensed arcs.
	vec2 dx = vec2(texel.x * 0.5, 0.0);
	vec2 dy = vec2(0.0, texel.y * 0.5);
	vec2 gradient = vec2(
		textureLod(rays, uv + dx, 0.0).r - textureLod(rays, uv - dx, 0.0).r,
		textureLod(rays, uv + dy, 0.0).r - textureLod(rays, uv - dy, 0.0).r);
	float lr = log(r);
	float log_width = length(gradient * footprint / texel) / inverse_r;
	float width = r * log_width;
	// 64 noise samples per unit, with margin for the displacement in streams().
	float lod = log2(max(log_width * 96.0, 0.0625));
	float speed = 2.04 / (r * sqrt(r));
	float cycle = orbit_time / 5.4;
	vec3 flow_a = streams(phi, lr, speed, cycle, lod);
	vec3 flow_b = streams(phi, lr, speed, cycle + 0.5, lod);
	vec3 flow = mix(flow_b, flow_a, smoothstep(0.0, 0.5, 0.5 - abs(fract(cycle) - 0.5)));

	float approach = cos(phi) / sqrt(r);
	float hot = smoothstep(0.97, 1.7, r) * (1.0 - smoothstep(2.75, 5.7, r));
	float drift = 0.68 * (flow.x - 0.5) + 0.25 * (flow.z - 0.5);
	float inner = smoothstep(0.86, 1.51, r + drift * 0.36);
	float outer = 1.0 - smoothstep(2.4, 6.2 + drift * 3.8, r);
	float lane = r + drift * 0.27 + 0.067 * sin(3.0 * phi + 6.0 * lr - orbit_time);
	float bands = 0.105 + 0.70 * lane_light(lane - 1.54, 5.9, width) + 0.43 * lane_light(lane - 2.1, 3.9, width);
	bands += 0.31 * lane_light(lane - 3.2, 3.1, width) + 0.21 * lane_light(lane - 4.4, 5.3, width);
	float texture_energy = exp2((flow.x - 0.5) * 4.45 + (flow.y - 0.5) * 3.75 + (flow.z - 0.5) * 1.7);
	float density = inner * outer * bands * texture_energy;
	// Two uneven flares drift through the gas and are visible in its other images.
	float front = 1.0 - cos(phi - 0.49 * orbit_time + 0.4);
	float back = 1.0 - cos(phi - 0.25 * orbit_time - 1.94);
	float flare = lane_light(lane - 2.59, 4.1, width) * exp(-front * 13.0);
	flare += 0.77 * lane_light(lane - 4.05, 5.0, width) * exp(-back * 9.0);
	density += flare * (0.46 + 1.8 * reasoning_density) * texture_energy;
	float power = density * (1.45 + 1.04 * disk_energy) * exp2(1.16 * approach);
	power *= 1.0 / (1.0 + order * 0.93);

	vec3 amber = mix(vec3(1.0, 0.093, 0.035), vec3(1.0, 0.42, 0.11), hot);
	vec3 blue = mix(vec3(0.19, 0.12, 1.0), ice(), hot);
	vec3 hue = mix(amber, blue, smoothstep(-0.12, 0.36, approach + (r - 2.4) * 0.065));
	hue = mix(hue, vec3(1.0, 0.79, 0.48), 0.52 * bell((r - 1.59) * 2.42));
	hue = mix(hue, vec3(1.0, 0.95, 0.81), smoothstep(1.1, 4.4, power) * 0.72);
	return vec4(hue * power, 1.0 - exp(-density * 2.8));
}

vec3 accretion(vec2 p, float b, float px) {
	vec2 n = p / max(b, 0.00001);
	float delta = b - 1.0;
	float ray = 0.5 + 0.5 * sign(delta) * sqrt(abs(delta) / (1.0 + abs(delta)));
	float tilt = tan(inclination);
	float sweep = atan(tilt, n.y);
	float phi = atan(cos(sweep), sin(sweep) * n.x * cos(inclination) + 0.00001);
	float row = 1.0 / float(textureSize(rays, 0).y);
	vec2 lookup = vec2(ray, sweep / (3.0 * PI) * (1.0 - row) + 0.5 * row);
	// Impact and sweep vary along perpendicular directions in the image.
	float radial = 0.25 / (sqrt(max(abs(delta), px * 0.33)) * pow(1.0 + abs(delta), 1.5));
	float angular = tilt * n.x / ((tilt * tilt + n.y * n.y) * max(b, 0.001));
	vec2 footprint = px * vec2(radial, angular * (1.0 - row) / (3.0 * PI));
	vec4 primary = disk_crossing(lookup, footprint, phi, 0.0);
	vec3 light = primary.rgb;
	if (b < 3.0) {
		vec4 secondary = disk_crossing(lookup, footprint, phi + PI, 1.0);
		vec4 third = disk_crossing(lookup, footprint, phi, 2.0);
		light += (secondary.rgb + third.rgb * (1.0 - secondary.a)) * (1.0 - primary.a);
	}
	float width = max(px * 0.86, 0.009);
	float rim = bell(delta / width) * 3.1 + exp(-abs(delta) * 25.0) * 0.59;
	vec2 knot = rotate_by(n, -orbit_time * 0.9);
	float spark = bell(length(knot - vec2(1.0, 0.0)) * 2.7);
	rim += (0.34 + 1.9 * spark) * exp(-abs(delta) * 12.0);
	vec3 photon = mix(vec3(1.0, 0.42, 0.12), vec3(0.37, 0.78, 1.0), smoothstep(-0.6, 0.65, n.x));
	light += photon * rim * (0.93 + 0.45 * n.x) * (1.0 - primary.a * 0.80);
	return light;
}

// Thread the cooler, diffuse outer gas around the plane. Leave plenty of space
// between the arms, and no haze in the shadow or outside the field.
vec3 vapor(vec2 p, float b) {
	vec2 q = rotate_by(p, 0.62 * log(0.5 + b) - 0.99);
	float height = p.y + 0.048 * sin(p.x * 1.8 + age * 0.17);
	vec2 uv = q * vec2(0.022, 0.046) + vec2(0.004 * age, 0.0);
	vec2 warp = textureLod(grains, uv, 0.0).rg - 0.5;
	uv += 0.012 * warp;
	float w = textureLod(grains, uv * 2.2, 0.0).b;
	w = 0.48 * w + 0.30 * textureLod(grains, uv * 4.8, 0.0).r
			+ 0.15 * textureLod(grains, uv * 12.5, 0.0).g + 0.07 * textureLod(grains, uv * 32.0, 0.0).a;
	float cloud = exp2((w - 0.5) * 6.4 + warp.x * 1.3);
	float falloff = smoothstep(1.05, 2.7, b) * (1.0 - smoothstep(4.3, 7.8, b));
	float intensity = cloud * falloff * bell(height * 0.53 + warp.y * 0.52);
	vec3 gas = mix(vec3(0.72, 0.088, 0.016), vec3(0.055, 0.20, 0.92), smoothstep(-2.2, 1.7, q.x));
	return gas * intensity * (0.051 + 0.062 * reasoning_density);
}

// A collimated blue core, wound filaments and a slower copper counterjet.
// Density travels out along the field instead of flashing once per token.
vec3 jets(vec2 p, float px) {
	float h = abs(p.y);
	float side = sign(p.y);
	float d = h - horizon;
	float reach = jet_reach() * (0.60 + 0.40 * jet_energy);
	if (d < -0.014 || h > reach || abs(p.x) > 0.21) {
		return vec3(0.0);
	}
	float width = 0.009 + 0.015 * exp(-35.0 * d) + d * 0.095;
	float x = (p.x - jet_midline(d, side)) / width;
	float z = 3.1 * d - 1.30 * age;
	vec2 turbulence = textureLod(grains, vec2(x * 0.024, z * 0.13), 0.0).rg - 0.5;
	float phase = d * 47.0 - age * 7.8 + side;
	float braid = (0.75 + 0.36 * sin(phase * 0.37)) * sin(phase);
	float knots = 0.61 + 0.34 * cos(z * 17.0 + sin(z * 7.1)) + 0.45 * turbulence.x;
	float center = x - 0.15 * braid + 0.08 * turbulence.y;
	float core = bell(center / max(0.12, 1.2 * px / width)) * 3.6 + 0.48 * bell(x);
	float wire = bell((x - braid + 0.14 * turbulence.x) * 7.2);
	wire += bell((x + braid - 0.12 * turbulence.y) * 9.2) * 0.84;
	wire += 0.87 * bell((x - 1.42 * braid - 0.22 * sin(phase)) * 12.0);
	float gas = bell(x * 0.52) * exp2(2.5 * turbulence.y + turbulence.x);
	vec3 hue = jet_color(side);
	vec3 tint = mix(hue, vec3(0.31, 0.94, 1.0), side < 0.0 ? 0.65 : 0.0);
	vec3 light = mix(tint, vec3(1.0, 0.95, 0.83), 0.58) * core * knots;
	light += hue * gas * 0.46 + tint * wire * (0.62 + knots);
	light += tint * (exp(-length(vec2(p.x, d)) * 65.0) * 2.64);
	float falloff = smoothstep(-0.012, 0.005, d) * (1.0 - smoothstep(horizon + 0.06, reach, h));
	return light * falloff * jet_energy * (side < 0.0 ? 1.53 : 1.04);
}

void fragment() {
	vec2 p = (UV - 0.5) * extent;
	vec2 plane = to_disk(p);
	float px = max(SCREEN_PIXEL_SIZE.x, SCREEN_PIXEL_SIZE.y);
	float r = length(p);
	float b = r / horizon;
	vec3 light = vec3(0.0);
	if (b < 8.4 && completion < 0.60) {
		light = accretion(plane / horizon, b, px / horizon);
		light += vapor(plane / horizon, b);
		light *= smoothstep(0.0, 0.38, age) * (0.42 + disk_energy * 0.68);
		light *= (1.0 + 0.72 * collapse()) * (1.0 - smoothstep(0.545, 0.60, completion));
	}
	if (jet_energy > 0.002) {
		light += jets(plane, px) * (1.0 - smoothstep(0.0, 0.36, completion));
	}
	if (gate_open + success_return > 0.002) {
		light += transfer(p, r, px) * (1.0 - smoothstep(0.0, 0.26, completion));
	}
	if (failure_shock > 0.0) {
		light += fracture(p, r, light, px);
	}
	COLOR = vec4(1.0 - exp(-light * 0.56), 1.0);
}
