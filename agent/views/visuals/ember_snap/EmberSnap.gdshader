shader_type canvas_item;

// One post-process combines local scorch, wind-driven grain motion, and a
// single end-of-run sweep. The source screen is sampled once for the base
// image and again only for returning dust grains.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform int zone_count = 0;
// xy = screen UV center, z = radius in viewport-height units, w = dissolve progress.
uniform vec4 zones[6];
// x = red error amount, y = noise seed, z = active, w = failed.
uniform vec4 zone_fx[6];
uniform float end_progress = 0.0;
uniform float end_red = 0.0;
uniform float activity_energy : hint_range(0.0, 1.0) = 0.0;
uniform float time = 0.0;
uniform float light_mode : hint_range(0.0, 1.0) = 0.0;
uniform vec4 bg_color : source_color = vec4(0.08, 0.08, 0.09, 1.0);
uniform vec4 ash_color : source_color = vec4(0.55, 0.5, 0.45, 1.0);
uniform vec4 scorch_color : source_color = vec4(0.04, 0.03, 0.03, 1.0);
uniform vec4 ember_color : source_color = vec4(1.0, 0.55, 0.2, 1.0);
uniform vec4 ember_core : source_color = vec4(1.0, 0.86, 0.55, 1.0);
uniform vec4 error_color : source_color = vec4(1.0, 0.3, 0.25, 1.0);

const float GRAIN_PX = 3.0;
const int SEARCH_STEPS = 10;
const int REFINE_STEPS = 3;
const vec2 WIND = vec2(0.87, -0.49);


float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}


float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}


float zone_age(vec2 px, vec2 viewport_px, out float red, out float seed) {
	vec2 uv = px / viewport_px;
	float aspect = viewport_px.x / viewport_px.y;
	float best = -1.0;
	red = 0.0;
	seed = 0.0;
	float grain_noise = hash12(floor(px / GRAIN_PX) + 91.0);
	for (int index = 0; index < 6; index++) {
		if (index >= zone_count) {
			break;
		}
		vec4 zone = zones[index];
		float dist = length((uv - zone.xy) * vec2(aspect, 1.0)) / max(zone.z, 0.0001);
		if (dist > 1.45) {
			continue;
		}
		float noise = value_noise(uv * vec2(aspect, 1.0) * 22.0 + zone_fx[index].y * 37.0) * 0.86 + grain_noise * 0.14;
		float age = zone.w - (dist * 0.78 + noise * 0.22);
		if (age > best) {
			best = age;
			red = zone_fx[index].x;
			seed = zone_fx[index].y;
		}
	}
	return best;
}


float end_age(vec2 px, vec2 viewport_px) {
	if (end_progress <= 0.0) {
		return -1.0;
	}
	vec2 uv = px / viewport_px;
	float aspect = viewport_px.x / viewport_px.y;
	float noise = value_noise(uv * vec2(aspect, 1.0) * 9.0) * 0.86 + hash12(floor(px / GRAIN_PX) + 91.0) * 0.14;
	return end_progress - (0.74 * (1.0 - uv.x) + 0.26 * noise);
}


float age_at(vec2 px, vec2 viewport_px, bool end_layer, out float red, out float seed) {
	if (end_layer) {
		red = end_red;
		seed = 17.0;
		return end_age(px, viewport_px);
	}
	return zone_age(px, viewport_px, red, seed);
}


float residual(vec2 p, float walked, float reach, vec2 viewport_px, bool end_layer) {
	float red;
	float seed;
	float age = age_at(p - WIND * walked, viewport_px, end_layer, red, seed);
	return max(age, 0.0) * max(age, 0.0) * reach - walked;
}


