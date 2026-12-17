shader_type canvas_item;
render_mode unshaded, blend_premul_alpha;

#include "deck.gdshaderinc"
#include "perspective.gdshaderinc"
#include "orbit_plane.gdshaderinc"

uniform vec2 panel_size;
uniform vec3 glass : source_color;
uniform vec2 contacts[8];
uniform vec4 ends[8];
varying vec2 screen;
// Free text interval, execution time at result, position on the wire.
uniform vec4 traces[8];
varying vec4 trace;
varying vec2 port;
varying vec2 pixel;
varying vec4 params;
varying vec4 ink;
varying vec3 amber;
varying vec3 blue;
varying float bank;

void vertex() {
	pixel = VERTEX + panel_size * 0.5;
	ink = COLOR;
	amber = beacon_image(pilot_position(false));
	blue = beacon_image(pilot_position(true));
	params = INSTANCE_CUSTOM;
	port = contacts[INSTANCE_ID];
	screen = (ends[INSTANCE_ID].zw + pixel - port) / radius_px;
	trace = traces[INSTANCE_ID];
	bank = float(INSTANCE_ID % 2);
}

// Recess the glyph into a fixed-size bezel. Only the two arcs turn.
// The spinner settles into a pair of stationary catches after a result.
vec2 bezel(vec2 p, float radius, float unit, float age, float live, float echo) {
	float ring = length(p);
	float angle = atan(p.y, p.x);
	float hex = max(abs(p.y), dot(abs(p), vec2(0.8660254, 0.5))) - radius;
	float latch = smoothstep(0.0, 0.27, age);
	// Integrate the angular velocity as it eases to rest.
	float coast = min(age, 0.34);
	float phase = 2.35 * mix(trace.z + coast * (1.0 - coast / 0.68), age, live);
	float highlight = 0.5 + 0.5 * cos(2.0 * (angle - phase));
	float blades = smoothstep(0.41, 0.56, highlight);
	float fade = 1.0 - smoothstep(0.0, 2.8, hex);
	float distance = ring - radius + unit * (2.0 + (1.0 - live) * (1.0 - latch) * 3.5);
	float rim = hair(hex, 0.87 * unit);
	float facets = smoothstep(0.78, 1.08, abs(p.x) / radius);
	float housing = (0.042 + 0.053 * live + 0.047 * echo) * fade;
	housing += rim * (0.23 + 0.61 * facets + 0.074 * live);
	housing += 0.096 * bell(distance / (4.2 * unit)) * fade;
	float rotor = (0.12 + 0.58 * live + 0.36 * echo) * blades;
	float light = rotor * (hair(distance, 1.35 * unit) + 0.26 * bell(distance / (2.3 * unit)));
	light += (0.39 * live + 0.68 * echo) * hair(distance, 2.3 * unit) * pow(highlight, 22.0);
	return vec2(housing, light);
}

