shader_type canvas_item;
render_mode unshaded;

uniform vec2 rect_size;
uniform vec4 surface : source_color;
uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
uniform float list_end;
uniform float span = 1.0;
uniform float travel : hint_range(0.0, 1.0) = 0.0;

#include "res://agent/views/sidebar/sky_math.gdshaderinc"

vec4 random4(vec4 p) {
	p = fract(p * vec4(0.1031, 0.1099, 0.1173, 0.1217));
	p *= p + 33.33;
	return fract(p * (p + p));
}

vec4 noise4(vec4 p) {
	vec4 t = fract(p);
	return mix(random4(floor(p)), random4(floor(p) + 1.0), t * t * (3.0 - 2.0 * t)) - 0.5;
}

// Four independent silhouettes. Each octave carves smaller facets in the rock.
vec4 ridges(float x) {
	vec4 p = vec4(5.7, 7.1, 8.2, 6.3) * x + vec4(41.0, 9.7, 28.6, 10.3);
	vec4 rough = noise4(p) + 0.51 * noise4(p * 2.19) + 0.26 * noise4(p * 5.76)
			+ 0.13 * noise4(p * 13.9) + 0.06 * noise4(p * 34.6);
	vec4 valley = abs(x - vec4(0.62, 0.63, 0.52, 0.55));
	vec4 h = vec4(0.312, 0.245, 0.183, 0.093);
	h += vec4(0.11, 0.18, 0.14, 0.17) * smoothstep(vec4(0.04, 0.1, 0.12, 0.21), vec4(0.55, 0.56, 0.57, 0.6), valley);
	h += vec4(0.085, 0.19, 0.17, 0.11) * smoothstep(0.69, 0.98, x);
	h.y += 0.10 * (1.0 - smoothstep(0.0, 0.13, abs(x - 0.21)));
	h.x += 0.106 * (1.0 - smoothstep(0.0, 0.14, abs(x - 0.44)));
	h.z -= 0.05 * (1.0 - smoothstep(0.0, 0.16, abs(x - 0.59)));
	return h + rough * vec4(0.115, 0.155, 0.14, 0.09);
}

float glints(vec2 p, float pixel, float motion) {
	vec2 tile = p * vec2(14.0, 13.0);
	vec2 cell = floor(tile);
	float brightness = hash(cell);
	vec2 offset = vec2(hash(cell + 37.0), hash(cell - 23.0)) * 0.8 + 0.1;
	float r = length(fract(tile) - offset) / 14.0;
	float intensity = (1.0 - smoothstep(0.0, pixel * 0.82 + brightness * 0.002, r)) * smoothstep(0.52, 1.0, brightness);
	if (motion == 0.0 || intensity == 0.0) {
		return intensity;
	}
	// Each star keeps its position. Two rhythms per cell avoid synchronized flashes.
	vec2 rates = floor(vec2(19.0, 43.0) + offset * vec2(26.0, 31.0));
	vec2 pulse = sin(phase * rates + TAU * offset.yx);
	return intensity * (1.0 + motion * dot(pulse, vec2(0.38, 0.16)));
}

// The long swells and the smaller cross-ripples also support the two ends of the hull.
float swell(vec2 p) {
	vec3 fronts = p.x * vec3(13.0, -29.0, 43.0) + p.y * vec3(107.0, 197.0, 325.0);
	return dot(sin(fronts + phase * vec3(38.0, 61.0, -93.0)), vec3(0.54, 0.30, 0.16));
}

