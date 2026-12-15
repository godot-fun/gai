// Coordinates are relative to the compass radius. Integer windings close the
// curve exactly. Moving the pen across the strip changes phase, not frequency.
uniform float radius;
uniform float stroke_scale = 1.0;
uniform float seconds;
uniform float motion;
uniform vec4 entrance; // geometry, handedness, depth, angular correction
uniform vec4 parting; // incoming gesture and time on the departing threads only
uniform vec4 form; // positive winding, negative winding, weave, orientation
uniform vec3 lobes; // angular warp, second harmonic, phase
uniform vec4 activity; // pen travel, reasoning, answer, tool impulse
uniform vec2 tilt;
uniform float finish;
uniform float inspection;
uniform float wave_radius;
uniform vec3 finish_color : source_color;
uniform bool night;
uniform vec3 accent : source_color;
uniform vec3 metal : source_color;
uniform vec3 dye : source_color;
uniform vec3 shadow : source_color;
uniform vec3 glaze : source_color;

vec2 polar(float a) {
	return vec2(cos(a), sin(a));
}

vec2 rotate_by(vec2 p, float a) {
	vec2 c = polar(a);
	return mat2(c, vec2(-c.y, c.x)) * p;
}

float bell(float x) {
	return exp2(-x * x);
}

vec3 pearl() {
	return night ? vec3(0.88, 1.0, 0.99) : vec3(0.04, 0.13, 0.29);
}

// Mirrors GeometricGenesis.GeometryKind. The construction, the moving
// surface and the sparks all use the same symmetry and winding.
const float STAR = 0.0;
const float ROSETTE = 1.0;
const float RADIAL = 2.0;
const float NESTED = 3.0;
const float WEAVE = 4.0;
const float ELLIPSE = 5.0;
const float PARABOLA = 6.0;
const float ROSE = 7.0;
const float LISSAJOUS = 8.0;
const float SPIRAL = 9.0;

// One moving front illuminates both the fabric and the compass. The
// first component is its radius, the second its optical intensity.
vec2 contact_at(float angle) {
	float kind = entrance.x;
	float n = form.x-form.y;
	float travel = (activity.x - 0.427)*3.55;
	float turn = angle - form.w - motion*0.092;
	float petal = n*(turn + entrance.y*0.52*(1.0-travel));
	float wave = cos(petal);
	float offset = 0.055*wave + 0.022*cos(2.0*petal + entrance.z*TAU);
	float light = cos(n*turn);
	if (kind == STAR || kind == WEAVE) {
		// Reflected rays meet at the original vertices.
		float tip = 1.0 - 2.0*abs(fract(petal/TAU + 0.5)-0.5);
		offset = 0.19*tip*tip - 0.081;
		light = 2.0*tip - 1.0;
	} else if (kind == ELLIPSE || kind == NESTED) {
		float axis = 2.0*(angle + entrance.z + entrance.y*(0.67-travel));
		float slope = cos(axis)*(kind == ELLIPSE ? 1.0 : -1.0);
		offset = 0.157*slope - 0.046 + wave*0.021;
		light = 0.74*slope + 0.26*light;
	} else if (kind == ROSE || kind == ROSETTE) {
		offset = (0.136*wave - 0.026*cos(2.0*petal))*min(1.0, 5.0/n);
		light = wave;
	} else if (kind == SPIRAL) {
		float arc = 2.0*turn + 5.2*travel*entrance.y;
		offset = 0.18*sin(arc);
		light = cos(arc);
	} else if (kind == PARABOLA || kind == LISSAJOUS) {
		float glint = cos(4.0*angle - 2.16*travel*entrance.y);
		offset = 0.086*glint + 0.054*wave;
		light = glint;
	}
	return vec2(0.165 + travel + offset, 0.5 + 0.5*light);
}

// Leave a soft break in the spray above the live formula at y = 1.19.
float clear_caption(vec2 p) {
	float band = smoothstep(1.01,1.12,p.y) * (1.0-smoothstep(0.46,0.86,abs(p.x)));
	return 1.0 - 0.97*band;
}

