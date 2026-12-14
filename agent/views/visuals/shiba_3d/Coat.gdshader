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
const int TONGUE = 9;
const vec3 KEY_LIGHT = vec3(-0.51,0.78,0.63);

uniform int part;
uniform bool black_tan;
uniform bool cream_coat;
uniform bool sesame_coat;
uniform bool puppy;
uniform float blink;
uniform float pant;
uniform float speech;
uniform float grip;
uniform vec2 glance;
uniform vec3 visitor_light;
uniform vec2 daylight;
uniform mat4 left_arm;
uniform mat4 right_arm;
uniform float smug;
uniform float sleeping;
uniform vec2 eye_open = vec2(1.0);
uniform float eye_size = 1.0;
uniform float eye_curve = 1.0;
uniform float sparkle;
uniform float stars;
uniform vec2 brow_height;
uniform vec2 brow_slope;
uniform float mouth_width = 1.0;
uniform float mouth_tilt;
uniform float smile = 1.0;
uniform float jaw;
uniform float blush;
uniform float seated;
uniform float unfurled;
uniform mat4 thigh_to_body;
uniform mat4 body_to_head;
uniform mat4 world_to_head;
uniform vec3 ginger : source_color = vec3(0.975,0.478,0.147);
uniform vec3 milk : source_color = vec3(1.0,0.94,0.805);
uniform vec3 ink : source_color = vec3(0.215,0.085,0.055);
uniform vec3 rose : source_color = vec3(1.0,0.49,0.43);
varying vec3 p;
varying float sole_visibility;
varying float wrist_view;
varying float chin_shade;
varying float height;
varying vec2 reflection;
varying float under_arm;

void vertex() {
	p = VERTEX;
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
	// Project the same softbox onto both eyes and the nose. Ignore the
	// non-uniform scale of the muzzle when finding the light direction.
	vec3 light = normalize(KEY_LIGHT);
	reflection = vec2(dot(normalize(MODELVIEW_MATRIX[0].xyz),light),dot(normalize(MODELVIEW_MATRIX[1].xyz),light));
	if (part == BODY) {
		float d = min(length((left_arm*vec4(p,1.0)).xyz),length((right_arm*vec4(p,1.0)).xyz));
		under_arm = 1.0 - smoothstep(0.97,1.67,d);
	}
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
	if (part == FORELEG) {
		vec3 q = (world_to_head * MODEL_MATRIX * vec4(p, 1.0)).xyz;
		chin_shade = 1.0 - smoothstep(0.99, 1.45, length(q));
	}
}

float mask(float d) {
	float aa = max(fwidth(d)*0.65,0.003);
	return 1.0-smoothstep(-aa,aa,d);
}

// The black-and-tan coat has a cool mantle and a warm undercoat.
// Use the same roots at shoulders, thighs, ears and the base of the curl.
vec3 guard_hair() {
	if (black_tan) {
		return puppy ? vec3(0.197,0.166,0.224) : vec3(0.135,0.125,0.165);
	}
	if (sesame_coat) {
		// Dark guard hairs along the spine, with copper legs and flanks.
		float mantle = smoothstep(-0.48,0.67,p.y-0.27*p.z);
		return mix(vec3(0.835,0.419,0.185),vec3(0.272,0.199,0.208),mantle);
	}
	return cream_coat ? vec3(0.967,0.857,0.721) : ginger;
}

