shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Solar.gdshaderinc"
#include "res://agent/views/visuals/abacus/Shockwave.gdshaderinc"

uniform vec4 sun;
uniform vec4 moon;
uniform vec4 tips;
uniform vec2 current;

// A stream starts inside the jaw. Past the pearl's resting place it
// curls into the same quadratic spiral as the moving armillary sphere.
vec3 torrent(vec2 p, vec4 jaw, float progress, float sign_side, float pixel) {
	float lag = sign_side * polarity > 0.0 ? 0.0 : 0.167;
	float charge = smoothstep(-0.935 + lag, -0.608 + lag, time);
	charge *= 1.0 - smoothstep(0.024, 0.262, time);
	if (charge < 0.001) { return vec3(0.0); }
	vec2 root = jaw.xy - core;
	vec2 start = jaw.zw - core;
	float span = max(0.31, length(start));
	float r = length(p);
	float u = clamp(1.0 - r / span, 0.0, 1.0);
	float twist = polarity * 2.48 * u * u;
	vec2 axis = rot(twist) * start / span;
	float x = dot(p, axis);
	float d = dot(p, vec2(-axis.y, axis.x)) * inversesqrt(1.0 + 24.6 * u * u * (1.0 - u) * (1.0 - u));
	float allow = smoothstep(-0.05, 0.26, x);
	float from_lip = clamp(dot(p - root, start - root) / max(0.001, dot(start - root, start - root)), 0.0, 1.0);
	float throat = length(p - mix(root, start, from_lip));
	float width = 0.276 + 0.14 * sin(u * PI) + 0.055 * cos(33.12 * time + 16.0 * u);
	// The current keeps its spin while falling into the core. Cut it
	// from the throat forward as a separate return arc carries the pearl.
	float head = time > 0.0 ? 1.0 : progress;
	float front = smoothstep(-0.13, 0.061, head - u);
	vec2 forward = normalize(start - root + vec2(0.00001));
	float extension = dot(p - start, forward);
	float lateral = dot(p - start, vec2(forward.y, -forward.x));
	float jet = smoothstep(-0.17, 0.25, extension);
	d = mix(lateral, d, jet);
	allow *= front * smoothstep(-0.04, 0.43, from_lip);
	float edge = min(throat, abs(d) + (1.0 - allow) * 1.53);
	if (edge > 1.47) { return vec3(0.0); }
	float s = mix(extension, u * span * 1.35, jet);
	float retreat = smoothstep(0.024, 0.202, time);
	charge *= 1.0 - smoothstep(1.74 - 1.66 * retreat, 2.01 - 1.70 * retreat, r / span);
	float advance = s * 3.87 - 22.4 * time;
	vec2 uv = vec2(advance, d * 6.24 + 0.43 * sin(s * 4.34)) + sign_side * 8.31;
	float warp = smoke(uv * 0.89) - 0.5;
	float licks = smoke(uv * vec2(1.66, 2.04) + 3.29 * warp);
	float fire = exp(-abs(d + warp * 0.26) / width * 1.67);
	fire *= smoothstep(0.07, 0.66, licks + 0.44 * warp) * allow;
	float blaze = exp(-throat * (8.6 - 3.4 * from_lip)) * (1.19 + licks);
	blaze += exp(-length(p - root) * 6.4) * (0.53 + 0.47 * warp);
	float envelope = (1.0 - smoothstep(0.0, width * (2.41 + warp), edge));
	float strands = 0.0;
	float ribbon = 0.0;
	for (int i = 0; i < 6; i++) {
		float k = float(i) * 1.0471976;
		float a = 5.7 * s - 15.0 * time + k + 0.64 * cos(k * 3.21 + 1.8 * s);
		float reach = (0.24 + 0.71 * sin((u * 0.83 + 0.09) * PI)) * from_lip;
		float z = abs(d - width * reach * sin(a) - 0.166 * warp);
		float flare = 0.14 + 0.86 * pow(0.5 + 0.5 * cos(a - 1.67 * s), 3.0);
		strands += flare * line(z, 0.004 + 0.014 * flare, pixel);
		ribbon += flare * exp(-27.0 * z);
	}
	vec3 ember = sign_side > 0.0 ? FIRE : ICE;
	vec3 jewel = sign_side > 0.0 ? SUN : MOON;
	vec3 white = sign_side > 0.0 ? WHITE : vec3(0.83, 1.0, 1.0);
	float heat = 0.28 * envelope * (0.46 + licks) + fire * 1.28 + 0.64 * blaze;
	float wire = (0.57 * strands + 0.34 * ribbon) * allow;
	float core_light = 0.62 * max(0.0, blaze - 0.41) + max(0.0, fire - 0.18) * 2.72;
	return charge * (ember * heat + jewel * (wire + heat * heat * 0.53) + white * (core_light + strands * allow * 0.39));
}

