shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "res://agent/views/visuals/neural_aurora/AuroraCommon.gdshaderinc"
#include "res://agent/views/visuals/neural_aurora/AuroraWorld.gdshaderinc"

// Folded three-dimensional solids. Each level applies an isometry and a
// uniform dilation so distance remains in world units after division.
// All angles and scales that are constant across the frame live on the quad.
varying flat vec4 spin;
varying flat vec4 parameters;
varying flat vec3 offset;
varying flat vec3 eye;
varying flat vec3 forward;
varying flat vec3 up;
varying flat vec3 side;

vec3 camera_space(vec3 p, vec3 angles) {
	p.xy = turn(angles.z) * p.xy;
	p.yz = turn(angles.x) * p.yz;
	p.xz = turn(angles.y) * p.xz;
	return p;
}

void vertex() {
	float t = voyage.x;
	float h = voyage.z;
	float f = smoothstep(-0.087, 0.89, voyage.y);
	float e = 0.5 - 0.5 * cos(TAU * f);
	float speed = 0.421 + 0.285 * h;
	float plunge = smoothstep(0.086, 0.586, voyage.y) * (1.0 - smoothstep(0.632, 1.097, voyage.y));
	float approach_distance = staging % 2 == 0 ? 2.394 : 1.436;
	float distance_to_center = 3.876 - approach_distance * plunge;
	float scale = 2.19 + 0.71 * h;
	vec3 center = vec3(0.71, 0.381, 0.207);
	float a = 0.117 + 0.241 * h + 0.271 * sin(t * 0.433);
	float b = -0.341 + 0.31 * cos(0.751 * t + TAU * h);
	if (staging == 0) {
		scale = 2.113 + h * 0.18;
		center = vec3(0.91, 0.034 + 0.164 * e, 0.114);
	} else if (staging == 1) {
		scale = 2.537 + h * 0.37;
		center = vec3(0.599, 0.59, 0.341);
		a = 0.117 * sin(t * 0.462);
		b = 0.171 * sin(t * 0.421);
	} else if (staging == 2) {
		center = vec3(0.564, 0.514, 0.534);
		scale = 1.691 + 0.27 * h;
		a = 0.81 + e * 0.44;
		b = 0.066 + 0.157 * cos(t * 0.51);
	} else if (staging == 3) {
		scale = 1.986 + 0.179 * h;
		center = vec3(0.936, 0.019, 0.071);
		a = 0.173 + 0.173 * e;
		b = 0.275 + h * 0.774;
	} else if (staging == 4) {
		center = vec3(0.55, 0.597, 0.48);
		scale = 2.01 + h * 0.39;
		a = 1.43 - 0.539 * e;
		b = -0.789 + 0.319 * sin(t * 0.31);
	} else if (staging == 5) {
		center = vec3(0.776, 0.427, 0.146);
		a = 0.52 - 0.271 * e;
		b = 0.218 + 0.263 * cos(t * 0.38);
	} else if (staging == 6) {
		center = vec3(0.707, 0.434, 0.248);
		a = 0.086 - 0.41 * e;
		b = 0.273 * sin(t * 0.417);
	} else {
		center = vec3(0.714, 0.381, 0.418);
		scale = 1.74 + 0.126 * h;
		a = 0.643 + 0.19 * e;
		b = -0.536 + 0.27 * cos(t * 0.41);
	}
	spin = vec4(cos(a), sin(a), cos(b), sin(b));
	parameters = vec4(scale, 1.0 / scale, 0.807 + 0.107 * e, distance_to_center);
	offset = center * (scale - 1.0);
	vec3 view = vec3(0.243 + 0.517 * sin(0.314 * t + 6.03 * h), speed * (0.437 * t + 0.18 * f), 0.43 * sin(t * 0.236) + h * PI);
	eye = camera_space(vec3(0.0, 0.0, parameters.w), view);
	forward = camera_space(vec3(0.0, 0.0, -1.0), view);
	up = camera_space(vec3(0.0, 1.0, 0.0), view);
	side = camera_space(vec3(1.0, 0.0, 0.0), view);
}

vec3 mirror_fold(vec3 p) {
	if (staging == 2 || staging == 7) {
		if (p.x + p.y < 0.0) { p.xy = -p.yx; }
		if (p.x + p.z < 0.0) { p.xz = -p.zx; }
		if (p.y + p.z < 0.0) { p.yz = -p.zy; }
		return p;
	}
	p = abs(p);
	if (staging == 0 || staging == 6) {
		const vec3 plane = vec3(-0.80901699, 0.5, 0.30901699);
		p -= 2.0 * min(dot(p, plane), 0.0) * plane;
		p.xy = abs(p.xy);
		p -= 2.0 * min(dot(p, plane), 0.0) * plane;
	}
	if (staging != 4) {
		if (p.x < p.y) { p.xy = p.yx; }
		if (p.x < p.z) { p.xz = p.zx; }
		if (p.y < p.z) { p.yz = p.zy; }
	}
	return p;
}

