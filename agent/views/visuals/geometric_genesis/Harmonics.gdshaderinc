// Coordinates are relative to the compass radius. Integer windings close the
// curve exactly. Moving the pen across the strip changes phase, not frequency.
uniform float radius;
uniform float stroke_scale = 1.0;
uniform float seconds;
uniform float motion;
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

// A moving frame on a closed space curve. Columns hold the spine, the half
// width and the camber. The surface, loose filaments and sparks all share it.
mat3 section_at(float t) {
	float order = form.x - form.y;
	float k = t * order;
	float a = t * form.x;
	float v = sin(k);
	float w = cos(k);
	float sway = 0.55 * sin(0.52 * motion);
	float pitch = 0.46 * sin(0.65 * motion);
	float width = (0.142 + 0.024*v) * (1.0 - 0.26*smoothstep(3.0, 6.0, form.x));
	float twist;
	vec3 spine;
	vec3 axis;
	vec3 up;
	if (form.z == 1.0) {
		// The two wheels of a hypotrochoid lift into a trefoil.
		vec2 primary = 0.55 * polar(a);
		vec2 secondary = 0.263 * polar(t*form.y);
		vec2 d = form.x*primary + form.y*secondary;
		vec3 tangent = normalize(vec3(-d.y, d.x, 0.304*order*w));
		spine = vec3(primary + secondary, 0.304*v);
		axis = normalize(vec3(d, 0.0));
		up = cross(axis, tangent);
		twist = 1.06*sin(k - 0.91 + sway) + pitch;
	} else if (form.z == 2.0) {
		// A petal fans out in azimuth while it curls back on itself.
		float theta = k + 0.34*sin(0.66*motion);
		float r = 0.575 + 0.239*cos(theta) + 0.032*sin(2.0*theta);
		float angle = a + lobes.x*sin(theta);
		spine = vec3(r*polar(angle), 0.303*sin(theta));
		axis = vec3(polar(angle), 0.0);
		up = vec3(0.0, 0.0, 1.0);
		width = (0.153 + 0.025*sin(theta))*(1.0 - 0.18*smoothstep(4.0, 8.0, order));
		twist = -theta + 0.34*cos(0.66*motion) - 0.62;
	} else {
		// The other knots wind around a torus. Differentiate the winding
		// angle analytically so the frame stays continuous at the cusps.
		float warp = lobes.x + 0.057 * sin(0.49*motion);
		float fold = lobes.y;
		float phase = lobes.z;
		if (form.z == 0.0) {
			twist = -1.31*sin(k - 0.73) - pitch - 1.0;
		} else if (form.z == 3.0) {
			twist = 0.81*sin(k + sway) - pitch;
		} else if (form.z == 4.0) {
			twist = -k - 0.69*cos(k + sway) + pitch;
			width *= 0.99 - 0.24*v;
		} else {
			twist = 0.65 + 0.56*cos(k - sway) + 0.63*sin(0.46*motion);
		}
		float r = 0.575 + 0.236*w;
		float angle = a + warp*v + fold*sin(2.0*k + phase);
		float speed = form.x + order * (warp*w + 2.0*fold*cos(2.0*k + phase));
		vec2 direction = polar(angle);
		vec2 d = -0.236*v*order*direction + r*speed*vec2(-direction.y, direction.x);
		vec3 tangent = normalize(vec3(d, 0.304*order*w));
		spine = vec3(r*direction, 0.304*v);
		up = normalize(cross(vec3(w*direction, v), tangent));
		axis = cross(tangent, up);
	}
	twist += 0.15*sin(k + 0.89*motion) * activity.y;
	float unfurl = smoothstep(0.0, 0.78, activity.x);
	twist -= (1.0-unfurl) * 1.36 + 0.7*finish;
	vec2 roll = polar(twist);
	vec3 across = width * (roll.x*axis + roll.y*up);
	if (form.z == 2.0) {
		across.xy += 0.17*cos(twist - 0.7)*vec2(-spine.y, spine.x);
	}
	vec3 crest = width * 0.35 * (roll.x*up - roll.y*axis);
	return mat3(spine, across, crest);
}

vec3 thread_at(float t, float lane) {
	mat3 frame = section_at(t);
	vec3 p = frame[0] + lane*frame[1] + (1.0-lane*lane)*frame[2];
	float unfurl = smoothstep(0.0, 0.76, activity.x);
	float angle = form.w + 0.092*motion - 0.78*(1.0-unfurl) + 0.4*finish;
	p.xy = rotate_by(p.xy, angle);
	p.yz = rotate_by(p.yz, 0.14*sin(motion*0.54) - tilt.y*0.208);
	p.xz = rotate_by(p.xz, 0.16*cos(motion*0.65) - tilt.x*0.208);
	float lift = -0.094*bell((finish - 0.156)*12.0)*smoothstep(0.0, 0.093, finish);
	lift += 0.047*bell((finish - 0.342)*13.0);
	p *= (0.18 + 0.775*unfurl) * (1.0 + 0.014*activity.w + lift);
	// Bend light around the central lens. A smooth radial lower bound keeps
	// the inside turns clear even at maximum tilt. A hard cut clips the hem.
	float r = length(p.xy);
	float gap = 0.194 - r;
	float bend = 0.5 * (gap + sqrt(gap*gap + 0.007));
	bend *= 1.0 - smoothstep(0.28, 0.51, r);
	bend += inspection * 0.18 * (1.0 - smoothstep(0.22, 0.79, r));
	p.xy *= 1.0 + bend * smoothstep(0.27, 0.72, activity.x) / max(0.09, r);
	return p;
}

// Nibs start at the inner crossings and meet on each outer lobe.
float pen_distance(float t, float lane) {
	float sector = fract(t * (form.x - form.y) / TAU);
	return 1.32 * activity.x - abs(2.0*sector - 1.0) - 0.23 * abs(lane);
}