// The two halves of the crown draw a live arc across the last gap.
// Use distance in the rail's instantaneous basis, even through a roll.
vec3 clasp(vec2 p, float pixel) {
	float alpha = smoothstep(-1.15, -0.566, time) * (1.0 - smoothstep(0.056, 0.42, time));
	if (alpha <= 0.0) { return vec3(0.0); }
	vec2 a = tips.xy - core;
	vec2 b = tips.zw - core;
	vec2 v = b - a;
	float span = length(v);
	float d1 = length(p - a);
	float d2 = length(p - b);
	float d = min(d1, d2);
	vec3 light = SUN * exp(-6.1 * d1) + MOON * exp(-6.1 * d2);
	light += 2.83 * WHITE * exp(-16.5 * d);
	light += 0.37 * (d1 < d2 ? FIRE : ICE) * exp(-2.14 * d);
	float gap = smoothstep(-0.536, -0.221, time) * smoothstep(0.01, 0.39, span);
	if (gap > 0.0) {
		vec2 q = p - a;
		float u = dot(q, v) / (span * span);
		float h = dot(q, vec2(-v.y, v.x)) / span;
		if (u > 0.0 && u < 1.0 && abs(h) < 1.52) {
			float arc = sin(u * PI);
			vec2 lightning = vec2(13.0 * u - time * 9.6, time * 21.16);
			float surge = smoke(lightning) - 0.5;
			float s = h - arc * (0.12 * span + 0.65 * surge);
			float spill = abs(s - 0.11 * sin(u * 43.0 + 21.78 * time));
			vec3 base = mix(SUN, MOON, u);
			light += gap * base * (exp(-abs(s) * 9.6) + 0.57 * exp(-spill * 27.0));
			light += gap * WHITE * (line(s, 0.014, pixel) + line(spill, 0.004, pixel) * 0.46);
		}
	}
	vec2 q = p - 0.5 * (a + b);
	float weld = smoothstep(-0.108, 0.0, time) * exp(-max(0.0, time - 0.047) * 9.4);
	vec2 ray = rot(-bearing) * q;
	float forge = exp(-1.63 * length(q)) + 8.27 * exp(-6.9 * length(q));
	forge += 4.36 * exp(-abs(ray.x) * 1.27 - abs(ray.y) * 35.0);
	return light * alpha + weld * forge * vec3(1.0, 0.75, 0.31);
}

// The seam and the axle share a clock. A pinprick precedes the long
// flare. A pressure front runs out past the rim as the flare subsides.
vec3 impact(vec2 q, float pixel) {
	if (time < -0.495 || time > 1.26) { return vec3(0.0); }
	float r = length(q);
	vec2 unit = q / max(r, 0.0001);
	float angle = atan(q.y, q.x + 0.00001);
	float t = max(0.0, time);
	float ignition = smoothstep(-0.067, 0.013, time) * exp(-max(0.0, time - 0.038) * 10.1);
	float crush = smoothstep(-0.51, -0.027, time) * (1.0 - smoothstep(0.0, 0.192, t));
	float star = 0.51 * crush * exp(-3.8 * r) + 0.82 * crush * exp(-8.2 * r);
	float halo = exp(-1.2 * r) + 1.67 * exp(-4.54 * r);
	float core_flash = ignition * (3.24 * halo + 1.86 * exp(-r * r * 1.54));
	float shutter = smoothstep(-0.034, 0.021, time) * exp(-max(0.0, time - 0.024) * 11.4);
	float streak = exp(-abs(q.x) * 0.158) * (1.16 * exp(-abs(q.y) * 8.2) + 4.1 * exp(-abs(q.y) * 67.0));
	streak += 1.27 * exp(-abs(q.y) * 0.54 - abs(q.x) * 56.0);
	float spoke = pow(max(0.0, cos((angle - bearing) * 9.0)), 44.0);
	float glint = exp(-8.9 * r) * exp(-102.0 * abs(q.x * q.y));
	vec3 rgb = (polarity > 0.0 ? SUN : mix(MOON, ICE, 0.19)) * (star + core_flash + 0.47 * ignition * spoke * exp(-0.24 * r));
	rgb += WHITE * (shutter * streak + crush * glint);
	if (t <= 0.0 || r < 0.08) { return rgb; }
	float shell = shock_radius(t);
	float front = r - shell;
	float strength = shock_gain(t);
	if (abs(front) < 3.3) {
		float grain_a = smoke(unit * 8.83 + vec2(3.71 * front, 1.76 * t));
		float grain_b = smoke(unit * 19.74 - 4.8 * t + grain_a * 2.17);
		float fold = front + (grain_a - 0.52) * 0.46 + (grain_b - 0.5) * 0.22;
		float veil = 0.47 * exp(-abs(front) * 2.04) + 0.49 * exp(-abs(fold) * 7.41);
		float fire = 1.6 * exp(-8.2 * abs(fold - 0.31 * grain_b));
		float fringe = line(fold, 0.019, pixel) + 0.67 * line(fold + 0.154 * grain_a, 0.009, pixel);
		float heat = 0.51 + 0.53 * sin(angle * 4.0 - polarity * time * 8.1 + grain_b * 2.1);
		vec3 hue = mix(FIRE, MOON, smoothstep(0.01, 0.96, heat));
		rgb += strength * (hue * (veil + fire * grain_a) + WHITE * (fringe + fire * 0.38));
	}
	// The second wave comes to rest on the circumference of the dial.
	float echo = r - 4.19 * (1.0 - exp(-11.0 * t));
	float residue = smoothstep(0.079, 0.17, t) * (1.0 - smoothstep(0.36, 1.17, t));
	float etch = 0.37 * line(echo, 0.013, pixel) + 0.26 * line(echo + 0.072, 0.004, pixel);
	rgb += residue * (WHITE * etch + SUN * 0.27 * exp(-abs(echo) * 9.4));
	return rgb;
}

void fragment() {
	vec2 p = (UV - 0.5) * field - core;
	float pixel = max(fwidth(p.x), fwidth(p.y));
	vec3 hot = torrent(p, sun, current.x, 1.0, pixel) + torrent(p, moon, current.y, -1.0, pixel);
	hot += clasp(p, pixel) + impact(p, pixel);
	vec4 light = emission(hot);
	if (daylight) { light.rgb *= mix(vec3(0.91, 0.73, 0.56), vec3(1.0), light.a); }
	COLOR = vec4(light.rgb, COLOR.a * light.a);
}
