shader_type canvas_item;
render_mode unshaded;
#include "Harmonics.gdshaderinc"

uniform vec2 span;
uniform vec3 last_dye : source_color;
uniform vec3 last_shadow : source_color;
uniform vec4 last_form;
uniform vec4 last_cue;
uniform float reveal;
uniform float detail;
uniform bool failed;
uniform vec2 stops;

float stroke(float d, float w) {
	return 1.0 - smoothstep(max(0.0, w - 0.76), w + 0.76, abs(d));
}

float graduation(float a, float r, float ticks, float len, float at) {
	float dist = abs(fract(a*ticks + 0.5) - 0.5) * (TAU*at / ticks);
	return stroke(dist, 0.41) * smoothstep(-1.0, 0.0, r - at) * (1.0 - smoothstep(len, len + 1.0, r - at));
}


// Project each proof onto both rulers. The spectrum and beat follow the
// current winding. The two reflected bundles carry a pulse out to each wing.
vec4 projection(vec2 p, float extent, float width, float opening) {
	float side = sign(p.x);
	float start = p.x < 0.0 ? stops.x : stops.y;
	float span_x = max(1.0, extent - start);
	float t = clamp((abs(p.x) - start) / span_x, 0.0, 1.0);
	float fade = smoothstep(0.0, 0.033, t) * (1.0 - smoothstep(0.78, 1.0, t));
	float beat = 0.62*activity.y + 0.38*activity.z;
	float time = motion * 1.14;
	float blend = smoothstep(0.0, 0.62, activity.x);
	vec3 hue = mix(last_dye, dye, blend);
	vec3 shade = mix(last_shadow, shadow, blend);
	float petals = mix(last_form.x - last_form.y, form.x - form.y, blend);
	float amplitude = min(radius * (0.275 + 0.046*beat), span_x * 0.285);
	float impulse = bell((activity.x - 0.619 - 0.177*t)*24.0);
	impulse *= 1.0-smoothstep(0.75,0.845,activity.x);
	float envelope = sin(PI*t)*amplitude*(1.0 + 0.39*impulse);
	float rate = clamp(span_x*(9.8 + 0.62*petals)/radius, 5.0, 16.8);
	float phase = t*rate - time + side*0.63;
	float warp = cos(0.52*phase - 0.41*time + side*0.84);
	float path = sin(phase)*(0.76 - 0.25*t) + 0.096*sin(phase*1.8 + time);
	float dist = p.y - side * envelope * path;
	float band = max(0.35, envelope * (0.078 + 0.72*abs(warp)));
	float lane = dist / band;
	float derivative = max(1.0, length(vec2(dFdx(dist), dFdy(dist))));
	float step_size = band / (8.0*derivative);
	float fiber = abs(fract(lane*8.0 + 0.5) - 0.5) * step_size;
	float silk = stroke(fiber, 0.45*width) * smoothstep(0.56, 2.6, step_size);
	float inner = dist / derivative / width;
	float rim = (abs(dist)-band) / derivative / width;
	float light = 0.5 + 0.5*cos(3.7*lane + phase*0.83);
	float front = 0.5 + 0.5*warp;
	float area = 1.0 - smoothstep(0.96, 1.02, abs(lane));
	float woven = (0.062 + 0.40*silk) * (0.30 + 0.54*light + 0.36*front) * area;
	float edge = (0.42*stroke(rim, 0.5) + 0.072*bell(rim*0.19))*(0.39 + 0.68*front);
	float tip = (t - fract(0.265*time + side*0.16))*span_x / width;
	float flare = bell(tip/5.0)*bell(dist/(3.2*width));
	float pulse = (0.37 + 0.27*beat + 0.34*activity.w) * bell(tip/54.0);
	float gold = (0.31 + pulse) * stroke(inner, 0.57) + 0.29*pulse*bell(inner*0.21);
	vec3 tone = mix(shade, hue, smoothstep(0.04, 0.89, light));
	vec3 color = woven*tone + edge*mix(hue, pearl(), 0.36*front) + gold*metal;
	float alpha = woven + edge + gold;
	// A single loose strand turns back against the wave.
	float line = p.y + side*envelope*(0.51*sin(phase - 0.75) + 0.26*warp);
	float line_dist = line / max(1.0, length(vec2(dFdx(line), dFdy(line)))) / width;
	float loose = (0.21 + 0.18*light)*stroke(line_dist, 0.46) + 0.045*bell(line_dist/5.2);
	float glint = flare + pulse*bell(tip/15.0)*bell(dist/(10.0*width));
	color += loose*mix(hue, accent, 0.52) + glint*pearl();
	alpha += loose + glint;
	float spark = impulse * (0.64*bell(inner*0.086) + 0.57*stroke(inner,1.0));
	color += impulse*color*0.62 + spark*mix(hue,pearl(),0.44);
	alpha += impulse*alpha*0.62 + spark;
	float amount = fade * smoothstep(0.0, 0.16, opening - t*0.8);
	amount *= smoothstep(0.15, 0.63, span_x/radius) * (1.0 - 0.8*finish);
	return vec4(color, alpha) * amount;
}


