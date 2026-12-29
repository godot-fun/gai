// Shared by the eclipse, footprints, airborne grains and staff.
const float FIRST_WAVE = 0.41;
const float RETURN_WAVE = 19.97;

// A wave travels away from the staff. Distance is measured on the
// terrain so it stays in place through parallax and camera movement.
float wave_age(vec2 p) {
	float r = length((p - TRAVELER_FOOT) * vec2(1.0, 0.86));
	return phase - 0.74 * min(r, 11.4);
}

vec2 tide_at(vec2 p) {
	float age = wave_age(p);
	float night = smoothstep(-0.73, 2.86, age) * (1.0 - smoothstep(17.35, 21.88, age));
	float ripple = bell((age - FIRST_WAVE) * 3.4) + 0.5 * bell((age - FIRST_WAVE - 0.59) * 5.4) +
	               0.89 * bell((age - RETURN_WAVE) * 2.86) + 0.42 * bell((age - RETURN_WAVE - 0.66) * 3.6);
	return vec2(night, ripple);
}

vec3 star_sand(vec3 color, vec3 p, float ridge, float lip, float width, float t, float bed, float roughness) {
	vec2 wave = tide_at(p.xz);
	float night = wave.x;
	if (night + wave.y < 0.001) {
		return color;
	}
	vec3 moon =
	    vec3(0.39 * color.r + 0.017 * color.b, 0.44 * color.g + 0.122 * color.r, 0.69 * color.b + 0.157 * color.r);
	float skirt = abs(p.y - crest_height(p.z));
	float dune = (1.0 - smoothstep(0.04, 0.64, skirt)) * exp(-abs(ridge) * 1.45);
	vec3 glow = vec3(0.21, 0.896, 1.28);
	vec3 amber = vec3(1.29, 0.631, 0.137);
	float line = (0.5 + 0.5 * sin(ridge * 36.0 + 17.4 * bed + 0.87 * t));
	float froth = pow(line, 6.0) * (0.18 + roughness);
	float flare = wave.y * (0.32 + 0.96 * roughness);
	float shine = night * lip * (0.28 + 0.49 * dune);
	vec3 c = mix(color, moon, night);
	c += glow * shine * (0.4 + 0.76 * bed);
	c += amber * (0.178 * pow(max(0.0, color.r), 2.65) + 0.106 * color.r) * night;
	c += glow * dune * night * (0.036 + 0.076 * froth);
	c += mix(glow, amber, bed) * flare * (0.28 + 0.34 * lip + 0.13 * roughness);
	if (width < 0.014) {
		vec2 q = vec2(ridge, p.z);
		float spark = grains((q + 0.04 * bed) * vec2(56, 39), clamp(45.0 * width, 0.072, 0.135), t * 0.86, 0.0);
		float glitter = grains(q * vec2(115, 94) + bed, clamp(88.0 * width, 0.083, 0.137), t * 0.46, 0.0);
		float bright = (1.0 - smoothstep(0.009, 0.014, width)) * (night * dune + 2.2 * flare);
		c += (amber * 1.76 * spark + glow * 1.19 * glitter) * (0.6 + froth) * bright;
	}
	return c;
}

#include "res://agent/views/visuals/sand_dunes/WhaleMotion.gdshaderinc"

// A filament leaves each moving tip. Sample the earlier pose at increasing
// distances behind the animal, then let gravity and crosswind spread it.
vec3 wake(vec2 p, int part, float time, float px) {
	vec2 tip = posed(vec2(1.0, 0.5), part, time).xy;
	float x = tip.x - p.x;
	if (x < -0.047 || x > 1.84) {
		return vec3(0.0);
	}
	float d = max(0.0, x);
	float earlier = time - 1.51 * d;
	vec2 old = posed(vec2(1.0, 0.5), part, earlier).xy;
	float path = d - 0.57 * time;
	float eddy = noise2(vec2(3.7 * path, 0.61 * d + float(part) * 13.2));
	float rise = part == 1 ? 0.31 : -0.17;
	float y = p.y - old.y - d * (rise - 0.148 * d + 0.12 * (eddy - 0.5));
	float width = 0.019 + 0.118 * d;
	if (abs(y) > width * 3.2) {
		return vec3(0.0);
	}
	float height = y / width;
	vec2 uv = vec2(4.6 * path + float(part) * 13.11, height * 2.9 + 2.0 * eddy);
	uv.y += 0.85 * sin(1.65 * uv.x + time) + 1.91 * noise2(uv * 0.45);
	float twine = dust(uv);
	float thread = noise2(vec2(1.74 * uv.x, uv.y * 3.0 + 2.63 * twine));
	float veil = bell(height * 0.77) * smoothstep(0.26, 0.84, twine) * (0.08 + pow(thread, 2.8));
	float beads = grains(vec2(path * 59.0, y * 127.0 + 1.5 * eddy), clamp(px * 73.0, 0.053, 0.142), time, 0.23);
	float intensity = smoothstep(-0.047, 0.062, x) * exp(-1.84 * d) * (1.0 - smoothstep(1.22, 1.84, x));
	vec3 tint = mix(vec3(0.091, 0.49, 0.805), vec3(1.13, 0.64, 0.243), smoothstep(0.19, 0.81, twine));
	return intensity * (tint * 1.66 * veil + vec3(1.95, 1.29, 0.589) * beads * bell(height * 0.56));
}