// The two eyes are mirrored in q. Restore the sign for the gaze and catchlight
// so both pupils look in the same direction through the expression change.
vec3 eyes(vec3 c, vec2 q, float compact) {
	float side = step(0.0,p.x);
	vec2 brow = q-vec2(0.335,0.335+mix(brow_height.x,brow_height.y,side));
	brow.y -= mix(brow_slope.x,brow_slope.y,side)*brow.x;
	brow.y += 0.67*brow.x*brow.x;
	float brow_edge = length(brow*vec2(0.73,1.0))-0.089;
	c *= vec3(1.0) - vec3(0.012,0.082,0.09)*(1.0-smoothstep(0.0,0.072,brow_edge))*smoothstep(0.0,0.07,-brow.y);
	vec3 brow_hair = milk;
	if (black_tan) {
		brow_hair = mix(vec3(1.0,0.59,0.235),milk,smoothstep(-0.059,0.12,brow.y));
	} else if (cream_coat) {
		brow_hair = mix(vec3(0.79,0.467,0.278),vec3(0.96,0.742,0.513),smoothstep(-0.085,0.11,brow.y));
	}
	c = mix(c,brow_hair,mask(brow_edge));
	float shut = 1.0-mix(eye_open.x,eye_open.y,side)*(1.0-blink);
	vec2 eye = q-vec2(0.435,0.052);
	eye -= vec2(sign(p.x),1.0)*glance*(1.0-shut)*(1.0-smug);
	eye *= 1.0-0.095*compact;
	eye.y -= smug*0.32*eye.x;
	float h = mix(mix(0.136*eye_size,0.089+0.023*compact,smug),0.031,shut);
	float x = eye.x/mix(mix(0.107*eye_size,0.217,smug),0.162,shut);
	float upper = eye.y+(0.071*x*x-0.023)*shut*mix(eye_curve,-1.0,sleeping);
	float lid = mix(length(vec2(x*h,upper))-h,abs(upper)-h*(1.0-x*x*x*x),max(smug,shut));
	float inside = mask(max(lid,abs(x)-1.05));
	// A warm lower rim meets the lid, leaving the expression legible
	// against both the dark coat and the pale part of the muzzle.
	float rim = (1.0-smoothstep(0.0,0.042,lid))*(1.0-smoothstep(0.94,1.23,abs(x)));
	if (black_tan) {
		// Leave a little reflected light on the lid even when shut.
		float lower = 1.0-smoothstep(-0.045,0.06,upper);
		c = mix(c,vec3(0.98,0.64,0.35),rim*(0.28+0.51*lower));
	} else {
		c = mix(c,vec3(1.0,0.78,0.41),rim*0.62*(1.0-compact)*(1.0-shut));
	}
	c = mix(c,ink,inside);
	float white = mask(max(lid+0.025+0.011*smoothstep(-0.04,0.04,upper),abs(x)-0.87));
	white *= smoothstep(0.01,0.4,smug)*(1.0-shut);
	vec2 gaze = vec2((0.071*sign(p.x)-0.012)*smug,-0.006*smug);
	float pupil = mask(length(eye-gaze)-mix(0.163,0.101,smug));
	c = mix(c,vec3(1.0),white*(1.0-pupil));
	// Keep both reflections inside the pupil as the eyelid closes.
	vec2 lens = (eye-gaze)*vec2(sign(p.x),1.0)/eye_size;
	vec2 gleam = vec2(-0.017,0.009) + reflection*vec2(0.037,0.053);
	gleam -= glance*vec2(0.16,0.20);
	gleam = mix(gleam,vec2(-0.025,0.042),compact);
	gleam.y *= 1.0-0.56*smug;
	vec2 shine = abs(lens-gleam);
	float star = shine.x+shine.y+24.0*shine.x*shine.y-0.081;
	float glint = mask(mix(length(shine)-0.032-0.013*sparkle-0.012*compact,star,stars*(1.0-compact)));
	float small = mask(length(lens-vec2(0.036,-0.014)+0.28*gleam)-0.014-0.006*sparkle-0.005*compact);
	float light = mask(lid+0.012*(1.0-compact))*inside*pupil*(1.0-smoothstep(0.32,0.81,shut));
	// Dark limbal ring, amber lower iris and a broad reflection above the
	// pupil. Preserve the single, clear catchlight in a four-pixel eye.
	float radius = length(lens*vec2(1.24,1.0));
	float glass = (1.0-compact)*(1.0-0.68*smug);
	float iris = smoothstep(0.01,0.116,-lens.y+0.26*abs(lens.x));
	iris *= 1.0-smoothstep(0.099,0.134,radius);
	vec3 amber = mix(vec3(0.61,0.245,0.065),vec3(0.92,0.49,0.13),sparkle);
	if (black_tan) {
		amber = mix(amber,vec3(1.0,0.62,0.19),0.60);
		glass = max(glass,0.74*(1.0-smug));
	}
	vec3 pool = mix(vec3(0.148,0.054,0.063),amber,iris);
	float pupil_edge = 0.062+0.014*sparkle;
	float pupil_core = 1.0-smoothstep(pupil_edge-0.012,pupil_edge+0.004,radius);
	pool = mix(pool,vec3(0.070,0.024,0.038),0.54*pupil_core);
	float water = exp(-5100.0*pow(abs(radius-0.092),2.0))*smoothstep(0.048,0.091,-lens.y);
	pool += water*vec3(0.54,0.38,0.21)*(0.33+0.67*sparkle);
	// The second reflection skims the curved iris as the dog looks up.
	float arc = mask(abs(radius-0.111)-0.006)*smoothstep(0.036,0.072,lens.y);
	pool += vec3(0.28,0.22,0.26)*arc*(0.32+0.44*sparkle);
	float sky = 1.0-smoothstep(0.043,0.087,length(shine*vec2(0.80,1.0)));
	pool = mix(pool,vec3(0.68,0.50,0.50),0.30*sky);
	c = mix(c,pool,glass*light);
	float glisten = mask(abs(radius-0.105)-0.010)*smoothstep(0.058,0.102,-lens.y);
	c = mix(c,milk,glisten*max(0.23*glass,max(-eye_curve,0.0)*sparkle)*light);
	return mix(c,vec3(1.0),max(glint,small*max(0.61*glass,sparkle))*light);
}

