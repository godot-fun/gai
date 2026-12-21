// The material between large captures has its own distribution of orbital
// periods. Tilt a piece about the direction in which it is falling and heat
// its leading edge as it crosses the disk.
shader_type canvas_item;
render_mode blend_premul_alpha, unshaded;

#include "res://agent/views/visuals/event_horizon/eh_capture.gdshaderinc"

uniform vec2 u_rain;

varying vec4 body;
varying vec4 illum;
varying vec2 material_uv;
varying vec3 stone_uv;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float f = seed.y;
	float mass = seed.z;
	float lane = fract(f * 43.19 + mass * 78.2);
	float speed = 0.086 + 0.13 * fract(f * 27.6 + 11.4 * mass);
	float cycle = u_rain.x * speed + 3.0 * f;
	float epoch = floor(cycle);
	float phase = 1.45 * fract(cycle) - 0.2;
	float incident = TAU * fract(11.4 * lane + 0.618 * epoch);
	float hand = incident > 1.58 && incident < 4.7 ? 1.0 : -1.0;
	// A diffuse component, and two broad feeder lanes above and below the disk.
	float stream = step(0.28, f);
	float azimuth = PI + sign(lane - 0.5) * (0.38 + 0.19 * sin(epoch * 1.7 + seed.x));
	azimuth += (fract(f * 15.73) - 0.5) * (0.17 + 0.82 * lane);
	float angle = mix(incident, azimuth, stream);
	float sense = mix(hand, sign(lane - 0.5), stream);
	vec4 orbit = vec4(phase, angle, 0.0, sense * (0.18 + 0.81 * mass));
	vec2 p = fall_point(orbit, phase);
	vec2 delta = fall_point(orbit, phase + 0.002) - p;
	vec2 tangent = normalize(delta + vec2(1e-6));
	vec2 normal = vec2(-tangent.y, tangent.x);
	float radius = length(p);
	float hot = 1.0 - smoothstep(0.94, 4.7, radius);
	float size = (0.014 + 0.099 * pow(mass, 6.0)) * (0.91 + 0.31 * lane);
	// With the main collapse, stretch the grains in their own direction
	// of travel. Keep the outer field visibly falling into the bright rim.
	float surge = u_rain.y;
	float speed_px = min(0.34, length(delta) * (0.75 + 1.2 * lane) * (0.85 + 1.86 * surge));
	float fade = smoothstep(-0.2, 0.14, phase) * (1.0 - smoothstep(1.01, 1.2, phase));
	float spin = 13.0 * f + u_rain.x * (0.68 + lane * 1.4) + 2.0 * hot;
	float power = 0.71 + 0.29 * sin(spin);
	float trail = 0.0;
	vec2 extent;
	vec2 uv = UV * 2.0 - 1.0;
	if (seed.w < 0.5) {
		float width = max(1.35, u_shadow * size * (1.0 - 0.66 * hot));
		extent = width * vec2(1.0 + 2.1 * hot * hot, 0.67 + 0.51 * f);
		// A short piece of the orbital tangent behind each rock is reserved
		// for ablated dust. Shorten the wake on the tight inner turn.
		float friction = smoothstep(1.03, 2.25, radius) * (1.0 - smoothstep(2.9, 6.7, radius));
		trail = (0.52 + 3.7 * friction + 1.86 * surge) * (0.22 + 0.78 * mass);
		uv.x -= (1.0 - UV.x) * trail;
	} else {
		float width = u_shadow * (0.003 + 0.006 * mass * mass);
		float half_width = max(1.16, width);
		extent = vec2(half_width + speed_px * u_shadow, half_width);
		power *= (0.07 + pow(mass, 4.0)) * width / half_width * (1.0 + 0.57 * surge);
	}
	VERTEX = u_center + p * u_shadow + mat2(tangent, normal) * (uv * extent);
	body = vec4(hot, power, fade * u_gain, seed.w);
	vec2 source = -normalize(p);
	illum = vec4(dot(tangent, source), dot(normal, source), lane, f);
	stone_uv = vec3(uv, trail);
	material_uv = mat2(bearing(spin), bearing(spin + PI * 0.5)) * uv;
}