vec3 distance_sample(vec3 p) {
	float reduction = 1.0;
	float vein = 100.0;
	float trap = 100.0;
	mat2 rot_a = mat2(spin.xy, vec2(-spin.y, spin.x));
	mat2 rot_b = mat2(spin.zw, vec2(-spin.w, spin.z));
	for (int i = 0; i < 5; i++) {
		p = mirror_fold(p);
		p = p * parameters.x - offset;
		p.xy = rot_a * p.xy;
		p.yz = rot_b * p.yz;
		reduction *= parameters.y;
		float r = dot(p, p);
		vein = min(vein, abs(p.z) + 0.24 * abs(p.y));
		trap = min(trap, r);
		if (r > 4.1) { break; }
	}
	float d = (length(p) - parameters.z) * reduction;
	return vec3(d, vein, trap);
}

vec3 normal_at(vec3 p, float step_size) {
	vec2 e = vec2(1.0, -1.0) * step_size;
	vec3 n = e.xyy * distance_sample(p + e.xyy).x + e.yyx * distance_sample(p + e.yyx).x;
	n += e.yxy * distance_sample(p + e.yxy).x + e.xxx * distance_sample(p + e.xxx).x;
	return n / max(length(n), 0.0000001);
}

vec4 growth(vec3 ray, float pixel) {
	float b = dot(ray, eye);
	float disc = b * b - dot(eye, eye) + 1.154;
	if (disc < 0.0) { return vec4(0.0); }
	float limit = -b + sqrt(disc);
	float z = -b - sqrt(disc);
	vec3 hit = vec3(0.0);
	float steps = 0.0;
	float nearest = 0.613;
	float width = pixel * z;
	for (int i = 0; i < 68; i++) {
		vec3 p = eye + z * ray;
		hit = distance_sample(p);
		nearest = min(nearest, hit.x);
		steps += 1.0;
		if (hit.x < width || z > limit) { break; }
		z += hit.x * 0.886;
	}
	float t = voyage.x;
	float energy_band = 0.5 + 0.5 * sin(t * 0.753 + (dot(ray, up) + dot(ray, side)) * 14.3 + 3.1 * voyage.z);
	vec3 cold = mix(air.rgb, jewel.rgb, energy_band);
	float light = exp(-nearest * 39.5) * smoothstep(5.0, 48.0, steps);
	if (hit.x >= width || z > limit) {
		return vec4(cold * light * 0.157, 0.0);
	}
	vec3 p = eye + z * ray;
	vec3 n = normal_at(p, max(0.0037, width * 1.94));
	vec3 sun = normalize(-forward - up * 0.71 + side * 0.83);
	vec3 reflected = reflect(ray, n);
	float half_light = 0.5 + 0.5 * dot(sun, n);
	float spec = pow(max(0.0, dot(reflected, sun)), 21.0);
	float rim = square(1.0 - abs(dot(n, ray)));
	float ao = clamp(distance_sample(p + 0.067 * n).x * 15.17, 0.0, 1.0);
	float hollow = clamp(distance_sample(p + 0.176 * n).x * 5.94, 0.0, 1.0);
	float glint = 0.5 + 0.5 * cos(14.0 * hit.z - t * 2.16);
	float glow = exp(-abs(0.091 + 0.081 * sin(1.74 * t + 2.13 * hit.z) - hit.y) * 34.0);
	vec3 metal = mix(nightside.rgb, cold, 0.27 + 0.681 * glint);
	vec3 gold = mix(vec3(1.0, 0.365, 0.097), daystar.rgb, half_light);
	vec3 color = metal * (0.067 + 0.756 * half_light * half_light) * (0.031 + 0.72 * ao) * (0.201 + 0.793 * hollow);
	color += gold * (0.44 * spec + 0.137 * rim) * ao;
	color += gold * glow * (0.196 + 0.649 * glint * glint);
	float incandescence = smoothstep(0.191, 0.63, 1.0 - hollow);
	color += cold * light * 0.113 + gold * incandescence * (0.023 + 0.14 * glint * glint);
	return vec4(color, 0.984);
}

void fragment() {
	vec2 p = (UV - 0.5) * extent;
	float scale = 1.493 + 0.131 * sin(PI * voyage.y);
	vec3 ray = normalize(forward * scale + side * p.x + up * p.y);
	vec4 matter = growth(ray, 0.48 / (span * scale));
	// Roll off the brightest facets before bloom, preserving their hue.
	vec3 exposed = matter.rgb / (1.0 + 0.42 * peak(matter.rgb));
	COLOR = vec4(radiance(exposed, FRAGCOORD.xy), matter.a * voyage.w);
}