vec3 muzzle(vec3 c, vec2 q) {
	float width = 0.21*mouth_width + smug*(0.02+0.07*sign(p.x));
	float u = min(q.x/width,1.0);
	q.y -= mouth_tilt*sign(p.x)*u*u;
	float depth = 0.336*clamp(smile,0.0,1.0);
	float bend = depth + 0.059*smug + 0.16*max(smile-1.0,0.0) + 0.106*min(smile,0.0);
	float seam = q.y+0.302+depth*u-bend*u*u;
	// Project onto the smile curve, including its round end caps.
	float t = u;
	for (int i = 0; i < 2; i++) {
		vec2 offset = q - vec2(width*t, -0.302 - depth*t + bend*t*t);
		vec2 slope = vec2(width, -depth + 2.0*bend*t);
		t = clamp(t + dot(offset,slope)/dot(slope,slope),0.0,1.0);
	}
	float lip = distance(q, vec2(width*t, -0.302 - depth*t + bend*t*t))-0.028;
	// Close the corners of the smile around the seam of the envelope.
	lip = max(lip,q.x-mix(0.36,0.09,grip));
	// A narrow mouth rounds into an O. Speech and panting share the same
	// upper lip, and the envelope takes priority over all jaw motion.
	// Hand off the tongue to the open jaw only once as a grin becomes a pant.
	float extension = pant*(1.0-grip)*(1.0-smoothstep(0.0,0.16,speech));
	float amount = max(speech,jaw*(1.0-smoothstep(0.0,0.24,extension)))*(1.0-grip);
	float roundness = (1.0-smoothstep(0.46,0.71,mouth_width))*smoothstep(0.0,0.55,amount);
	vec2 throat = vec2(q.x, q.y+0.302+mix(0.088,0.162,roundness)*amount);
	float radius = mix(0.154,0.116,roundness)*amount;
	float jaw_width = mix(1.06,0.58,roundness);
	float opening = length(throat*vec2(jaw_width/mouth_width,1.0))-radius;
	float open = mask(max(opening,seam))*smoothstep(0.0,0.18,amount);
	vec3 palate = mix(ink,vec3(0.46,0.115,0.11),smoothstep(0.0,0.14,-throat.y));
	c = mix(c,palate,open);
	float tongue_tip = length((throat+vec2(0.0,1.24*radius))*vec2(0.91/mouth_width,1.0));
	vec3 tongue_color = mix(vec3(0.93,0.275,0.28),rose,smoothstep(0.28,0.91,-throat.y/max(radius,0.001)));
	tongue_color += vec3(0.0,0.20,0.19)*mask(length((throat+vec2(0.048,0.095))*vec2(0.66,1.0))-0.014);
	c = mix(c,tongue_color,mask(max(opening+0.019,tongue_tip-0.87*radius))*open*(1.0-roundness));
	vec2 tip = vec2(q.x, min(0.0, q.y+0.32+0.178*extension));
	float tongue = length(tip) - 0.115*extension;
	float mouth = mask(seam)*smoothstep(0.08,0.28,extension);
	c = mix(c,ink,mask(tongue-0.024)*mouth);
	vec3 pink = mix(vec3(0.79,0.235,0.208),rose,smoothstep(0.015,0.16,-seam));
	float groove = mask(q.x-0.009)*(1.0-smoothstep(0.04,0.185,-seam));
	pink = mix(pink,vec3(0.58,0.15,0.13),0.49*groove);
	c = mix(c,pink,mask(tongue)*mouth);
	float bridge = max(q.x-0.023,abs(q.y+0.237)-0.08);
	return mix(c,ink,mask(max(min(lip,bridge),q.x-width*(1.25-1.45*roundness))));
}

