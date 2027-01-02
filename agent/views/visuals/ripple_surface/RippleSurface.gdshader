shader_type canvas_item;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"
#include "res://agent/views/visuals/ripple_surface/RipplePlane.gdshaderinc"

uniform sampler2D field_tex : repeat_disable, filter_linear;
uniform float activity;
uniform float lead;
uniform float field_time;
uniform float failure_tint;
uniform vec2 fault_position;
uniform vec4 accent_color : source_color;
uniform vec4 deep_color : source_color;
uniform vec4 error_color : source_color;
uniform bool daylight;

float bell(float x) {
	return exp2(-x * x);
}

// Integrate glints narrower than a pixel instead of letting them flicker.
float strip(float x, float width) {
	float footprint = fwidth(x);
	float scale = inversesqrt(width * width + 0.22 * footprint * footprint);
	return width * scale * bell(x * scale);
}

// Wind in three directions. Different phase velocities break up the long
// reflections without adding noise to the simulated wave velocities.
vec2 wind(vec2 p, float time) {
	vec3 phase = p.x * vec3(31.0, 16.0, -19.0) + p.y * vec3(15.0, 51.0, 72.0);
	phase += time * vec3(0.54, -0.59, 0.83);
	vec3 v = sin(phase);
	vec3 w = cos(phase.yzx * 2.3 + v.zxy);
	return vec2(v.x + 0.53 * v.z + 0.28 * w.y, v.y + 0.73 * v.z + 0.45 * w.x + 0.21 * w.z);
}

float height_at(vec2 uv) {
	vec4 state = texture(field_tex, uv);
	return state.r + state.g + dot(state.ba, WAVE_SPEEDS) * lead;
}

// Concentration of refracted light on the bed. A bundle of neighbouring
// rays pinches to a line when the area of its footprint falls to zero.
float focus(vec2 pos, vec2 step_uv, float h) {
	float xx = height_at(pos + vec2(step_uv.x, 0.0)) + height_at(pos - vec2(step_uv.x, 0.0)) - 2.0 * h;
	float yy = height_at(pos + vec2(0.0, step_uv.y)) + height_at(pos - vec2(0.0, step_uv.y)) - 2.0 * h;
	float xy = 0.25 * (height_at(pos + step_uv) + height_at(pos - step_uv)
		- height_at(pos + vec2(step_uv.x, -step_uv.y)) - height_at(pos - vec2(step_uv.x, -step_uv.y)));
	float area = (1.0 + 87.0 * xx) * (1.0 + 87.0 * yy) - 87.0 * 87.0 * xy * xy;
	return strip(area, 0.13) + 0.21 * strip(area, 0.46);
}

vec3 seeds(vec2 id) {
	vec3 q = fract(id.xyx * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19);
	return fract((q.xxy + q.yzz) * q.zyx);
}

// Small suspended motes. Each one comes in and out of focus as the light
// moves across the water. Their projected depth controls the parallax.
float motes(vec2 p, float time, float depth) {
	vec2 grid = p * vec2(20.0, 25.0) + vec2(0.031, 0.008) * time;
	vec3 v = seeds(floor(grid));
	vec2 delta = fract(grid) - 0.2 - 0.6 * v.xy;
	float phase = v.z * 74.0 + time * (0.5 + v.x);
	delta += 0.07 * vec2(sin(phase), cos(phase * 0.73));
	float radius = length(delta);
	float flicker = smoothstep(0.27, 1.0, cos(phase * 1.8));
	float spread = 0.017 + 0.038 * v.y * v.y + depth;
	float point = bell(radius / spread);
	float halo = bell(radius / (spread * 3.6));
	return flicker * (0.14 + 0.86 * v.z) * (point + 0.12 * halo);
}

#include "res://agent/views/visuals/ripple_surface/RippleSplash.gdshaderinc"