// Local coordinates in mast heights. Mirror both sails into the same broken bands as the light.
vec3 sailboat(vec3 water, vec2 p, float aa, float ripple, float tilt, vec3 ink, vec3 sun) {
	// A hard waterline would flash an entire row of pixels when the hull bobs.
	float mirror = 1.0 - smoothstep(-aa * 0.75, aa * 0.75, p.y);
	p.x += mirror * (ripple - 0.5) * (0.07 + 0.42 * abs(p.y));
	p.y = abs(p.y);
	p = mat2(vec2(cos(tilt), -sin(tilt)), vec2(sin(tilt), cos(tilt))) * p;
	vec3 c = water;
	float hull = max(abs(p.x) - 0.42 - 1.05 * p.y, p.y - 0.091 - 0.20 * p.x * p.x);
	c = mix(c, ink, 1.0 - smoothstep(-aa, aa, hull));

	for (int i = 0; i < 2; i++) {
		vec2 q = i == 0 ? p : (p - vec2(0.12,0.036)) * vec2(-1.51,1.47);
		float mast = max(abs(q.x) - 0.017, q.y - 1.0);
		c = mix(c, ink, 1.0 - smoothstep(-aa, aa, mast));
		float curve = q.x + 0.37 - 0.18 * q.y * q.y;
		float cloth = max(max(-curve, q.x + 0.035), max(0.16 - q.y, q.y - 0.97 - q.x * 0.77));
		vec3 silk = mix(vec3(0.76, 0.155, 0.079), sun, 0.85 * (1.0 - q.y) + 0.14 * cos(q.y * 36.0));
		c = mix(c, silk, 1.0 - smoothstep(-aa, aa, cloth));
	}
	return mix(c, water, mirror * (0.53 + 0.46 * ripple));
}

float orbit(float x) {
	float t = x - 0.76;
	return 0.566 + t * 0.35 - t * t * 0.74;
}

