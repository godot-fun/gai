shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

#include "Light.gdshaderinc"
#include "Fluke.gdshaderinc"

uniform vec3 boat;
uniform float distance_along;
uniform int lantern_count;
uniform int ember_count;
uniform int wake_start;
uniform mat4 leader;
varying flat vec4 glow;
varying flat float lantern;
varying flat float ribbon;

vec3 wake_point(float age, float side) {
	float t = beat_time(swim_time - age * 3.14, 0.0);
	vec3 p = fluke(vec3(-0.543, 0.011, side * 0.15), t);
	p.x -= age * 1.10;
	p.y += age * (0.04 + 0.099 * cos(7.1 * age + side * 1.56));
	p.z += side * age * 0.13 * sin(6.7 * age + 0.31);
	return p;
}

vec3 random_point(float index) {
	vec3 p = fract(vec3(index) * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.xxy + p.yzz) * p.zyx);
}

// Quads live in gallery space and test against the columns. The first
// four per bay correspond to the two pendants and their reflections.
void vertex() {
	int index = INSTANCE_ID;
	lantern = index < lantern_count ? 1.0 : 0.0;
	ribbon = 0.0;
	vec3 center;
	float size;
	if (lantern > 0.5) {
		float z = (float(index / 4 + 1) - travel / span) * span;
		vec2 side = vec2(index % 2 == 0 ? -1.0 : 1.0, index % 4 < 2 ? 1.0 : -1.0);
		center = vec3(lamp * side - CAMERA_POSITION_WORLD.xy, -z);
		// Put the halo just on the camera side of the glass.
		center *= 1.0 - min(0.24 / max(0.01, z), 0.32);
		float highlight = pulse(z);
		float light = (1.0 + 0.86 * activity.z + highlight) * exp(-0.0036 * z * z);
		glow = vec4(mix(brass_light(), beacon(), highlight), light * (day ? 0.38 : 1.0));
		size = 3.6;
	} else {
		vec3 seed = random_point(float(index));
		float time = clock * (0.41 + seed.x * 0.39);
		float flicker = 0.61 + 0.39 * sin(time * 4.1 + seed.z * TAU);
		if (index < lantern_count + ember_count) {
			float z = mod(seed.z * 20.0 - mod(distance_along, 20.0), 20.0);
			vec2 drift = vec2(0.24 * sin(time + seed.y * 31.0), 0.20 * sin(time * 1.31 + seed.x * 15.0));
			center = vec3((seed.x - 0.5) * 6.96, 0.27 + seed.y * 4.9, -z);
			center.xy += drift;
			float focus = smoothstep(0.65, 3.7, z) * (1.0 - smoothstep(13.0, 19.8, z));
			glow = vec4(mix(brass_light(), skylight(), seed.y * 0.45), focus * flicker * (0.76 + 0.66 * activity.x));
			size = (0.085 + 0.16 * seed.y) * (1.0 + 1.7 * (1.0 - smoothstep(1.4, 4.0, z)));
		} else if (index >= wake_start) {
			// The first 64 pairs share edges to form continuous trails.
			// The remaining quads drift away from the same curve.
			int segment = (index - wake_start) / 2;
			float side = index % 2 == 0 ? -1.0 : 1.0;
			float age = segment < 64 ? (float(segment) + UV.x) / 64.0 : fract(seed.x + swim_time * (0.29 + seed.z * 0.05));
			vec3 point = wake_point(age, side);
			vec3 hue = side > 0.0 ? vec3(0.24, 0.89, 1.0) : vec3(0.70, 0.53, 1.0);
			float life = smoothstep(0.0, 0.043, age) * (1.0 - smoothstep(0.12, 0.95, age));
			if (segment < 64) {
				ribbon = 1.0;
				size = 0.0;
				point.y += (UV.y - 0.5) * (0.022 + age * 0.06);
				glow = vec4(hue, life * opening * 0.84);
			} else {
				point.yz += (seed.yz - 0.5) * (0.024 + age * 0.195);
				size = 0.31 + 0.58 * seed.z * seed.z;
				glow = vec4(mix(hue, vec3(1.0, 0.77, 0.28), step(0.74, seed.z)), life * opening * flicker);
			}
			center = (leader * vec4(point, 1.0)).xyz;
		} else {
			// Flecks of light lift from the folded paper and trace the
			// current into the distance. No transcript data enters the mesh.
			float age = fract(seed.x + clock * (0.22 + 0.068 * seed.z));
			float spread = sin(PI * age);
			float orbit = age * 11.3 + seed.y * 0.96 + clock * 0.64;
			float x = boat.x * (1.0 - age) + sin(orbit) * 1.71 * spread;
			float y = 0.43 + age * 3.28 + cos(orbit) * 0.86 * spread;
			center = vec3(x, y, -boat.y - age * (7.0 + age * 11.0));
			center.xy += (seed.yz - 0.5) * (0.21 + spread * 0.24);
			float life = smoothstep(0.0, 0.082, age) * (1.0 - smoothstep(0.64, 0.97, age));
			float power = 0.14 + 1.08 * activity.y + 0.65 * pulse(-center.z);
			float flight = smoothstep(0.0, 0.29, takeoff.x);
			vec3 tail = vec3(boat.x, takeoff.y, -boat.y);
			tail.x += sin(orbit) * (0.27 + 0.55 * age);
			tail.y += 0.18 + cos(orbit) * 0.34 - age * min(2.25, takeoff.y + 0.15);
			tail.z += age * min(boat.y - 4.7, 9.0);
			center = mix(center, tail, flight);
			power += flight * 1.73;
			glow = vec4(mix(brass_light(), beacon(), age), life * power * flicker);
			size = (0.14 + seed.z * 0.15) * (1.0 + age);
		}
		center.xy -= CAMERA_POSITION_WORLD.xy;
		if (day) {
			glow.rgb = mix(glow.rgb, vec3(1.0, 0.78, 0.39), 0.62);
		}
	}
	vec4 clip = PROJECTION_MATRIX * vec4(center + VERTEX * size, 1.0);
	clip.xy += (horizon - 0.5) * 2.0 * clip.w;
	POSITION = clip;
}

void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p);
	float falloff;
	if (lantern > 0.5) {
		float radius = r * 3.6;
		falloff = 0.56 * exp(-radius * 3.8) + 0.15 * exp(-radius * 1.34);
		falloff += 0.20 * exp(-abs(p.y) * 146.0 - abs(p.x) * 7.2);
	} else {
		falloff = 1.15 * exp(-r*r * 196.0) + 0.23 * exp(-r * 9.0);
	}
	ALBEDO = glow.rgb;
	ALPHA = falloff * glow.a * (1.0 - smoothstep(0.31, 0.5, r));
	if (ribbon > 0.5) {
		ALPHA = glow.a * (exp(-p.y * p.y * 261.0) * 0.86 + 0.34 * exp(-abs(p.y) * 6.83));
	}
}
