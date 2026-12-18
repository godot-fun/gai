shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"
#include "orbit_plane.gdshaderinc"

uniform vec2 panel_size;
uniform vec2 world_offset;
uniform vec3 glass : source_color;
uniform vec2 contacts[8];
uniform vec4 ends[8];
varying vec2 screen;
// Free text interval, execution time at result, position on the wire.
// A negative position reserves the interval for a textual result.
uniform vec4 traces[8];
uniform vec4 indicators[8];
varying vec4 cell;
varying vec4 trace;
varying vec2 port;
varying vec2 pixel;
varying vec4 params;
varying vec4 ink;
varying vec3 amber;
varying vec3 blue;
varying float bank;
varying float dial_index;

void vertex() {
	pixel = VERTEX + panel_size * 0.5;
	ink = COLOR;
	amber = beacon_image(pilot_position(false));
	blue = beacon_image(pilot_position(true));
	params = INSTANCE_CUSTOM;
	port = contacts[INSTANCE_ID];
	screen = (ends[INSTANCE_ID].zw + pixel - port - world_offset) / radius_px;
	trace = traces[INSTANCE_ID];
	cell = indicators[INSTANCE_ID];
	bank = float(INSTANCE_ID % 2);
	dial_index = float(INSTANCE_ID);
	if (params.w < 0.0) {
		dial_index = params.y;
		pixel = (UV * 2.0 - 1.0) * (-params.w * 1.95);
		VERTEX = pixel;
	}
}

// All dimensions here follow the same radius as the tool glyph. Lathe
// grooves, a bevel and optical glass sit behind a rotating illuminated scale.
vec3 instrument(vec3 base, vec2 p, float radius, float age, float live, float echo, vec3 tint, vec3 white) {
	float dist = length(p);
	float r = dist / radius;
	vec2 n = p / max(0.01, dist);
	float a = dist > 0.0001 ? atan(p.y, p.x) : 0.0;
	float scale = clamp(radius / 37.5, 0.48, 2.15);
	float light = dot(n, normalize(vec2(key_light.x, -key_light.y)));
	float sun = clamp(0.5 + 0.5 * light, 0.0, 1.0);
	float clear = light_theme ? 0.0 : 1.0;
	vec3 metal = mix(tint, white, 0.47);
	vec3 steel = mix(glass, metal, 0.31);
	vec3 face = mix(glass, tint, light_theme ? 0.054 : 0.107);
	// The inner rotor slows to a stop when the tool answers. Its angular
	// momentum and highlights survive the transition from live to latched.
	float coast = clamp(age, 0.0, 0.39);
	float clock = live > 0.0 ? age : trace.z + coast * (1.0 - coast / 0.78);
	if (params.w < 0.0) {
		clock = age + 0.195;
	}
	float phase = clock * 2.94 + dial_index * 2.39;
	float spin = a - phase;
	float turn = cos(spin);
	float needle = bell((1.0 - turn) * 173.0);
	float sector = smoothstep(-0.75, 0.99, turn) * smoothstep(-0.1, 0.24, -sin(spin));
	float rotor = 0.16 + 0.53 * live + 0.31 * echo;
	float sides = smoothstep(0.47, 0.54, abs(n.x));
	// A finely divided outer ring shares the globe's sun direction.
	float large = smoothstep(0.938, 0.997, cos(12.0 * a));
	float ticks = abs(fract(a * 60.0 / TAU + 0.5) - 0.5) * TAU * radius / 60.0;
	float tooth = hair(ticks, (0.78 + 0.42 * large) * scale);
	tooth *= (1.0 - smoothstep(0.928, 0.947, r)) * smoothstep(0.86 - 0.046 * large, 0.88 - 0.046 * large, r);
	float rim = (r - 1.0) * radius;
	float socket = 1.0 - smoothstep(-1.0, 0.74, rim - scale * 2.74);
	float bevel = hair(rim, 3.61 * scale) * (0.21 + 0.68 * pow(sun, 2.0));
	float lip = hair(rim - scale, 0.89 * scale);
	float glint = bell((1.0 - light) * 11.2) + bell((light + 0.93) * 27.0) * 0.53;
	vec3 case_color = mix(glass, steel, 0.29 + bevel);
	case_color = mix(case_color, metal, lip * (0.19 + 0.72 * glint));
	case_color = mix(case_color, face, 1.0 - smoothstep(-1.6 * scale, -1.06 * scale, rim));
	vec3 body = mix(base, case_color, socket);
	float orbit = (r - 0.753) * radius;
	float inside = 1.0 - smoothstep(-0.92, 0.92, orbit + 1.1 * scale);
	float fresnel = pow(clamp(r * 1.34, 0.0, 1.0), 3.3);
	vec3 lens = mix(glass, tint, 0.04 + 0.18 * fresnel + 0.068 * live);
	lens += metal * clear * (0.075 * bell((p.y + 0.6 * radius) / (0.21 * radius)) + 0.042 * max(0.0, light) * fresnel);
	body = mix(body, lens, inside);
	float brackets = smoothstep(0.27, 0.43, cos(2.0 * a + 0.14));
	float ring = hair(orbit, 1.35 * scale) * (0.17 + 0.36 * brackets + rotor * sector * 0.83);
	float track = hair(rim - 3.13 * scale, 1.41 * scale) * sides;
	float ticks_on = smoothstep(15.0, 30.0, radius);
	float level = ring + (0.21 + 0.42 * sides + 0.37 * sector) * tooth * ticks_on;
	level += track * (0.36 + 0.38 * live + 0.29 * echo);
	level += (0.09 + 0.36 * rotor * sector + 0.22 * echo) * bell(orbit / (4.5 * scale));
	level += (0.083 + 0.167 * live) * sides * bell(rim / (5.9 * scale));
	float star = rotor * needle * (0.96 * bell(orbit / (1.46 * scale)) + 0.41 * bell(orbit / (5.2 * scale)));
	vec4 light_layer = expose(tint * level + white * star);
	return body * (1.0 - light_layer.a * (light_theme ? 1.0 : 0.41)) + light_layer.rgb;
}