vec3 landscape(vec2 p, float px, float motion) {
	float lake = 0.18;
	vec2 source = vec2(0.68, 0.55);
	float radius = night ? 0.058 : 0.050;
	vec3 tint = mineral.rgb;
	vec3 shadow = night ? surface.rgb * 0.49 + tint * 0.026 : tint * 0.36 + vec3(0.045);
	vec3 sky = night ? tint * 0.55 + surface.rgb : mix(surface.rgb, tint, 0.19);
	vec3 pale = night ? mix(tint, vec3(1.0), 0.61) : vec3(1.0);
	vec3 gold = night ? vec3(1.0, 0.82, 0.47) : vec3(0.90, 0.52, 0.24);
	vec3 light = night ? vec3(0.84, 0.94, 1.0) : vec3(1.0, 0.68, 0.36);
	float dist = length(p - source);
	float haze = exp(-3.7 * abs(p.y - 0.27));
	vec3 c = mix(surface.rgb, sky, haze * (night ? 1.4 : 0.9));
	c = mix(c, pale, haze * haze * 0.82);
	c = mix(c, night ? light : gold, (night ? 0.08 : 0.35) * exp(-dist * 5.0));
	c += light * (night ? 0.10 : 0.27) * exp(-abs(dist - radius) * 18.0);
	float wind = sky_wind((p - source) * vec2(3.5, 2.8));
	if (night) {
		c += mix(tint, light, 0.28) * wind * 0.33;
	} else {
		c = mix(c, mix(tint, gold, 0.45), wind * 0.22);
	}
	if (night && p.y >= lake) {
		c += glints(p, px, motion) * light * 0.91;
	}
	vec2 arcs = vec2(p.y - orbit(p.x), p.y - orbit(p.x - 0.16) - 0.035);
	vec2 lines = 1.0 - smoothstep(vec2(0.0), px * vec2(1.0, 1.25), abs(arcs));
	vec3 trails = mix(c, gold, dot(lines, vec2(0.60, 0.27)) * smoothstep(0.30, 0.68, p.y));
	float sx = 0.49 + 0.33 * travel + 0.064 * sin(phase * 21.0) + 0.014 * sin(phase * 43.0);
	vec2 spark = p - vec2(sx, orbit(sx));
	float shimmer = sin(phase * 33.0);
	trails += gold * (star(spark, 0.024 + 0.005 * shimmer) + (0.5 + 0.12 * shimmer) * exp(-length(spark) * 95.0));
	c = sun_or_moon(c, trails, (p - source) / radius, px / radius);

	// Evaluate one set of ridges on either side of the waterline.
	float depth = max(0.0, lake - p.y);
	float value = 0.5;
	vec2 land = p + vec2(0.0, depth * 2.0);
	if (p.y < lake) {
		float ripple = hash(floor(vec2(p.x * 32.0 + p.y * 60.0, p.y * 237.0)));
		float stripe = hash(vec2(floor(p.y * 285.0), 12.7));
		// Keep the fine grain stationary. Move only the reflected contours and their light.
		float grain = mix(ripple, stripe, 0.6);
		float wave = smoothstep(0.0, 0.035, depth) * swell(p);
		value = clamp(grain + wave * 0.26, 0.0, 1.0);
		land.x += (grain - 0.5) * (0.012 + depth * 0.47) + wave * (0.002 + depth * 0.040);
		land.y += (stripe - 0.50) * 0.030 + wave * (0.001 + depth * 0.019);
	}

	vec4 z = ridges(land.x) - land.y;
	// Break up the closest ridgeline with groups of tiny conifers.
	float tree = land.x * 62.0;
	float size = hash(vec2(floor(tree), 5.23));
	float slope = abs(fract(tree) - 0.5);
	float crown = max(0.0, 1.0 - slope * 2.8) * size * size;
	z.w += crown * 0.065 * smoothstep(0.28, 0.43, abs(land.x - 0.52));
	vec4 rock = smoothstep(vec4(-px), vec4(px), z);
	// Long banks of mist drift through the gaps without moving the silhouettes.
	vec4 breeze = sin(land.x * vec4(11.0, 14.0, 17.0, 19.0) - phase * vec4(10.0, 14.0, 19.0, 23.0));
	vec4 mist = noise4(vec4(land.y * 36.0 + land.x * 1.8) + vec4(1.8, 7.1, 2.7, 14.4) + 0.43 * breeze);
	vec3 pigment = mix(tint, accent.rgb, 0.22);
	for (int i = 0; i < 4; i++) {
		float idx = float(i);
		float fog = smoothstep(0.0, 0.21, 0.46 - land.y - 0.054 * idx + mist[i] * 0.09 + breeze[i] * 0.035);
		float distance = 1.0 - 0.316 * idx;
		vec3 ink = mix(shadow, pigment, distance * (night ? 0.35 : 0.72));
		float tone = mix(0.02, night ? 0.35 : 0.59, distance * distance);
		ink = mix(ink, pale, tone + fog * distance * (night ? 0.38 : 0.31));
		ink = mix(ink, pale, 0.23 * distance * smoothstep(0.07, 0.5, mist[i]) * (0.5 + 0.5 * breeze[i]));
		float rim = (1.0 - smoothstep(0.0, px * 1.5, abs(z[i]))) * distance;
		ink = mix(ink, gold, 0.39 * rim);
		c = mix(c, ink, rock[i]);
	}
	if (p.y < lake) {
		float path = abs(p.x - source.x + (value - 0.5) * 0.13 + 0.016 * sin(depth * 77.0 - phase * 36.0));
		float beam = exp(-path / (0.035 + depth * 0.39));
		c = mix(c, sky, 0.12 + 0.26 * value);
		c = mix(c, shadow, 0.44 * smoothstep(0.0, lake, depth));
		c = mix(c, light, 0.07 * value + beam * (0.18 + 0.95 * smoothstep(0.51, 0.83, value)));
		// Broken crests advance toward the viewer through the reflected light.
		float crest = sin(depth * 290.0 - 69.0 * phase + 3.5 * value + 0.8 * sin(41.0 * p.x + phase * 18.0));
		c = mix(c, light, (beam * 0.48 + 0.12) * smoothstep(0.80, 1.0, crest) * value);
	}
	// The boat stays on its course as the list grows and shrinks.
	if (p.y < 0.21 && abs(p.x - 0.515) < 0.28) {
		// A shallow oval takes the boat slightly farther away on the return crossing.
		float drift = 0.113 * sin(phase * 4.0) + 0.007 * sin(phase * 7.0);
		float near_side = cos(phase * 4.0);
		float mast = 0.074 + 0.004 * near_side;
		vec2 center = vec2(0.515 + drift, 0.122 - 0.007 * near_side);
		// A pair of fine wake lines fades as the hull slows to turn.
		vec2 wake = p - center;
		float aft = abs(wake.x);
		float trail = (1.0 - smoothstep(0.04, 0.155, aft)) * smoothstep(0.0, 0.025, -wake.x * near_side);
		float foam = abs(wake.y) - 0.18 * aft + 0.003 * sin(aft * 162.0 - phase * 76.0);
		float wake_light = (0.19 + 0.55 * value) * trail * abs(near_side);
		c = mix(c, light, wake_light * (1.0 - smoothstep(0.0, px + 0.001, abs(foam))));
		if (abs(p.x - center.x) < 0.061) {
			float stern = swell(center - vec2(0.026, 0.0));
			float bow = swell(center + vec2(0.026, 0.0));
			center.y += (bow + stern) * 0.0015;
			float tilt = (bow - stern) * 0.028;
			c = sailboat(c, (p - center) / mast, px / mast, value, tilt, shadow * 0.61, vec3(1.0, 0.81, 0.36));
		}
	}
	return c;
}

