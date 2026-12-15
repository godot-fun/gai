shader_type canvas_item;
render_mode unshaded;
#include "Harmonics.gdshaderinc"

uniform float reveal;
uniform float opacity = 1.0;
varying vec2 offset;
varying vec4 ink;
varying float sparkle;

float seed(float n) {
	return fract(52.982 * fract(n * 0.06711056 + 0.131));
}

void vertex() {
	float id = float(INSTANCE_ID) + 1.0;
	float a = seed(id * 83.9);
	float b = seed(id * 17.3);
	float c = seed(id * 57.8);
	float d = seed(id * 31.4);
	float t = (a + motion * (0.016 + c*0.011)) * TAU;
	float lane = b*2.0 - 1.0;
	float depth = sin(t + id);
	vec2 p;
	float visibility = 1.0;
	float warm = step(0.68, c);
	if (INSTANCE_ID < 1350) {
		vec3 path = thread_at(t, lane);
		depth = path.z;
		p = path.xy + polar(6.28*c + motion*0.82) * (0.011 + 0.085*d*d*d);
		float pen = pen_distance(t, lane);
		visibility = smoothstep(-0.05, 0.05, pen);
		visibility *= 0.45 + 0.18*depth + 0.23*activity.y + 0.44*bell(9.0*pen);
	} else {
		// Two translucent rings of construction dust in the compass plane.
		float orbit = mix(0.36, 1.43, b) + 0.062*sin(1.1*seconds + 7.0*d);
		p = polar(a*TAU + seconds*(0.021 + 0.053*d)) * orbit;
		visibility = (1.0 - smoothstep(0.97, 1.44, orbit)) * smoothstep(0.1, 0.72, activity.x);
	}
	// At ignition the pens cast suspended sparks from their six tips.
	if (reveal < 1.0) {
		float age = max(0.0, reveal - 0.59*b*b);
		float open = 1.0 - pow(1.0 - age, 2.24);
		float turn = (floor(6.0*a) + 1.46*open)*TAU/6.0;
		vec2 tip = polar(turn + (d - 0.5)*age*0.63)*(0.848*open + age*(c-0.36)*0.64);
		float lift_off = smoothstep(0.04, 0.33, age) * (0.39 + 0.62*b);
		float handoff = smoothstep(0.42, 0.82, reveal);
		p = mix(tip, p, handoff);
		visibility = mix(lift_off, visibility, handoff);
	}
	visibility *= mix(1.0, smoothstep(0.31, 0.44, length(p)), inspection);
	// Each spark lifts from its actual position as the light crosses it.
	float gap = wave_radius/radius - length(p);
	float lift = smoothstep(0.0, 0.87, gap);
	float streak = smoothstep(0.0, 0.48, gap) * (1.0 - smoothstep(0.69, 1.65, gap));
	vec2 ray = normalize(p + vec2(1e-5));
	p += ray * max(gap, 0.0) * (0.26 + 0.79*c);
	p += vec2(-ray.y, ray.x) * (b - 0.5) * 0.25 * lift;
	float flicker = pow(0.5 + 0.5*sin(seconds*(1.45 + c*2.35) + id), 4.0);
	float strength = opacity * (0.28 + 0.72*flicker) * visibility;
	float pin = step(0.94, d);
	sparkle = pin * (0.3 + 0.7*flicker);
	float px = clamp(radius / 355.0, 0.8, 1.7) * stroke_scale;
	float size = (0.38 + 0.52*d + 0.55*pin + 0.38*activity.w + 0.65*streak) * px;
	offset = (UV - 0.5) * (6.0 + 16.0*pin);
	vec2 trail = ray * dot(ray, offset) * (5.0*c + 1.0) * streak;
	VERTEX = p * radius + (offset + trail) * size;
	vec3 color = mix(mix(dye, metal, warm), finish_color, lift);
	float gleam = strength + (0.36 + 0.32*c)*visibility*streak;
	ink = vec4(mix(color, pearl(), 0.48*flicker), gleam * (1.0 - smoothstep(0.73, 1.0, finish)));
}

void fragment() {
	float r = dot(offset, offset);
	float star = bell(offset.x*1.8)*bell(offset.y*0.29) + bell(offset.y*1.8)*bell(offset.x*0.29);
	float spot = exp2(-r*1.72) + sparkle * (0.39*star + 0.19*exp2(-0.12*r));
	COLOR = vec4(ink.rgb, min(1.0, spot*ink.a));
}
