shader_type canvas_item;
render_mode unshaded;
#include "Harmonics.gdshaderinc"
#include "Pen.gdshaderinc"

uniform float strands;
uniform float arc_scale;
varying vec4 pigment;
varying float across;
varying float width;
varying float shine;

void vertex() {
	float g = activity.x;
	float u = min(1.0, UV.x*arc_scale);
	float t = u * TAU;
	float lane = 2.0 * float(INSTANCE_ID)/(strands - 1.0) - 1.0;
	float n = form.x-form.y;
	vec3 p = pen_at(u,lane);
	float step_size = 1.0/intervals;
	vec2 v = pen_at(u+step_size,lane).xy - pen_at(u-step_size,lane).xy;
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
	bool chart = projected();
	if (chart) {
		// Four distinct planes of light keep a sparse section visible
		// even when the lanes run parallel, as on a harp or a pendulum.
		float band = mod(float(INSTANCE_ID),9.0);
		rim = max(rim,step(band,0.5));
		gilt = step(8.0,mod(float(INSTANCE_ID+2),9.0));
	}
	float face = smoothstep(-0.38, 0.38, p.z);
	float phase = fract(u*pen_count(entrance.x));
	float order = entrance.x == SPIRAL ? u : pen_phase(abs(2.0*phase - 1.0));
	float dst = pen_travel(g,lane) - order;
	float nib = bell(17.0*dst) * (1.0 - smoothstep(0.235,0.332,g));
	float crease = 0.5 + 0.5*cos(9.0*lane + t*n - 9.0*g);
	float light = smoothstep(0.01, 0.19, g)*(1.0 - smoothstep(0.381, 0.597, g + 0.031*lane));
	if (entrance.x == LISSAJOUS || entrance.x == ELLIPSE || entrance.x == SPIRAL) {
		// The open spiral winds back from the inside. The pendulum and
		// gimbal strokes retract to their axes as the solid rolls through.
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
	if (chart) {
		strength *= 1.356-0.26*rim;
	} else if (entrance.x == LISSAJOUS) {
		strength *= (0.29 + 0.27*rim)*5.3/n;
	} else if (entrance.x == WEAVE) {
		strength *= min(1.0,6.2/n);
	} else if (entrance.x == ROSETTE) {
		strength *= 1.0 - 0.49*smoothstep(4.0,9.0,n);
	} else if (entrance.x == ROSE && mod(n,2.0) == 0.0) {
		strength *= min(1.0, 4.7/n);
	}
	strength *= night ? 1.0 : 0.85;
	strength *= smoothstep(0.023, 0.137, length(p.xy)) * (1.0-smoothstep(1.05,1.23,length(p.xy)));
	strength *= 1.0 - smoothstep(0.04, 0.36, finish);
	vec3 color = mix(shadow, dye, 0.64*crease + 0.36*face);
	color = mix(color, glaze, 0.36*abs(lane));
	color = mix(color, metal, gilt);
	color = mix(color, pearl(), min(1.0, nib*0.83 + 0.19*flash + 0.16*rim));
	float px = clamp(radius / 346.0, 0.83, 1.82) * stroke_scale;
	width = max(0.56*sqrt(stroke_scale), px*((chart ? 0.866 : 0.69) + 0.32*rim + 0.67*nib));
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
