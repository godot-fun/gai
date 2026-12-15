shader_type canvas_item;
render_mode unshaded;
#include "Harmonics.gdshaderinc"
#include "Construction.gdshaderinc"

uniform float strands;
uniform float inverse_winding;
uniform float arc_scale;
varying vec4 pigment;
varying float across;
varying float width;
varying float shine;

// Follow the nearest petal of the new knot. Blending the two neighbouring
// windings across the bisector avoids the long chord a hard index change
// would draw through the centre of the dial.
vec3 fold_into_ribbon(vec3 guide, float lane, float g) {
	if (g < 0.317 || entrance.x == LISSAJOUS || entrance.x == ELLIPSE || entrance.x == SPIRAL) {
		return guide;
	}
	float n = form.x-form.y;
	float angle = TAU/n;
	float a = (atan(guide.y, guide.x+1e-6) + PI*0.5)/angle;
	float index = floor(a);
	float f = fract(a);
	float offset = 0.77 + 0.12*lane;
	float u = (mod(index*inverse_winding,n) + offset*f) * angle;
	float v = (mod((index+1.0)*inverse_winding,n) + offset*(f-1.0)) * angle;
	vec3 first = thread_at(u, lane*1.23);
	vec3 second = thread_at(v, lane*1.23);
	vec3 fold = mix(first,second,smoothstep(0.33,0.67,f));
	float delay = 0.054*lane - 0.042*cos(f*TAU);
	float weight = smoothstep(0.34,0.63,g + delay*smoothstep(0.30,0.44,g));
	weight *= smoothstep(0.06,0.29,length(guide.xy));
	float bend = sin(weight*PI);
	vec3 p = mix(guide, fold, weight);
	p.xy = rotate_by(p.xy, entrance.y*bend*(0.38 + 0.14*lane));
	p.z += bend*0.24;
	return p;
}

vec3 raised_stroke(float t, float lane, float g) {
	return fold_into_ribbon(construction(t,lane,g),lane,g);
}

void vertex() {
	float g = activity.x;
	float u = min(1.0, UV.x*arc_scale);
	float t = u * TAU;
	float lane = 2.0 * float(INSTANCE_ID)/(strands - 1.0) - 1.0;
	float n = form.x-form.y;
	vec3 p = raised_stroke(t, lane, g);
	vec2 v = raised_stroke(t + 0.001, lane, g).xy - raised_stroke(t - 0.001, lane, g).xy;
	vec2 normal = normalize(vec2(-v.y, v.x) + vec2(0.000001));
	float rim = step(0.999, abs(lane));
	float gilt = step(0.999, lane) + (INSTANCE_ID == 3 ? 1.0 : 0.0);
	if (entrance.x == STAR && mod(n,2.0) == 0.0) {
		gilt = rim;
	} else if (entrance.x == ELLIPSE) {
		float track = mod(float(INSTANCE_ID),10.0);
		rim = step(4.0,abs(track-4.5));
		gilt = track == 5.0 ? 1.0 : 0.0;
	}
	float face = smoothstep(-0.38, 0.38, p.z);
	float phase = fract(u*pen_count(entrance.x));
	float order = entrance.x == SPIRAL ? u : pen_phase(abs(2.0*phase - 1.0));
	float dst = pen_travel(g,lane) - order;
	float nib = bell(17.0*dst) * (1.0 - smoothstep(0.235,0.332,g));
	float crease = 0.5 + 0.5*cos(9.0*lane + t*n - 9.0*g);
	float light = smoothstep(0.01, 0.19, g)*(1.0 - smoothstep(0.396, 0.69, g + 0.031*lane));
	if (entrance.x == LISSAJOUS || entrance.x == ELLIPSE || entrance.x == SPIRAL) {
		// The open spiral winds back from the inside. The pendulum and
		// gimbal strokes retract to their axes as the knot rolls through.
		float close = entrance.x == SPIRAL ? u : 1.0-order;
		float tip = g - 0.327 - 0.164*close - 0.019*lane;
		float speed = entrance.x == SPIRAL ? 93.0 : 52.0;
		nib += 0.64*bell(speed*(tip-0.018));
		light *= 1.0 - smoothstep(0.013,0.11,tip);
	}
	float flash = bell((g - 0.332 - 0.016*lane)*22.0);
	float strength = 0.155 + 0.18*crease + 0.23*face + 0.41*rim;
	strength += 0.32*gilt + 0.65*nib + 0.21*flash;
	strength *= light * smoothstep(-0.08, 0.02, dst) * (0.25 + 0.75*stroke_scale);
	if (entrance.x == LISSAJOUS) {
		strength *= (0.29 + 0.27*rim)*5.3/n;
	} else if (entrance.x == WEAVE) {
		strength *= min(1.0,6.2/n);
	} else if (entrance.x == ROSETTE) {
		strength *= 1.0 - 0.49*smoothstep(4.0,9.0,n);
	} else if (entrance.x == ROSE && mod(n,2.0) == 0.0) {
		strength *= min(1.0, 4.7/n);
	}
	strength *= night ? 1.0 : 0.85;
	strength *= smoothstep(0.076, 0.22, length(p.xy)) * (1.0-smoothstep(1.05,1.23,length(p.xy)));
	strength *= 1.0 - smoothstep(0.04, 0.36, finish);
	vec3 color = mix(shadow, dye, 0.64*crease + 0.36*face);
	color = mix(color, glaze, 0.36*abs(lane));
	color = mix(color, metal, gilt);
	color = mix(color, pearl(), min(1.0, nib*0.83 + 0.19*flash + 0.16*rim));
	float px = clamp(radius / 346.0, 0.83, 1.82) * stroke_scale;
	width = max(0.56*sqrt(stroke_scale), px*(0.69 + 0.32*rim + 0.67*nib));
	shine = 0.09*rim + 0.12*gilt + 0.19*nib + 0.04*flash;
	across = UV.y*(2.1 + px*(6.0*rim + 5.0*gilt + 12.0*nib + 3.0*flash));
	pigment = vec4(color, strength);
	VERTEX = p.xy*radius + normal*across;
}

void fragment() {
	float d = across / width;
	float weight = bell(d) + shine*bell(d/5.8);
	COLOR = vec4(pigment.rgb, min(1.0, pigment.a * weight));
}