// A tapered, slightly curved brush stroke from root to tip. Its position
// stays on the coat through head turns and breathing.
float lock(vec2 at, vec2 root, vec2 tip, float width) {
	vec2 axis = tip-root;
	vec2 delta = at-root;
	float u = dot(delta,axis)/dot(axis,axis);
	float v = dot(delta,normalize(vec2(-axis.y,axis.x)))/width;
	float t = clamp(u,0.0,1.0);
	float edge = abs(v + 1.5*t*(1.0-t)) - 2.6*sqrt(t)*(1.0-t);
	return mask(max(edge,max(-u,u-1.0)*3.0));
}

// Short strokes in a combed coordinate field. The two phases scatter
// length and slope. Fade them before a cell falls below two pixels.
float fibers(vec2 flow) {
	vec2 footprint = fwidth(flow);
	float resolved = 1.0 - smoothstep(0.26,0.52,max(footprint.x,footprint.y));
	flow.x += fract(0.618*floor(flow.y));
	vec3 seed = fract(floor(flow.xyx)*vec3(0.1031,0.1030,0.0973));
	seed += dot(seed,seed.yzx+33.33);
	vec2 phase = fract((seed.xx+seed.yz)*seed.zy);
	vec2 q = fract(flow)-0.5;
	q.x += (fract(seed.y)-0.5)*0.18;
	q.y += (phase.y-0.5)*0.45 + q.x*(0.62*phase.x-0.31+0.27*q.x);
	q *= vec2(2.6+phase.y,6.8);
	return (phase.x-0.43)*(1.0-smoothstep(0.08,1.0,dot(q,q)))*resolved;
}