void fragment() {
	vec2 uv = stone_uv.xy;
	vec2 pixel = FRAGCOORD.xy / u_size;
	float radius = length(FRAGCOORD.xy - u_center) / u_shadow;
	vec4 bh = texture(bh_tex, pixel);
	float gate = at_horizon(radius) * body.z * (1.0 - 0.78 * smoothstep(0.38, 0.93, illum.z) * bh.a);
	gate *= lane_visibility(bh.rgb, radius) * smoothstep(0.89, 1.18, radius);
	float heat = body.x;
	vec3 fire = fire_color(illum.w, heat * 0.53 + 0.1);
	float alpha = 0.0;
	vec3 col;
	if (body.w < 0.5) {
		// The boulder splits along a rotating fault before the two pieces
		// dissolve. Their exposed edges stay hot as the gap opens.
		vec2 coord = material_uv * vec2(0.91 + 0.27 * illum.z, 1.06);
		float tear = smoothstep(0.12, 0.69, heat);
		float seam = coord.x + 0.13 * sin(6.0 * coord.y + 3.0 * illum.z);
		float gap = 0.26 * tear;
		coord.x -= sign(seam) * gap;
		coord *= 1.0 + 0.35 * tear;
		vec3 ore = textureLod(noise_tex, coord * 0.26 + illum.zw * 5.0, 1.9).rgb;
		vec2 pits = textureLod(noise_tex, coord * 0.53 + ore.gb * 0.16, 2.6).rg;
		float shape = max(abs(coord.y), dot(abs(coord), vec2(0.86, 0.52)));
		float cut = max(shape, abs(dot(coord, vec2(illum.z - 0.63, -0.97))));
		float d = cut + 0.28 * (ore.x - 0.46) + 0.18 * (ore.y - 0.4) + 0.1 * (pits.x - 0.4);
		float solid = 1.0 - smoothstep(0.64, 0.9, heat);
		float cover = 1.0 - smoothstep(0.71, 0.93, d);
		float open = abs(seam) - gap;
		cover *= mix(1.0, smoothstep(-0.052, 0.084, open), tear);
		vec2 facet = uv + vec2(ore.g - 0.35, pits.y - 0.38) * 0.62;
		float sun = clamp(dot(illum.xy, facet), 0.0, 1.0);
		float limb = smoothstep(0.36, 0.87, d);
		float crust = (0.05 + 0.98 * pits.x) * (0.13 + 1.4 * ore.y);
		vec3 surface = vec3(0.015, 0.035, 0.085) * crust;
		float melt = heat * heat * (0.28 + 2.1 * ore.y);
		surface += fire * tear * (0.46 + 1.48 * ore.r) * exp(-abs(open) * 8.5);
		surface += fire * ((0.14 + 2.14 * limb) * sun * sun * body.y + melt);
		surface += vec3(0.37, 0.67, 1.0) * limb * sun * sun * 0.25;
		float glow = exp(-abs(0.78 - d) * 4.5) * sun * (0.08 + 0.44 * heat);
		col = (surface * cover + fire * glow) * solid;
		alpha = cover * solid;

		float t = clamp((-uv.x - 0.28) / (stone_uv.z + 0.64), 0.0, 1.0);
		float curl = sin(t * 7.3 + illum.z * 14.0 - u_rain.x * 6.0);
		float width = max(0.17, 0.69 - t * 0.44);
		float y = (uv.y + t * (0.36 * curl + 0.21 * (pits.y - 0.35))) / width;
		float tail = smoothstep(0.0, 0.16, t) * (1.0 - smoothstep(0.17, 1.0, t));
		float dust = 0.04 + 1.5 * pits.y * pits.y + 0.07 * curl;
		col += fire * tail * (exp(-y * y) + 0.8 * exp(-abs(y) * 5.0)) * dust * (0.12 + 0.7 * heat);
	} else {
		float streak = (1.0 - abs(uv.x)) * exp(-uv.y * uv.y * 4.1);
		col = mix(fire, vec3(1.0, 0.78, 0.45), 0.2) * body.y * streak * (0.29 + 0.81 * heat);
	}
	COLOR = vec4(col, alpha) * gate;
}
