shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Solar.gdshaderinc"
#include "res://agent/views/visuals/abacus/Shockwave.gdshaderinc"

uniform vec4 tips;
uniform float stop;
uniform vec3 engage;
uniform vec4 arrest_cue;
uniform vec4 joints[9];

// The two halves of the crown draw a live arc across the last gap.
// Use distance in the rail's instantaneous basis, even through a roll.
vec3 clasp(vec2 p, float pixel) {
	float alpha = smoothstep(-1.15, -0.566, time) * (1.0 - smoothstep(-0.268, -0.101, time));
	if (alpha <= 0.0 && stop <= 0.0) { return vec3(0.0); }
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
	float gap = smoothstep(-0.536, -0.332, time) * smoothstep(0.01, 0.39, span);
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
	float weld = smoothstep(0.0, 0.34, arrest_cue.x) * (1.0 - smoothstep(0.345, 0.512, arrest_cue.x));
	vec2 ray = rot(-bearing) * q;
	float forge = exp(-1.63 * length(q)) + 8.27 * exp(-6.9 * length(q));
	forge += 4.36 * exp(-abs(ray.x) * 1.27 - abs(ray.y) * 35.0);
	return light * (alpha * 0.61) + weld * 0.213 * forge * vec3(1.0, 0.75, 0.31);
}