void fragment() {
	// The clock runs through zero at execution. The signed opening
	// fraction distinguishes an active module from a result folding up.
	float age = params.x;
	float live = step(0.0, params.y);
	float progress = live > 0.0 ? params.y : -1.0 - params.y;
	float echo = params.z;
	float icon = params.w;
	float w = panel_size.x;
	float h = panel_size.y;
	float unit = clamp(h / 84.0, 0.88, 2.12);
	float drive = 0.29 + 0.62 * live + 0.53 * echo;
	float detail = smoothstep(27.0, 50.0, h);
	vec3 tint = ink.rgb;
	vec3 bright = mix(tint, vec3(1.0), light_theme ? 0.0 : 0.72);

	// Extend from the actual cable contact, then spread the two jaws.
	// A vertical contact in portrait opens across both sides at once.
	vec2 spread = vec2(1.0 - pow(1.0 - min(1.0, progress * 1.47), 1.46),
			0.09 + 0.91 * smoothstep(0.04, 0.78, progress));
	vec2 size = panel_size * spread;
	vec2 local = pixel - port * (1.0 - spread);
	vec2 p = vec2(mix(local.x, size.x - local.x, bank), local.y);
	vec2 q = size - p;
	float cut = min(size.y * 0.22, size.x * 0.074);
	float bevel = (min(p.x + p.y, q.x + q.y) - cut) * 0.707107;
	float edge = min(bevel, min(min(p.x, p.y), min(q.x, q.y)));
	float mask = smoothstep(-0.74, 0.74, edge);
	float inside = smoothstep(0.41, 0.89, progress);
	float cap = 1.0 - smoothstep(0.0, 0.24 * w, min(p.x, q.x));
	float u = p.x / w;
	float v = pixel.y / h;
	float span = length(max(port, panel_size - port));
	float contact = length(pixel - port) / span;
	float front = contact - (1.0 - 1.2 * smoothstep(0.0, 0.35, age));
	float response = bell(front * 6.7) * (1.0 - live) * echo;
	float plate = pixel.x + 0.34 * abs(pixel.y - 0.5 * h);
	float bay = icon > 0.0 ? 1.0 - smoothstep(-0.7, 0.7, plate - icon * 2.13) : 0.0;
	float slant = pixel.x / w + (v - 0.5) * 0.46 * h / w;
	float glint = bell((slant - fract(mix(trace.z, age, live) * 0.28 + 0.17) * 1.8 + 0.32) * 9.5);
	float grain = bell(length(fract(pixel / (4.1 * unit)) - 0.5) * 5.3);
	float sheen = (0.025 + 0.018 * drive) * (1.0 - v) + 0.052 * glint * live;
	float relief = (0.038 + 0.091 * drive) * bell((edge - 1.4 * unit) / (4.3 * unit));
	float shade = 0.022 + sheen + relief + (0.024 + 0.054 * drive) * bay;
	shade += 0.079 * grain * cap * inside + (0.068 * response + 0.029 * echo);
	shade += hair(plate - icon * 2.13, unit) * step(1.0, icon) * inside * (0.11 + 0.16 * drive);

	// Layered glass, a shadow gap, and a reflected line on the lower lip.
	float lip = hair(edge - 0.72 * unit, unit * 1.27);
	float rim = hair(edge - 3.7 * unit, unit);
	shade += lip * (0.18 + 0.27 * drive) + rim * (0.07 + 0.077 * drive * cap);
	float corners = max(hair(p.x, unit * 1.89) * (1.0 - smoothstep(0.18, 0.71, v)),
			hair(q.x, unit * 1.89) * smoothstep(0.36, 0.84, v));
	float trim = max(corners, hair(bevel, 2.05 * unit)) * smoothstep(-1.24, -0.2, edge);
	float groove = hair(edge - 2.32 * unit, 1.35 * unit);
	float glow = (0.061 + 0.083 * cap) * drive * bell(edge / (5.0 * unit));
	float spark = 0.0;
	if (icon > 0.0) {
		vec2 ring = bezel(pixel - vec2(icon, h * 0.5), icon * 0.73, unit, age, live, echo);
		float show = live > 0.0 ? smoothstep(0.55, 0.83, progress) : smoothstep(0.79, 0.96, progress);
		shade += show * ring.x;
		glow += show * ring.y * mask;
	}

	// The connector illuminates both rails. Light runs along the bevels
	// as the glass locks, then retreats to the socket with the result.
	vec2 diff = pixel - port;
	bool horizontal = abs(port.x - w * 0.5) > 0.1;
	vec2 dock = horizontal ? diff : diff.yx;
	float supply = bell(dock.x / (4.7 * unit)) * bell(dock.y / (h * 0.123));
	float plug = hair(abs(dock.x) - unit, unit * 2.3) * (1.0 - smoothstep(0.11, 0.17, abs(dock.y) / h));
	float lock = bell((age + 0.23 - contact * 0.31) * 12.6) * live;
	float opening = 1.0 - smoothstep(0.27, 0.99, progress);
	float flash = 0.61 * opening + lock + response;
	// One short filament pulls the sides apart before the title enters.
	// The moving cut has two highlights, then dies out at the latch.
	float tip = horizontal ? size.x - abs(diff.x) : size.y - abs(diff.y);
	float spine = bell(tip / (12.0 * unit)) * bell(dock.y / (0.24 * h));
	float thread = bell(dock.y / (1.26 * unit)) * bell((tip - 12.0 * unit) / (w * 0.38));
	float filament = opening * (0.74 * thread * mask + 0.56 * spine);
	float facet = abs(dock.y) - 0.34 * h * spread.y;
	float flashpoint = bell(facet / (1.79 * unit)) * bell((tip - 2.8 * unit) / (8.9 * unit));
	glow += filament;
	spark += opening * (0.56 * spine + 0.89 * flashpoint);
	glow += supply * (0.19 + drive * 0.47) + plug * (0.26 + 0.54 * drive);
	glow += (0.31 * bell(edge / (7.1 * unit)) + 0.89 * lip) * flash;
	spark += 0.46 * lip * flash + 0.33 * plug * flash;
	glow += (0.17 + 0.45 * glint * live) * trim;

	// Angled vents and a travelling glint share the lower light pipe.
	float gate = smoothstep(0.23, 0.28, u) * (1.0 - smoothstep(0.65, 0.70, u));
	float slots = abs(fract((p.x + 0.52 * p.y) / (6.35 * unit)) - 0.5);
	float slits = (1.0 - smoothstep(0.14, 0.27, slots)) * gate;
	float dash = bell((u - 1.22 + fract(trace.w + 0.15) * 1.48) * 10.2);
	dash *= smoothstep(0.02, 0.17, min(u, 1.0 - u));
	float band = hair(q.y - 3.3 * unit, 3.9 * unit) * slits * detail;
	glow += inside * (0.16 + live * (0.17 + 0.74 * dash) + 0.46 * echo) * band;
	glow += inside * dash * live * detail * (hair(q.y - unit, 1.65 * unit) + 0.17 * bell(q.y / (8.1 * unit)));
	spark += inside * live * dash * band * 0.36;
	spark += inside * glint * live * detail * hair(p.y - unit, 1.67 * unit) * 0.94 * mask;
	// Glancing warm reflections tie the top cut to the sunlit guide.
	// Limit the reflection to polished edges, clear of the readout.
	vec3 bounce = bounced_light(screen, amber, blue) * smoothstep(0.47, 0.93, elapsed);
	float polish = (1.7 * lip + 2.9 * rim + 1.7 * trim + 0.16 * cap) * (0.7 + drive * 0.73);
	float gold = detail * live * glint * (0.35 * lip + 0.53 * trim);
	// The pulse that reached the inlet threads the negative space
	// between the two labels. It unwinds once on a returning result.
	if (trace.y > trace.x && pixel.x > trace.x && pixel.x < trace.y) {
		float along = (pixel.x - trace.x) / (trace.y - trace.x);
		along = mix(1.0 - along, along, bank);
		float clock = live > 0.0 ? trace.w : age * 1.56;
		float wave = live > 0.0 ? 1.52 * clock - 0.26 : 1.26 - clock * 2.0;
		float lobe = bell((along - wave) * 5.3);
		float height = sin(PI * along) * (0.13 + 0.87 * lobe);
		float transverse = (pixel.y - h * 0.67) / unit;
		float twist = 6.7 * sin((along * 1.62 - clock) * TAU) * height;
		float pulse = bell((transverse - twist) / 0.98) + 0.51 * bell((transverse + twist * 0.71) / 0.96);
		float gain = sin(PI * along) * inside * detail * (0.11 + 0.67 * live + 0.45 * echo);
		if (live > 0.0) {
			gain *= smoothstep(0.0, 0.14, age);
		}
		glow += gain * (pulse * (0.37 + 0.69 * lobe) + 0.22 * bell(transverse / 4.8) * lobe);
		spark += gain * 0.31 * lobe * pulse;
	}
	float base = mask * 0.994;
	vec3 face = mix(glass, tint, clamp(shade, 0.0, 1.0));
	face = mix(face, glass, 0.59 * groove);
	face = mix(face, tint, trim * 0.87);
	vec3 paint = face * base;
	float halo = min(glow, 1.0) * (light_theme ? 0.56 : 1.0);
	paint += (tint - paint * (light_theme ? 1.0 : 0.36)) * halo;
	paint = mix(paint, bright, min(spark, 1.0));
	paint = mix(paint, signal_color, light_theme ? 0.0 : mask * gold);
	paint += bounce * polish * mask * (1.0 - min(paint, vec3(1.0)));
	float opacity = 1.0 - (1.0 - base) * (1.0 - halo) * (1.0 - min(spark, 1.0));
	// Soften corners of the halo and let it vanish within the quad.
	vec2 outside = max(vec2(0.0), abs(pixel - 0.5 * panel_size) - 0.5 * panel_size);
	float veil = 1.0 - smoothstep(4.6 * unit, 10.9 * unit, length(outside));
	COLOR = vec4(paint, opacity) * ink.a * veil;
}
