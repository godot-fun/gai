shader_type spatial;
render_mode unshaded;

// Matches ShibaActor.Part. All markings follow the surface in model space.
const int HEAD = 0;
const int BODY = 1;
const int EAR = 2;
const int PAW = 3;
const int NOSE = 4;
const int TAIL = 5;
const int THIGH = 6;
const int FORELEG = 7;

uniform int part;
uniform float blink;
uniform float pant;
uniform float speech;
uniform float grip;
uniform vec2 glance;
uniform float smug;
uniform float sleeping;
uniform float worry;
uniform float seated;
uniform float unfurled;
uniform mat4 thigh_to_body;
uniform vec3 ginger : source_color = vec3(0.975,0.478,0.147);
uniform vec3 milk : source_color = vec3(1.0,0.94,0.805);
uniform vec3 ink : source_color = vec3(0.215,0.085,0.055);
uniform vec3 rose : source_color = vec3(1.0,0.49,0.43);
varying vec3 p;
varying float sole_visibility;
varying float wrist_view;

void vertex() {
	p = VERTEX;
	if (part == THIGH) {
		// Blend into the tapered torso where the hip enters the coat.
		vec3 q = (thigh_to_body * vec4(p, 1.0)).xyz;
		float width = 1.0 - 0.17*q.y;
		q.x /= width;
		vec3 n = vec3(q.x/width, q.y + 0.17*q.x*q.x/width, q.z);
		float blend = (1.0-seated)*smoothstep(-0.42, 0.24, p.y)*(1.0-smoothstep(0.98, 1.23, length(q)));
		NORMAL = normalize(mix(NORMAL, normalize(transpose(mat3(thigh_to_body))*n), blend));
	}
	// The pads only come into view when the sole tilts toward the camera.
	float facing = -normalize(MODELVIEW_MATRIX[1].xyz).z;
	sole_visibility = part == PAW ? smoothstep(-0.04,0.16,facing) : 0.0;
	wrist_view = part == FORELEG ? smoothstep(0.44,0.78,facing) : 0.0;
}

float mask(float d) {
	float aa = max(fwidth(d)*0.65,0.003);
	return 1.0-smoothstep(-aa,aa,d);
}

// The two eyes are mirrored in q. Restore the sign for the gaze and catchlight
// so both pupils look in the same direction through the expression change.
vec3 eyes(vec3 c, vec2 q, float compact) {
	vec2 brow = q-vec2(0.335,0.335+0.067*sign(p.x)*smug);
	brow.y -= (0.06-0.36*smug*sign(p.x)-0.58*worry)*brow.x;
	c = mix(c,milk,mask(length(brow*vec2(0.73,1.0))-0.089));
	vec2 eye = q-vec2(0.435,0.052);
	eye -= vec2(sign(p.x),1.0)*glance*(1.0-blink)*(1.0-smug);
	eye.y -= smug*0.32*eye.x;
	float h = mix(0.12,0.073+0.023*compact,smug)*(1.0-blink)+0.016+0.015*blink;
	float x = eye.x/mix(mix(0.107,0.217,smug),0.162,blink);
	float upper = eye.y+(0.071*x*x-0.023)*blink*(1.0-2.0*sleeping);
	float lid = mix(length(vec2(x*h,upper))-h,abs(upper)-h*(1.0-x*x*x*x),max(smug,blink));
	c = mix(c,ink,mask(max(lid,abs(x)-1.05)));
	float white = mask(max(lid+0.025+0.011*smoothstep(-0.04,0.04,upper),abs(x)-0.87));
	white *= smoothstep(0.01,0.16,smug);
	vec2 gaze = vec2((0.071*sign(p.x)-0.012)*smug,-0.006*smug);
	float pupil = length(eye-gaze);
	c = mix(c,vec3(1.0),white*(1.0-mask(pupil-mix(0.163,0.101,smug))));
	float shine = length(eye-gaze-vec2(-0.025*sign(p.x),0.042-0.023*smug));
	return mix(c,vec3(1.0),mask(shine-0.026-0.016*compact)*(1.0-blink));
}

