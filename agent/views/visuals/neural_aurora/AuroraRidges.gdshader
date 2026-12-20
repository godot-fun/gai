shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"

varying flat float layer;
varying vec2 terrain_uv;
varying float summit;
varying float steepness;

// Six profiles in world space. Samples at fixed world positions stay put
// during a long dolly, even where parallax reveals a previously hidden valley.
float ridge_height(float x, float z, float id) {
	float seed = voyage.z * 43.7 + id * 4.31;
	vec2 p = vec2(x * (3.46 - 1.7 * z) + seed, seed);
	float b = turbulence(p);
	float rough = noise(p * 38.1);
	float n = turbulence(p * 8.9 + vec2(0.0, b));
	float crag = 1.0 - abs(2.0 * noise(p * 2.04) - 1.0);
	float h = b * 0.79 + square(crag) * 0.21 + 0.21 * n + 0.046 * rough;
	if (topography == 1) {
		h = 0.26 * h + 0.52 * smoothstep(0.38, 0.63, b) + 0.17 * n;
	} else if (topography == 2) {
		h = 0.21 + square(b) * 0.89 + 0.14 * (1.0 - abs(2.0 * n - 1.0)) + 0.035 * rough;
	} else if (topography == 3) {
		h = 0.46 * h + 0.56 * smoothstep(0.38, 0.47, noise(p * 1.6));
	} else if (topography == 4) {
		h = 0.72 * b + 0.53 * square(crag) + 0.061 * rough;
	} else if (topography == 5) {
		h = 0.42 * h + 0.51 * square(0.5 + 0.5 * sin(4.0 * p.x + 1.89 * b));
	}
	if (subject == DUNES && z > 0.22) {
		h = 0.28 + 0.39 * noise(p) + 0.32 * sin(p.x * 2.7 + 0.61 * b);
	}
	float valley = smoothstep(0.0, 0.78, abs(x - 0.24 + 0.195 * sin(seed)));
	float view = 0.47 + 0.71 * valley;
	float scale = 1.0;
	if (subject == TUNDRA || subject == BEACON) {
		view = 0.58 + 0.65 * valley;
		scale = subject == TUNDRA ? 1.21 : 0.89;
	}
	if (subject == CITY || subject == ISLES || subject == AIRSHIP) {
		scale = 0.62;
	}
	if (subject == GROVE) { scale = 0.5; }
	float foot = 0.047 - z * 0.068;
	float massif = max(0.0, h - 0.22) * (0.437 - z * 0.216);
	float height = max(0.005, foot + scale * view * massif + (1.0 - z) * 0.051);
	return (0.535 - 0.535 * exp(-height * 2.34)) * scale_y();
}

void vertex() {
	layer = float(INSTANCE_ID);
	float depth = layer * 0.2;
	float parallax = 0.21 + 0.51 * depth;
	float world_x = (UV.x - 0.5) * extent.x;
	float x = scene_point(vec2(world_x, 0.0), parallax).x;
	summit = ridge_height(x, depth, layer);
	steepness = (ridge_height(x + 0.004, depth, layer) - summit) * 153.0;
	float v = max(0.0, 1.0 - UV.y);
	float y = -v * summit;
	terrain_uv = vec2(x, y);
	VERTEX = project_point(terrain_uv, parallax) * span;
}

void fragment() {
	float z = layer * 0.2;
	vec2 p = terrain_uv;
	float depth = max(0.0, summit + p.y);
	vec2 tex = (p + layer + voyage.z) * vec2(14.73, 10.64);
	float channel = turbulence(tex + 1.36 * sin(tex.y));
	float stone = turbulence(tex * vec2(7.8, 4.37) + 3.98 * channel);
	float grit = noise(tex * 68.5);
	float strata = steepness * exp(-depth * 12.0) * 1.58;
	float face = 0.5 + 0.5 * tanh(strata + 4.12 * stone + 2.64 * channel - 3.15);
	float sunward = exp(-abs(p.x - 0.319) * 2.7);
	float deep = smoothstep(0.0, 0.24, depth);
	vec3 fade = mix(air.rgb, daystar.rgb, 0.73 * sunward);
	vec3 haze = mix(nightside.rgb, fade, 1.0 - 0.83 * z);
	vec3 color = haze * (0.076 + 0.094 * (1.0 - z));
	float mist = (1.0 - z) * (0.68 + 0.54 * channel);
	color += fade * mist * (0.082 + 0.28 * deep + 0.086 * sunward);
	color *= 0.6 + 0.3 * face + 0.136 * stone + 0.085 * channel;
	vec3 rock = mix(air.rgb, daystar.rgb, 0.086 + 0.59 * sunward);
	color += rock * (0.022 + 0.074 * face) * (0.37 + 0.27 * grit + 0.9 * square(stone)) * (1.0 - deep);
	if (subject == TUNDRA || (topography == 2 && subject != DUNES)) {
		float snowline = -p.y - 0.111 + (stone - 0.5) * 0.127 + (channel - 0.5) * 0.192;
		float snow = smoothstep(0.003, 0.094, snowline + grit * 0.031);
		color += mix(air.rgb, vec3(0.84, 0.91, 1.0), face) * snow * (0.027 + 0.32 * face) * (0.49 + 0.48 * stone);
	}
	float sunlight = 0.27 + 0.67 * sunward + 0.43 * face;
	color += mix(air.rgb, daystar.rgb, 0.38 + 0.59 * sunward) * exp(-depth * (117.0 - 44.0 * channel)) * sunlight * (0.064 + 0.14 * (1.0 - z));
	color += daystar.rgb * exp(-depth / max(0.0016, fwidth(depth))) * sunlight * (0.037 + 0.136 * stone);
	if (subject == DUNES) {
		vec3 sand = mix(jewel.rgb, daystar.rgb, 0.76) * (0.047 + 0.36 * face) * (0.37 + 0.46 * grit);
		color = mix(color, sand, 0.42 * z + 0.22);
	}
	if (subject == ISLES) {
		color = mix(color, fade * (0.19 + 0.12 * stone), smoothstep(-0.12, 0.0, p.y));
	}
	COLOR = vec4(radiance(color * 0.53, FRAGCOORD.xy), 0.0);
}
