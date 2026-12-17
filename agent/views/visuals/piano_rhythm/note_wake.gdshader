shader_type canvas_item;
render_mode unshaded;

uniform float age;
uniform float release;
uniform float seed;
uniform float weight;
uniform bool daylight;
uniform bool pedal;

float bell(float x) {
	return exp2(-x * x);
}

vec2 random_pair(vec2 p) {
	vec3 q = fract(p.xyx * vec3(0.1031, 0.11369, 0.13787));
	q += dot(q, q.yzx + 19.19 + seed);
	return fract((q.xx + q.yz) * q.zy);
}

// The little facets stay in the wake as the head climbs. Their twinkle and
// parallax come from two lattices at different velocities, with no emitter.
float embers(vec2 p, float depth) {
	vec2 uv = p / vec2(14.0, 16.0) - vec2(seed * 17.0, age * depth);
	uv.x += uv.y * (0.23 + seed * 0.21);
	vec2 r = random_pair(floor(uv));
	vec2 d = (fract(uv) - 0.5 - 0.81 * (r - 0.5)) * vec2(13.0, 15.0);
	float size = 0.32 + r.x * 0.95;
	float spark = max(0.0, 1.0 - (abs(d.x) + 0.59 * abs(d.y)) / (size * 1.45));
	float glow = exp2(-dot(d, d) * 0.33);
	return (spark + 0.32 * glow) * smoothstep(0.48, 0.94, r.y);
}

void fragment() {
	vec2 p = UV * vec2(156.0, 340.0) - vec2(78.0, 62.0);
	float life = 1.0 - release;
	if (pedal) {
		life = max(life, 0.82 + 0.09 * sin(age * 3.7 + seed * TAU));
	}
	float len = pedal ? 258.0 : (146.0 + 117.0 * weight) * (0.3 + 0.7 * life);
	float t = clamp(p.y / len, 0.0, 1.0);
	float a = seed * TAU + 7.0 * t - age * 2.55;
	float b = seed * 19.0 + 13.5 * t - age * 3.8;
	float arc = t * (19.0 * sin(a) + 6.0 * sin(b));
	float x = p.x - arc;
	float fan = (0.70 + 0.30 * weight) * (0.6 + 0.4 * life);
	float width = fan * (3.5 + 13.0 * sin(PI * t));
	float folded = x - sin(b + 0.88) * width;
	float strand = x + cos(a + 0.12) * width * 0.56;
	float fade = (1.0 - smoothstep(0.06, 1.0, t)) * smoothstep(-3.0, 16.0, p.y);
	float silk = bell(x / width) * 0.27 + bell(folded / 5.6) * 0.15 + bell(strand / 3.0) * 0.14;
	float hair = bell(folded / 0.84) * 0.58 + bell(strand / 1.05) * 0.84 + bell((x - 0.39 * width) / 0.71) * 0.37;
	float dust = embers(p, 9.0) + 0.87 * embers(p + 6.4, 5.6);
	dust *= smoothstep(-52.0, 11.0, p.y) * bell(x / (1.6 * width + 6.0)) * (1.0 - smoothstep(0.24, 1.0, t));
	float streak = bell(p.x / 1.0) * bell(p.y / 49.0) * 0.19;
	float aura = exp2(-dot(p, p) / 748.0);
	float edge = exp2(-dot(p, p) / 128.0);
	float glint = bell(p.y * 0.85) * bell(p.x / 34.0);
	float power = ((silk + hair) * fade + dust * 1.18 + streak + glint * 0.32 + aura * 0.36 + edge * 0.61);
	if (pedal) {
		power += 0.7 * bell(p.x * 0.82) * (1.0 - t);
		power *= 1.0 - 0.84 * bell((p.y - 26.0) / 8.9);
	}
	vec3 color = COLOR.rgb;
	if (!daylight) {
		vec3 prism = mix(vec3(0.50, 0.46, 1.0), vec3(1.0, 0.76, 0.32), 0.5 + 0.5 * sin(a + t));
		color = mix(color, prism, min(0.87, t * 1.05 + 0.34 * bell(folded)) * fade);
		color = mix(color, vec3(0.92, 0.97, 1.0), clamp(hair * 0.44 + dust * 1.55 + edge * 0.4 + glint * 0.19, 0.0, 1.0));
	} else {
		power = (dust * 1.62 + (0.72 * hair + 0.85 * silk) * fade + 0.21 * aura + 0.18 * glint);
	}
	// Let the vertical and lateral glints taper before the quad's boundary.
	float fringe = smoothstep(0.0, 0.094, UV.y) * (1.0 - smoothstep(0.79, 1.0, abs(UV.x * 2.0 - 1.0)));
	COLOR = vec4(color, min(0.94, power) * life * life * fringe * COLOR.a);
}