// Three concentric engravings catch the same moving light. The highlights
// drift at a different rate from the index marks, as on a turned metal rim.
vec4 bezel(float r, float a, float iris, float px, float show, float opening) {
	float angle = a*TAU;
	float lamp = 0.5 + 0.5*cos(2.0*angle - 0.51*motion - 1.15);
	float flare = pow(lamp, 17.0);
	float brush = 0.5 + 0.5*cos(3.0*angle + 0.18*motion - 0.6);
	float d = (r - iris*radius) / px;
	float gate = smoothstep(0.16, 0.55, opening)*max(inspection,smoothstep(0.31,0.67,finish));
	float outer = (r - 0.974*radius) / px;
	float facet = (0.17 + 0.42*brush + 0.41*flare);
	float engrave = stroke(outer, 0.48)*(0.21 + 0.52*lamp);
	engrave += stroke(outer + 2.8, 0.51)*pow(brush, 5.0)*0.58;
	engrave += bell(outer/6.0)*flare*0.15;
	float band = 1.0-smoothstep(0.205, 0.237, abs(fract(a*12.0 + 0.5 + motion*0.041) - 0.5));
	float gold = engrave * show;
	gold += stroke((r - 1.058*radius)/px, 0.72)*band*facet*0.55*show;
	float rim = stroke(d, 0.83) + 0.39*stroke(d + 3.2, 0.46) + 0.19*bell(d/6.4);
	float glass = bell((d + 7.5)/7.0) * (0.08 + 0.19*flare) + 0.19*stroke(d + 6.8, 0.4);
	float detail_line = graduation(a - motion*0.012, r, radius < 112.0 ? 24.0 : 60.0, 2.7*px, iris*radius + 2.4*px);
	gold += gate * ((0.41 + 0.47*lamp)*rim + 0.41*detail_line);
	float sheen = (0.63*bell(d/1.5) + 0.19*bell(d/11.0))*gate*flare;
	sheen += show * (0.65*bell(outer/1.06) + 0.12*bell(outer/7.0))*flare;
	vec3 amber = mix(metal, finish_color, smoothstep(0.19, 0.68, finish))*(0.59 + 0.41*facet);
	vec3 crystal = mix(accent, mix(last_dye, dye, smoothstep(0.0, 0.62, activity.x)), 0.38);
	float enamel = glass * gate;
	return vec4(amber*gold + crystal*enamel + pearl()*sheen, gold + enamel + sheen);
}

