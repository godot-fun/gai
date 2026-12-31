shader_type canvas_item;
render_mode unshaded;

#include "res://agent/views/visuals/abacus/Solar.gdshaderinc"
#include "res://agent/views/visuals/abacus/Shockwave.gdshaderinc"

uniform vec4 sun;
uniform vec4 moon;
uniform vec4 tips;
uniform vec2 current;
uniform vec2 jet;
uniform vec4 sensor;
uniform sampler2D silhouettes : filter_linear, repeat_disable;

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
	// The throat can face out of the dial during a lunge. Clip the
	// spiral at its actual radius to avoid extending a second jet past
	// the pearl. Its tangent is independent of the direction of the lip.
	float sleeve = smoothstep(-0.11, 0.13, span - r);
	allow *= front * sleeve * smoothstep(0.0, 0.093, head);
	float edge = min(throat, abs(d) + (1.0 - allow) * 1.53);
	if (edge > 1.47) { return vec3(0.0); }
	float s = u * span * 1.35;
	// A rolling flame inside the jaw feeds the spiral. Bend its spine
	// back to the real lip and the pearl at either end of the segment.
	vec2 tube = start - root;
	float run = max(0.01, length(tube));
	float section = dot(p - root, vec2(-tube.y, tube.x)) / run;
	float arc = 4.0 * from_lip * (1.0 - from_lip);
	float stream = from_lip * run;
	float hot = smoke(vec2(stream * 4.8 - time * 23.3, section * 6.7 + sign_side * 9.29));
	float offset = (hot - 0.5) * (0.21 + 0.37 * arc);
	float delta = section + arc * offset;
	float lash = sin(12.0 * stream + 2.3 * hot - 39.0 * time);
	float strand = abs(delta - 0.119 * arc * lash);
	float plume = exp(-abs(delta) * 6.1) * (0.23 + 1.06 * hot);
	plume += exp(-strand * 27.0) * (0.24 + 1.36 * hot * hot);
	plume *= arc * smoothstep(-0.573, -0.226, time);
	float retreat = smoothstep(0.024, 0.202, time);
	charge *= 1.0 - smoothstep(1.74 - 1.66 * retreat, 2.01 - 1.70 * retreat, r / span);
	float advance = s * 3.87 - 22.4 * time;
	vec2 uv = vec2(advance, d * 6.24 + 0.43 * sin(s * 4.34)) + sign_side * 8.31;
	float warp = smoke(uv * 0.89) - 0.5;
	float licks = smoke(uv * vec2(1.66, 2.04) + 3.29 * warp);
	float fire = exp(-abs(d + warp * 0.26) / width * 1.67);
	fire *= smoothstep(0.07, 0.66, licks + 0.44 * warp) * allow;
	float blaze = exp(-throat * (8.6 - 3.4 * from_lip)) * (1.02 + licks + 0.28 * sin(14.0 * from_lip - 51.0 * time));
	blaze += exp(-length(p - root) * 6.4) * (0.53 + 0.47 * warp);
	float envelope = (1.0 - smoothstep(0.0, width * (2.41 + warp), edge)) * max(allow, exp(-throat * 4.3));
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
	float heat = 0.28 * envelope * (0.46 + licks) + fire * 1.28 + 0.64 * blaze + 0.91 * plume;
	float wire = (0.57 * strands + 0.34 * ribbon) * allow + 0.54 * plume;
	float core_light = 0.62 * max(0.0, blaze - 0.41) + max(0.0, fire - 0.18) * 2.72 + 1.41 * max(0.0, plume - 0.35);
	return charge * (ember * heat + jewel * (wire + heat * heat * 0.53) + white * (core_light + strands * allow * 0.39));
}

