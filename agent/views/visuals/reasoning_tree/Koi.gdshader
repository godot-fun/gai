shader_type canvas_item;
render_mode unshaded;
#include "Canopy.gdshaderinc"

const int BODY = 0;
const int TAIL = 1;
const int DORSAL = 2;
const int FIN = 3;
const int BARBEL = 4;
const int DROPLET = 5;
const int SPLASH = 6;

varying flat int part;
varying flat float seed;
varying float fade;
varying float glint;
varying float above;

// The head follows a ballistic arc. Solve backwards along it by the distance
// of each cross section from the nose. The midpoint speed estimate prevents
// the fish stretching at takeoff and contracting near the apex.
vec2 centerline(float t, float u, float height) {
	float span = abs(leap.z - leap.y);
	float trail = t;
	for (int i = 0; i < 3; i++) {
		float dy = 4.0 * height * (t + trail - 1.0);
		trail = t - u * inversesqrt(span * span + dy * dy);
	}
	return vec2(trail, (8.0 * trail - 4.0) * height / span);
}

void vertex() {
	part = int(COLOR.r * 255.0 + 0.5);
	seed = COLOR.b;
	float age = (seconds - leap.x) / leap_time;
	float height = leap.w > 0.0 ? 94.0 : 84.0;
	float span = leap.z - leap.y;
	float side = sign(span);
	fade = 1.0 - smoothstep(0.08, 0.60, finish);
	glint = 0.0;
	if (part == SPLASH) {
		float dt = seconds - leap.x - leap_time - CUSTOM0.x;
		vec2 speed = vec2(side * CUSTOM0.y, 1260.0 * dt - CUSTOM0.z);
		vec2 tangent = speed / max(0.01, length(speed));
		vec2 streak = vec2(-tangent.y, tangent.x) * UV.x + tangent * UV.y * (1.0 + length(speed) * 0.0055);
		vec2 start = vec2(leap.z - side * CUSTOM0.x * 28.0, 0.0);
		VERTEX = start + vec2(speed.x, 630.0 * dt - CUSTOM0.z) * dt + streak * CUSTOM0.w;
		fade *= smoothstep(0.0, 0.012, dt) * (1.0 - smoothstep(0.28, 0.54, dt));
	} else if (part == DROPLET) {
		float at = CUSTOM0.x;
		float dt = age - at;
		float y = -height * 4.0 * at * (1.0 - at);
		vec2 start = vec2(mix(leap.y, leap.z, at), y);
		vec2 speed = vec2(span * 0.39 + side * CUSTOM0.y, 3.3 * height * (at - 0.5) + CUSTOM0.z);
		VERTEX = start + dt * (speed + vec2(0.0, 498.0 * dt)) + UV * CUSTOM0.w;
		fade *= smoothstep(0.0, 0.03, dt) * (1.0 - smoothstep(0.17, 0.61, dt));
	} else {
		float u = VERTEX.x;
		vec2 axis = centerline(age, u, height);
		vec2 p = vec2(mix(leap.y, leap.z, axis.x), 4.0 * height * axis.x * (axis.x - 1.0));
		vec2 n = normalize(vec2(side * axis.y, -1.0));
		float drive = age * 10.75 - u * 0.046;
		float wave = sin(drive) * smoothstep(7.0, 143.0, u);
		float flex = COLOR.g * UV.y;
		float membrane = part == BODY ? 0.0 : flex * (0.23 * sin(drive + seed) + 0.17 * cos(3.0 * age + seed));
		float roll = cos(drive * 0.61) * 0.16;
		float radius = VERTEX.y * (0.90 + roll * roll + membrane);
		p += n * (radius + 11.0 * wave + 2.7 * sin(age * 5.0 + u * 0.063));
		glint = 0.57 * bell((u - 150.0 * age + 38.0) * 0.065) + 0.32 * wave;
		VERTEX = p;
	}
	above = -VERTEX.y;
}

vec3 lacquer(float t) {
	vec3 rouge = mix(vec3(0.51, 0.076, 0.018), vec3(1.0, 0.44, 0.069), smoothstep(0.14, 0.84, t));
	return leap.w > 0.0 ? rouge : jade(t * 0.84);
}