// A fan of grazing light confined to the moving compass. The space
// beyond the instrument stays transparent, including on the light theme.
vec4 corona(float u, float angle, float opening) {
	float blend = smoothstep(0.0, 0.62, activity.x);
	float spin = angle - 0.092*motion - 0.4*finish;
	float before = last_cue.z*(spin-last_cue.y);
	float after = cue.z*(spin-cue.y);
	float lobe = 0.5 + 0.5*mix(cos(before - 0.46), cos(after - 0.46), blend);
	float caustic = 0.5 + 0.5*cos(24.0*angle + 0.31*motion + 1.7*mix(sin(before), sin(after), blend));
	float shaft = 0.5 + 0.5*sin(96.0*angle - 0.42*motion + 2.0*sin(11.0*angle));
	float gold = pow(lobe, 7.0)*bell((u - 0.964)*9.1)*(0.085 + 0.079*caustic);
	float fog = bell((u - 0.704 + 0.11*lobe)*3.7) * (0.08 + 0.11*lobe);
	fog += (0.32 + 0.58*lobe) * caustic * (0.056 + 0.048*shaft) * bell((u-0.72)*2.42);
	float veil = smoothstep(0.16, 0.28, u) * (1.0 - smoothstep(0.96, 1.22, u));
	veil *= smoothstep(0.34, 0.98, opening) * (night ? 0.82 : 0.32) * (1.0 - finish);
	vec3 mist = mix(0.62*mix(last_shadow, shadow, blend), 0.32*mix(last_dye, dye, blend), lobe);
	return vec4(gold*metal + fog*mist, gold + fog) * veil;
}

// Nested ripples meet the moving components.
// An echo contracts towards the first reflection at each lobe.
vec4 resonance(float u, float angle, float px) {
	float g = activity.x;
	float peak = smoothstep(0.426,0.575,g)*(1.0 - smoothstep(0.647,0.744,g));
	peak *= smoothstep(0.17,0.35,u)*(1.0-smoothstep(1.05,1.37,u));
	peak *= (1.0-smoothstep(0.0,0.32,finish))*stroke_scale;
	float n = form.x-form.y;
	float phase = n*(angle-form.w-0.092*motion);
	vec2 contact = contact_at(u*polar(angle));
	float lobe = contact.y;
	float sharp = pow(lobe, 6.0);
	float gap = -contact.x;
	float d = gap * radius / px;
	float spread = 0.14 - 0.13*lobe;
	if (cue.x == RIPPLE || cue.x == ASCEND || cue.x == EQUATOR) {
		spread = 0.124 + 0.106*sin(3.0*angle+cue.y);
	}
	float echo = (gap+spread)*radius/px;
	float caustic = (gap+0.55*spread)*radius/px;
	float points = 0.5 + 0.5*cos(phase*11.0 + g*36.0);
	float gold = (0.39+0.62*lobe)*stroke(d,0.9) + 0.49*stroke(echo,0.48);
	gold += 0.23*bell(d*0.068)*(0.42+0.58*sharp);
	float silk = (0.25+0.16*points)*stroke(caustic,0.54);
	silk += bell(d/34.0)*(0.05+0.27*lobe + 0.054*points);
	float shine = sharp*(0.95*bell(d/2.9) + 0.36*bell(d/21.0));
	float strike = bell((u-0.99)*27.0)*bell((g-0.665)*20.0);
	gold += strike*(0.41 + 0.51*sharp)*stroke((u-0.977)*radius/px,1.16);
	silk += strike*(0.12 + 0.27*lobe);
	vec3 tint = mix(dye, glaze, 1.0-lobe);
	if (!night) {
		silk *= 0.48;
		shine *= 0.42;
		gold *= 0.76;
	}
	return vec4(metal*gold + tint*silk + pearl()*shine, gold+silk+shine)*peak;
}

