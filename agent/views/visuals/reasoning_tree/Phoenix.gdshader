shader_type canvas_item;
render_mode unshaded;
#include "Canopy.gdshaderinc"
#include "Flight.gdshaderinc"

// Corresponds to Ink in PhoenixPlumage.gd.
const int PRIMARY = 0;
const int COVERT = 1;
const int PLUME = 2;
const int SILK = 3;
const int BLADE = 4;
const int JEWEL = 5;
const int FACE = 6;
const int EYE = 7;
const int IRIS = 8;
const int WAKE = 9;

varying flat int kind;
varying flat float heat;
varying flat float seed;
varying flat vec4 year;
varying float reveal;
varying float sheen;
varying vec3 surface;

void vertex() {
	kind = int(COLOR.r * 255.0 + 0.5);
	heat = COLOR.g;
	seed = COLOR.b;
	year = seasons((seed - 0.5) * 0.37);
	vec2 pose = VERTEX;
	// A wake uses the exact unprojected point and rig of its emitter. Sample
	// two poses a small time step apart to get an antialiased tangent.
	if (kind == WAKE) {
		float u = UV.y;
		float at = finish - u * (0.56 + 0.29 * seed);
		surface = project_plume(pose, CUSTOM0, at);
		vec2 other = project_plume(pose, CUSTOM0, at + 0.008).xy;
		vec2 velocity = (other - surface.xy) * 125.0;
		float speed = length(velocity);
		float wake = (CUSTOM0.x == TAIL ? 0.70 : 1.0) * smoothstep(41.0, 437.0, speed);
		vec2 trail = vec2(CUSTOM0.z * (63.0 + 18.0 * sin(5.1 * finish + seed)), 54.0 * sin(seed * 7.0 + u * 2.3));
		vec2 axis = velocity - u * trail * 2.3;
		vec2 normal = vec2(-axis.y, axis.x) / max(0.01, length(axis));
		sheen = 0.0;
		reveal = smoothstep(1.72, 2.16, at) * (1.0 - smoothstep(3.27, 3.65, finish));
		reveal *= (1.0 - u) * wake * (0.62 + 0.38 * seed);
		float width = (7.0 + 4.0 * seed) * (1.0 - u * 0.4) * smoothstep(0.0, 0.09, reveal);
		VERTEX = surface.xy + u * u * trail + normal * width * UV.x;
	} else {
		float reach = length(pose * vec2(0.0015, 0.00165));
		float lag = CUSTOM0.x == TAIL ? 0.27 * smoothstep(0.0, 350.0, -pose.y) : 0.0;
		reveal = smoothstep(0.56, 1.06, finish - 0.45 * reach - seed * 0.095);
		reveal *= 1.0 - smoothstep(3.29, 3.58, finish - lag);
		sheen = 0.34 * sin(pose.x * 0.021 + pose.y * 0.012 - finish * 3.44);
		sheen += 0.75 * bell((reach - (finish - 0.84) * 1.23) * 5.0);
		surface = project_plume(pose, CUSTOM0, finish);
		VERTEX = surface.xy;
	}
}

// Use the phase held at completion. Adjacent feathers change at slightly
// different times so a transition keeps both pigments in separate vanes.
vec3 enamel(float t) {
	vec3 dark = year.x * vec3(0.13, 0.014, 0.14) + year.y * vec3(0.021, 0.058, 0.142)
			+ year.z * vec3(0.14, 0.016, 0.061) + year.w * vec3(0.026, 0.038, 0.18);
	vec3 body = year.x * vec3(0.71, 0.065, 0.32) + year.y * vec3(0.006, 0.341, 0.429)
			+ year.z * vec3(0.80, 0.096, 0.03) + year.w * vec3(0.065, 0.228, 0.64);
	vec3 edge = year.x * vec3(1.00, 0.77, 0.76) + year.y * vec3(0.26, 0.962, 0.887)
			+ year.z * vec3(1.00, 0.52, 0.068) + year.w * vec3(0.51, 0.90, 1.0);
	if (!night) {
		edge *= vec3(0.72, 0.79, 0.79);
		body = mix(body, dark, 0.15);
	}
	return mix(mix(dark, body, smoothstep(0.1, 0.62, t)), edge, smoothstep(0.51, 1.0, t));
}

vec3 gilding(float t) {
	vec3 silver = mix(vec3(0.111, 0.16, 0.32), vec3(0.60, 0.81, 1.0), smoothstep(0.04, 0.72, t));
	silver = mix(silver, vec3(0.99, 1.0, 1.0), smoothstep(0.48, 1.0, t));
	return mix(gold(t), silver * (night ? 1.0 : 0.67), year.w * 0.83);
}