vec3 head_coat(float detail) {
	float x = min(abs(p.x),0.95);
	float bib = p.y + 0.058 - 0.121*cos(8.3*x) + 0.19*pow(x,6.0);
	// Wrap the cream around the cheek instead of cutting it at the ear.
	float side = length((p.zy-vec2(0.52,-0.66))*vec2(0.78,1.0))-0.62;
	bib = mix(side,bib,smoothstep(0.04,0.58,p.z));
	float tuft = lock(p.zy,vec2(0.54,-0.213),vec2(0.075,-0.021),0.080);
	tuft = max(tuft,lock(p.zy,vec2(0.36,-0.29),vec2(-0.109,-0.145),0.086));
	tuft = max(tuft,lock(p.zy,vec2(0.09,-0.39),vec2(-0.226,-0.31),0.074));
	float cream = max(mask(bib),tuft);
	float crown = smoothstep(0.42,0.89,p.y+0.056*cos(7.0*p.x));
	vec3 c = guard_hair();
	if (black_tan) {
		c += vec3(0.082,0.103,0.161)*crown;
		float tan = 1.0-smoothstep(0.012,0.153,bib+0.076*cos(9.2*x));
		c = mix(c,vec3(0.96,0.517,0.185),tan*0.91);
	} else if (sesame_coat) {
		float cap = smoothstep(0.02,0.61,p.y+0.22*(1.0-p.z)+0.06*cos(8.0*x));
		c = mix(vec3(0.918,0.498,0.219),vec3(0.308,0.223,0.235),cap);
	} else if (cream_coat) {
		c = mix(c,vec3(1.0,0.94,0.81),0.86*crown);
		c = mix(c,vec3(1.0,0.889,0.75),0.49*(1.0-smoothstep(0.0,0.23,bib)));
	} else {
		c = mix(c,vec3(1.0,0.64,0.254),smoothstep(0.20,0.98,p.y)*0.76);
		c = mix(c,vec3(1.0,0.72,0.31),0.55*crown);
		c = mix(c,vec3(1.0,0.724,0.38),0.40*(1.0-smoothstep(0.0,0.165,bib)));
	}
	if (puppy) {
		// A white blaze tapers up the bridge between the eyebrows.
		float width = 0.048 + 0.18*(1.0-smoothstep(-0.091,0.215,p.y));
		width += 0.021*sin(8.6*p.y);
		float blaze = length(vec2(p.x+0.021*sin(8.1*p.y),max(0.0,p.y-0.35)))-width;
		float tip = lock(p.xy,vec2(-0.016,0.29),vec2(0.032,0.445),0.024);
		c = mix(c,milk,max(mask(blaze),tip)*smoothstep(0.54,0.83,p.z));
	}
	float flick = lock(p.zy,vec2(0.37,-0.064),vec2(0.21,0.052),0.022);
	flick = max(flick, lock(p.zy,vec2(0.24,-0.066),vec2(0.13,0.01),0.018));
	c = mix(c,milk,0.53*flick*detail);
	c = mix(c,milk,cream);
	if (detail > 0.0) {
		// Follow the entire curve to the nape. A planar projection stretches
		// across the ears and the profile as the head turns.
		float a = atan(p.x,p.z+0.0001);
		float v = asin(clamp(p.y,-0.999,0.999));
		vec2 flow = vec2(a,v+0.22*cos(a)+0.23*v*cos(2.0*a));
		float strokes = fibers(flow*vec2(10.0,31.0)) + 0.75*fibers(flow*vec2(17.0,43.0));
		float quiet = smoothstep(0.52,0.95,p.z)*(1.0-smoothstep(0.38,0.75,p.y));
		c += vec3(0.105,0.121,0.081)*strokes*detail*(1.0-0.81*quiet);
	}
	return c;
}

vec3 ear_coat(float detail, vec3 n) {
	vec3 tip = black_tan ? vec3(0.26,0.269,0.36) : (cream_coat ? vec3(0.968,0.651,0.425) : vec3(1.0,0.628,0.247));
	if (sesame_coat) {
		tip = vec3(0.244,0.171,0.193);
	}
	vec3 c = mix(guard_hair(),tip,smoothstep(-0.04,0.98,p.y));
	if (p.z > 0.0) {
		vec2 v = vec2(abs(p.x),p.y-0.53);
		vec2 edge = vec2(0.50,-0.89);
		float u = clamp(dot(v,edge)/dot(edge,edge),0.0,1.0);
		float d = length(v-edge*u)*sign(v.x*0.89+v.y*0.5)-0.145;
		// Light through the thin pinna, with a deeper fold under the rim.
		float glow = smoothstep(-0.16,0.70,p.y-0.22*n.x);
		float fold = smoothstep(0.0,0.18,-d+0.035*n.x);
		vec3 pink = mix(rose,vec3(1.0,0.768,0.57),0.82*glow);
		vec3 inner = mix(vec3(0.79,0.235,0.175),pink,fold);
		float tuft = max(0.21 - 1.52*abs(p.x+0.04),0.13 - 1.35*abs(abs(p.x)-0.23));
		float fluff = max(tuft,0.084-1.14*abs(abs(p.x+0.11)-0.31));
		inner = mix(inner,milk,0.49*mask(p.y-fluff-0.042)*smoothstep(0.0,0.1,-d));
		inner = mix(inner,milk,mask(p.y-tuft+0.04)*smoothstep(0.0,0.07,-d));
		vec3 fringe = black_tan ? vec3(0.77,0.48,0.36) : vec3(1.0,0.76,0.34);
		c = mix(c,fringe,glow*0.57*(1.0-smoothstep(0.0,0.13,d)));
		c = mix(c,inner,mask(max(d,-p.y-0.50)));
	}
	return c + 0.069*detail*fibers(p.yx*vec2(6.0,13.0));
}

