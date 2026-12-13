shader_type spatial;
render_mode unshaded;

uniform bool transition;
uniform bool editing;
uniform vec4 pointer;
uniform int mode;
uniform float clock_sec;
uniform vec2 search_target;
uniform float selection;
uniform float code_time;
uniform float sleep_depth;
const vec3 mint = vec3(0.49, 0.97, 0.85);
const vec3 gold = vec3(1.0, 0.82, 0.36);
const vec3 coral = vec3(1.0, 0.44, 0.48);

float mark(float d) {
	return 1.0 - smoothstep(-0.01, 0.01, d);
}

float stroke(vec2 p, vec2 a, vec2 b, float r) {
	vec2 v = b - a;
	return mark(length(p - a - v * clamp(dot(p - a, v) / max(0.00001, dot(v, v)), 0.0, 1.0)) - r);
}

// Window controls stay large enough to read on the desktop-sized monitor.
vec3 window_bar(vec3 color, vec2 p) {
	vec3 bar = vec3(0.29, 0.36, 0.54);
	for (int j = 0; j < 3; j++) {
		vec3 dot_color = j == 0 ? coral : (j == 1 ? gold : mint);
		bar = mix(bar, dot_color, mark(length(p - vec2(-0.57 + 0.11 * float(j), -0.426)) - 0.032));
	}
	bar = mix(bar, vec3(0.64, 0.72, 0.88), stroke(p, vec2(0.36, -0.426), vec2(0.56, -0.426), 0.014));
	return mix(color, bar, mark(p.y + 0.36));
}

vec3 mouse_pointer(vec3 color, vec2 p) {
	vec2 q = p - pointer.xy;
	float ring = abs(length(q) - (0.16 - 0.065 * pointer.w));
	color = mix(color, gold, mark(ring - 0.016) * pointer.w);
	float arrow = max(max(-q.x + 0.23 * q.y, q.x - 1.15 * q.y), q.y + 0.38 * q.x - 0.135);
	vec2 stem = vec2(0.024, 0.034);
	vec2 base = q - vec2(0.09, 0.14);
	arrow = min(arrow, length(base - stem * clamp(dot(base, stem) / dot(stem, stem), -1.0, 1.0)) - 0.018);
	color = mix(color, vec3(0.055, 0.08, 0.18), mark(arrow - 0.024));
	return mix(color, vec3(1.0), mark(arrow));
}