// A pulse crosses the free interval in the footer and returns on receipt.
// Both hands of the trace start and end on the baseline, even when resized.
vec2 scope(vec2 at, float phase, float live, float age, float unit) {
	float span = trace.y - trace.x;
	float x = (at.x - trace.x) / span;
	x = mix(1.0 - x, x, bank);
	float strip = sin(PI * x);
	float across = at.y - panel_size.y * 0.801;
	float y = across / unit;
	float lattice = hair((abs(fract(x * 24.0 + 0.5) - 0.5) * span / 24.0), unit * 0.84);
	float tick = lattice * (1.0 - smoothstep(1.0, 4.8, abs(y)));
	float signal_clock = live > 0.0 ? phase : 1.0 - smoothstep(0.0, 0.163, age);
	float center = signal_clock * 1.51 - 0.25;
	float peak = bell((x - center) * 6.2);
	float pulse = live > 0.0 ? smoothstep(0.0, 0.16, age) : (1.0 - smoothstep(0.122, 0.38, age));
	float wave = strip * pulse * (0.19 + 0.81 * peak);
	float d = sin(TAU * (x * 3.0 - phase)) + 0.51 * sin(TAU * (x * 5.0 + phase));
	float amp = panel_size.y * 0.060 * wave * d;
	float a = hair(across - amp, unit * 1.18);
	float b = hair(across + amp * 0.79, unit);
	float level = 0.21 * hair(across, 0.91 * unit) + tick * (0.14 + 0.34 * peak * pulse);
	level += (a + b * 0.46) * pulse * (0.22 + 0.58 * peak);
	level += bell(y / 4.9) * peak * pulse * 0.32;
	float tip = bell((x - center) * 37.0) * bell((across - amp) / (1.68 * unit)) * pulse;
	return vec2(level, tip) * smoothstep(0.0, 0.22, strip);
}

