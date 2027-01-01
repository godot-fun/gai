shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

#include "Light.gdshaderinc"
#include "Ocean.gdshaderinc"

uniform bool sand;
varying vec3 point;
varying vec3 facing;
varying float elevation;

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = mat3(MODEL_MATRIX) * NORMAL;
	elevation = VERTEX.y;
	if (sand) {
		point.y = bed(point.xz);
	} else {
		// Fragments of the same masonry as on the surface. The bays
		// have settled at different angles and the lamps are gone.
		if (abs(UV2.x) > 2.5 || UV.x == 6.0) {
			point = vec3(0.0, -100.0, -20.0);
		}
		float fracture = textureLod(grain, point.xy * 0.037, 0.0).r - 0.5;
		point += vec3(fracture * 0.17, fracture * 0.48, 0.0);
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(point, 1.0);
}

void fragment() {
	vec3 ray = point - CAMERA_POSITION_WORLD;
	vec3 normal = sand ? normalize(cross(dFdx(point), dFdy(point))) : normalize(facing);
	if (sand && normal.y < 0.0) {
		normal = -normal;
	}
	vec2 uv = point.xz + point.y * vec2(0.44, -0.32);
	float coarse = texture(grain, uv * vec2(0.047, 0.023)).r;
	float silt = texture(grain, uv * 0.23 + 0.057 * coarse).r;
	float glow = caustic(uv * 0.039, dive_time);
	float light = max(dot(normal, normalize(vec3(0.36, 0.76, -0.64))), 0.0);
	float haze = smoothstep(10.0, 83.0, -ray.z);
	float beam = texture(grain, vec2(0.015 * point.x + 0.013 * dive_time, 0.029 * point.z)).r;
	vec3 slate = day ? vec3(0.004, 0.189, 0.281) : vec3(0.016, 0.058, 0.155);
	vec3 aqua = day ? vec3(0.12, 0.51, 0.56) : vec3(0.034, 0.29, 0.37);
	vec3 rock = mix(slate, aqua, (coarse * 0.7 + silt * 0.3) * (0.24 + 0.91 * light));
	rock *= 0.31 + 0.79 * beam;
	float echo = tide_light(point);
	if (!sand) {
		float crown = smoothstep(2.4, 6.9, elevation);
		float metal = 1.0 - smoothstep(0.1, 0.23, abs(UV.x - 1.0));
		float shell = smoothstep(0.48, 0.74, 0.46 * coarse + 0.54 * silt);
		rock *= 0.71 + 0.27 * crown;
		rock += vec3(0.13, 0.38, 0.41) * metal * (0.31 + shell) * (0.62 + light);
		rock += brass_light() * step(1.9, UV.x) * step(UV.x, 2.1) * (0.32 + shell + 0.86 * echo) * (0.4 + crown);
		rock += brass_light() * smoothstep(6.3, 7.98, elevation) * 0.34 * echo;
	}
	rock += mix(vec3(0.12, 0.96, 0.87), brass_light(), coarse) * echo * (0.038 + 0.63 * glow + 0.82 * smoothstep(0.73, 0.91, silt));
	rock += vec3(0.03, 0.64, 0.71) * glow * (0.18 + 0.82 * light) * beam * 0.79;
	rock += vec3(0.38, 0.85, 1.0) * smoothstep(0.78, 0.92, silt) * 0.45;
	vec3 water = ocean_haze(normalize(ray).y + 0.13);
	water += (day ? vec3(0.066, 0.12, 0.15) : vec3(0.009, 0.064, 0.123)) * (0.25 + beam);
	ALBEDO = mix(rock, water, 0.17 + 0.83 * haze);
}