void fragment() {
	// Coordinates in screen heights. Mode order follows CatActor.Screen.
	vec2 p = (UV - 0.5) * vec2(1.435, 1.0);
	float t = clock_sec;
	vec3 c = mix(vec3(0.22, 0.29, 0.45), vec3(0.12, 0.15, 0.28), UV.y);
	if (mode == 0) {
		p.y += sin(t * 1.6) * 0.045;
		float pad = mark(length(vec2(max(abs(p.x) - 0.07, 0.0), p.y - 0.12)) - 0.16);
		vec2 toe = abs(p.x) > 0.2 ? vec2(0.29, -0.065) : vec2(0.11, -0.22);
		c = mix(c, gold, max(pad, mark(length(vec2(abs(p.x), p.y) - toe) - 0.086)));
	} else if (mode == 1) {
		for (int i = 0; i < 3; i++) {
			float h = max(0.0, sin(t * 5.0 - float(i)));
			c = mix(c, mix(mint, gold, h), mark(length(p - vec2(float(i-1)*0.29, 0.06-h*0.15)) - 0.086));
		}
	} else if (mode == 4) {
		vec2 lens = search_target;
		c = mix(c, gold, 0.24 * selection * mark(max(abs(p.x) - 0.59, abs(p.y - lens.y) - 0.084)));
		float lines = mark(abs(fract((p.y+0.05)*5.0)-0.5)-0.07) * mark(abs(p.x)-0.49);
		c = mix(c, mix(vec3(0.48,0.56,0.73), gold, 1.0-smoothstep(0.05,0.25,length(p-lens))), lines);
		p -= lens;
		c = mix(c, mint, mark(abs(length(p+0.065)-0.21)-0.04));
		c = mix(c, gold, stroke(p, vec2(0.1), vec2(0.31), 0.052));
	} else if (mode == 8) {
		float horizon = min(abs(p.x + 0.2) * 0.88 - 0.14, abs(p.x - 0.24) * 0.86 - 0.01);
		c = mix(c, mint, mark(max(max(abs(p.x)-0.51, abs(p.y)-0.32), horizon-p.y)));
		c = mix(c, gold, mark(length(p - vec2(0.24, -0.19)) - 0.087));
	} else if (mode == 9) {
		float column = floor(p.x * 10.0 + 0.5);
		float wave = 0.055 + 0.25 * abs(sin(t*4.4 + column*0.73) * cos(column*0.35 - t));
		float bar = max(abs(p.y)-wave, abs(p.x - column*0.1) - 0.031);
		c = mix(c, mix(mint, gold, wave*2.6), mark(max(bar, abs(column)-5.0)));
	} else if (mode == 6 || mode == 7) {
		vec3 accent = mode == 6 ? mint : coral;
		c = mix(c, accent, 0.16 * mark(length(p)-0.39));
		bool success = mode == 6;
		vec2 start = success ? vec2(-0.24, 0.0) : vec2(-0.18);
		vec2 end = success ? vec2(-0.07, 0.17) : vec2(0.18);
		vec2 next = success ? end : vec2(-0.18, 0.18);
		vec2 finish = success ? vec2(0.25, -0.18) : vec2(0.18, -0.18);
		float first = smoothstep(0.0, 0.095, t);
		float second = smoothstep(0.085, 0.225, t);
		float icon = stroke(p, start, mix(start, end, first), 0.055);
		icon = max(icon, stroke(p, next, mix(next, finish, second), 0.055) * min(1.0, second * 8.0));
		float glint = 1.0 - smoothstep(0.0, 0.115, abs(p.x - (t - 0.36) * 3.2));
		c = mix(c, mix(accent, vec3(1.0), glint * 0.55), icon);
	} else {
		// Synthetic document, editor and terminal. No user content enters the texture.
		if (mode == 2) {
			c = mix(c, vec3(1.0,0.95,0.82), mark(max(abs(p.x)-0.33, abs(p.y)-0.39)));
		}
		vec2 q = p;
		if (mode == 5) {
			c = mix(c, mint, stroke(vec2(p.x,abs(p.y)),vec2(-0.56,0.12),vec2(-0.42,0),0.035));
			q.x -= 0.13;
		}
		// Scroll only on a line break. Keep completed lines on screen during pauses.
		float line = 3.0 + code_time * 2.65;
		float scroll = floor(line) - 3.0 + smoothstep(0.8, 1.0, fract(line));
		float page = max(0.0, t - 1.44) / 1.44;
		float wheel = 2.0 * (floor(page) + smoothstep(0.0, 0.21, fract(page)));
		float row = (q.y+0.35)*7.0 + (mode == 3 ? scroll : (mode == 2 ? wheel : t*2.0));
		float i = floor(row);
		if (mode == 2) {
			float highlight = mark(max(abs(p.x)-0.312, abs(fract(row)-0.5)*0.14-0.058));
			c = mix(c, gold, (0.62 + 0.36 * pointer.w) * highlight * (1.0 - smoothstep(0.07, 0.18, abs(q.y - pointer.y * pointer.z))));
		}
		float w = 0.58 + 0.29*sin(3.4*i+0.6);
		float progress = line - i;
		if (mode == 3) { w *= clamp(progress,0.0,1.0); }
		float x = mode == 2 ? q.x*2.0+0.5 : q.x+0.39;
		if (mode == 3) {
			x += 0.015 - mod(i,3.0)*0.066;
			float band = abs(fract(row)-0.5)*0.14;
			bool removed = mod(i, 4.0) == 1.0;
			bool changed = editing && progress > 0.0 && (removed || mod(i, 4.0) == 2.0);
			vec3 accent = removed ? coral : mint;
			if (changed) {
				c = mix(c, accent, 0.26 * mark(band - 0.064));
			}
			float gutter = abs(p.x + 0.55);
			float icon = max(gutter - 0.047, band - 0.012);
			if (!removed) { icon = min(icon, max(gutter - 0.012, band - 0.048)); }
			c = mix(c, changed ? accent : vec3(0.42, 0.53, 0.72), mark(changed ? icon : length(vec2(gutter, band)) - 0.017));
			w = min(w, 0.95 - mod(i,3.0)*0.066);
			if (progress >= 0.0 && progress < 1.0) {
				float active = mark(max(abs(p.x)-0.61, abs(fract(row)-0.5)*0.14-0.061));
				c = mix(c, mint, active * 0.115);
				c = mix(c, gold, mark(max(abs(x-w-0.042)-0.014, abs(fract(row)-0.5)*0.14-0.044)));
			}
		}
		float bar = max(max(-x,x-w),abs(fract(row)-0.5)*0.14-0.021);
		vec3 ink = mode == 2 ? vec3(0.32,0.44,0.61) : (mod(i,3.0)==0.0 ? gold : mint);
		if (mode == 3) {
			if (x < 0.18) { ink = vec3(0.82,0.65,1.0); }
			bar = max(bar, 0.024-abs(x-0.2));
		}
		c = mix(c, ink, mark(bar)*mark(abs(q.y)-0.32)*smoothstep(0.0,0.02,w));
	}
	if (mode == 3 || mode == 5) { c = window_bar(c, p); }
	if (mode == 2 || mode == 8) { c = mix(c, mouse_pointer(c, p), pointer.z); }
	vec2 edge = abs(UV - 0.5);
	c *= 1.0 - 0.22 * smoothstep(0.41, 0.51, max(edge.x, edge.y));
	float glass = 1.0 - smoothstep(0.0,0.21,abs(UV.x + UV.y*0.48 - 0.42));
	c = mix(c, vec3(1.0), glass*0.065);
	if (length(max(abs((UV - 0.5) * vec2(1.435,1.0)) - vec2(0.65,0.433),vec2(0.0))) > 0.068) { discard; }
	if (transition) {
		c *= 0.78 + 0.22 * smoothstep(0.0, 0.135, t);
	}
	c *= 1.0 - 0.48 * sleep_depth;
	ALBEDO = mix(c/12.92, pow((c+0.055)/1.055,vec3(2.4)),step(vec3(0.04045),c));
	if (OUTPUT_IS_SRGB) { ALBEDO = c; }
}