vec3 face(vec3 c, float compact) {
	vec2 q = vec2(abs(p.x),p.y);
	vec2 cheek = q-vec2(0.675,-0.225);
	// The tint and the three strokes share the expression envelope.
	float r = length(cheek*vec2(0.76,1.0));
	float pink = mix(mask(r-0.134),1.0-smoothstep(0.055,0.196,r),0.74-0.46*compact);
	float warmth = (cream_coat || puppy ? 0.31 : 0.13)*(1.0-sleeping)*(1.0-compact);
	pink *= mix(warmth,1.0,smoothstep(0.0,1.0,blush));
	c = mix(c,rose,pink*0.81);
	float glimmer = mask(length((cheek-vec2(-0.059,0.037))*vec2(0.58,1.0))-0.019);
	glimmer += mask(length(cheek-vec2(0.018,0.045))-0.012);
	c = mix(c,milk,0.70*glimmer*pink*(1.0-smug)*(1.0-compact));
	vec2 hatch = vec2(abs(cheek.x-0.46*cheek.y),cheek.y);
	hatch.x = min(hatch.x, abs(hatch.x-0.077));
	hatch.y = max(0.0,abs(hatch.y)-0.054);
	c = mix(c,vec3(0.92,0.268,0.23),mask(length(hatch)-0.016)*pink*max(smug,0.27*blush*(1.0-compact)));
	float shadow = 1.0 - smoothstep(0.04,0.20,length((q-vec2(0.0,-0.203))*vec2(0.80,1.0)));
	c *= 1.0 - vec3(0.046,0.16,0.187)*shadow;
	return muzzle(eyes(c,q,compact),q);
}

// Keep a distinct cel terminator within a broader gradient. Warm light
// grazes the upper contour, reflected light lifts the shaded edge.
vec3 coat_light(vec3 c, vec3 n) {
	float key = dot(n, normalize(KEY_LIGHT));
	if (part == HEAD) {
		// Wrap the light around both cheeks without flattening the brow.
		float fill = 0.64 + 0.65*p.y + 0.21*n.y - 0.18*n.x;
		key = mix(key, fill, 0.65*smoothstep(0.02,0.82,p.z));
	}
	vec3 shade = mix(vec3(0.92,0.69,0.59),vec3(1.0),smoothstep(-0.60,0.55,key));
	shade *= mix(vec3(0.92,0.85,0.85),vec3(1.0),smoothstep(-0.18,0.035,key));
	float spot = 0.54*smoothstep(0.32,0.98,key) + 0.46*smoothstep(0.80,0.96,key);
	float rim = 1.0 - smoothstep(0.03,0.44,n.z);
	float sun = smoothstep(-0.48,0.83,key);
	vec3 edge = mix(vec3(0.095,0.085,0.095),vec3(0.23,0.29,0.17),sun);
	if (black_tan) {
		float dark = 1.0-smoothstep(0.26,0.62,c.r);
		edge = mix(edge,vec3(0.16,0.239,0.38),dark);
		shade = mix(shade,vec3(0.66,0.71,0.89)+0.32*sun,dark);
	}
	c = c*shade + vec3(0.083,0.087,0.048)*spot + edge*rim;
	c += vec3(0.053,0.043,0.048)*smoothstep(0.63,1.0,-n.y);
	float floor_shade = 1.0 - smoothstep(0.0,0.18,height);
	return c*mix(vec3(1.0),vec3(0.83,0.68,0.64),floor_shade);
}

