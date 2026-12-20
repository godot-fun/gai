shader_type canvas_item;
render_mode unshaded;

uniform vec4 surface : source_color;
uniform vec4 glint : source_color;
uniform bool light_mode;

// Per-instance payload: signed radius (negative for tools), spin,
// charge or signed travel, then GateKind + half the remaining reveal.
varying flat vec4 gate;

void vertex() {
	gate = INSTANCE_CUSTOM;
}

float halo(float distance_px, float size_px) {
	float d = distance_px / size_px;
	return 1.0 / (1.0 + d * d);
}

void fragment() {
	bool tool = gate.x < 0.0;
	float radius = abs(gate.x);
	vec2 p = (UV * 2.0 - 1.0) * (radius + 19.0);
	p.y = -p.y;
	float radial = length(p);
	vec2 q = abs(p);
	// A clipped square keeps the labels upright while its edge light moves.
	float box = max(max(q.x, q.y) - radius, (q.x + q.y - radius * 1.65) * 0.7071);
	float d = tool ? radial - radius : box;
	float inside = 1.0 - smoothstep(-1.0, 0.0, d);
	float border = 1.0 - smoothstep(0.25, 1.3, abs(d));
	vec2 dir = p / max(0.001, radial);
	vec2 sweep = vec2(cos(gate.y), sin(gate.y));
	float spec = max(0.0, dot(dir, sweep));
	float sheen = pow(spec, 9.0);
	float edge = 0.5 - 0.5 * dot(dir, vec2(0.6, 0.8));
	vec3 hue = COLOR.rgb;
	vec3 light = glint.rgb;
	vec3 rgb;
	float alpha;
	if (tool) {
		// A convex inspection window above the tool label. Strip reflections
		// stay on the shoulders, leaving the center free of glare.
		float charge = gate.z;
		vec2 n = p / radius;
		float lens = smoothstep(0.36, 0.98, length(n));
		float reflection = n.y + 0.68 - 0.23 * n.x - 0.34 * n.x * n.x;
		float softbox = halo(reflection, 0.038) + 0.42 * halo(reflection + 0.092, 0.018);
		float gleam = clamp(0.16 * edge + 0.77 * sheen + 0.27 * charge, 0.0, 1.0);
		vec3 body = mix(surface.rgb, hue, 0.064 + edge * 0.12 + 0.12 * charge);
		body = mix(body, hue, lens * (0.27 + 0.13 * charge));
		body = mix(body, light, softbox * lens * 0.49);
		body = mix(body, surface.rgb, 0.79 * halo(d + 1.75, 0.74));
		body = mix(body, light, 0.29 * halo(d + 3.05, 0.52) * (edge + sheen));
		rgb = mix(hue, body, inside);
		rgb = mix(rgb, mix(hue, light, gleam), border);
		alpha = max(inside * 0.97, border * (0.66 + 0.38 * edge + 0.36 * charge));
		alpha = max(alpha, halo(d, 4.5) * (0.14 + 0.19 * sheen + 0.35 * charge));
		float outer = radial - radius - 5.0;
		float head = abs(dot(dir, sweep));
		float arc = smoothstep(0.38, 1.0, head) * halo(outer, 0.88);
		float pins = min(length(p - sweep * (radius + 5.0)), length(p + sweep * (radius + 5.0)));
		float sparks = halo(pins, 1.88) + 0.26 * halo(pins, 4.2);
		alpha = max(alpha, arc + sparks);
		rgb = mix(rgb, light, min(1.0, sparks));
	} else {
		// The chamfer catches two strip lights. Keep the recessed center dark
		// enough for the engraving, even at the peak of a pulse.
		float travel = gate.z;
		float gain = 0.46 + 0.54 * smoothstep(0.69, 0.97, COLOR.a);
		float charge = exp(-abs(travel) / (travel < 0.0 ? 16.0 : 49.0)) * gain;
		float inlet = halo(travel + radius + 2.0, 7.5) * gain;
		float outlet = halo(travel - radius - 2.0, 8.0) * gain;
		float transit = halo(travel - p.x, 6.2) * gain;
		float cut = abs(q.x + q.y - radius * 1.65);
		float corner = 1.0 - smoothstep(0.35, 1.3, cut);
		float facet = smoothstep(radius * 0.47, radius * 0.76, min(q.x, q.y));
		float top = clamp(0.5 - p.y / radius, 0.0, 1.0);
		float metal = halo(d + 0.22, 0.92);
		float inset = halo(d + 2.15, 0.54);
		float undercut = halo(d + 1.37, 0.64);
		float gloss = halo(p.y + radius * 0.54 - 0.23 * p.x, 0.66);
		float key = pow(max(0.0, dot(dir, vec2(-0.50, -0.866))), 9.0);
		float strip = max(sheen, key);
		float edge_light = 0.22 * top + 0.35 * facet + 0.56 * corner + 0.52 * strip;
		float pulse = halo(d, 1.64) * transit;
		float socket_light = (p.x < 0.0 ? inlet : outlet) * halo(q.x - radius, 4.0) * halo(q.y, 5.0);
		vec3 plate = mix(surface.rgb, hue, 0.058 + 0.12 * top + 0.085 * charge);
		plate = mix(plate, light, 0.19 * gloss + 0.08 * key * top);
		plate = mix(plate, hue, 0.24 * inset + 0.26 * socket_light);
		float refraction = halo(travel * 0.72 - p.x - p.y * 0.24, 2.2);
		plate = mix(plate, light, refraction * charge * (0.09 + 0.14 * smoothstep(3.0, 9.0, q.y)));
		plate = mix(plate, surface.rgb, 0.8 * undercut);
		// Etched fiducials identify H, S and Ry with one, two or three short cuts.
		float ticks = min(floor(gate.w) + 1.0, 3.0);
		float slot = p.x / 3.2 + (ticks - 1.0) * 0.5;
		float track = abs(slot - clamp(floor(slot + 0.5), 0.0, ticks - 1.0)) * 3.2;
		float code = halo(track, 0.72) * halo(p.y - radius + 3.36, 0.56);
		plate = mix(plate, mix(hue, light, charge), code * (0.64 + 0.34 * charge));
		rgb = mix(hue, plate, inside);
		vec3 steel = mix(hue, light, clamp(edge_light + 0.38 * transit, 0.0, 1.0));
		rgb = mix(rgb, steel, min(1.0, metal + 0.33 * border));
		rgb = mix(rgb, light, min(1.0, pulse * 0.83 + 0.78 * socket_light));
		alpha = max(inside * 0.99, border * (0.72 + 0.24 * top));
		alpha = max(alpha, halo(radial - radius, 5.7) * (0.13 + 0.12 * sheen + 0.34 * charge));
		alpha = max(alpha, 0.84 * pulse);

		// Lead sockets and a thin reflected glint on each side of the die.
		float pins = max(abs(q.x - radius - 2.58) - 1.94, q.y - 3.1);
		float socket = 1.0 - smoothstep(-0.35, 0.65, pins);
		float contact = p.x < 0.0 ? inlet : outlet;
		float collar = socket * (0.28 + 0.56 * halo(q.y - 1.92, 0.76) + 0.40 * contact);
		float spark = halo(length(vec2(q.x - radius - 3.0, p.y)), 2.4) * contact;
		rgb = mix(rgb, mix(hue, light, 0.28 + 0.72 * contact), collar);
		alpha = max(alpha, collar);
		float flash = halo(q.y, 1.15) * halo(q.x - radius, 10.0) * contact;
		float ring = halo(d - max(0.0, travel) * 0.28, 1.0) * smoothstep(0.0, 9.0, travel) * exp(-max(0.0, travel) / 29.0);
		float corona = (spark + flash + 0.62 * ring * gain) * (1.0 - inside);
		rgb = mix(rgb, light, min(1.0, corona));
		alpha = max(alpha, corona + 0.29 * charge * halo(radial - radius, 6.0));

		// The inlet divides into two highlights tracing the upper and lower
		// chamfers. The plate condenses behind them, then the glyph appears.
		float lift = 1.0 - 2.0 * fract(gate.w);
		if (lift < 1.0) {
			float arc = atan(q.y, -p.x + 0.00001) / PI;
			float sweep_time = 0.77 * arc;
			float lip = smoothstep(-0.08, 0.09, lift - sweep_time);
			float arrival = halo(lift - sweep_time, 0.068);
			float etch = halo(d, 0.72) + 0.27 * halo(d + 2.0, 0.52);
			float front = p.x + 0.29 * p.y - radius * (3.4 * lift - 1.54);
			float plate_gain = smoothstep(0.04, 0.68, lift) * (1.0 - smoothstep(-5.0, 6.0, front));
			float catch_light = halo(front, 1.83) * inside * (0.27 + 0.37 * facet);
			float shine = (arrival * (1.13 * etch + 0.26 * halo(d, 4.5)) + catch_light) * (1.0 - smoothstep(0.76, 1.0, lift));
			alpha = max(alpha * max(lip * max(1.0 - inside, border), plate_gain), shine);
			rgb = mix(rgb, light, 1.0 - exp(-1.92 * shine));
		}
	}
	if (light_mode) {
		alpha *= 1.0 - 0.65 * smoothstep(0.0, 4.5, d) * (tool ? 0.2 : 1.0);
	}
	alpha *= 1.0 - smoothstep(10.0, 18.0, d);
	COLOR = vec4(rgb, min(1.0, alpha) * COLOR.a);
}