// The status cell follows the measured text, including the shorter
// variants on smaller screens. Its inlay lights up as the reply leaves.
vec3 annunciator(vec3 base, vec3 tint, vec3 white, float live, float age, float opacity, float unit) {
	vec2 at = pixel - cell.xy;
	vec2 d = cell.zw - abs(at);
	float clip = (cell.z + cell.w * 0.46 - abs(at.x + at.y)) * 0.7071;
	float rim = min(clip, min(d.x, d.y));
	float on = smoothstep(-0.6, 0.64, rim);
	float gradient = 0.5 + 0.5 * clamp(at.y / cell.w, -1.0, 1.0);
	float reply = (1.0 - live) * bell((age - 0.12) / 0.116);
	float reflections = bell((at.x / cell.z - at.y / cell.w * 0.18 - 1.48 + 2.96 * age / 0.31) * 3.18);
	float focus = 0.035 * live + 0.12 * reply;
	float line = hair(rim - 0.7 * unit, 1.04 * unit);
	float gloss = hair(rim + 0.58 * unit, 0.9 * unit) * gradient * 0.09;
	float specular = 0.32 + 0.24 * (1.0 - gradient) + 0.36 * reflections;
	vec3 pane = mix(glass, tint, 0.084 + gradient * 0.068 + focus);
	vec3 body = mix(base, pane, 0.81 * on);
	body = mix(body, tint, line * specular * (0.52 + focus));
	return mix(base, mix(body, white, gloss + on * reflections * reply * 0.088), opacity);
}