void fragment() {
	vec3 c = guard_hair();
	float detail = smoothstep(220.0,650.0,VIEWPORT_SIZE.x);
	if (part == HEAD) {
		c = head_coat(detail);
		if (p.z > 0.0) {
			c = face(c,1.0-smoothstep(195.0,425.0,VIEWPORT_SIZE.x));
		}
	} else if (part == BODY) {
		float bib = 0.51-p.z+0.26*p.y;
		if (black_tan) {
			c = mix(c,vec3(0.88,0.419,0.14),1.0-smoothstep(0.10,0.25,bib));
		}
		c = mix(c,milk,mask(bib));
		float x = abs(p.x);
		float locks = min(1.38*x-0.35, min(1.48*abs(x-0.181)-0.226,1.03*abs(x-0.403)-0.075));
		float fringe = p.y-locks+0.017*sin(19.0*x);
		float front = smoothstep(0.38,0.76,p.z);
		c *= 1.0 - vec3(0.10,0.22,0.27) * front * smoothstep(-0.17,0.0,fringe);
		c = mix(c,vec3(1.0,0.97,0.87),front*mask(-fringe));
		float chin = 1.0 - smoothstep(0.98,1.54,length((body_to_head*vec4(p,1.0)).xyz));
		c *= mix(vec3(1.0),vec3(0.83,0.59,0.51),chin);
		c *= mix(vec3(1.0),vec3(0.87,0.68,0.58),under_arm);
		c += 0.079*detail*fibers(vec2(p.y*8.0,atan(p.x,p.z+0.0001)*19.0));
	} else if (part == EAR) {
		c = ear_coat(detail,NORMAL);
	} else if (part == PAW) {
		c = milk;
		vec2 toe = vec2(abs(p.x)-0.306+0.07*p.y,max(p.y-0.25,0.0));
		float crease = mask(length(toe)-0.058)*smoothstep(0.64,0.87,p.z);
		c = mix(c,ink,0.74*crease*smoothstep(-0.96,-0.64,p.y));
		if (p.y < -0.45) {
			vec2 sole = vec2(abs(p.x),p.z);
			float pad = length((sole-vec2(0.0,-0.22))*vec2(0.78,1.0))-0.31;
			float bean = min(length(sole-vec2(0.0,0.44)),length(sole-vec2(0.45,0.27)))-0.161;
			float d = min(pad,bean);
			vec3 cushion = mix(vec3(0.79,0.245,0.20),rose,smoothstep(0.0,0.104,-d));
			float speck = mask(length(p.xz-vec2(-0.12,-0.13))-0.075);
			cushion = mix(cushion,milk,0.52*speck*detail);
			c = mix(c,cushion,mask(d)*sole_visibility);
		}
	} else if (part == TONGUE) {
		float groove = mask(abs(p.x)-0.052)*smoothstep(0.68,0.98,p.z);
		c = mix(rose,vec3(0.73,0.18,0.16),max(0.56*groove,0.6*smoothstep(0.15,0.8,-p.y)));
	} else if (part == NOSE) {
		float bridge = smoothstep(0.05,0.77,NORMAL.y-0.22*NORMAL.x);
		vec2 glint = p.xy - vec2(-0.13,0.14) - reflection*vec2(0.46,0.40);
		glint.y += 0.58*glint.x*glint.x;
		c = mix(vec3(0.16,0.058,0.055),vec3(0.47,0.24,0.16),bridge);
		if (cream_coat) {
			c += vec3(0.153,0.086,0.057);
		}
		c += vec3(0.13,0.065,0.048)*(1.0-smoothstep(0.05,0.40,NORMAL.z));
		float nostril = length((vec2(abs(p.x),p.y)-vec2(0.56,0.02))*vec2(0.94,1.36));
		c *= 1.0 - 0.43*(1.0-smoothstep(0.06,0.27,nostril))*detail;
		c = mix(c,vec3(1.0,0.77,0.56),mask(length(glint*vec2(0.52,1.0))-0.147)*step(0.0,p.z));
		c += vec3(0.61,0.34,0.19)*mask(length(glint-vec2(0.47,-0.03))-0.067)*detail*step(0.0,p.z);
	} else if (part == THIGH) {
		if (black_tan) {
			c = mix(c,vec3(0.925,0.485,0.148),1.0-smoothstep(-0.62,-0.27,p.y-0.19*p.z));
		}
		vec2 knee = vec2(abs(p.x), p.y);
		float line = length((knee - vec2(0.94,-0.19))*vec2(1.34,0.91))-0.57;
		float fold = mask(abs(line)-0.041)*smoothstep(0.0,0.18,p.y)*(1.0-smoothstep(0.7,0.93,knee.x));
		c += 0.072*detail*fibers(vec2(p.z-0.66*p.y,p.y+0.4*p.z)*vec2(3.7,11.0));
		c = mix(c,ink,0.74*fold*step(0.0,p.z)*smoothstep(0.3,1.0,seated));
	} else if (part == FORELEG) {
		if (black_tan) {
			c = mix(c,vec3(0.956,0.534,0.175),1.0-smoothstep(0.06,0.49,p.y+0.105*p.x*p.x));
		}
		c = mix(c,milk,mask(p.y+0.40+0.07*p.x*p.x));
		c += 0.058*detail*fibers(vec2(p.y*6.0, p.x*12.0));
		c *= mix(vec3(1.0),vec3(0.80,0.53,0.43),chin_shade);
		// Avoid a dark ring around a foreshortened wrist during a wave.
		float seam = 1.0-smoothstep(0.46,0.56,NORMAL.z+0.4*wrist_view);
		c = mix(c,ink,0.88*seam*(1.0-smoothstep(0.16,0.6,p.y)));
	} else if (part == TAIL) {
		float tufts = max(0.0,1.0-abs(UV.x-0.296)*64.0) + max(0.0,1.0-abs(UV.x-0.334)*56.0);
		tufts += max(0.0,1.0-abs(UV.x-0.588)*44.0);
		float stripe = mix(0.52, 0.26, unfurled);
		float inner = stripe*smoothstep(0.07,0.225,UV.x) + (1.07-stripe)*smoothstep(0.64,0.85,UV.x);
		float border = UV.y-inner-0.15*tufts;
		if (sesame_coat) {
			c = mix(vec3(0.835,0.419,0.185),vec3(0.272,0.199,0.208),smoothstep(0.0,0.35,border));
		}
		vec3 fringe = black_tan ? vec3(0.86,0.43,0.17) : (cream_coat ? vec3(1.0,0.91,0.74) : vec3(1.0,0.68,0.26));
		c = mix(c,fringe,0.71*(1.0-smoothstep(0.0,0.23,border)));
		c = mix(c,milk,mask(border));
		c += 0.10*detail*fibers(UV*vec2(20.0,9.0));
	}
	ALBEDO = part == NOSE ? c : coat_light(c, normalize(NORMAL));
	// Keep warm cream in the shade and cool only the rim after dusk.
	float rim = pow(1.0-clamp(NORMAL.z,0.0,1.0),2.0);
	ALBEDO *= vec3(1.0) - daylight.x*vec3(0.096,0.087,0.021);
	ALBEDO += daylight.x*rim*vec3(0.058,0.096,0.164);
	ALBEDO += daylight.y*vec3(0.103,0.036,0.002)*smoothstep(-0.25,1.0,NORMAL.x);
	if (visitor_light.z > 0.0) {
		vec2 delta = SCREEN_UV - visitor_light.xy;
		float warmth = exp(-26.0*dot(delta,delta))*visitor_light.z;
		ALBEDO += vec3(0.37,0.23,0.059)*warmth;
	}
}