// Scatter an irregular halo of loose sand just outside the silhouette.
float spray(vec2 p, float t, float px) {
	float fuzz = dust(p * vec2(15.0, 28.0) + vec2(2.14 * t, 0.0));
	vec2 offset = vec2(0.049 + 0.051 * fuzz, 0.075 * (fuzz - 0.5));
	float coverage = 0.0;
	for (int i = 0; i < 6; i++) {
		coverage += textureLod(whale_map, p + offset * vec2(0.33, 0.66), 0.0).a;
		offset = mat2(vec2(0.5, 0.866), vec2(-0.866, 0.5)) * offset;
	}
	vec2 q = p + vec2(t * 0.075, 0.027 * t) + vec2(0.0009, 0.0011) * fuzz;
	float grit = grains(q * vec2(349.0, 211.0), clamp(82.0 * px, 0.046, 0.131), t, 0.16);
	return coverage * (0.023 * fuzz + 0.64 * grit);
}

// The whale passes behind clouds and mountain ridges.
vec3 migration(vec3 sky, vec2 uv, float aspect, float px) {
	if (phase <= -3.0 || phase >= 22.0) {
		return sky;
	}
	vec4 info = flight(phase, aspect);
	float scale = info.z;
	vec2 p = rotate_plane(-info.w) * ((uv - info.xy) * vec2(aspect, -1.0) / scale);
	if (p.x > 1.18 || p.x < -3.0 || abs(p.y) > 1.10) {
		return sky;
	}
	vec2 map = p * vec2(1.0 / 3.0, -1.0 / 1.5) + 0.5;
	float t = phase + 0.5;
	float appearance = smoothstep(-3.0, 1.8, phase) * (1.0 - smoothstep(17.2, 22.0, phase));
	float pixel = px / scale;
	vec3 trail = wake(p, 1, t, pixel) + wake(p, 3, t, pixel) + wake(p, 4, t, pixel);
	sky += trail * appearance * smoothstep(-0.18, 2.7, phase) * (1.0 - smoothstep(14.68, 17.4, phase));
	if (min(map.x, map.y) > 0.0 && max(map.x, map.y) < 1.0) {
		vec4 animal = textureLod(whale_map, map, 0.0);
		float erosion = dust(p * vec2(3.86, 13.84) + vec2(t * 1.6, 0.0));
		float shedding = (dissolve_at(p.x) - phase) * SHEDDING_SPEED + 0.65 * (erosion - 0.5);
		float birth = smoothstep(-0.86, 0.68, p.x + 0.43 * phase + 0.37 * (erosion - 0.5));
		float mask = smoothstep(-0.38, 0.21, shedding) * birth;
		float sparkle = spray(map, t, pixel);
		vec3 gold = vec3(1.43, 0.849, 0.32);
		float flow = grains((p + vec2(0.23 * t, 0.02 * t)) * 136.0, clamp(pixel * 67.0, 0.063, 0.124), t, 0.25);
		vec3 sand = gold * (0.21 + flow * 3.5) * bell(shedding * 2.3);
		sky = mix(sky, animal.rgb, animal.a * appearance * (0.77 + 0.23 * erosion) * mask);
		sky += appearance * (gold * sparkle * mask + animal.a * sand);
	}
	return sky;
}