vec2 gather_dust(vec2 p, float reach, vec2 viewport_px, vec2 pixel, bool end_layer, out vec3 dust) {
	dust = vec3(0.0);
	vec2 perp = vec2(-WIND.y, WIND.x);
	vec2 seek = p - perp * (value_noise(p * 0.012 + time * 0.25) - 0.5) * reach * 0.18;
	float prev_s = 0.5;
	float prev_r = residual(seek, prev_s, reach, viewport_px, end_layer);
	float lo = -1.0;
	float hi = -1.0;
	float lo_r = 0.0;
	for (int step_index = 1; step_index <= SEARCH_STEPS; step_index++) {
		float s = reach * pow(float(step_index) / float(SEARCH_STEPS), 1.35) + 0.5;
		float r = residual(seek, s, reach, viewport_px, end_layer);
		if ((prev_r > 0.0) != (r > 0.0)) {
			lo = prev_s;
			hi = s;
			lo_r = prev_r;
			break;
		}
		prev_s = s;
		prev_r = r;
	}
	if (lo < 0.0) {
		return vec2(0.0);
	}
	for (int refine = 0; refine < REFINE_STEPS; refine++) {
		float mid = (lo + hi) * 0.5;
		float r = residual(seek, mid, reach, viewport_px, end_layer);
		if ((r > 0.0) == (lo_r > 0.0)) {
			lo = mid;
			lo_r = r;
		} else {
			hi = mid;
		}
	}
	vec2 source = seek - WIND * ((lo + hi) * 0.5);
	float red;
	float seed;
	float age = age_at(source, viewport_px, end_layer, red, seed);
	if (age <= 0.0) {
		return vec2(0.0);
	}
	vec2 grain = floor(source / GRAIN_PX);
	vec3 src = texture(screen_texture, clamp((grain + 0.5) * GRAIN_PX * pixel, vec2(0.0), vec2(1.0))).rgb;
	float ink = clamp(length(src - bg_color.rgb) * 3.0, 0.0, 1.0);
	float pick = hash12(grain + 17.0 + seed);
	if (pick > mix(0.18, 0.72, ink)) {
		return vec2(0.0);
	}
	vec2 jitter = vec2(hash12(grain + 3.1), hash12(grain + 7.9)) - 0.5;
	vec2 local = fract(source / GRAIN_PX) - 0.5 - jitter * 0.3;
	float dot_radius = 0.48 - age * 0.16;
	float dot_mask = 1.0 - smoothstep(dot_radius - 0.12, dot_radius, length(local));
	float fade = 1.0 - smoothstep(0.55, 1.15, age);
	vec3 dust_color = mix(ash_color.rgb, mix(ember_core.rgb, error_color.rgb, red), clamp(age * 0.65, 0.0, 0.65));
	dust = mix(src, dust_color, clamp(age * 0.6, 0.0, 0.65));
	return vec2(dot_mask * fade * (0.12 + 0.88 * ink), red);
}


float gather_flake(vec2 p, vec2 pixel, out vec3 flake) {
	flake = vec3(0.0);
	if (activity_energy <= 0.001) {
		return 0.0;
	}
	const float FLAKE_REACH = 58.0;
	for (int step_index = 0; step_index < 5; step_index++) {
		float s = FLAKE_REACH * (float(step_index) + 0.5) / 5.0;
		vec2 source = p - WIND * s;
		vec2 grain = floor(source / GRAIN_PX);
		float pick = hash12(grain + 41.0);
		if (pick > activity_energy * 0.06) {
			continue;
		}
		float phase = fract(time * (0.35 + pick * 6.0) + hash12(grain + 5.0));
		vec2 landed = (grain + 0.5) * GRAIN_PX + WIND * phase * FLAKE_REACH;
		if (length(landed - p) > GRAIN_PX * 0.65) {
			continue;
		}
		vec3 src = texture(screen_texture, clamp((grain + 0.5) * GRAIN_PX * pixel, vec2(0.0), vec2(1.0))).rgb;
		if (length(src - bg_color.rgb) < 0.12) {
			continue;
		}
		flake = mix(src, ash_color.rgb, phase * 0.6);
		return sin(phase * PI) * 0.8;
	}
	return 0.0;
}


void fragment() {
	vec3 source = texture(screen_texture, SCREEN_UV).rgb;
	vec2 viewport_px = vec2(1.0) / SCREEN_PIXEL_SIZE;
	vec2 p = SCREEN_UV * viewport_px;
	vec3 result = source;
	float zone_red;
	float zone_seed;
	float local_age = zone_age(p, viewport_px, zone_red, zone_seed);
	float end_layer_age = end_age(p, viewport_px);
	float own = max(local_age, end_layer_age);
	float own_red = end_layer_age >= local_age ? end_red : zone_red;
	vec3 ember = mix(ember_color.rgb, error_color.rgb, own_red);

	if (own > -0.24) {
		float scorch = smoothstep(-0.24, 0.42, own);
		float soot_noise = 0.68 + 0.32 * value_noise(p * 0.08 + zone_seed * 13.0);
		result = mix(result, mix(scorch_color.rgb, result * 0.42, 0.32), scorch * 0.58 * soot_noise);
	}
	if (own > 0.0) {
		result = bg_color.rgb;
	} else if (own > -0.045) {
		float edge = 1.0 - smoothstep(0.0, 0.045, -own);
		float flicker = 0.75 + 0.25 * hash12(floor(p / GRAIN_PX) + floor(time * 18.0));
		result = mix(result, light_mode > 0.5 ? result * ember : ember, edge * 0.72 * flicker);
	}
	if (zone_count > 0) {
		vec3 dust;
		vec2 hit = gather_dust(p, viewport_px.y * 0.19, viewport_px, SCREEN_PIXEL_SIZE, false, dust);
		result = mix(result, dust, hit.x);
	}
	if (end_progress > 0.0) {
		vec3 dust;
		vec2 hit = gather_dust(p, viewport_px.x * 0.52, viewport_px, SCREEN_PIXEL_SIZE, true, dust);
		result = mix(result, dust, hit.x);
	}
	vec3 flake;
	float flake_alpha = gather_flake(p, SCREEN_PIXEL_SIZE, flake);
	result = mix(result, flake, flake_alpha);
	float glow = exp(-abs(own) / 0.055) * (0.12 + 0.3 * activity_energy);
	result += mix(ember_core.rgb, ember.rgb, 0.42) * glow;
	COLOR = vec4(clamp(result, 0.0, 1.0), 1.0);
}
