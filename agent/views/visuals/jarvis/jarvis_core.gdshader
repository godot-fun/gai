shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

#include "jarvis_field.gdshaderinc"

varying vec3 local;
varying vec3 eye;
varying vec3 right;
varying vec3 up;

void vertex() {
	// Construct the image plane perpendicular to the actual sight line.
	// Looking to one side moves the lens *inside* the aperture but keeps
	// the circular shadow and the two images of the disk concentric.
	float radius = optics.x * LENS_RADIUS;
	vec3 offset = vec3(0.0, 0.0, optics.x * LENS_OFFSET);
	eye = transpose(mat3(MODEL_MATRIX)) * (CAMERA_POSITION_WORLD - MODEL_MATRIX[3].xyz);
	eye = (eye - offset) / max(radius, 0.00001);
	vec3 axis = normalize(eye);
	right = normalize(cross(vec3(0.0, 1.0, 0.0), axis));
	up = cross(axis, right);
	local = VERTEX;
	VERTEX = VERTEX * radius + offset;
}

// Differential rotation winds each ridge into the one below it. Filter
// the fine strands in disk coordinates before they reach the pixel grid.
float matter(float height, vec2 azimuth, float t) {
	float h = height * 11.0;
	vec2 q = turn(0.48 * h - t * 1.37) * azimuth;
	float vortex = q.x * 1.53 + 0.46 * sin(5.0 * q.y - 1.6 * t + h);
	float crest = h + 0.57 * vortex + 0.22 * sin(3.9 * h - q.x * 7.0 + t);
	float ridges = stripe(sin(crest + q.y * 3.0), 0.34);
	float fine = stripe(sin(2.1 * crest - 4.0 * vortex), 0.21);
	float roll = 0.5 + 0.5 * cos(crest * 0.72 - vortex);
	return 0.46 + 0.46 * roll + 0.72 * ridges + 0.57 * fine * detail;
}

vec3 disk(vec2 p, float t, float shadow, float heat) {
	float r = length(p);
	vec2 dir = p / max(r, 0.001);
	float edge = r - shadow;
	float approaching = 0.5 - 0.5 * dir.x;
	float doppler = 0.57 + 0.64 * approaching;
	float lift = 0.51 + 0.073 * sin(0.51 * t) + 0.094 * form.x;
	// The far face arches up over the shadow. A compressed, inverted
	// image lies underneath. The two meet the direct image at the sides.
	float stretch = mix(0.066, 0.215, smoothstep(-0.29, 0.5, dir.y));
	stretch += 0.19 * sq(dir.x) * (0.71 + dir.y * 0.49);
	float far_side = edge / stretch;
	float ring = bell((far_side - 0.61) * 2.2) + 0.39 * bell((far_side - 1.18) * 1.5);
	float wake = exp2(-max(0.0, far_side) * 1.5) * smoothstep(-0.008, 0.07, edge);
	float flow = matter(far_side, dir, t);
	float lensed = (0.49 * ring + 0.59 * wake) * flow * doppler;
	float crease = stripe(edge - 0.029, 0.005) + 0.36 * stripe(edge - 0.073, 0.006);
	float shadow_mask = smoothstep(-0.012, 0.028, edge);
	vec3 cold = mix(COBALT, primary.rgb, 0.47 + 0.44 * approaching);
	vec3 hot = mix(vec3(1.0, 0.32, 0.051), CHAMPAGNE, 0.29 + 0.55 * wake);
	float copper = smoothstep(-0.15, 0.92, dir.x + 0.23 * dir.y);
	vec3 light = mix(cold, hot, copper) * (lensed + 0.4 * crease) * shadow_mask;
	// Perspective on the near edge. Keep a pool of darkness above the
	// first filament, even at thumbnail size or during a bright return.
	float y = p.y + shadow * lift * (1.0 - 0.41 * sq(p.x));
	y += 0.008 * sin(5.6 * p.x - t) + 0.021 * p.x * sin(0.43 * t);
	float layer = y / (0.079 + 0.15 * sq(p.x));
	float body = bell(layer + 0.42) * (0.64 + 0.36 * abs(p.x));
	float dust = matter(layer, vec2(p.x, 0.72), -0.78 * t);
	float front = stripe(y, 0.014) + 0.47 * stripe(y + 0.032, 0.007);
	float fade = 1.0 - smoothstep(0.79, 1.02, r);
	vec3 flame = mix(primary.rgb, vec3(1.0, 0.39, 0.07), smoothstep(-0.65, 0.51, p.x));
	vec3 white = mix(ICE, CHAMPAGNE, smoothstep(-0.38, 0.37, p.x));
	light *= 1.0 - 0.68 * body;
	light += (flame * body * 0.94 * dust + white * front * (1.37 + 0.64 * dust)) * (1.0 - 0.51 * p.x);
	// A moving caustic makes one sector of the photon ring flare at a
	// time. Its light falls off rapidly on the inside of the shadow.
	float caustic = sq(sq(0.5 + 0.5 * dot(dir, polar(0.91 * t))));
	float bounce = bell(edge / 0.059) + 0.22 * bell(edge / 0.17);
	float thin = stripe(edge, 0.014) + 0.39 * stripe(edge + 0.024, 0.005);
	vec3 rim = mix(mix(primary.rgb, ICE, 0.51), CHAMPAGNE, copper);
	light += rim * (0.32 * bounce + (0.96 + caustic + heat) * thin) * (1.0 - 0.63 * body);
	return light * fade;
}

void fragment() {
	vec3 ray = normalize(local - eye);
	vec3 closest = local - dot(local, ray) * ray;
	vec2 p = vec2(dot(closest, right), dot(closest, up));
	float t = motion.y;
	float opening = 1.0 - smoothstep(0.11, 0.66, deployment);
	float heat = abs(optics.z) + 0.53 * exp2(-7.0 * wave.w);
	float shadow = 0.405 + optics.y * 0.097 + 0.016 * (1.0 - detail);
	float roll = 0.32 + 0.16 * sin(t * 0.51) - 0.47 * form.y + 0.29 * form.x;
	roll += 0.23 * eye.x / max(length(eye), 0.001);
	roll *= 1.0 - form.w;
	vec3 light = disk(turn(-roll) * p, t, shadow, heat);
	float dist = length(p);
	float heart = max(opening, max(heat, max(0.0, behavior.z) * form.w));
	float spark = stripe(dist, 0.022 + 0.023 * heart);
	float beam = stripe(p.y, 0.005) * exp2(-6.7 * abs(p.x));
	float crossbeam = stripe(p.x, 0.004) * exp2(-11.0 * abs(p.y));
	vec3 flare = mix(ICE, FAULT, step(optics.z, -0.001));
	light += flare * (2.37 * spark + beam + crossbeam) * (0.19 + heart * 1.82);
	light += primary.rgb * (0.063 + 0.69 * heart) * exp2(-15.0 * dist);
	light += mix(CHAMPAGNE, FAULT, step(optics.z, -0.001)) * abs(optics.z) * bell((dist - shadow) * 8.0);
	ALBEDO = finish_light(light + NIGHT * 0.17);
}
