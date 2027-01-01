shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "Light.gdshaderinc"
#include "Ocean.gdshaderinc"

varying vec3 sight;

void vertex() {
	sight = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
}

void fragment() {
	vec3 dir = normalize(sight);
	vec3 sun = normalize(vec3(0.114, 0.562, -1.0));
	float gap = length(dir - sun);
	float t = dive_time;
	vec2 q = dir.xy / max(0.05, -dir.z);
	vec3 water = ocean_haze(dir.y + 0.09);
	float d = 1.0 / max(dir.y, 0.048);
	vec2 uv = (dir.xz * d + CAMERA_POSITION_WORLD.xz * 0.079) * vec2(0.109, 0.196);
	vec2 wind = vec2(0.006, 0.013) * t;
	float waves = texture(grain, uv * 0.55 + wind).r;
	float fleck = texture(grain, uv * 3.7 - wind + 0.13 * waves).r;
	float foam = texture(grain, uv * 1.35 + 0.19 * waves + wind * 1.3).r;
	float crest = smoothstep(0.38, 0.74, 0.28 * waves + 0.44 * foam + 0.28 * fleck);
	float crests = caustic(uv * 1.61, dive_time);
	float overhead = smoothstep(0.043, 0.59, dir.y);
	vec3 top = mix(day ? vec3(0.01, 0.37, 0.48) : vec3(0.008, 0.071, 0.23), ocean_light(), crest);
	top += ocean_light() * 0.47 * crests;
	water = mix(water, top, overhead * (0.34 + 0.67 * exp(-gap * 1.46)));
	// Shafts share an origin at the moving surface and lose contrast
	// with depth. Two octaves travel in opposite directions.
	float u = (q.x - 0.114) / max(0.092, 0.705 - q.y);
	float shaft = texture(grain, vec2(0.079 * u + 0.007 * t, 0.52 + 0.006 * t)).r;
	float fine = texture(grain, vec2(0.337 * u - 0.019 * t, 0.42)).r;
	float beam = smoothstep(0.30, 0.80, shaft * 0.73 + fine * 0.27);
	vec3 light = mix(vec3(0.01, 0.55, 0.96), ocean_light(), 0.24 + overhead * 0.69);
	float falloff = exp(-gap * 1.68) * (1.0 - 0.64 * overhead);
	water += light * (beam * 0.74 + 0.37 * fine + 0.15 * waves * overhead) * falloff;
	water += ocean_light() * (0.68 * exp(-gap * 4.23) + 1.77 * exp(-gap * 19.0)) * (0.58 + 0.96 * foam);
	float mist = texture(grain, dir.xy * 0.22 + wind * 0.41).r;
	water += vec3(0.082, 0.06, 0.23) * mist * (0.15 + 0.34 * max(0.0, -dir.y));
	ALBEDO = water;
}