// A moving frame on a closed space curve. Columns hold the spine, the half
// width and the camber. The surface, loose filaments and sparks all share it.
mat3 section_at(float t, vec4 wheels, vec3 harmonics, float progress) {
	float order = wheels.x - wheels.y;
	float k = t * order;
	float a = t * wheels.x;
	float v = sin(k);
	float w = cos(k);
	float sway = 0.55 * sin(0.52 * motion);
	float pitch = 0.46 * sin(0.65 * motion);
	float width = (0.142 + 0.024*v) * (1.0 - 0.26*smoothstep(3.0, 6.0, wheels.x));
	float twist;
	vec3 spine;
	vec3 axis;
	vec3 up;
	if (wheels.z == 1.0) {
		// The two wheels of a hypotrochoid lift into a trefoil.
		vec2 primary = 0.55 * polar(a);
		vec2 secondary = 0.263 * polar(t*wheels.y);
		vec2 d = wheels.x*primary + wheels.y*secondary;
		vec3 tangent = normalize(vec3(-d.y, d.x, 0.304*order*w));
		spine = vec3(primary + secondary, 0.304*v);
		axis = normalize(vec3(d, 0.0));
		up = cross(axis, tangent);
		twist = 1.06*sin(k - 0.91 + sway) + pitch;
	} else if (wheels.z == 2.0) {
		// A petal fans out in azimuth while it curls back on itself.
		float theta = k + 0.34*sin(0.66*motion);
		float r = 0.575 + 0.239*cos(theta) + 0.032*sin(2.0*theta);
		float angle = a + harmonics.x*sin(theta);
		spine = vec3(r*polar(angle), 0.303*sin(theta));
		axis = vec3(polar(angle), 0.0);
		up = vec3(0.0, 0.0, 1.0);
		width = (0.153 + 0.025*sin(theta))*(1.0 - 0.18*smoothstep(4.0, 8.0, order));
		twist = -theta + 0.34*cos(0.66*motion) - 0.62;
	} else {
		// The other knots wind around a torus. Differentiate the winding
		// angle analytically so the frame stays continuous at the cusps.
		float warp = harmonics.x + 0.057 * sin(0.49*motion);
		float fold = harmonics.y;
		float phase = harmonics.z;
		if (wheels.z == 0.0) {
			twist = -1.31*sin(k - 0.73) - pitch - 1.0;
		} else if (wheels.z == 3.0) {
			twist = 0.81*sin(k + sway) - pitch;
		} else if (wheels.z == 4.0) {
			twist = -k - 0.69*cos(k + sway) + pitch;
			width *= 0.99 - 0.24*v;
		} else {
			twist = 0.65 + 0.56*cos(k - sway) + 0.63*sin(0.46*motion);
		}
		float r = 0.575 + 0.236*w;
		float angle = a + warp*v + fold*sin(2.0*k + phase);
		float speed = wheels.x + order * (warp*w + 2.0*fold*cos(2.0*k + phase));
		vec2 direction = polar(angle);
		vec2 d = -0.236*v*order*direction + r*speed*vec2(-direction.y, direction.x);
		vec3 tangent = normalize(vec3(d, 0.304*order*w));
		spine = vec3(r*direction, 0.304*v);
		up = normalize(cross(vec3(w*direction, v), tangent));
		axis = cross(tangent, up);
	}
	twist += 0.15*sin(k + 0.89*motion) * activity.y;
	float roll_in = 1.0 - smoothstep(0.27, 0.76, progress);
	twist -= roll_in * (1.29 + 0.68*entrance.z) * entrance.y + 0.7*finish;
	vec2 roll = polar(twist);
	vec3 across = width * (roll.x*axis + roll.y*up);
	if (wheels.z == 2.0) {
		across.xy += 0.17*cos(twist - 0.7)*vec2(-spine.y, spine.x);
	}
	vec3 crest = width * 0.35 * (roll.x*up - roll.y*axis);
	return mat3(spine, across, crest);
}

// Throw the ribbon into the third dimension while the large construction
// is still visible. Each gesture ends at the same rest pose with zero velocity.
vec3 unfold(vec3 p, float t, float lane, float g) {
	float kind = entrance.x;
	float hand = entrance.y;
	float n = form.x - form.y;
	float k = n*t;
	float depth = entrance.z;
	float q = 1.0 - smoothstep(0.28, 0.735, g);
	float angle = entrance.w*q;
	float dim = 1.0;
	if (kind == NESTED || kind == ELLIPSE) {
		float hinge = q * (1.35 + 0.43*depth)*hand;
		if (kind == NESTED) {
			p.yz = rotate_by(p.yz, hinge);
		} else {
			p.xz = rotate_by(p.xz, hinge);
		}
		angle += 0.84*q*hand;
	} else if (kind == STAR || kind == WEAVE) {
		// The tips stay on the rim while each inner fold is pulled taut.
		float r = length(p.xy);
		float bias = kind == STAR ? 0.92 : 0.68;
		float force = q*(bias - r);
		p.xy *= 1.0 + force / max(0.24, r);
		angle += hand*q*(kind == STAR ? 0.21 : 1.61) + 0.45*force;
		p.z *= 1.0 - 0.79*q;
	} else if (kind == ROSETTE || kind == ROSE) {
		float bud = 1.0 - smoothstep(0.26, 0.69, g + 0.049*sin(k + t));
		dim = 1.0 - bud * (0.50 + 0.18*cos(k));
		angle -= hand * (0.48 + 0.38*cos(k))*bud;
		p.z += 0.45*bud*cos(k);
	} else if (kind == PARABOLA || kind == LISSAJOUS) {
		float offset = q * (0.83 + 0.30*cos(t*2.0));
		p.xz = rotate_by(p.xz, hand*(kind == LISSAJOUS ? 1.38 : -0.52)*offset);
		p.yz = rotate_by(p.yz, hand*(kind == PARABOLA ? 1.52 : -0.44)*offset);
		angle += q*0.38*sin(2.0*k);
	} else {
		// A fan opens from its hub. The outer fibres follow the core.
		float roll = 1.0 - smoothstep(0.23, 0.71, g - 0.035*lane);
		angle -= roll*hand*(kind == SPIRAL ? 2.98 : 1.65)*(0.63 + length(p.xy));
		dim = 1.0 - 0.49*roll;
	}
	p.xy = rotate_by(p.xy, angle);
	float spring = 0.057*bell(16.0*(g - 0.675)) - 0.017*bell(23.0*(g - 0.769));
	return p * (dim + spring*(1.0-smoothstep(0.79, 0.84, g)));
}