// Shingled rows bend around the flank. The dark shoulder, operculum and
// lacquer markings live in body coordinates and flex with the scales.
vec4 scales(vec2 uv) {
	float t = uv.y;
	float v = clamp(uv.x, -1.0, 1.0);
	float aa = max(0.001, 0.64 * fwidth(uv.x));
	float face = sqrt(max(0.0, 1.0 - v * v));
	float light = 0.25 + 0.48 * face + 0.24 * v + glint;
	float stripe = sin(17.0 * t - 2.5 * v) + 0.29 * cos(27.0 * t + 8.2 * v) + 0.57 * v;
	float patch = smoothstep(0.01, 0.17, stripe + 0.51 * cos(8.0 * t + 2.74 * v));
	float operculum = t - 0.293 + 0.077 * v * v;
	patch *= 0.44 + 0.56 * smoothstep(0.002, 0.043, abs(operculum));
	vec3 pearl = mix(jade(0.28), vec3(1.0, 0.958, 0.80), smoothstep(0.0, 0.78, light));
	vec3 col = mix(pearl, lacquer(light), patch);
	float y = asin(v) * 3.41;
	float lane = floor(y);
	vec2 tile = fract(vec2(14.0 * t + 0.5 * lane, y)) - 0.5;
	float arc = tile.x + 0.83 * tile.y * tile.y - 0.073;
	float rim = bell(arc * 8.0);
	float sheen = rim * smoothstep(0.0, 0.077, operculum) * (0.36 + 0.29 * sin(67.0 * t + lane));
	col *= 0.71 + 0.29 * light;
	col = mix(col, gold(1.0), clamp(sheen + 0.39 * bell(operculum * 44.0) + glint * 0.42, 0.0, 1.0));
	col = mix(col, gold(0.94), smoothstep(0.83, 1.0, abs(v)));
	float eye = length(vec2((t - 0.137) * 6.9, v - 0.24));
	col = mix(col, gold(0.91), 1.0 - smoothstep(0.21, 0.34, eye));
	col = mix(col, vec3(0.022, 0.062, 0.12), 1.0 - smoothstep(0.14, 0.23, eye));
	col += vec3(0.99, 0.99, 0.94) * bell(length(vec2((t - 0.128) * 7.0, v - 0.31)) * 14.0);
	float lip = bell((v + 0.12 + 1.94 * t) * 11.0) * (1.0 - smoothstep(0.05, 0.095, t));
	return vec4(col * (1.0 - 0.83 * lip), 1.0 - smoothstep(1.0 - aa, 1.0 + aa, abs(uv.x)));
}

void fragment() {
	vec4 fish;
	if (part == BODY) {
		fish = scales(UV);
	} else if (part == DROPLET || part == SPLASH) {
		float d = length(UV);
		fish = vec4(mix(jade(0.88), gold(0.99), seed), bell(d * 2.2) + 0.29 * bell((d - 0.51) * 11.0));
	} else {
		float waves = UV.x * (part == TAIL ? 32.0 : 21.0) + 1.25 * sin(UV.y * 5.4 + seed);
		float rib = 0.5 + 0.5 * sin(waves);
		float spine = mix(0.21, pow(rib, 4.0), 1.0 - smoothstep(1.5, 5.6, fwidth(waves)));
		float edge = smoothstep(0.78, 0.99, abs(UV.x));
		vec3 fin = mix(lacquer(0.58 + glint + 0.22 * rib), gold(0.95), 0.54 * UV.y + 0.43 * spine);
		fin = mix(fin, gold(1.0), edge);
		float opacity = 0.51 + 0.35 * spine + 0.38 * edge;
		if (part == TAIL) {
			// Scalloped trailing edge and individual gold rays in the veil.
			float hem = 0.96 - UV.y + 0.026 * rib - 0.065 * sin((UV.x + 1.0) * 1.57);
			float aa = max(0.01, fwidth(UV.y));
			opacity = (0.59 - UV.y * 0.31 + 0.52 * spine + 0.24 * edge) * smoothstep(-aa, aa, hem);
			fin = mix(fin, gold(1.0), 0.73 * bell(hem * 31.0));
		} else if (part == BARBEL) {
			fin = gold(0.92);
			opacity = 0.72;
		}
		fish = vec4(fin, opacity);
	}
	COLOR = vec4(fish.rgb, clamp(fish.a * fade * smoothstep(0.0, 7.0, above), 0.0, 1.0));
}