vec4 vane(vec2 uv) {
	float edge = min(1.0, abs(uv.x));
	float u = clamp(uv.x, -1.0, 1.0);
	float t = uv.y;
	float aa = max(0.001, fwidth(uv.x));
	float ridge = bell(u * 18.0);
	float rim = smoothstep(0.84, 1.0, edge);
	float tip = smoothstep(0.61, 1.0, t);
	float arch = pow(max(0.0, sin(t * PI)), 0.44);
	float line = t - (edge - 0.23 * u * u) * 0.124 * arch;
	float etch = sin(line * 286.0 + 3.5 * seed);
	float barb = 0.5 + 0.5 * etch;
	float shaft = (1.0 - smoothstep(0.002, max(0.041, aa), edge)) * 0.62;
	// Recover the changing surface normal from the projected depth. The two
	// vanes meet at a shallow ridge along the rachis.
	vec3 dx = dFdx(surface);
	vec3 dy = dFdy(surface);
	vec3 n = cross(dx, dy);
	n = normalize(n * sign(n.z) + vec3(0.0, 0.0, 0.0001));
	vec3 crosswise = normalize(dx * dFdx(uv.x) + dy * dFdy(uv.x) + vec3(0.00001));
	n = normalize(n + crosswise * (u * 0.31 + sign(u) * 0.21 + 0.033 * etch));
	vec3 lamp = normalize(vec3(moon_center() - surface.xy, 553.0 - surface.z));
	vec3 half_ray = normalize(lamp + vec3(0.0, 0.0, 1.0));
	float reflection = clamp(dot(n, half_ray), 0.0, 1.0);
	float glint = pow(reflection, 38.0);
	float key = clamp(dot(n, lamp), 0.0, 1.0);
	float facet = 0.52 * (key - 0.49) + 0.08 * u + 0.04 * step(0.0, u);
	float value = 0.14 + facet + heat * 0.26 + 0.36 * t + 0.09 * barb + sheen * 0.41 + 0.082 * seed;
	vec3 ink = mix(enamel(value), gilding(value), smoothstep(0.30, 0.82, heat));
	float shine = max(shaft, rim * 0.92);
	float opacity = 1.0;
	if (kind == PRIMARY || kind == PLUME) {
		float streak = smoothstep(0.75, 1.0, barb);
		float pattern = 0.24 * streak + 0.25 * smoothstep(0.0, 0.75, edge);
		ink = mix(ink, gilding(value + 0.09), smoothstep(0.61, 0.99, t) + 0.24 * pattern);
		shine += pattern * 0.53;
		opacity = 0.87 + 0.13 * streak;
		if (kind == PLUME) {
			float d = length(vec2(u * 1.30, (t - 0.78) * 10.5));
			ink = mix(ink, enamel(0.52 + 0.32 * d), 1.0 - smoothstep(0.64, 0.83, d));
			shine += 0.96 * bell((d - 0.83) * 9.0) + 0.7 * bell(d * 3.1);
		}
	} else if (kind == COVERT) {
		shine += 0.28 * bell((line - 0.76) * 20.0);
	} else if (kind == FACE) {
		ink = gilding(0.85 + 0.13 * u - 0.34 * edge + 0.07 * barb);
		shine = 0.72 * rim;
	} else if (kind == SILK) {
		ink = gilding(0.75 + 0.27 * sin(7.2 * t - finish * 3.4 + seed * 4.1));
		shine = 0.19 + 0.46 * ridge;
		opacity = 0.46 + 0.54 * arch;
	} else if (kind == BLADE) {
		shine = 0.38 * ridge + rim;
	} else if (kind == IRIS) {
		// Reconstruct a radial iris inside the almond-shaped eyelids.
		vec2 q = vec2((t - 0.55) * 3.43, u * arch);
		float r = length(q);
		float pupil = 1.0 - smoothstep(0.41, 0.59, r);
		float spokes = 0.08 * sin(14.0 * atan(q.y, q.x + 0.001));
		vec3 iris = mix(enamel(0.61 + spokes), gold(0.93 + spokes), smoothstep(0.47, 0.81, r));
		float ring = 1.0 - smoothstep(0.85, 1.11, r);
		ink = mix(vec3(0.05, 0.07, 0.11), iris, ring * (1.0 - pupil));
		shine = 0.18 * rim + 0.54 * bell((r - 0.88) * 11.0);
	} else if (kind == JEWEL) {
		ink = gold(1.0);
		shine = 0.0;
	} else if (kind == EYE) {
		ink = vec3(0.044, 0.053, 0.094);
		shine = 0.0;
	}
	ink = mix(ink, gilding(0.87 + 0.18 * sheen + 0.11 * tip), clamp(shine, 0.0, 1.0));
	if (kind <= PLUME) {
		vec3 highlight = mix(gilding(0.91), vec3(1.0, 0.983, 0.87), night ? 0.80 : 0.33);
		ink = mix(ink, highlight, glint * (0.47 + 0.27 * ridge + 0.14 * barb));
		ink *= 0.77 + 0.23 * smoothstep(0.04, 0.61, t);
	}
	float cover = 1.0 - smoothstep(1.0 - aa * 0.60, 1.0 + aa * 0.60, abs(uv.x));
	cover *= min(1.0, 1.96 / aa);
	return vec4(ink, opacity * reveal * cover);
}

void fragment() {
	if (kind == WAKE) {
		float d = abs(UV.x);
		float u = UV.y;
		float aa = max(0.046, fwidth(UV.x) * 0.57);
		float core = 1.0 - smoothstep(0.008, aa + 0.042, d);
		float path = 37.0 * u - 19.0 * finish + seed * 59.0;
		float pulse = 0.5 + 0.5 * sin(path);
		float bead = u * (114.0 + 74.0 * seed) - 20.0 * finish + seed * 412.0;
		float dust = pow(0.5 + 0.5 * sin(bead + 1.5 * sin(27.0 * u + 11.0 * seed)), 8.0);
		float shine = (0.37 + 0.59 * pulse) * core + 0.83 * dust * bell(d * 4.2);
		float light = shine + (0.17 + 0.18 * pulse) * bell(d * 2.0);
		vec3 tint = mix(enamel(0.71 + heat * 0.17), gilding(0.99), min(1.0, 0.18 + heat * 0.52 + 0.66 * shine));
		COLOR = vec4(tint, light * reveal);
	} else {
		COLOR = vane(UV);
	}
}