// Sample either wheel pair during a handoff. A departing ribbon is at rest.
vec3 filament_at(float t, float lane, vec4 wheels, vec3 harmonics, float progress) {
	mat3 frame = section_at(t, wheels, harmonics, progress);
	vec3 p = frame[0] + lane*frame[1] + (1.0-lane*lane)*frame[2];
	if (progress < 0.84) {
		p = unfold(p, t, lane, progress);
	}
	float angle = wheels.w + 0.092*motion + 0.4*finish;
	p.xy = rotate_by(p.xy, angle);
	p.yz = rotate_by(p.yz, 0.14*sin(motion*0.54) - tilt.y*0.208);
	p.xz = rotate_by(p.xz, 0.16*cos(motion*0.65) - tilt.x*0.208);
	float lift = -0.094*bell((finish - 0.156)*12.0)*smoothstep(0.0, 0.093, finish);
	lift += 0.047*bell((finish - 0.342)*13.0);
	p *= 0.955 * (1.0 + 0.014*activity.w + lift);
	// Bend light around the central lens. A smooth radial lower bound keeps
	// the inside turns clear even at maximum tilt. A hard cut clips the hem.
	float r = length(p.xy);
	float gap = 0.194 - r;
	float bend = 0.5 * (gap + sqrt(gap*gap + 0.007));
	bend *= 1.0 - smoothstep(0.28, 0.51, r);
	bend += inspection * 0.18 * (1.0 - smoothstep(0.22, 0.79, r));
	p.xy *= 1.0 + bend * smoothstep(0.27, 0.72, progress) / max(0.09, r);
	return p;
}

// Turn the outgoing surface about the incoming axes. Its original
// winding survives as a tiny wire knot on the flight to the archive.
vec3 depart(vec3 p, vec4 gesture) {
	float kind = gesture.x;
	float phase = smoothstep(0.008,0.29,gesture.w);
	float curl = sin(PI*phase);
	float turn = gesture.y * phase;
	float settle = smoothstep(0.205, 0.49, gesture.w);
	float angle = turn;
	float r = length(p.xy);
	if (kind == NESTED || kind == PARABOLA) {
		p.yz = rotate_by(p.yz, turn*1.35*(1.0-settle));
		angle *= 0.35 + gesture.z;
	} else if (kind == ELLIPSE || kind == LISSAJOUS) {
		p.xz = rotate_by(p.xz, 1.63*turn*(1.0-settle));
		angle *= 0.62;
	} else if (kind == ROSETTE || kind == ROSE) {
		angle *= 0.21 + 2.57*r;
		p.xy *= 1.0 - 0.42*r*curl;
	} else if (kind == SPIRAL || kind == RADIAL) {
		angle *= 4.79 - 3.41*r;
	} else {
		float shift = (0.72-r)*curl;
		p.xy *= 1.0 + 0.64*shift;
		angle *= 1.19 + shift;
	}
	p.xy = rotate_by(p.xy, mix(angle,turn,settle));
	return p;
}

vec3 thread_at(float t, float lane) {
	vec3 p = filament_at(t, lane, form, lobes, activity.x);
	if (parting.w > 0.0) {
		p = depart(p,parting);
	}
	return p;
}

// A signed time to the nib. Vary the order of the strokes as well as
// the orientation of the surface. The final hem closes before handoff.
float pen_distance(float t, float lane) {
	float sector = fract(t * (form.x - form.y) / TAU);
	float phase = abs(2.0*sector - 1.0);
	float kind = entrance.x;
	if (kind == STAR || kind == ROSETTE || kind == WEAVE) {
		phase = 1.0 - phase;
	} else if (kind == ELLIPSE || kind == PARABOLA) {
		phase = 0.5 + 0.5*cos(t*2.0);
	} else if (kind == SPIRAL) {
		phase = 0.5 + 0.5*cos(t + entrance.y*1.1);
	} else if (kind == LISSAJOUS) {
		phase = 0.5 + 0.5*cos(t*(form.x-form.y)*2.0);
	}
	return 2.52*(activity.x - 0.211) - phase - 0.22*abs(lane);
}