// The opening construction shares one compass span. Fold the polar angle
// into a sixth of a turn and ink the nearest three intersecting circles.
vec4 rosette(vec2 p, float r, float a, float px) {
	float bloom = 1.0 - pow(1.0 - reveal, 2.24);
	float span_r = 0.424*radius*bloom;
	float sector = (fract(a*6.0 - 1.46*bloom + 0.5) - 0.5)*TAU/6.0;
	vec2 q = polar(sector)*r;
	float ring = abs(length(q - vec2(span_r, 0.0)) - span_r);
	float wing = abs(length(q - vec2(0.5, 0.8660254)*span_r) - span_r);
	float other = abs(length(q - vec2(0.5, -0.8660254)*span_r) - span_r);
	float d = min(ring, min(wing, other)) / px;
	float t = r / max(1.0, 2.0*span_r);
	float size = 1.7 + 2.04*sin(PI*clamp(t, 0.0, 1.0));
	float lines = stroke((fract(d / size + 0.5) - 0.5)*size, 0.39) * bell(d/11.5);
	float turn = 0.5 + 0.5*cos(3.0*sector + 9.0*t - 3.0*bloom);
	float gold = stroke(d, 0.75) * (0.31 + 0.74*turn);
	gold += stroke((r-span_r)/px, 0.76) * 0.63;
	float silk = lines*(0.23 + 0.35*turn) + 0.19*bell(d/9.0);
	float quill = length(q - vec2(span_r*2.0, 0.0)) / px;
	float star = bell(quill/3.5) + 0.27*bell(quill/13.0);
	star += bell(q.y/px)*bell((q.x - span_r*2.0)/(px*27.0));
	float ray = pow(max(0.0, cos(6.0*sector)), 24.0);
	gold += ray*bell((r - span_r*1.8)/(0.28*radius))*0.26;
	float fade = smoothstep(0.0, 0.11, reveal)*(1.0 - smoothstep(0.40, 0.94, reveal));
	vec3 hue = mix(accent, dye, turn);
	vec4 petals = vec4(gold*metal + silk*hue + star*pearl(), gold + silk + star)*fade;
	float lens = bell((reveal - 0.22)*6.0);
	float flash = 0.72*bell(p.y/px)*bell(p.x/(radius*0.75)) + 0.43*bell(p.x/px)*bell(p.y/(radius*0.42));
	flash += 0.29*bell(r/(radius*0.23)) + bell(r/(8.2*px));
	return petals + vec4(mix(metal, pearl(), 0.66), 1.0)*(lens*flash);
}

