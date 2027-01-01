shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

#include "Light.gdshaderinc"

uniform vec2 pier; // distance from the axis and height of the springing
varying vec3 point;
varying vec3 facing;
varying float depth;
varying vec3 observer;

void vertex() {
	vec4 pos = MODEL_MATRIX * vec4(VERTEX, 1.0);
	point = VERTEX;
	facing = NORMAL;
	depth = -pos.z - travel;
	observer = vec3(CAMERA_POSITION_WORLD.x, CAMERA_POSITION_WORLD.y * MODEL_MATRIX[1].y, 0.0);
	vec4 clip = PROJECTION_MATRIX * (VIEW_MATRIX * pos);
	clip.xy += (horizon - 0.5) * 2.0 * clip.w;
	POSITION = clip;
}

// Filter the engravings down to their average coverage at a distance.
float stripe(float value, float width) {
	float pixel = max(fwidth(value), 0.0001);
	float distance = abs(fract(value + 0.5) - 0.5);
	float line = 1.0 - smoothstep(width - 0.55 * pixel, width + 0.55 * pixel, distance);
	line *= min(1.0, 2.0 * width / pixel);
	return mix(line, 2.0 * width, smoothstep(0.16, 0.65, pixel));
}

float filigree(float angle, bool transverse) {
	float r = transverse ? length(point.xy - vec2(0.0, pier.y)) - pier.x
		: length(point.zy + vec2(span * 0.5, -pier.y)) - 0.5 * span;
	float arc = angle * (transverse ? 32.0 : 20.0) / PI;
	vec2 q = vec2((fract(arc) - 0.5) * 0.374, r - 0.03);
	float pixel = max(fwidth(r), fwidth(arc) * 0.374);
	float octagon = max(max(abs(q.x), abs(q.y)), dot(abs(q), vec2(0.7071)));
	float leaf = min(abs(octagon - 0.116), abs(abs(q.x) + abs(q.y) - 0.107));
	float cut = min(min(leaf, abs(abs(q.y) - 0.186)), length(q) * 0.23);
	float relief = 1.0 - smoothstep(0.006 - pixel * 0.5, 0.006 + pixel * 0.5, cut);
	return relief * min(1.0, 0.021 / max(pixel, 0.0001)) + stripe(arc, 0.012);
}

// The floor receives the footprint of the column and a diagonal shadow
// across each bay. Its highlights stay fixed to individual stone slabs.
float pavement(vec2 p, float veins, out float gold) {
	float joint = max(stripe((p.y + 0.4) * 3.0 / span, 0.008), stripe((p.x + 0.14) * 1.48, 0.006));
	vec2 base = p - vec2(pier.x, 0.0);
	float foot = max(0.0, length(base) - 0.61);
	float shade = 1.0 - 0.86 * exp(-foot * 6.6);
	float projected = p.y + 0.61 * (abs(point.x) - pier.x) * sign(point.x);
	float light = smoothstep(0.21, 1.16, abs(projected));
	float bevel = abs(p.x - (pier.x - 0.60));
	float rim = 1.0 - smoothstep(0.035, 0.12, bevel);
	gold = stripe((p.x - pier.x) * 1.59, 0.011) * rim;
	float grain_shadow = 0.81 + 0.26 * veins;
	return (0.62 + 0.64 * light) * grain_shadow * shade * (1.0 - 0.47 * joint);
}

