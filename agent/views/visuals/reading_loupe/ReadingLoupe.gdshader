shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/VisualBlend.gdshaderinc"

uniform vec2 radius_uv = vec2(0.30);
uniform vec2 center_uv = vec2(0.4, 0.6);
uniform vec2 focus_uv = vec2(0.4, 0.6);
uniform vec2 tilt = vec2(0.0);
uniform float zoom_scale : hint_range(1.0, 1.75) = 1.0;
uniform float lift = 0.0;
uniform float phase = 0.0;
uniform float activity = 0.0;
uniform float pulse = 0.0;
uniform float scale_opacity = 0.0;
uniform vec4 accent : source_color;
uniform bool light_theme;

const float GLASS = 0.902;
const vec3 SILVER = vec3(0.87, 0.94, 1.0);
const vec3 GOLD = vec3(1.0, 0.81, 0.53);

// A Gaussian strip in local lens coordinates.
float strip(float d, float width) {
	float x = d / width;
	return exp2(-x * x);
}

float band(float x, float start, float end, float aa) {
	return smoothstep(start - aa, start + aa, x) * (1.0 - smoothstep(end - aa, end + aa, x));
}

// Reconstruct the centre of a text stroke with the five strongest taps of a
// separable cubic filter. Group each central pair into one hardware linear read.
vec3 typeset(vec2 uv, vec2 pixel) {
	vec2 coord = uv / pixel - 0.5;
	vec2 base = floor(coord);
	vec2 t = coord - base;
	vec2 a = -0.5 * t * (1.0 - t) * (1.0 - t);
	vec2 d = -0.5 * t * t * (1.0 - t);
	vec2 c = t * t * (2.0 - 1.5 * t) + 0.5 * t;
	vec2 mid = 1.0 - a - d;
	vec2 sample_pos = (base + 0.5 + c / mid) * pixel;
	vec2 lo = (base - 0.5) * pixel;
	vec2 hi = (base + 2.5) * pixel;
	vec3 center = textureLod(ui, sample_pos, 0.0).rgb;
	vec3 x0 = textureLod(ui, vec2(lo.x, sample_pos.y), 0.0).rgb;
	vec3 x1 = textureLod(ui, vec2(hi.x, sample_pos.y), 0.0).rgb;
	vec3 y0 = textureLod(ui, vec2(sample_pos.x, lo.y), 0.0).rgb;
	vec3 y1 = textureLod(ui, vec2(sample_pos.x, hi.y), 0.0).rgb;
	vec3 detail = ((x0 - center) * a.x + (x1 - center) * d.x) * mid.y
		+ ((y0 - center) * a.y + (y1 - center) * d.y) * mid.x;
	// Limit the sharpening to the range already present in the five samples.
	// A light glyph cannot leave a dark halo, or vice versa on white paper.
	vec3 low = min(min(x0, x1), min(y0, y1));
	vec3 high = max(max(x0, x1), max(y0, y1));
	vec3 contrast = center - (x0 + x1 + y0 + y1) * 0.25;
	detail += 0.24 * contrast * smoothstep(1.0, 1.38, zoom_scale);
	return clamp(center + detail, min(low, center), max(high, center));
}

// Two studio windows and a warm bounce, reflected in the machined bevels.
vec3 reflection(vec2 n) {
	float key = dot(n, vec2(0.788, -0.616));
	float side = dot(n, vec2(0.418, 0.908));
	vec3 metal = vec3(0.10, 0.13, 0.17) + SILVER * (0.12 + 0.09 * n.x - 0.065 * n.y);
	metal += SILVER * (0.60 * strip(key, 0.36) + 0.48 * strip(key + 0.18, 0.05));
	metal += vec3(0.52, 0.67, 0.88) * (0.67 * strip(side, 0.16) + 0.53 * strip(side - 0.11, 0.023));
	metal += GOLD * 0.64 * strip(n.x + 0.02, 0.16);
	return metal;
}

// Turn the graduated ring with focus. The stationary witness at twelve
// o'clock and the axial light reflections belong to the housing.
vec3 housing(vec2 n, float r, float aa, float gleam, vec2 frag_coord) {
	float t = (r - GLASS) / (1.0 - GLASS);
	float feather = aa / (1.0 - GLASS);
	float theta = atan(n.x, -n.y);
	float turn = theta - (zoom_scale - 1.0) * TAU / 3.0 - 0.52 * (1.0 - lift);
	vec3 metal = reflection(normalize(n - tilt * 0.26));
	vec3 black = vec3(0.017, 0.024, 0.034);
	vec3 face = black + metal * 0.18;
	float grain = fract(52.982 * fract(dot(frag_coord, vec2(0.06711, 0.00584))));
	face += (grain - 0.5) * 0.034;
	face *= 1.0 + 0.045 * cos(128.0 * t);
	float tick = turn * 144.0 / TAU;
	float count = floor(tick + 0.5);
	float major = 1.0 - step(0.5, mod(count, 6.0));
	float medium = 1.0 - step(0.5, mod(count, 3.0));
	float dx = abs(tick - count) * TAU / 144.0;
	float engrave = 1.0 - smoothstep(0.0008, max(aa * 1.6, 0.0035) + major * 0.002, dx);
	engrave *= band(t, 0.353, 0.52 + 0.085 * medium + 0.11 * major, feather);
	face = mix(face, mix(SILVER * 0.74, vec3(1.0), major), engrave * (0.58 + major * 0.39));
	float plate = PI - abs(theta);
	float fascia = scale_opacity * (1.0 - smoothstep(0.123, 0.133, plate));
	face = mix(face, black * 1.55, fascia);
	float pin = length(vec2(10.0 * (plate - 0.112), t - 0.49));
	face += accent.rgb * (0.82 + 0.35 * pulse) * strip(pin, 0.077) * scale_opacity;
	float index = 1.0 - smoothstep(-feather, feather, 15.0 * abs(theta) - (t - 0.48));
	face = mix(face, mix(accent.rgb, SILVER, 0.14), index);
	vec3 color = mix(black, face, band(t, mix(0.29, 0.20, fascia), 0.78, feather));
	color += metal * (strip(t - 0.035, 0.034) + 0.74 * strip(t - 0.218, 0.032) * (1.0 - fascia));
	color += (0.06 + 0.18 * metal + accent.rgb * (0.28 + 0.30 * activity + 0.29 * pulse + gleam)) * strip(t - 0.133, 0.038);
	color += metal * (0.52 * strip(t - 0.793, 0.021) + strip(t - 0.90, 0.043));
	float knurl = 0.5 + 0.5 * sin(turn * 288.0 + t * 3.0) * (1.0 - smoothstep(0.004, 0.009, aa));
	color += (0.15 + knurl * 0.48) * metal * band(t, 0.915, 0.985, feather);
	return color;
}