vec3 muzzle(vec3 c, vec2 q) {
	float width = 0.21 + smug*(0.02+0.07*sign(p.x));
	float u = min(q.x/width,1.0);
	float smile = q.y+0.302+0.084*4.0*u*(1.0-u)-smug*0.059*u*u;
	// Project onto the smile curve, including its round end caps.
	float t = u;
	float bend = 0.336 + 0.059*smug;
	for (int i = 0; i < 2; i++) {
		vec2 offset = q - vec2(width*t, -0.302 - 0.336*t + bend*t*t);
		vec2 slope = vec2(width, -0.336 + 2.0*bend*t);
		t = clamp(t + dot(offset,slope)/dot(slope,slope),0.0,1.0);
	}
	float lip = distance(q, vec2(width*t, -0.302 - 0.336*t + bend*t*t))-0.028;
	float sad = length(vec2(max(q.x-0.148,0.0),q.y+0.32+2.8*min(q.x*q.x,0.022)))-0.026;
	lip = mix(lip,sad,worry);
	// Close the corners of the smile around the seam of the envelope.
	lip = max(lip,q.x-mix(0.36,0.09,grip));
	vec2 tip = vec2(q.x, min(0.0, q.y+0.32+0.178*pant));
	float tongue = length(tip) - 0.115*pant;
	float mouth = mask(smile)*smoothstep(0.08,0.28,pant);
	c = mix(c,ink,mask(tongue-0.024)*mouth);
	c = mix(c,rose,mask(tongue)*mouth);
	// Speech opens the jaw behind the smile. A pant extends the tongue.
	vec2 jaw = vec2(q.x, q.y+0.337);
	float open = mask(length(jaw*vec2(0.55+0.42*speech, 1.0))-0.186*speech)*mask(smile);
	open *= smoothstep(0.0,0.21,speech);
	c = mix(c, ink, open);
	c = mix(c, rose, open*mask(length(jaw+vec2(0.0,0.218*speech))-0.116*speech));
	return mix(c,ink,mask(min(lip,max(q.x-0.023,abs(q.y+0.237)-0.08))));
}

vec3 face(vec3 c, float compact) {
	vec2 q = vec2(abs(p.x),p.y);
	float bib = q.y + 0.058 - 0.121*cos(8.3*q.x) + 0.235*pow(q.x,6.0);
	c = mix(c,milk,mask(bib));
	vec2 cheek = q-vec2(0.675,-0.225);
	// The tint and the three strokes share the expression envelope.
	float pink = mask(length(cheek*vec2(0.76,1.0))-0.134) * smoothstep(0.0,1.0,smug);
	c = mix(c,rose,pink*0.74);
	vec2 hatch = vec2(abs(cheek.x-0.46*cheek.y),cheek.y);
	hatch.x = min(hatch.x, abs(hatch.x-0.077));
	hatch.y = max(0.0,abs(hatch.y)-0.054);
	c = mix(c,vec3(0.92,0.268,0.23),mask(length(hatch)-0.016)*pink);
	return muzzle(eyes(c,q,compact),q);
}