// The seam and the axle share a clock. A pinprick precedes the long
// flare. A pressure front runs out past the rim as the flare subsides.
vec3 impact(vec2 q, float pixel) {
	if (time < -0.495 || time > 1.26) { return vec3(0.0); }
	float r = length(q);
	vec2 unit = q / max(r, 0.0001);
	float angle = atan(q.y, q.x + 0.00001);
	float t = max(0.0, time);
	float ignition = smoothstep(0.004, 0.019, time) * exp(-max(0.0, time - 0.038) * 10.1);
	float crush = smoothstep(0.071, 0.16, arrest_cue.x) * (1.0 - smoothstep(0.64, 0.978, arrest_cue.y));
	float star = 0.51 * crush * exp(-3.8 * r) + 0.82 * crush * exp(-8.2 * r);
	float halo = exp(-1.2 * r) + 1.67 * exp(-4.54 * r);
	float core_flash = ignition * (3.24 * halo + 1.86 * exp(-r * r * 1.54));
	float shutter = smoothstep(0.003, 0.018, time) * exp(-max(0.0, time - 0.024) * 11.4);
	float streak = exp(-abs(q.x) * 0.158) * (1.16 * exp(-abs(q.y) * 8.2) + 4.1 * exp(-abs(q.y) * 67.0));
	streak += 1.27 * exp(-abs(q.y) * 0.54 - abs(q.x) * 56.0);
	float spoke = pow(max(0.0, cos((angle - bearing) * 9.0)), 44.0);
	float glint = exp(-8.9 * r) * exp(-102.0 * abs(q.x * q.y));
	// Keep the key light behind the flying brass. The brief starburst
	// contracts to the iris once the teeth break the plane of the dial.
	float breakaway = smoothstep(0.008, 0.028, time) * (1.0 - smoothstep(0.072, 0.136, time));
	float beam = 1.0 - 0.678 * breakaway * smoothstep(0.51, 1.73, r);
	vec3 rgb = (polarity > 0.0 ? SUN : mix(MOON, ICE, 0.19)) * (star + core_flash * beam + 0.47 * ignition * spoke * exp(-0.24 * r));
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

// The solar disc collapses into the hub as the last gap closes.
vec4 occult(vec2 p, float pixel, vec4 glow) {
	float r = length(p);
	float link = smoothstep(0.092, 0.19, arrest_cue.x) * (1.0 - smoothstep(0.817, 1.0, arrest_cue.y));
	if (link < 0.0001 || r > 2.51) { return glow; }
	float collapse = arrest_cue.y;
	float diameter = 0.326 + 0.243 * smoothstep(0.112, 0.431, arrest_cue.x);
	float radius = diameter * (1.0 - collapse);
	float d = r - radius;
	float a = atan(p.y, p.x + 0.0001);
	vec2 dir = p / max(r, 0.001);
	float whirl = polarity * (0.466 * arrest_cue.x + 2.91 * collapse);
	float w = a - whirl + 0.57 * d;
	float poles = cos(w - 1.44);
	float height = smoke(rot(-whirl - 1.91 * d) * dir * 7.42 + 3.34 * d);
	float rough = d + 0.033 * (height - 0.51);
	float filaments = pow(clamp(noise_at(dir * 25.1 + 8.2 * d), 0.0, 1.0), 4.6);
	float rays = exp(-max(0.0, d) * 3.1) * filaments;
	float scar = line(rough, 0.012, pixel) + 0.166 * line(rough - 0.078, 0.005, pixel);
	float arch = 1.78 * exp(-18.0 * abs(rough)) + 0.81 * exp(-5.8 * abs(d)) * height;
	float corona = arch + rays * 2.16 + 0.39 * exp(-13.0 * abs(rough - 0.108));
	vec3 hue = mix(ICE, FIRE, smoothstep(-0.64, 0.64, poles));
	vec3 plasma = hue * corona + WHITE * (scar * 1.94 + 0.52 * arch * pow(abs(poles), 7.0));
	vec4 edge = emission(plasma * (1.0 - smoothstep(1.43, 2.50, r)));
	float umbra = 1.0 - smoothstep(-pixel, pixel, d);
	float alpha = mix(glow.a, umbra + (1.0 - umbra) * glow.a, link);
	vec3 black = vec3(0.002, 0.012, 0.039) + hue * pow(clamp(r / max(radius, pixel), 0.0, 1.0), 5.0) * 0.123;
	if (umbra > 0.0 && radius > 0.022) {
		// Twin embers orbit in the shadow, echoing the koi at the hub.
		// They accelerate on the way in and disappear under the weld.
		float s = r / radius;
		float phase = whirl * 1.82 + polarity * (4.52 * s - 1.83 * s * s);
		vec2 track = rot(-phase) * p / radius;
		vec2 q = vec2(abs(track.x) - 0.44, track.y);
		float head = length(q);
		float fold = exp(-abs(q.y) * 23.0) * smoothstep(0.24, 0.462, s);
		float fade = 1.0 - smoothstep(0.44, 1.04, s);
		float vein = exp(-abs(q.y + 0.065 * sin(13.0 * s + phase)) * 16.0);
		float mist = smoke(3.72 * track + vec2(3.19 * s, -6.71 * time));
		vec3 stream = mix(ICE, FIRE, smoothstep(-0.21, 0.21, track.x));
		float tail = fold * 0.23 + 0.13 * vein * (1.0 - smoothstep(0.54, 0.87, abs(q.x)));
		black += stream * (mist * 0.063 + tail * fade + 0.84 * exp(-head * 13.0));
		black += WHITE * 1.02 * exp(-head * head * 452.0);
	}
	vec3 rgb = mix(glow.rgb * glow.a, black, link * umbra);
	float skin = edge.a * link * smoothstep(-0.098, -0.016, d);
	alpha = skin + (1.0 - skin) * alpha;
	return vec4(mix(rgb, edge.rgb, skin) / max(0.0001, alpha), alpha);
}

// The cam gives one short glint. Follow its central rail into the iris,
// then pick out each actual bolt as it bottoms out on the toothed ring.
vec3 relay(vec2 p, float pixel) {
	if (engage.z < -0.08 || arrest_cue.x > 0.561) { return vec3(0.0); }
	vec3 jade = vec3(0.131, 0.997, 0.883);
	vec3 light = vec3(0.0);
	if (engage.z < 0.41) {
		vec2 v = engage.xy;
		vec2 along = v / max(length(v), 0.001);
		vec2 q = p - v;
		float r = length(q);
		float dt = engage.z;
		float a = dot(q, along);
		float b = dot(q, vec2(-along.y, along.x));
		float click = smoothstep(-0.038, 0.0, dt) * exp(-max(0.0, dt) * 22.5);
		float glint = 3.8 * exp(-47.0 * r) + 0.91 * exp(-10.0 * r);
		glint += 1.26 * exp(-5.7 * abs(b) - 116.0 * abs(a));
		glint += 0.79 * exp(-71.0 * abs(b) - 9.3 * abs(a));
		light = click * (jade * glint + WHITE * 3.1 * exp(-94.0 * r));
		float sweep = clamp((dt - 0.042) / 0.31, 0.0, 1.0);
		float flame = sweep * length(v) + a;
		float width = 0.012 + 0.057 * sweep;
		float trail = exp(-7.1 * max(0.0, flame) - 57.0 * max(0.0, -flame));
		float fade = smoothstep(0.0, 0.107, sweep) * (1.0 - smoothstep(0.76, 1.0, sweep));
		float tracer = line(b, width, pixel) + 0.59 * exp(-12.0 * abs(b));
		light += fade * trail * (1.8 * jade * tracer + WHITE * exp(-32.0 * abs(b)));
	}
	if (arrest_cue.x < -0.198 || arrest_cue.x > 0.561) { return light; }
	float dt = arrest_cue.x;
	float tap = step(0.0, dt) * exp(-14.32 * max(dt - 0.013, 0.0));
	float after = smoothstep(0.0, 0.041, dt) * (1.0 - smoothstep(0.184, 0.363, dt));
	float ready = smoothstep(-0.198, -0.089, dt) * (1.0 - smoothstep(-0.029, 0.023, dt));
	float distance_out = 1.0 - exp(-6.7 * max(dt, 0.0));
	float rims = smoothstep(0.129, 0.344, dt) * (1.0 - smoothstep(0.346, 0.521, dt));
	for (int i = 0; i < 9; i++) {
		vec4 anchor = joints[i];
		vec2 axis = anchor.zw;
		float radius = max(length(axis), 0.0001);
		vec2 normal = axis / radius;
		vec2 delta = p - axis;
		float a = dot(delta, normal);
		float b = dot(delta, vec2(-normal.y, normal.x));
		float flanks = abs(abs(b) - radius * 0.106);
		vec3 hue = mix(ICE, vec3(1.0, 0.384, 0.034), smoothstep(-0.243, 0.243, polarity * normal.x + 0.041));
		if (abs(b) < 0.84 && a > -0.59) {
			// Two flashes per ram, on the transverse shoulder where
			// it meets the upper face of each toothed socket.
			float socket = length(vec2(a, flanks));
			float seat = exp(-64.0 * abs(a) - 12.1 * flanks);
			// Heat reflected in the rails leaves a short pair of tails
			// behind each approaching hammer. Cut them at the hard stop.
			float rush = smoothstep(-0.129, -0.009, dt) * (1.0 - smoothstep(0.0, 0.019, dt));
			float rail = abs(abs(b) - 0.157);
			float drag = exp(-a * a * 7.72 / (rush + 0.014)) * smoothstep(-0.019, 0.043, a);
			light += rush * drag * (hue * exp(-rail * 26.3) + 0.57 * WHITE * exp(-rail * 104.8));
			float spray = exp(-4.4 * flanks - 32.1 * abs(a - 0.38 * flanks));
			float metal = 3.6 * exp(-17.2 * socket) + 1.49 * seat + 0.793 * spray;
			float edge = exp(-9.41 * abs(a) - 88.2 * flanks);
			float glint = exp(-12.3 * flanks) * line(a, 0.012, pixel);
			float light_off = exp(-54.0 * abs(a + 0.04) - 8.34 * abs(b));
			light += ready * (hue * 0.53 * light_off + 0.23 * WHITE * exp(-39.7 * length(delta)));
			light += hue * (tap * (metal + 0.574 * exp(-6.72 * socket)) + after * (0.648 * seat + 0.32 * edge));
			light += WHITE * (tap * (2.71 * glint + 0.954 * edge) + after * 0.447 * glint);
			float front = a - distance_out * 3.57;
			float streak = exp(-6.41 * abs(front)) * exp(-abs(b) * 18.4);
			light += (hue + 0.39 * WHITE) * after * streak * 1.94;
		}
		if (rims > 0.0) {
			vec2 dir = normalize(anchor.xy);
			vec2 motor = p - anchor.xy;
			float h = dot(motor, dir);
			float v = dot(motor, vec2(-dir.y, dir.x));
			float d = length(motor);
			float star = exp(-4.3 * abs(h) - 84.0 * abs(v)) + 0.81 * exp(-71.7 * abs(h) - 3.62 * abs(v));
			light += rims * (hue * (1.34 * exp(-5.6 * d) + star) + WHITE * 0.44 * star);
		}
	}
	return light;
}

// The pressure pocket closes from the rim inward. Both colours finish
// at one white point, with a brief dark interval before the forward wave.
vec3 discharge(vec2 p, float pixel) {
	float progress = arrest_cue.y;
	float stamp = arrest_cue.z;
	float r = length(p);
	if (progress <= 0.0 || stamp > 0.196) { return vec3(0.0); }
	float compression = smoothstep(0.61, 0.994, progress) * (1.0 - smoothstep(0.002, 0.048, stamp));
	float ignition = arrest_cue.w;
	vec3 hue = mix(ICE, SUN, 0.5 + polarity * 0.5);
	float focus = 6.7 * exp(-r * 53.1) + 0.57 * exp(-r * 8.26);
	float slash = 0.91 * exp(-abs(p.x) * 1.8 - 96.7 * abs(p.y));
	slash += 0.65 * exp(-abs(p.y) * 3.6 - 113.0 * abs(p.x));
	vec3 star = WHITE * focus + hue * (0.38 * slash + 0.3 * exp(-6.8 * r));
	vec3 light = star * compression;
	if (ignition > 0.0) {
		vec2 axis = p / max(0.001, r);
		float s = stamp * 58.29;
		float wave = r - s;
		float eddy = smoke(9.1 * axis - 1.64 * wave - 7.7 * stamp);
		float film = wave + 0.67 * (eddy - 0.51);
		float hot = 1.86 * exp(-abs(film) * 7.1) + 0.65 * exp(-abs(wave) * 2.41);
		float gas = noise_at(171.0 * axis + 2.7 * eddy - 0.58 * wave);
		float rays = smoothstep(-0.33, 0.41, s - r) * pow(max(0.0, gas), 4.81);
		float crack = line(film, 0.023, pixel) + 0.53 * line(film + eddy * 0.29, 0.009, pixel);
		vec3 jet = mix(ICE, vec3(1.0, 0.419, 0.036), smoothstep(-0.47, 0.37, polarity * axis.x + 0.79 * (eddy - 0.5)));
		light += ignition * (jet * (hot * (0.36 + eddy) + rays * 1.48) + WHITE * crack);
		light += ignition * (hue + WHITE) * (1.23 * exp(-r * 1.01) + slash * 1.82);
	}
	return light;
}

// Light strips off successive metal faces at the moving eclipse edge.
// Fine rays stay in the same angular cell as the wave passes over them.
vec3 caustic(vec2 p, float radius, float fall, float pixel) {
	float r = length(p);
	float d = r - radius;
	if (abs(d) > 3.2 || r < 0.045) { return vec3(0.0); }
	vec2 axis = p / r;
	vec2 filament = rot(polarity * (0.067 * r - 0.44 * fall)) * axis;
	float band = smoke(filament * 7.36 + 2.32 * d);
	float detail = smoke(filament * 24.5 - d * 2.13 + 1.566 * band);
	float height = (0.251 * (band - 0.5) + 0.227 * (detail - 0.5)) * min(1.0, radius);
	float crest = d - height;
	float haze = exp(-abs(crest) * 3.49);
	float narrow = exp(-23.1 * abs(crest));
	float flame = exp(-abs(crest - 0.172 * detail) * 11.41);
	float fringe = line(crest, 0.007, pixel) + 0.43 * line(crest - 0.084, 0.004, pixel);
	float strands = noise_at(filament * 61.43 + 0.761 * d) * 0.67 + 0.33 * noise_at(filament * 153.2);
	float ray = exp(-abs(crest) * 1.1) * pow(strands, 4.39);
	float shear = pow(max(0.0, cos(9.0 * (atan(axis.y, axis.x + 0.00001) - bearing) - 1.87 * d)), 12.0);
	float fill = smoothstep(0.298, 0.83, 0.58 * detail + 0.52 * band);
	float t = smoothstep(0.004, 0.205, fall) * (1.0 - smoothstep(0.8, 1.0, fall));
	float side = polarity * axis.x + 0.374 * (band - 0.51);
	vec3 hue = mix(vec3(0.016, 0.457, 1.0), vec3(1.0, 0.32, 0.028), smoothstep(-0.29, 0.29, side));
	vec3 glow = hue * (0.27 * haze + 0.958 * narrow + 0.457 * flame + 2.4 * ray) * fill;
	glow += (WHITE + hue * 0.5) * (0.68 * fringe * fill + 0.627 * shear * haze);
	return glow * t;
}

void fragment() {
	vec2 p = (UV - 0.5) * field - core;
	float pixel = max(fwidth(p.x), fwidth(p.y));
	vec3 hot = clasp(p, pixel) + impact(p, pixel) + relay(p, pixel) + discharge(p, pixel);
	float fall = arrest_cue.y;
	float rim = 4.85 * (1.0 - fall);
	if (fall > 0.0 && fall < 1.0) { hot += caustic(p, rim, fall, pixel); }
	vec4 light = occult(p, pixel, emission(hot));
	if (fall > 0.0 && arrest_cue.z < 0.08) {
		float envelope = smoothstep(0.002, 0.252, fall) * (1.0 - smoothstep(0.0, 0.061, arrest_cue.z));
		float d = length(p) - rim;
		float film = smoothstep(-0.46, 0.477, d);
		float dark = envelope * (0.14 + 0.504 * film + 0.322 * smoothstep(0.69, 1.0, fall));
		vec3 ink = vec3(0.001, 0.007, 0.019);
		float opacity = light.a + (1.0 - light.a) * dark;
		light = vec4(mix(ink * dark, light.rgb, light.a) / max(0.0001, opacity), opacity);
	}
	if (daylight) { light.rgb *= mix(vec3(0.91, 0.73, 0.56), vec3(1.0), light.a); }
	COLOR = vec4(light.rgb, COLOR.a * light.a);
}