vec3 glass(vec2 p, vec2 n, float r, float gleam, vec2 pixel) {
	float edge = r / GLASS;
	// A flat reading zone, then a curved meniscus in the last few millimetres.
	float bend = smoothstep(0.914, 1.015, edge);
	vec2 span = radius_uv / zoom_scale;
	vec2 uv = focus_uv + p * span * (1.0 - 0.018 * bend * bend * lift);
	vec3 color = typeset(uv, pixel);
	if (edge < 0.42) {
		return color;
	}
	if (edge > 0.914) {
		vec2 dispersion = pixel * n * bend * 0.44 * lift;
		color.r = mix(color.r, textureLod(ui, uv + dispersion, 0.0).r, bend);
		color.b = mix(color.b, textureLod(ui, uv - dispersion, 0.0).b, bend);
	}
	float fade = smoothstep(0.42, 0.68, edge);
	float shade = 0.038 * edge * edge * fade + 0.28 * bend;
	color *= 1.0 - shade * lift;
	float fresnel = pow(edge, 5.0);
	float sky = dot(n, vec2(-0.56, -0.828));
	float drift = sin(phase) * 0.046 + (1.0 - lift) * 0.22 + dot(tilt, vec2(0.15, 0.19));
	float window = dot(p, vec2(-0.54, -0.842)) + 0.12 * p.x * p.x + drift;
	float softbox = band(window, 0.54, 0.88, 0.065) * smoothstep(0.24, 0.92, sky);
	float crest = band(window, 0.71, 0.77, 0.026) * smoothstep(0.63, 1.0, sky);
	float halo = strip(edge - 0.968, 0.016) * (0.04 + 0.54 * max(sky, 0.0) + 0.59 * gleam);
	float caustic = strip(edge - 0.926 - n.x * 0.028, 0.025) * smoothstep(0.67, 1.0, -sky);
	vec3 coat = mix(accent.rgb, vec3(0.48, 0.41, 1.0), 0.49 + 0.48 * n.x);
	vec3 highlights = coat * fresnel * (0.17 + 0.31 * gleam) + SILVER * (0.095 * softbox + 0.115 * crest);
	highlights += (0.66 * SILVER + 0.34 * coat) * halo + (0.39 * coat + 0.18 * GOLD) * caustic;
	highlights += reflection(n) * strip(edge - 0.991, 0.0065) * 0.78;
	if (light_theme) {
		color *= 1.0 - (1.0 - coat) * (fresnel * (0.15 + gleam * 0.25) + caustic * 0.24) * lift * fade;
	}
	return color + (1.0 - color) * highlights * lift * fade;
}

void fragment() {
	vec2 p = (SCREEN_UV - center_uv) / radius_uv;
	float r = length(p);
	float aa = 0.62 * SCREEN_PIXEL_SIZE.y / radius_uv.y;
	float opacity = smoothstep(0.0, 0.52, lift);
	if (r > 1.32) {
		discard;
	}
	if (r > 1.0 + aa) {
		float gap = max(0.0, length(p - vec2(0.023, 0.042)) - 1.0);
		float shadow = 0.39 * strip(gap, 0.093) + 0.39 * strip(r - 1.0, 0.029);
		float keep = protected_ui(SCREEN_UV).a;
		COLOR.rgb = vec3(0.012, 0.016, 0.022);
		COLOR.a *= opacity * shadow * (1.0 - 0.50 * keep) * (light_theme ? 0.54 : 1.0);
	} else {
		vec2 n = p / max(r, 0.0001);
		vec2 light = vec2(cos(phase), sin(phase));
		float gleam = smoothstep(0.87, 1.0, dot(n, light)) * (0.57 + 0.33 * activity + 0.62 * pulse);
		vec3 color = vec3(0.0);
		if (r < GLASS + aa) {
			color = glass(p, n, r, gleam, SCREEN_PIXEL_SIZE);
		}
		if (r > GLASS - aa) {
			vec3 metal = housing(n, r, aa, gleam, FRAGCOORD.xy);
			color = mix(color, metal, smoothstep(GLASS - aa, GLASS + aa, r));
		}
		// A tool call catches the inner chamfer. The glint never crosses the type.
		float along = length(n - light);
		float flare = strip(along, 0.088) * strip(r - GLASS, 0.012)
			+ strip(along, 0.016) * strip(r - GLASS, 0.038);
		color += mix(accent.rgb, SILVER, 0.63) * flare * (0.23 * activity + 0.79 * pulse);
		COLOR.rgb = color;
		COLOR.a *= opacity * (1.0 - smoothstep(1.0 - aa, 1.0 + aa, r));
	}
}