vec4 panel() {
	float age = params.x;
	float live = step(0.0, params.y);
	float progress = live > 0.0 ? params.y : -1.0 - params.y;
	float echo = params.z;
	float icon = params.w;
	float w = panel_size.x;
	float h = panel_size.y;
	float unit = clamp(h / 106.0, 0.83, 2.45);
	float drive = 0.28 + 0.61 * live + 0.41 * echo;
	float detail = smoothstep(31.0, 63.0, h);
	vec3 tint = ink.rgb;
	vec3 white = mix(tint, vec3(1.0), light_theme ? 0.0 : 0.76);
	// A contact on a vertical edge opens the plate from the globe out.
	// Portrait contacts sometimes sit on a horizontal edge instead.
	vec2 spread = vec2(1.0 - pow(1.0 - min(1.0, progress * 1.47), 1.46),
			0.076 + 0.924 * smoothstep(0.045, 0.78, progress));
	vec2 size = panel_size * spread;
	vec2 local = pixel - port * (1.0 - spread);
	vec2 p = vec2(mix(local.x, size.x - local.x, bank), local.y);
	vec2 q = size - p;
	float v = p.y / h;
	float inner = min(p.y, q.y);
	float away = mix(pixel.x, w - pixel.x, bank);
	float latched = smoothstep(0.47, 0.89, progress);
	float cut = min(size.x * 0.081, size.y * 0.166);
	float corner = (min(p.x + p.y, p.x + q.y + 0.53 * cut) - cut) * 0.7071;
	float bow = (q.x + inner - 1.53 * cut) * 0.7071;
	float step_in = clamp(p.x - w * 0.32, 0.0, 3.21 * unit) * detail;
	float edge = min(min(p.y - step_in, q.y), min(min(p.x, q.x), min(corner, bow)));
	float mask = smoothstep(-0.79, 0.79, edge);
	float cap = 1.0 - smoothstep(0.03 * h, 0.23 * h, p.x);
	float near_end = 1.0 - smoothstep(0.74 * h, 1.26 * h, q.x);
	float bevel = hair(edge - unit * 0.68, 1.54 * unit);
	float inner_lip = hair(edge - 3.12 * unit, 1.08 * unit);
	float plate = 1.0 - smoothstep(0.063, 0.28, v);
	float glint = bell((pixel.x / w + (v - 0.52) * 0.45 * h / w - fract(age * 0.221) * 1.82 + 0.42) * 9.7);
	float micro = bell(length(fract(pixel / (4.38 * unit)) - 0.5) * 4.3);
	float shadow = bell((edge - 2.08 * unit) / (1.61 * unit));
	float edge_light = 0.13 + 0.61 * (cap + near_end) + 0.13 * glint;
	float energy_in = (0.045 + 0.074 * drive) * near_end;
	vec3 night = mix(glass, cold, light_theme ? 0.038 : 0.078);
	vec3 body = mix(night, tint, 0.012 + 0.049 * (1.0 - v) + energy_in);
	vec3 specular = mix(white, beam, 0.28);
	body = mix(body, specular, 0.079 * plate + 0.032 * glint * live + 0.055 * micro * detail * (cap + near_end));
	body = mix(body, glass, 0.57 * shadow);
	body = mix(body, mix(tint, white, 0.47 * plate), bevel * (0.14 + edge_light * drive * 0.64));
	body = mix(body, specular, inner_lip * (0.13 + plate * 0.14));

	// A slightly recessed strip keeps the timing scale apart from text.
	float bay = w - away;
	float gate = smoothstep(0.046 * h, 0.153 * h, away) * smoothstep(0.0, 0.123 * h, bay - icon * 1.82);
	float glow = 0.0;
	float flash = 0.0;
	if (trace.y > trace.x) {
		float channel = pixel.y - 0.663 * h;
		float groove = smoothstep(-0.58, 0.58, channel) * (1.0 - smoothstep(0.89, 0.951, v));
		body = mix(body, glass, 0.46 * gate * groove);
		body += (tint - body) * hair(channel, unit) * gate * 0.18;
		if (pixel.x > trace.x && pixel.x < trace.y) {
			vec2 pulse_pair = scope(pixel, max(trace.w, 0.0), live, age, unit);
			if (trace.w < 0.0) {
				pulse_pair *= 1.0 - smoothstep(0.13, 0.24, age);
			}
			glow += pulse_pair.x * latched;
			flash += pulse_pair.y * latched;
		}
	}

	if (cell.w > 0.0 && abs(pixel.y - cell.y) < cell.w + 3.0 * unit) {
		body = annunciator(body, tint, white, live, age, smoothstep(0.84, 0.975, progress), unit);
	}
	vec2 offset = vec2(bay - icon, pixel.y - h * 0.5);
	// Extinguish the fixed rotor as the moving badge clears its recess.
	float show = live > 0.0 ? smoothstep(0.43, 0.85, progress) : smoothstep(0.733, 0.948, progress);
	if (icon > 0.0 && length(offset) < icon * 1.44) {
		float radius = icon * 0.758;
		float mount = length(offset) - radius;
		float edge_shadow = bell((mount - 2.0 * unit) / (6.7 * unit));
		body = mix(body, glass, 0.66 * edge_shadow * show);
		vec3 face = instrument(body, offset, radius, age, live, echo, tint, white);
		body = mix(body, face, show);
	}

	// The frame has a lit feed at its inboard end and a narrow status rail
	// at the other. The arrival pulse changes direction when the tool ends.
	vec2 diff = pixel - port;
	bool horizontal = abs(port.x - w * 0.5) > 0.1;
	vec2 dock = horizontal ? diff : diff.yx;
	float contact = length(diff) / length(max(port, panel_size - port));
	float supply = bell(dock.x / (5.7 * unit)) * bell(dock.y / (h * 0.123));
	float plug = hair(abs(dock.x) - unit, unit * 2.45) * (1.0 - smoothstep(0.086, 0.136, abs(dock.y) / h));
	float lock = bell((age + 0.213 - contact * 0.33) * 12.6) * live;
	float intake = live * bell((age + 0.228) * 10.1) + (1.0 - live) * bell((age - 0.115) * 12.1);
	float reply = bell((contact - 1.0 + 1.16 * smoothstep(0.0, 0.164, age)) * 6.7) * (1.0 - live) * echo;
	float opening = 1.0 - smoothstep(0.27, 0.99, progress);
	float power = 0.57 * opening + lock + reply;
	float tip = horizontal ? size.x - abs(diff.x) : size.y - abs(diff.y);
	float spine = bell(tip / (12.0 * unit)) * bell(dock.y / (0.24 * h));
	float thread = bell(dock.y / (1.26 * unit)) * bell((tip - 12.0 * unit) / (w * 0.38));
	float rail = smoothstep(0.224, 0.27, v) * (1.0 - smoothstep(0.71, 0.756, v));
	float flare = bell((edge - 0.67 * unit) / (6.8 * unit));
	float fillet = hair(min(corner, bow) - unit, unit * 1.7);
	float shoulder = (1.0 - smoothstep(0.11 * w, 0.27 * w, p.x));
	float spine_light = bevel * shoulder * (1.0 - smoothstep(0.06, 0.23, v));
	glow += mask * rail * drive * (hair(p.x - unit, 3.4 * unit) * 0.92 + 0.32 * bell(p.x / (5.8 * unit)));
	glow += (0.46 + 0.43 * drive) * (spine_light + fillet * mask * 0.74);
	glow += opening * (0.74 * thread * mask + 0.56 * spine);
	glow += supply * (0.23 + drive * 0.44) + plug * (0.27 + 0.61 * drive);
	glow += (0.21 * flare + 0.75 * bevel) * power;
	glow += 0.073 * drive * flare * (0.53 + near_end + cap);
	// A short, asymmetric reflection at the jack ties the light travelling
	// on the wire to the one that sweeps across the scale.
	float glimmer = bell(dock.y / (1.7 * unit)) * bell(dock.x / (28.0 * unit));
	glow += intake * (0.54 * supply + 0.23 * glimmer);
	flash += intake * (0.63 * glimmer + 0.54 * plug);
	flash += (0.51 * bevel + 0.32 * plug) * power + opening * spine * 0.74;
	flash += (0.27 * spine_light + 0.76 * bevel * glint * live + 0.14 * fillet) * mask;
	// Three angled stops sit in the break in the top rail.
	float key = (p.x + p.y * 0.71 - w * 0.32) / unit;
	float rib = hair(abs(mod(key + 2.7, 5.4) - 2.7) * unit, unit * 2.52) * step(abs(key + 8.4), 8.15);
	glow += mask * rib * hair(p.y - unit * 2.53, unit * 4.4) * detail * drive * latched;
	vec3 bounce = bounced_light(screen, amber, blue) * smoothstep(0.47, 0.93, elapsed);
	float polish = (2.5 * bevel + 1.32 * inner_lip + 0.27 * near_end) * (0.71 + drive);
	body += bounce * polish * (1.0 - min(body, vec3(1.0)));
	// Let chat text show through the glass while keeping the dial legible.
	float dial = show * (1.0 - smoothstep(icon * 0.76, icon * 0.94 + unit, length(offset)));
	vec4 base = vec4(body, 1.0) * mask * mix(0.45, 0.9, dial);
	float shade = bell((edge + 0.36 * unit) / (5.76 * unit)) * (light_theme ? 0.13 : 0.49);
	base += vec4(glass * 0.24, 1.0) * shade * (1.0 - mask);
	vec4 sheen = expose(tint * glow + white * flash);
	vec4 result = sheen + base * (1.0 - sheen.a * (light_theme ? 1.0 : 0.47));
	result.a = base.a + (1.0 - base.a) * sheen.a;
	vec2 outside = max(vec2(0.0), abs(pixel - 0.5 * panel_size) - 0.5 * panel_size);
	float veil = 1.0 - smoothstep(4.1 * unit, 10.0 * unit, length(outside));
	return result * ink.a * veil;
}