void fragment() {
	vec2 p = (UV - 0.5) * span;
	float r = length(p);
	float u = r / radius;
	float angle = atan(p.y, p.x + 1e-6);
	float a = angle / TAU;
	float opening = smoothstep(0.0, 0.95, reveal);
	float px = clamp(radius / 356.0, 0.82, 1.52) * stroke_scale;
	float axis = stroke(min(abs(p.x), abs(p.y)), 0.32) * 0.23;
	float travel = max(abs(UV.x - 0.5), abs(UV.y - 0.5))*2.0;
	axis *= 1.0 - smoothstep(0.77*opening, opening + 0.0001, travel);
	float inst = 0.0;
	float gilt = 0.0;
	float flash = 0.0;
	float scale = smoothstep(0.13, 0.89, reveal);
	float dial = 0.985*radius;
	vec4 frame = vec4(0.0);
	if (u < 1.23) {
		float show = smoothstep(-0.03, 0.03, scale - abs(fract(a + 0.75) - 0.5)*1.88);
		float phase = a + motion * 0.005;
		float arc = 0.5 + 0.5*cos(angle * 6.0 + motion * 0.34);
		inst += stroke(r - dial, 0.48*px) * (0.17 + 0.31*arc);
		inst += stroke(r - 0.935*radius, 0.33*px) * 0.25;
		inst += stroke(r - 0.618*radius, 0.3) * 0.16;
		inst += stroke(r - 0.382*radius, 0.3) * 0.19;
		inst += graduation(phase, r, radius < 112.0 ? 72.0 : 180.0, 4.0*px, dial+2.0*px) * 0.31;
		gilt += graduation(phase, r, 36.0, 8.0*px, dial+2.0*px) * 0.60;
		gilt += graduation(phase, r, 12.0, 14.0*px, dial+2.0*px) * 0.86;
		gilt += stroke(r - 1.048*radius, 0.50*px) * smoothstep(0.42, 0.57, arc) * 0.41;
		float sweep = pow(0.5 + 0.5*cos(angle*3.0 - motion*1.25), 9.0);
		gilt += stroke(r - 0.955*radius, 0.62*px) * sweep * 0.72;
		float iris = 0.169 + inspection*0.18 + 0.17*smoothstep(0.41, 0.86, finish);
		float lens = max(inspection, smoothstep(0.31,0.67,finish));
		frame = bezel(r, a, iris, px, show, reveal) + corona(u, angle, reveal);
		if (detail > 0.0) {
			float band = 0.5 + 0.5*sin(12.0*angle - 0.48*motion);
			inst += graduation(-phase, r, 96.0, 3.5*px, radius*0.908) * (0.38*detail*band);
			gilt += stroke(r - radius*0.89, 0.53*px) * 0.45 * detail * pow(band, 8.0);
		}
		inst *= show;
		gilt *= show;
		float bloom = smoothstep(0.02, 0.56, activity.x)*lens;
		float core = radius * (iris + 0.010 + 0.012*sin(1.15*motion));
		gilt += stroke(r - core, 0.53*px) * bloom * (0.31 + 0.29*sin(3.0*angle + motion));
		inst += graduation(-phase, r, 12.0, 4.1*px, core+1.7*px) * 0.52*bloom;
		gilt += inspection*stroke(r - radius*(iris - 0.027), 0.56*px)*0.63;
		axis *= 1.0 - 0.62*inspection*(1.0 - smoothstep(iris, iris + 0.02, u));
		float trace = r - radius * opening;
		inst += (1.0-scale) * (0.57*stroke(trace,0.68*px) + 0.14*bell(trace/(9.0*px)));
		if (reveal < 1.0) {
			frame += rosette(p, r, a, px);
		}
		flash += bell(r/(3.2*px)) + 0.22*bell(r/(18.0*px));
		flash += bell(p.y/px)*bell(p.x/(31.0*px))*0.68 + bell(p.x/px)*bell(p.y/(16.0*px))*0.48;
	}
	if (activity.x > 0.426 && activity.x < 0.744 && u < 1.37) {
		frame += resonance(u, angle, px)*clear_caption(p/radius);
	}
	vec2 plane = span.x >= span.y ? p : p.yx;
	float extent = max(span.x,span.y)*0.48;
	vec4 trace = projection(plane, extent, px, smoothstep(0.36, 0.99, reveal));
	float tick = abs(fract(plane.x/(radius*0.077) + 0.5) - 0.5) * radius*0.077;
	float divisions = step(0.80, fract(plane.x/(radius*0.308)+0.88));
	float rule = stroke(tick, 0.36) * (1.0 - smoothstep(2.0*px, (5.0 + 5.0*divisions)*px, abs(plane.y)));
	float reach = 1.0 - smoothstep(extent*opening*0.87, extent*opening+0.001, abs(plane.x));
	axis += rule * 0.32 * smoothstep(radius*1.054, radius*1.09, abs(plane.x)) * reach;
	float hit = (r - wave_radius)/px;
	float pulse = smoothstep(0.05, 0.24, finish) * (1.0 - smoothstep(0.66, 0.99, finish));
	float flute = pow(0.5 + 0.5*cos(12.0*angle + 0.52*motion), 3.0);
	float wave = pulse * (0.68*stroke(hit, 0.85) + 0.18*bell(hit/17.0));
	wave += pulse * flute * (0.32*stroke(hit + 13.0, 0.6) + 0.08*bell(hit/42.0));
	if (failed) {
		wave *= smoothstep(0.12, 0.23, abs(fract(12.0*a + 0.31*finish) - 0.5));
	}
	flash += pulse * 0.54 * bell(hit/4.0) * flute;
	float cool = inst + axis;
	vec3 blue = mix(accent, night ? vec3(0.26, 0.55, 1.0) : vec3(0.05, 0.20, 0.56), 0.66);
	vec3 color = blue * cool + metal * gilt + pearl() * flash + finish_color * wave;
	color += trace.rgb + frame.rgb;
	float alpha = cool + gilt + flash + wave + trace.a + frame.a;
	COLOR = vec4(color/max(0.0001, alpha), min(1.0, alpha));
}
