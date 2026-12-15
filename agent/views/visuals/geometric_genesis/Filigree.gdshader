shader_type canvas_item;
render_mode unshaded;
#include "Harmonics.gdshaderinc"

uniform float strands;
uniform float opacity = 1.0;
uniform float release;
uniform bool failed;
varying vec4 ink;
varying float across;
varying float pen_width;
varying float spill;

// The final pressure wave releases the fabric into the guilloche of a
// planar seal. Keep the same two integer windings through the whole move.
vec3 sweep(float t, float lane, float offset) {
	vec3 p = thread_at(t, offset);
	if (finish > 0.31) {
		float k = t * (form.x - form.y);
		float s = k + 1.33*lane;
		float a = t*form.x + form.w + 0.092*motion + 0.4*finish;
		float r = 0.63 + 0.227*cos(s) + 0.034*cos(2.0*s + 0.57*lane);
		vec2 lattice = r * polar(a - 0.31*sin(s) + 0.24*lane);
		float delay = 0.047*cos(s) + 0.023*lane;
		float seal = smoothstep(0.39, 0.86, finish - delay);
		p = mix(p, vec3(lattice, 0.33*sin(s - 0.56)), seal);
	}
	return p;
}

void vertex() {
	float t = UV.x * TAU;
	float lane = float(INSTANCE_ID) / (strands - 1.0) * 2.0 - 1.0;
	float flight = max(release, smoothstep(0.28, 0.85, finish));
	float fold = cos((form.x - form.y)*t + lane*2.1 - 0.83*motion);
	float fringe = smoothstep(0.39, 1.0, abs(lane));
	float stretch = 1.0 + (0.58 + 0.19*fold)*fringe*smoothstep(0.21, 0.89, activity.x);
	float offset = lane*stretch*(1.0 - 0.62*release);
	vec3 p = sweep(t, lane, offset);
	vec2 tangent = sweep(t + 0.0006, lane, offset).xy - sweep(t - 0.0006, lane, offset).xy;
	vec2 normal = normalize(vec2(-tangent.y, tangent.x) + vec2(1e-8));

	float k = t * (form.x - form.y);
	float rim = step(0.999, abs(lane));
	float gold = (INSTANCE_ID == 2 || lane > 0.999) ? 1.0 : 0.0;
	float front = smoothstep(-0.4, 0.33, p.z);
	float highlight = pow(0.5 + 0.5*cos(k - 2.0*lane + 1.3 + 0.42*motion), 6.0);
	float wave = 0.5 + 0.5*sin(3.12*lane - 1.1 + 1.4*p.z);
	vec3 color = mix(shadow, glaze, smoothstep(-0.84, 0.51, lane + p.z*0.53));
	vec3 silk = mix(dye, accent, 0.62*smoothstep(0.46, 1.38, lane + 0.29*p.z));
	color = mix(color, silk, smoothstep(0.03, 0.78, wave));
	color = mix(color, pearl(), min(1.0, highlight*0.75 + front*0.08));
	color = mix(color, mix(metal, pearl(), highlight*0.72), gold);

	float distance_left = pen_distance(t, lane);
	float nib = bell(29.0 * (distance_left - 0.02)) * (1.0 - smoothstep(0.94, 1.0, activity.x));
	float pulse = bell(22.0 * (fract((k - 2.9*motion + 1.4*lane)/TAU) - 0.5));
	float answer = pulse * (0.16 + 0.84*activity.z);
	float delta = wave_radius / radius - length(p.xy);
	float crest = bell(delta * 10.0) * smoothstep(0.06, 0.21, finish);
	float after = smoothstep(0.0, 0.34, delta);
	vec3 foil = mix(finish_color, pearl(), 0.04 + 0.62*highlight);
	color = mix(color, foil, clamp(0.47*crest + after*(0.61 + 0.36*front) + release, 0.0, 1.0));
	float glint = 0.76*nib + answer + 0.36*crest + activity.w * highlight * 0.18;
	float band = 0.5 + 0.5*cos(7.4*lane + 1.77*p.z);
	float strength = (0.12 + 0.22*band + 0.33*front + 0.17*highlight) * (0.34 + 0.66*front);
	strength += 0.15*rim + 0.26*gold + 0.40*glint;
	strength *= smoothstep(-0.03, 0.035, distance_left) * opacity * mix(0.14, 1.0, stroke_scale);
	strength *= mix(1.0, 0.28 + 0.56*fringe, smoothstep(0.36, 0.72, activity.x)*(1.0-flight));
	strength *= 1.0 - smoothstep(0.94, 1.03, length(p.xy));
	strength *= mix(1.0, smoothstep(0.153, 0.244, length(p.xy) - inspection*0.18), smoothstep(0.37, 0.64, activity.x));
	strength *= mix(1.0, 0.75, smoothstep(3.0, 8.0, form.x - form.y));
	float stamp = smoothstep(0.38, 0.87, finish);
	strength *= 1.0 - (0.62 - 0.38*rim - 0.19*gold)*after*(1.0-stamp);
	strength *= 1.0 - (0.24 - 0.25*rim - 0.22*gold)*stamp;
	strength *= smoothstep(0.16 + 0.18*stamp, 0.19 + 0.21*stamp, length(p.xy) + 0.2*(1.0-activity.x));
	if (failed) {
		float gap = abs(fract(2.0*k/TAU + lane*0.19) - 0.5);
		strength *= mix(1.0, smoothstep(0.026, 0.086, gap), stamp);
	}
	vec3 spark = mix(metal, finish_color, smoothstep(0.06, 0.18, finish));
	ink = vec4(mix(color, mix(spark, pearl(), 0.68 - 0.34*crest), min(1.0, glint)), strength);

	float px = clamp(radius / 365.0, 0.75, 1.85) * stroke_scale;
	pen_width = max(0.70*sqrt(stroke_scale), px * (0.62 + 0.19*rim + 0.14*gold));
	spill = (0.13 + 0.14*stamp)*rim + 0.04*gold + 0.15*glint;
	across = UV.y * (2.1 + px*(6.0*rim + 4.5*gold + 6.0*glint));
	VERTEX = radius * p.xy + normal * across;
}

void fragment() {
	// Smooth subpixel threads as adjacent lanes converge at a fold.
	float coverage = bell(across / pen_width);
	float glow = spill * bell(across / (4.5 * pen_width));
	COLOR = vec4(ink.rgb, min(1.0, ink.a * (coverage + glow)));
}