// Negative radii identify the loose instruments. Their quads follow
// the original port and are only as large as the halo around each disc.
vec4 badge() {
	float radius = -params.w;
	float flare = params.z;
	float scale = clamp(radius / 37.5, 0.54, 2.15);
	float d = length(pixel);
	float edge = (d - radius) / scale;
	vec3 tint = ink.rgb;
	vec3 white = mix(tint, vec3(1.0), light_theme ? 0.0 : 0.76);
	vec3 face = instrument(glass, pixel, radius, params.x, 0.0, flare, tint, white);
	float disc = 1.0 - smoothstep(1.5 * scale - 0.68, 1.5 * scale + 0.68, d - radius);
	float halo = bell(edge / 7.8) * 0.34 + bell(edge / 15.2) * 0.12;
	float edge_light = hair(d - radius - 1.53 * scale, 1.24 * scale);
	float catch_light = bell((pixel.x + radius * 0.41) / (0.31 * radius)) * step(pixel.y, 0.0);
	vec4 hot = expose(tint * (halo * flare + edge_light * (0.48 + 0.58 * flare)) + white * edge_light * catch_light * 0.71);
	vec4 base = vec4(face, 1.0) * disc;
	float fade = 1.0 - smoothstep(1.53, 1.92, d / radius);
	return (hot + base * (1.0 - hot.a)) * fade * ink.a;
}

void fragment() {
	if (params.w < 0.0) {
		COLOR = badge();
	} else {
		COLOR = panel();
	}
}