void fragment() {
	vec3 c = ginger;
	if (part == HEAD && p.z > 0.0) {
		c = face(c,1.0-smoothstep(195.0,425.0,VIEWPORT_SIZE.x));
	} else if (part == BODY) {
		c = mix(c,milk,mask(0.51-p.z+0.26*p.y));
		float x = abs(p.x);
		float locks = min(0.83*x-0.28, 1.12*abs(x-0.29)-0.145);
		float fringe = p.y-locks;
		float front = smoothstep(0.38,0.76,p.z);
		c *= 1.0 - 0.21 * front * smoothstep(-0.10,0.0,fringe);
		c = mix(c,vec3(1.0,0.97,0.87),front*mask(-fringe));
		float chin = smoothstep(-0.13,0.27,p.y + 0.09*p.z) * smoothstep(-0.5,0.68,p.z);
		c *= mix(vec3(1.0),vec3(0.83,0.59,0.51),chin);
	} else if (part == EAR && p.z > 0.0) {
		vec2 v = vec2(abs(p.x),p.y-0.53);
		vec2 edge = vec2(0.50,-0.89);
		float u = clamp(dot(v,edge)/dot(edge,edge),0.0,1.0);
		float d = length(v - edge*u)*sign(v.x*0.89 + v.y*0.5) - 0.126;
		float fold = smoothstep(-0.145,-0.108,d+0.08*p.y);
		vec3 inner = mix(mix(rose,milk,0.56),rose*vec3(0.92,0.71,0.62),fold);
		float tuft = max(0.23 - 1.2*abs(p.x+0.04),0.15 - 1.5*abs(abs(p.x)-0.23));
		inner = mix(inner,milk,mask(p.y-tuft+0.035));
		c = mix(c,inner,mask(max(d,-p.y-0.50)));
	} else if (part == PAW) {
		c = milk;
		vec2 toe = vec2(abs(p.x)-0.306+0.07*p.y,max(p.y-0.25,0.0));
		float crease = mask(length(toe)-0.058)*smoothstep(0.64,0.87,p.z);
		c = mix(c,ink,0.74*crease);
		if (p.y < -0.45) {
			vec2 sole = vec2(abs(p.x),p.z);
			float pad = length((sole-vec2(0.0,-0.22))*vec2(0.78,1.0))-0.31;
			float bean = min(length(sole-vec2(0.0,0.44)),length(sole-vec2(0.45,0.27)))-0.161;
			c = mix(c,rose,mask(min(pad,bean))*sole_visibility);
		}
	} else if (part == NOSE) {
		float bridge = smoothstep(0.13,0.58,NORMAL.y);
		vec2 glint = p.xy - vec2(-0.18,0.38);
		glint.y += 0.42*glint.x*glint.x;
		c = mix(ink,vec3(0.45,0.207,0.091),bridge);
		c = mix(c,vec3(0.92,0.59,0.38),mask(length(glint*vec2(0.46,1.0))-0.133)*step(0.0,p.z));
	} else if (part == THIGH) {
		vec2 knee = vec2(abs(p.x), p.y);
		float line = length((knee - vec2(0.94,-0.19))*vec2(1.34,0.91))-0.57;
		float fold = mask(abs(line)-0.041)*smoothstep(0.0,0.18,p.y)*(1.0-smoothstep(0.7,0.93,knee.x));
		c = mix(c,ink,0.74*fold*step(0.0,p.z)*smoothstep(0.3,1.0,seated));
	} else if (part == FORELEG) {
		c = mix(c,milk,mask(p.y+0.43+0.07*p.x*p.x));
		// Avoid a dark ring around a foreshortened wrist during a wave.
		float seam = 1.0-smoothstep(0.46,0.56,NORMAL.z+0.4*wrist_view);
		c = mix(c,ink,0.88*seam*(1.0-smoothstep(0.16,0.6,p.y)));
	} else if (part == TAIL) {
		float tufts = max(0.0,1.0-abs(UV.x-0.296)*64.0) + max(0.0,1.0-abs(UV.x-0.334)*56.0);
		tufts += max(0.0,1.0-abs(UV.x-0.588)*44.0);
		float stripe = mix(0.52, 0.26, unfurled);
		float inner = stripe*smoothstep(0.07,0.225,UV.x) + (1.07-stripe)*smoothstep(0.64,0.85,UV.x);
		c = mix(c,milk,mask(UV.y-inner-0.15*tufts));
	}
	float key = dot(normalize(NORMAL),normalize(vec3(-0.5,0.78,0.63)));
	if (part == HEAD) {
		float cheek_light = 0.87 + 0.95*p.y - 0.14*p.x;
		key = mix(key, cheek_light, smoothstep(0.18,0.78,p.z)*0.88);
	}
	vec3 shade = mix(vec3(0.83,0.55,0.48),vec3(1.0),smoothstep(-0.15,-0.08,key));
	shade *= mix(vec3(0.97,0.87,0.8),vec3(1.0),smoothstep(0.31,0.38,key));
	float rim = (1.0 - smoothstep(0.07, 0.43, NORMAL.z))*smoothstep(-0.32,0.68,key);
	vec3 bounce = part == NOSE ? vec3(0.0) : vec3(0.25,0.225,0.112)*rim;
	ALBEDO = c*shade + vec3(0.09,0.046,0.018)*smoothstep(0.91,0.96,key) + bounce;
}
