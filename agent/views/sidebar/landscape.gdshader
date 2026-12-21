shader_type canvas_item;
render_mode unshaded;

uniform vec2 rect_size;
uniform vec4 surface : source_color;
uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
uniform float list_top;
uniform float list_end;
uniform float span = 1.0;
uniform float travel : hint_range(0.0, 1.0) = 0.0;

#include "res://agent/views/sidebar/sky_math.gdshaderinc"
#include "res://agent/views/sidebar/valley_wind.gdshaderinc"

const vec2 SKY_SOURCE = vec2(0.68, 0.55);
const float MOON_RADIUS = 0.058;

// The sky reaches full contrast just below the last visible row.
float valley_clearance(float y) {
	return smoothstep(0.0, span * 0.15, y - list_end);
}

#include "res://agent/views/sidebar/valley_life.gdshaderinc"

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
	if (intensity == 0.0) {
		return intensity;
	}
	// Each star keeps its position. Two rhythms per cell avoid synchronized flashes.
	vec2 rates = floor(vec2(19.0, 43.0) + offset * vec2(26.0, 31.0));
	vec2 pulse = sin(phase * rates + TAU * offset.yx);
	return intensity * (1.0 + motion * dot(pulse, vec2(0.38, 0.16)));
}

// A break in the mist casts two soft shafts across the distant slopes and their reflection.
// They appear only in the space below the list.
float valley_light(vec2 land, float clear) {
	float height = SKY_SOURCE.y - land.y;
	if (clear <= 0.0 || height <= 0.07) {
		return 0.0;
	}
	float angle = (land.x - SKY_SOURCE.x) / height + 0.17 + 0.14 * sin(phase * 6.0);
	float wide = 1.0 - smoothstep(0.04, 0.39, abs(angle));
	float narrow = 1.0 - smoothstep(0.015, 0.105, abs(angle + 0.39 + 0.06 * sin(phase * 9.0)));
	return (wide + 0.48 * narrow) * clear * smoothstep(0.07, 0.22, height);
}

// The long swells and the smaller cross-ripples also support the two ends of the hull.
float swell(vec2 p) {
	vec3 fronts = p.x * vec3(13.0, -29.0, 43.0) + p.y * vec3(107.0, 197.0, 325.0);
	return dot(sin(fronts + phase * vec3(38.0, 61.0, -93.0)), vec3(0.54, 0.30, 0.16));
}

// Local coordinates in mast heights. Mirror both sails into the same broken bands as the light.
vec3 sailboat(vec3 water, vec2 p, float aa, float ripple, float tilt, vec3 ink, float backlight, float gust) {
	// A hard waterline would flash an entire row of pixels when the hull bobs.
	float mirror = 1.0 - smoothstep(-aa * 0.75, aa * 0.75, p.y);
	p.x += mirror * (ripple - 0.5) * (0.07 + 0.42 * abs(p.y));
	p.y = abs(p.y);
	p = mat2(vec2(cos(tilt), -sin(tilt)), vec2(sin(tilt), cos(tilt))) * p;
	vec3 c = water;
	float hull = max(abs(p.x) - 0.42 - 1.05 * p.y, p.y - 0.091 - 0.20 * p.x * p.x);
	c = mix(c, ink, 1.0 - smoothstep(-aa, aa, hull));
	vec3 canvas = night ? vec3(1.0, 0.86, 0.46) : vec3(0.92, 0.52, 0.17);
	vec3 rim = night ? vec3(0.88, 0.96, 1.0) : vec3(1.0, 0.92, 0.61);
	float deck = abs(p.y - 0.102 - 0.20 * p.x * p.x);
	c = mix(c, rim, backlight * 0.74 * (1.0 - smoothstep(0.0, aa + 0.01, max(deck, abs(p.x) - 0.51))));

	for (int i = 0; i < 2; i++) {
		vec2 q = i == 0 ? p : (p - vec2(0.12, 0.036)) * vec2(-1.51, 1.47);
		float mast = max(abs(q.x) - 0.017, q.y - 1.0);
		c = mix(c, ink, 1.0 - smoothstep(-aa, aa, mast));

		// Bend the seams and both hems around the same fullness of the sail.
		float wind = sin(phase * 21.0 + float(i) * 1.3) + gust * (i == 0 ? 2.25 : 1.48);
		float chord = 0.37 - 0.18 * q.y * q.y + (0.040 + 0.016 * wind) * sin((q.y - 0.16) * 5.0);
		float u = clamp(-q.x / max(0.08, chord), 0.0, 1.0);
		float arch = u * (1.0 - u);
		float top = q.y - 0.97 - q.x * 0.77 + 0.07 * arch;
		float cloth = max(max(-q.x - chord, q.x + 0.035), max(0.16 + 0.09 * arch - q.y, top));
		if (cloth >= aa) {
			continue;
		}
		float seams = cos((q.y - 0.18 * arch) * 35.0);
		float fold = sin(4.0 * u - 0.68 + 0.24 * wind);
		vec3 silk = mix(vec3(0.77, 0.108, 0.052), canvas, 0.79 * (1.0 - q.y) + 0.095 * seams + 0.105 * fold);
		silk *= 0.89 + 0.11 * fold;
		silk += backlight * vec3(0.21, 0.11, 0.03) * (0.81 + 0.32 * fold);
		float hem = 1.0 - smoothstep(0.0, aa + 0.011, abs(max(top, -q.x - chord)));
		silk = mix(silk, rim, hem * (0.14 + 0.76 * backlight));
		c = mix(c, silk, 1.0 - smoothstep(-aa, aa, cloth));
	}
	return mix(c, water, mirror * (0.53 + 0.46 * ripple));
}