// A rolling rim of condensation leaves each mouth as the jaws open.
// Its crest reaches the viewer before the two streams turn inwards.
vec3 plume(vec2 p, vec2 mouth, float energy, float side, float pixel) {
	if (energy < 0.002) { return vec3(0.0); }
	float dt = time + 0.951 - (side * polarity < 0.0 ? 0.352 : 0.0);
	vec2 q = p + core - mouth;
	float r = length(q);
	if (dt <= 0.0 || dt > 0.51 || r > 4.4) { return vec3(0.0); }
	float turn = atan(q.y, q.x + 0.0001);
	vec2 norm = q / max(r, 0.0001);
	float t = clamp(dt / 0.36, 0.0, 1.0);
	float swell = (0.093 + 0.49 * t) / max(0.09, 1.10 - t);
	float rim = r - swell;
	float weight = smoothstep(0.0, 0.12, t) * (1.0 - smoothstep(0.39, 1.0, t));
	float wind = smoke(norm * 3.6 + vec2(rim * 3.7, -8.1 * dt));
	float wave = rim + (wind - 0.53) * (0.08 + 0.36 * t);
	float fall = 0.063 + 0.94 * smoothstep(-0.62, -0.07, norm.y);
	float foam = weight * fall * (0.28 + 0.79 * wind);
	float shine = smoothstep(0.0, 0.114, dt) * (1.0 - smoothstep(0.202, 0.459, dt));
	float glint = exp(-8.7 * r) + 0.59 * exp(-3.8 * abs(q.x) - 51.0 * abs(q.y));
	float stream = length(q * vec2(1.0, 0.87)) + wind * 0.088;
	float flame = 0.5 + 0.5 * sin(9.0 * turn - side * (48.0 * dt + 4.6 * r) + 7.0 * wind);
	float sheath = exp(-5.7 * abs(stream - 0.13)) * (0.26 + flame) * fall;
	vec3 aura = (side > 0.0 ? FIRE : ICE) * (0.61 * exp(-abs(wave) * 5.11) + 1.29 * exp(-21.0 * abs(wave)));
	aura += WHITE * (0.57 * line(wave, 0.008, pixel) + 0.27 * line(wave - 0.092, 0.003, pixel));
	vec3 ember = (side > 0.0 ? SUN : MOON) * sheath * 1.14 + glint * WHITE * 4.36;
	return energy * (foam * aura + shine * ember);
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
	float weld = smoothstep(-0.035, 0.003, time) * exp(-max(0.0, time - 0.047) * 9.4);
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
	float ignition = smoothstep(0.004, 0.019, time) * exp(-max(0.0, time - 0.038) * 10.1);
	float crush = smoothstep(-0.51, -0.027, time) * (1.0 - smoothstep(0.0, 0.192, t));
	float star = 0.51 * crush * exp(-3.8 * r) + 0.82 * crush * exp(-8.2 * r);
	float halo = exp(-1.2 * r) + 1.67 * exp(-4.54 * r);
	float core_flash = ignition * (3.24 * halo + 1.86 * exp(-r * r * 1.54));
	float shutter = smoothstep(0.003, 0.018, time) * exp(-max(0.0, time - 0.024) * 11.4);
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

// The two currents enter opposite limbs of an eclipse. As the last
// gap vanishes the silhouette implodes to a single point of light.
vec4 occult(vec2 p, float pixel, vec4 glow) {
	float r = length(p);
	float link = smoothstep(-0.112, -0.048, time) * (1.0 - smoothstep(0.006, 0.016, time));
	if (link < 0.0001 || r > 2.51) { return glow; }
	float collapse = 0.41 * smoothstep(-0.031, -0.001, time);
	collapse += 0.59 * smoothstep(0.0024, 0.014, time);
	float radius = (0.26 + 0.683 * smoothstep(-0.116, -0.032, time)) * (1.0 - collapse);
	float d = r - radius;
	float a = atan(p.y, p.x + 0.0001);
	vec2 dir = p / max(r, 0.001);
	float whirl = polarity * (time * 12.3 + 0.96 * collapse + 0.16 * smoothstep(-0.0008, 0.0031, time));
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

void fragment() {
	vec2 p = (UV - 0.5) * field - core;
	float pixel = max(fwidth(p.x), fwidth(p.y));
	vec3 hot = torrent(p, sun, current.x, 1.0, pixel) + torrent(p, moon, current.y, -1.0, pixel);
	hot += plume(p, sun.xy, jet.x, 1.0, pixel) + plume(p, moon.xy, jet.y, -1.0, pixel);
	// The clasp travels behind the skull. Only the jets and shock
	// can light the foreground when the metal crosses a dragon's face.
	float cover = 0.0;
	float fingers = 0.0;
	if (time < 0.42) {
		vec2 at = (UV - 0.5) * sensor.xy + sensor.zw;
		vec4 matte = textureLod(silhouettes, at, 0.0);
		cover = matte.b;
		fingers = matte.g;
	}
	hot += (1.0 - 0.992 * cover) * clasp(p, pixel) + impact(p, pixel);
	vec4 light = occult(p, pixel, emission(hot));
	// The near talons reach beyond the plume. Retain a thin luminous
	// outline at the silhouette without bleaching the enamel under it.
	light.a *= 1.0 - 0.924 * smoothstep(0.13, 1.0, fingers);
	if (daylight) { light.rgb *= mix(vec3(0.91, 0.73, 0.56), vec3(1.0), light.a); }
	COLOR = vec4(light.rgb, COLOR.a * light.a);
}
