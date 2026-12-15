shader_type canvas_item;
render_mode unshaded;
#include "Harmonics.gdshaderinc"
#include "Construction.gdshaderinc"

uniform float strands;
uniform float opacity = 1.0;
uniform float release;
uniform bool failed;
varying vec4 ink;
varying float across;
varying float pen_width;
varying float spill;

// The pen takes a small gilded impression of the original drawing to the
// archive. At the very end, engrave a second copy around the open lens.
vec2 imprint(float t, float lane, float stamp) {
	vec3 proof = construction(t,lane,0.33);
	float k = t*(form.x-form.y);
	float twist = 1.0 - stamp;
	float r = length(proof.xy);
	float rim = max(0.0,0.39 - r);
	float margin = 0.5*(rim+sqrt(rim*rim+0.011));
	proof.xy *= 1.0 + stamp*margin/max(0.11,r);
	float lift = release > 0.0 ? 1.0-release : twist;
	return rotate_by(proof.xy,entrance.y*lift*(1.03 + 0.31*sin(k+lane))) * (1.0 - 0.27*lift);
}

void vertex() {
	float t = UV.x*TAU;
	float lane = float(INSTANCE_ID)/(strands-1.0)*2.0-1.0;
	float stamp = smoothstep(0.21,0.77,finish);
	vec2 p = imprint(t,lane,stamp);
	vec2 tangent = imprint(t+0.0006,lane,stamp)-imprint(t-0.0006,lane,stamp);
	vec2 normal = normalize(vec2(-tangent.y,tangent.x) + vec2(1e-7));
	float k = t*(form.x-form.y);
	float edge = step(0.998,abs(lane));
	float glint = pow(0.5 + 0.5*cos(k - lane*2.41 + 1.3 + 0.71*motion), 6.0);
	vec3 color = mix(metal,finish_color,stamp);
	color = mix(color,pearl(),min(0.97,0.21 + glint*0.66 + edge*0.14));
	float strength = (0.22 + 0.37*glint + 0.39*edge)*opacity*mix(0.24,1.0,stroke_scale);
	strength *= release > 0.0 ? 0.8 : stamp*smoothstep(0.35,0.40,length(p));
	if (failed) {
		float gap = abs(fract(2.0*k/TAU + lane*0.19)-0.5);
		strength *= mix(1.0,smoothstep(0.026,0.086,gap),stamp);
	}
	ink = vec4(color,strength);
	float px = clamp(radius/365.0,0.75,1.85)*stroke_scale;
	pen_width = max(0.68*sqrt(stroke_scale),px*(0.68 + 0.23*edge));
	spill = 0.14*edge + 0.093*glint;
	across = UV.y*(2.1 + px*(6.0*edge + 4.5*glint));
	VERTEX = radius*p + normal*across;
}

void fragment() {
	float coverage = bell(across/pen_width);
	float glow = spill*bell(across/(4.5*pen_width));
	COLOR = vec4(ink.rgb,min(1.0,ink.a*(coverage+glow)));
}