void fragment() {
	vec2 p = pool_uv(UV);
	vec2 cell = 1.0 / vec2(textureSize(field_tex, 0));
	vec2 metric = vec2(cell.y / cell.x, 1.0);
	vec2 plane = (p - 0.5) * metric;
	vec2 swell = wind(plane, field_time);
	vec2 facets = wind(plane * 4.6 + 0.009 * swell, field_time * 2.4);
	float heat = failure_tint * bell(length((p - pool_uv(fault_position)) * metric) * 3.8);
	vec3 glass = mix(accent_color.rgb, error_color.rgb, heat);
	vec3 blue = mix(deep_color.rgb, error_color.rgb, heat * 0.64);
	vec3 pearl = mix(vec3(1.0), glass, 0.095);
	vec3 gold = vec3(1.0, 0.77, 0.44);

	p += (0.0014 * swell + 0.00029 * facets) / metric;
	float h = height_at(p);
	float l = height_at(p - vec2(cell.x, 0.0));
	float r = height_at(p + vec2(cell.x, 0.0));
	float u = height_at(p - vec2(0.0, cell.y));
	float d = height_at(p + vec2(0.0, cell.y));
	vec2 slope = vec2(r - l, d - u) * 11.9;
	float curvature = (4.0 * h - l - r - u - d) * 65.0;
	float energy = length(slope);
	float weight = 1.0 - exp(-energy * 7.0);
	float crest = 1.0 - exp(-1.75 * max(0.0, curvature));
	float trough = 1.0 - exp(-1.35 * max(0.0, -curvature));

	// An oblique view into a clear pool. Resolve the sky in the reflected
	// direction, including a narrow, much warmer streak of sunlight.
	vec3 eye = normalize(vec3((0.50 - UV.x) * 0.65, 0.93 - UV.y * 0.15, 0.45 + 0.36 * UV.y));
	vec2 gradient = slope * inversesqrt(1.0 + energy * energy * 0.68);
	gradient += (0.007 * swell + 0.0033 * facets) * (1.0 + weight);
	vec3 n = normalize(vec3(-gradient, 1.0));
	vec3 ray = reflect(-eye, n);
	float fresnel = pow(1.0 - clamp(dot(eye, n), 0.0, 1.0), 3.0);
	float sky = ray.z - ray.x * 0.22;
	float light = sky - 0.836;
	float canopy = sky - 0.36;
	float side = ray.x - 0.225 + 0.145 * ray.z;
	float path = bell(side * 4.7);
	float sheen = bell(light * 7.0);
	float glint = strip(light, 0.017) + 0.55 * strip(light - 0.067, 0.009);
	float fleck = strip(canopy, 0.008) + 0.64 * strip(canopy + 0.028, 0.024);
	float flicker = 0.5 + 0.5 * sin(plane.y * 852.0 + facets.x * 2.0 + field_time * 2.4);
	float spark = strip(side + 0.026 * facets.x, 0.009) * bell((ray.z - 0.54 + 0.026 * facets.y) * 27.0);
	spark *= 0.17 + 0.83 * flicker;
	float sunrise = path * bell((ray.z - 0.58) * 5.0);
	float silver = (0.87 * glint + 0.74 * fleck + 0.45 * strip(side + 0.56, 0.013)) * weight;
	float fringe = strip(sky - 0.62, 0.006) * bell((ray.x + 0.07) * 3.2);
	silver += fringe * weight * 0.90;
	float amber = 0.36 * sunrise * weight + 0.98 * spark;

	vec4 reading = protected_ui(SCREEN_UV);
	vec2 bend = slope * inversesqrt(1.0 + dot(slope, slope));
	vec2 offset = bend * vec2(1.0, 0.67) / metric * 0.038;
	vec3 refracted = textureLod(ui, SCREEN_UV + offset, 2.3).rgb;
	vec3 base = reading.rgb + clamp(refracted - reading.rgb, vec3(-0.07), vec3(0.07)) * weight;
	vec3 water = base;
	float light_path = bell((UV.x - 0.74 + UV.y * 0.29 + 0.1 * bend.y) * 4.7);
	// Shafts of light part at the far rim of the pool.
	float shaft = (UV.x - 0.92 + bend.x * 0.12) / (0.71 + UV.y + 0.04 * bend.y);
	float drift = 0.31 * field_time;
	float beams = 0.39 * cos(26.0 * shaft + drift) + 0.25 * sin(58.0 * shaft - drift * 0.76);
	beams += 0.17 * sin(117.0 * shaft + drift) + 0.1 * cos(223.0 * shaft - drift * 0.35);
	float depth = max(0.0, light_path * (1.08 - UV.y) * (1.0 + 0.48 * beams) + 0.19 * path + 0.046 * swell.y);
	float radiance = bell((UV.x - 0.75 + UV.y * 0.06 + 0.08 * bend.x) * 8.9) * bell(UV.y * 4.1);
	float caustic = focus(p, cell * 2.0, h);
	float dust = motes(plane + bend * 0.027, field_time, 0.018) * (0.085 + 0.20 * depth + 0.21 * weight);
	dust += motes(plane * 0.68 + 4.0 + bend * 0.014, field_time, 0.0) * (0.14 + 0.31 * depth + 0.54 * weight);
	if (daylight) {
		vec3 tint = mix(blue, glass, 0.05 + 0.95 * smoothstep(0.2, 0.87, sky));
		// A bright surface needs shadows below the crests and a darker
		// patch of reflected sky behind the path of the sun.
		float pool = 0.26 * depth + path * bell((UV.y - 0.22) * 2.7) * 0.16;
		float shade = 0.83 * trough + weight * (0.37 + 0.31 * (1.0 - sheen)) + 0.26 * crest;
		water = mix(water, tint, clamp(pool + 0.86 * shade, 0.0, 0.93));
		water *= 1.0 - min(0.57, (0.44 * fleck + 0.27 * fresnel) * weight + 0.26 * trough + 0.21 * caustic);
		water = mix(water, gold, min(1.0, amber * 0.58 + radiance * 0.33));
		float highlights = silver + 0.59 * crest + 0.33 * weight * sheen + 0.17 * caustic;
		water = mix(water, vec3(1.0), min(1.0, highlights + 0.46 * spark));
		water = mix(water, mix(tint, gold, 0.22), min(1.0, dust));
	} else {
		water = base * (1.0 - 0.63 * weight) + (glass * 0.105 + blue * 0.195) * depth;
		water += weight * (blue * (0.115 + 0.37 * fresnel) + glass * (0.085 + sheen * 0.34));
		water *= 1.0 - 0.82 * trough;
		water += crest * (0.23 * glass + 0.05 * pearl);
		water += caustic * (0.29 * glass + 0.19 * pearl);
		water += silver * pearl + (amber + radiance * (0.20 + 0.19 * path)) * gold;
		water += dust * mix(pearl, gold, 0.57);
		// Roll the brightest glints into white without hard clipping.
		vec3 excess = max(water - 0.66, vec3(0.0));
		water += 0.34 * (vec3(1.0) - exp(-excess * 2.94)) - excess;
	}
	water = splash_water(UV, SCREEN_PIXEL_SIZE, slope, glass, blue, water);
	COLOR = vec4(water, COLOR.a * smoothstep(0.0, 0.86, activity) * (1.0 - reading.a));
}