// A few points catch the light as they rise out of the valley. Wrap cells, not
// particles, so a point never jumps across the panel at a tile boundary.
float motes(vec2 p, float px) {
	vec2 grid = vec2(p.x * 9.0 + 0.25 * sin(6.0 * p.y - phase * 16.0), p.y * 6.0 - phase * (42.0 / TAU));
	vec2 tile = floor(grid);
	tile.y = mod(tile.y, 42.0);
	float h = hash(tile);
	vec2 d = (fract(grid) - 0.5 - 0.29 * sin(TAU * vec2(h, hash(tile.yx + 3.0)))) / vec2(9.0, 6.0);
	float fire = 0.55 + 0.45 * sin(phase * floor(21.0 + 12.0 * h) + TAU * h);
	float r = length(d);
	float core = 1.0 - smoothstep(0.0, px + 0.004 * h, r);
	return (core + 0.22 * exp(-r * 120.0)) * smoothstep(0.54, 0.86, h) * fire;
}

void fragment() {
	vec2 point = UV * rect_size;
	vec2 p = vec2((point.x - rect_size.x * 0.68) / span + 0.68, (rect_size.y - point.y) / span);
	float glow = max(0.0, 1.0 - length(vec2((UV.x - 0.87) * 0.74, point.y / span * 1.24)));
	vec3 color = mix(surface.rgb, accent.rgb, glow * glow * (night ? 0.095 : 0.07));
	// Keep the stronger washes along the gutters, leaving the reading area quiet.
	float air = sin(5.0 * UV.x + 3.2 * p.y - 20.0 * phase) + 0.52 * sin(7.1 * p.y + phase * 14.0);
	float side = smoothstep(0.32, 1.0, abs(2.0 * UV.x - 1.0));
	color = mix(color, mineral.rgb, (0.042 + 0.12 * side) * smoothstep(-0.75, 1.45, air));
	float margin = smoothstep(0.50, 0.94, UV.x) * smoothstep(0.37, 1.03, p.y);
	if (margin > 0.0) {
		float distance = (1.0 - UV.x) * 1.45 + 0.095 * air;
		float wisp = sky_wind(vec2(-p.y * 1.48, distance));
		float light = 0.17 * wisp + 0.50 * motes(p, 1.0 / span);
		vec3 hue = night ? mix(mineral.rgb, vec3(1.0, 0.88, 0.60), 0.62) : mix(mineral.rgb, vec3(0.94, 0.56, 0.19), 0.58);
		color = mix(color, hue, light * margin);
	}
	if (p.y < 1.0) {
		// A full list lowers the contrast of the moving scene instead of stopping it.
		float clear = smoothstep(0.0, span * 0.15, point.y - list_end);
		vec3 art = landscape(p, 1.0 / span, 0.65 + clear * 0.35);
		float pigment = mix(mix(0.19, 0.52, smoothstep(0.30, 0.86, UV.x)), 1.0, clear);
		art += (hash(floor(point)) - 0.5) * 0.032;
		// Clamp additive highlights before applying the veil, so the passing glint
		// cannot burn through the lettering when an ellipsized title spans the panel.
		color = mix(color, clamp(art, 0.0, 1.0), pigment * (1.0 - smoothstep(0.65, 1.0, p.y)));
	}
	float edge = smoothstep(rect_size.x - 1.1, rect_size.x, point.x);
	color = mix(color, vec3(night ? 1.0 : 0.0), edge * 0.11);
	COLOR = vec4(color, 1.0);
}