float orbit(float x) {
	float t = x - 0.76;
	return 0.566 + t * 0.35 - t * t * 0.74;
}

vec3 landscape(vec2 p, float px, float clear, out vec4 silhouettes) {
	float lake = 0.18;
	vec2 source = SKY_SOURCE;
	float radius = night ? MOON_RADIUS : 0.050;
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
	// The mist follows the breeze down the right bank, then across the water.
	float room = mix(0.55 * smoothstep(0.28, 0.76, p.x), 1.0, clear);
	float valley = wind_at(2.94 + 0.84 * (1.0 - clamp(p.x, 0.0, 1.0))) * room;
	vec2 air = (p - source) * vec2(3.5, 2.8) + vec2(0.22, -0.047) * valley;
	float wind = sky_wind(air) * (0.86 + 0.34 * clear + 0.28 * valley);
	if (night) {
		c += mix(tint, light, 0.28) * wind * 0.33;
	} else {
		c = mix(c, mix(tint, gold, 0.45), wind * 0.22);
	}
	if (night && p.y >= lake) {
		c += glints(p, px, 0.65 + 0.35 * clear) * light * (0.52 + 0.48 * clear);
	}
	// The moving spark belongs in the open sky, away from the ends of titles.
	vec3 trails = c;
	if (clear > 0.0) {
		vec2 arcs = vec2(p.y - orbit(p.x), p.y - orbit(p.x - 0.16) - 0.035);
		vec2 lines = 1.0 - smoothstep(vec2(0.0), px * vec2(1.0, 1.25), abs(arcs));
		trails = mix(c, gold, dot(lines, vec2(0.60, 0.27)) * smoothstep(0.30, 0.68, p.y));
		float sx = 0.49 + 0.33 * travel + 0.084 * sin(phase * 23.0) + 0.023 * sin(phase * 43.0);
		vec2 spark = p - vec2(sx, orbit(sx));
		float shimmer = sin(phase * 33.0);
		trails += gold * (star(spark, 0.024 + 0.005 * shimmer) + (0.5 + 0.12 * shimmer) * exp(-length(spark) * 95.0));
		trails = mix(c, trails, clear);
	}
	c = sun_or_moon(c, trails, (p - source) / radius, px / radius);

	// Evaluate one set of ridges on either side of the waterline.
	float depth = max(0.0, lake - p.y);
	float value = 0.5;
	float ripples = 0.0;
	vec2 land = p + vec2(0.0, depth * 2.0);
	if (p.y < lake) {
		float ripple = hash(floor(vec2(p.x * 32.0 + p.y * 60.0, p.y * 237.0)));
		float stripe = hash(vec2(floor(p.y * 285.0), 12.7));
		// Keep the fine grain stationary. Move only the reflected contours and their light.
		float grain = mix(ripple, stripe, 0.6);
		// A soft front moves diagonally from the far bank toward the viewer.
		ripples = wind_at(3.45 + depth * 5.2 + 0.47 * (1.0 - clamp(p.x, 0.0, 1.0)));
		ripples *= mix(0.28 * smoothstep(0.35, 0.76, p.x), 1.0, clear);
		float wave = smoothstep(0.0, 0.035, depth) * swell(p) * (1.0 + mix(0.64, 0.94, clear) * ripples);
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
	// Keep the birds behind every ridge, but give their fine lines a separate
	// opacity in the gaps between titles. The left text column stays quieter.
	silhouettes = vec4(shadow, 0.0);
	float visibility = flock_opacity * (night ? edge_light_opacity : mix(edge_light_opacity, 1.0, clear));
	if (visibility > 0.0 && p.y > 0.28 && p.y < 0.72) {
		vec4 sky_mask = 1.0 - rock;
		float open_sky = sky_mask.x * sky_mask.y * sky_mask.z * sky_mask.w;
		float contrast = mix(0.20, 0.84, smoothstep(0.19, 0.68, p.x));
		vec2 wings = flock(p, px, clear);
		// Distant wings catch a sliver of light, then go dark across the crescent.
		float shine = wings.y * mix(0.55, 0.16, clear) * smoothstep(radius, 1.8 * radius, dist);
		if (shine > 0.0) {
			silhouettes.rgb = mix(shadow, light, shine / (wings.x + shine));
		}
		silhouettes.a = visibility * mix(contrast, 1.0, clear) * open_sky * (wings.x + shine);
	}

	// Long banks of mist drift through the gaps without moving the silhouettes.
	vec4 breeze = sin(land.x * vec4(11.0, 14.0, 17.0, 19.0) - phase * vec4(15.0, 19.0, 25.0, 29.0));
	vec4 mist = noise4(vec4(land.y * 36.0 + land.x * 1.8) + vec4(1.8, 7.1, 2.7, 14.4) + 0.63 * breeze + valley * vec4(0.78, 0.98, 1.18, 1.32));
	vec3 pigment = mix(tint, accent.rgb, 0.22);
	float shafts = valley_light(land + vec2(0.036 * valley, 0.0), clear);
	c = mix(c, light, 0.17 * shafts);
	for (int i = 0; i < 4; i++) {
		float idx = float(i);
		float fog = smoothstep(0.0, 0.21, 0.46 - land.y - 0.054 * idx + mist[i] * 0.09 + breeze[i] * 0.035);
		float distance = 1.0 - 0.316 * idx;
		vec3 ink = mix(shadow, pigment, distance * (night ? 0.35 : 0.72));
		float tone = mix(0.02, night ? 0.35 : 0.59, distance * distance);
		ink = mix(ink, pale, tone + fog * distance * (night ? 0.38 : 0.31));
		ink = mix(ink, pale, (0.42 - 0.13 * clear + 0.20 * valley) * distance * smoothstep(0.02, 0.5, mist[i]) * (0.5 + 0.5 * breeze[i]));
		float rim = (1.0 - smoothstep(0.0, px * 1.5, abs(z[i]))) * distance;
		ink = mix(ink, gold, 0.39 * rim);
		ink = mix(ink, light, shafts * (0.26 + 0.41 * rim) * distance);
		c = mix(c, ink, rock[i]);
	}
	if (p.y < lake) {
		float path = abs(p.x - source.x + (value - 0.5) * 0.16 + 0.032 * sin(depth * 77.0 - phase * 36.0));
		float beam = exp(-path / (0.035 + depth * 0.39));
		c = mix(c, sky, 0.12 + 0.26 * value);
		c = mix(c, shadow, 0.44 * smoothstep(0.0, lake, depth));
		// Spread the reflected light over a softer band behind the last few rows.
		float reflection = (0.62 + 0.33 * clear) * smoothstep(0.43, 0.86, value);
		c = mix(c, light, 0.07 * value + beam * (0.18 + reflection));
		// Broken crests advance toward the viewer through the reflected light.
		float crest = sin(depth * 290.0 - 69.0 * phase + 3.5 * value + 0.8 * sin(41.0 * p.x + phase * 18.0));
		c = mix(c, light, (beam * 0.43 + 0.21 + mix(0.24, 0.56, clear) * ripples) * smoothstep(0.64, 1.0, crest) * value);
	}
	// The boat stays on its course as the list grows and shrinks.
	const float course = 0.57;
	if (p.y < 0.21 && abs(p.x - course) < 0.28) {
		// A shallow oval takes the boat slightly farther away on the return crossing.
		float drift = 0.113 * sin(phase * 5.0) + 0.007 * sin(phase * 7.0);
		float near_side = cos(phase * 5.0);
		float mast = 0.074 + 0.004 * near_side;
		vec2 center = vec2(course + drift, 0.122 - 0.007 * near_side);
		// A pair of fine wake lines fades as the hull slows to turn.
		vec2 wake = p - center;
		float aft = abs(wake.x);
		float trail = (1.0 - smoothstep(0.04, 0.155, aft)) * smoothstep(0.0, 0.025, -wake.x * near_side);
		float foam = abs(wake.y) - 0.18 * aft + 0.003 * sin(aft * 162.0 - phase * 76.0);
		float wake_light = (0.19 + 0.55 * value) * trail * abs(near_side);
		c = mix(c, light, wake_light * (1.0 - smoothstep(0.0, px + 0.001, abs(foam))));
		if (aft < 0.061 && abs(wake.y) < 1.2 * mast) {
			float stern = swell(center - vec2(0.026, 0.0));
			float bow = swell(center + vec2(0.026, 0.0));
			center.y += (bow + stern) * 0.0015;
			float gust = wind_at(3.65 + 0.40 * (1.0 - center.x)) * mix(0.23, 1.0, clear);
			float tilt = (bow - stern) * 0.028 - 0.078 * gust;
			// The sail catches the reflection as a whole, independent of each small ripple.
			float beam = 1.0 - smoothstep(0.0, 0.13, abs(center.x - source.x));
			float backlight = beam * mix(0.52 * edge_light_opacity, 1.0, clear);
			c = sailboat(c, (p - center) / mast, px / mast, value, tilt, shadow * 0.61, backlight, gust);
		}
	}
	return c;
}

// One soft ribbon rises along the right edge. Its light is spread over a long
// section of the curve so no isolated spark competes with the text.
vec3 edge_light(vec3 color, vec2 p, float gust) {
	float bend = sin(6.1 * p.y - 12.0 * phase + 0.84 * gust);
	float curl = sin(9.3 * p.y - 18.0 * phase + 0.55 * bend + 1.0);
	float d = p.x - (0.071 + 0.041 * bend - 0.012 * curl + 0.012 * gust);
	float sheen = 0.5 + 0.5 * sin(7.3 * p.y - 15.0 * phase + 0.5 * curl - 1.1);
	float width = mix(0.016, 0.005, sheen) + 0.6 / span;
	float rim = exp(-abs(d) / width);
	float veil = exp(-abs(d + 0.032 * curl) * 24.0);
	vec3 tint = mix(mineral.rgb, accent.rgb, 0.42);
	vec3 light = night ? vec3(1.0, 0.91, 0.70) : vec3(0.94, 0.51, 0.18);
	color = mix(color, tint, (0.12 + 0.14 * sheen + 0.046 * gust) * veil);
	return mix(color, light, (0.062 + 0.135 * sheen) * rim);
}

void fragment() {
	vec2 point = UV * rect_size;
	vec2 p = vec2((point.x - rect_size.x * 0.68) / span + 0.68, (rect_size.y - point.y) / span);
	float glow = max(0.0, 1.0 - length(vec2((UV.x - 0.87) * 0.74, point.y / span * 1.24)));
	vec3 color = mix(surface.rgb, accent.rgb, glow * glow * (night ? 0.095 : 0.07));
	// Soften the bright seam more than the mist behind the first few titles.
	float list_y = point.y - list_top;
	float run = wind_progress(list_y, rect_size.y - list_top, span);
	float upper = upper_list_weight(run);
	float band = smoothstep(0.0, 0.18 * span, list_y) * smoothstep(0.55, 0.95, p.y);
	// Broad shifts in the mist at the far edge leave the title column still.
	float drift = sin(3.6 * p.y + 2.8 * UV.x - 13.0 * phase);
	float bank = sin(7.2 * p.y - 4.2 * UV.x + 0.8 * drift + 9.0 * phase);
	float mist = smoothstep(0.54, 1.0, UV.x) * (0.025 + 0.14 * smoothstep(-1.18, 1.38, drift + 0.60 * bank));
	color = mix(color, mineral.rgb, mist * (1.0 - 0.40 * upper * band));
	float margin = smoothstep(0.68, 0.84, UV.x) * band * edge_light_opacity * (1.0 - 0.56 * upper);
	if (margin > 0.0) {
		vec2 side = vec2((rect_size.x - point.x) / span, p.y);
		color = mix(color, edge_light(color, side, descending_wind(run)), margin);
	}
	if (p.y < 1.0) {
		float clear = valley_clearance(point.y);
		vec4 silhouettes;
		vec3 art = landscape(p, 1.0 / span, clear, silhouettes);
		// Let the sail and its reflection show through the gaps between rows.
		float lake = 1.0 - smoothstep(0.16, 0.42, p.y);
		float pigment = mix(0.12, 0.60 + 0.055 * lake, smoothstep(0.33, 0.86, UV.x + 0.13 * lake));
		art += (hash(floor(point)) - 0.5) * 0.032;
		color = mix(color, clamp(art, 0.0, 1.0), mix(pigment, 1.0, clear) * (1.0 - smoothstep(0.65, 1.0, p.y)));
		color = mix(color, silhouettes.rgb, silhouettes.a);
	}
	float edge = smoothstep(rect_size.x - 1.1, rect_size.x, point.x);
	color = mix(color, vec3(night ? 1.0 : 0.0), edge * 0.11);
	COLOR = vec4(color, 1.0);
}