void fragment() {
	// Illuminate both images in the real gallery. The reflection uses the
	// virtual eye below the steps for its view-dependent highlights.
	vec3 n = normalize(facing);
	vec3 v = normalize(observer - vec3(point.xy, -depth));
	vec3 key = normalize(vec3(-0.82, 0.44, -0.34));
	vec3 lamp_vector = vec3(lamp - vec2(abs(point.x), point.y), -point.z);
	lamp_vector.x *= sign(point.x);
	float lamp_distance = max(0.08, length(lamp_vector));
	vec3 l = lamp_vector / lamp_distance;
	vec2 uv = point.xy * vec2(0.33, 0.14) + point.z * vec2(0.21, 0.35);
	float flecks = texture(grain, uv * 4.7).r;
	float veins = texture(grain, uv * vec2(2.0, 0.65) + flecks * 0.014).r;
	float brass = 0.0;
	float strength = 1.0;
	float enamel = 0.0;
	float radiance = pulse(depth);
	float lantern = 1.0 + 1.25 * activity.z + radiance * 1.25;
	vec3 emission = vec3(0.0);

	// UV.x is the finish on a strip of the profile in Arcade.gd.
	int finish = int(UV.x + 0.5);
	if (finish == 1) {
		brass = 1.0;
	} else if (finish == 2) {
		brass = 1.0;
		emission = mix(skylight(), beacon(), radiance) * (0.52 + radiance * 1.15 + activity.x * 0.25);
	} else if (finish == 3) {
		strength = 0.44;
	} else if (finish == 4) {
		float ribs = UV.y * 24.0 / TAU;
		float groove = sin(TAU * ribs);
		float fade = 1.0 - smoothstep(0.19, 0.55, fwidth(ribs));
		n = normalize(n + vec3(n.z, 0.0, -n.x) * groove * 0.37 * fade);
		float turn = abs(point.y - 2.02);
		float seal = 1.0 - smoothstep(0.035, 0.050, abs(turn - 0.90));
		float crown = smoothstep(0.80, 1.07, turn);
		strength *= (0.87 + 0.13 * groove * fade) * (1.0 - 0.49 * crown);
		brass = stripe(ribs * 0.25, 0.016) + seal * (0.55 + 0.45 * groove);
	} else if (finish == 5) {
		brass = filigree(UV.y, abs(n.z) > 0.5) * 0.92;
		enamel = 1.0;
	} else if (finish == 6) {
		strength = pavement(vec2(abs(point.x), point.z), veins, brass);
	} else if (finish == 7) {
		float cell = UV.y * 8.0 / TAU;
		float bars = stripe(cell, 0.063);
		float height = abs(point.y - lamp.y);
		float links = stripe(cell + height * 8.0, 0.052) + stripe(cell - height * 8.0, 0.052);
		brass = clamp(bars + links * smoothstep(0.051, 0.115, height), 0.0, 1.0);
		vec3 lamp_color = mix(brass_light(), beacon(), 0.77 * radiance);
		emission = lamp_color * (1.0 - brass) * lantern * (1.32 - height * 4.0);
	} else if (finish == 8) {
		brass = 0.68;
		strength *= 0.41;
	}

	float sky = 0.5 + 0.5 * n.y;
	float direct = max(0.0, dot(n, key));
	float bounce = max(0.0, -dot(n, key));
	float fire = max(0.0, dot(n, l)) / (1.0 + 2.8 * lamp_distance * lamp_distance);
	vec3 reflection = reflect(-v, n);
	float sheen = pow(1.0 - clamp(dot(v,n), 0.0, 1.0), 3.0);
	float spec = pow(max(dot(reflection, key), 0.0), 21.0);
	float highlight = pow(max(dot(reflection, l), 0.0), 40.0);
	float band = pow(max(0.0, 1.0 - abs(reflection.y - 0.17)), 6.0);
	float cut = abs(veins - 0.44);
	float grain_value = 0.64 + veins * 0.38 + flecks * 0.29 + 0.13 * exp(-cut * 85.0);
	float shade = smoothstep(0.13, 1.3, point.y) * 0.31 + 0.69;
	vec3 diffuse = day ? vec3(0.37, 0.41, 0.49) : vec3(0.047, 0.076, 0.14);
	diffuse *= 0.55 + 0.58 * sky + 0.22 * bounce;
	diffuse += (day ? vec3(0.63, 0.53, 0.39) : skylight() * 0.36) * direct;
	diffuse += brass_light() * (fire * 1.36 + highlight * 0.58) * lantern * (day ? 0.56 : 1.0);
	diffuse += skylight() * (spec * 0.41 + band * 0.095 + sheen * 0.14 + 0.063 * activity.x);
	diffuse += beacon() * radiance * 0.19;
	diffuse *= mix(vec3(1.0), vec3(0.56, 0.80, 1.06), enamel);
	vec3 metal = vec3(0.86, 0.50, 0.21) * (0.15 + 0.56 * direct + 0.17 * bounce + 0.14 * sky);
	metal += vec3(1.0, 0.82, 0.54) * (0.53 * band + 0.43 * sheen + 1.15 * spec + (highlight + fire) * 1.73);
	metal += beacon() * radiance * 0.46;
	vec3 color = mix(diffuse * strength, metal, clamp(brass, 0.0, 1.0));
	color = color * grain_value * shade + emission;
	float mist = 1.0 - exp(-0.00192 * depth * depth);
	vec3 fog = mix(day ? vec3(0.62, 0.74, 0.81) : vec3(0.069, 0.25, 0.41), mist_color(), smoothstep(12.0, 40.0, depth));
	ALBEDO = mix(color, fog, mist);
}
