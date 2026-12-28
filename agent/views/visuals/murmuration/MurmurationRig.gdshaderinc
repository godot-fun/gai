// Part numbers and rest coordinates are defined by MurmurationSwiftMesh.
const int BODY = 0;
const int WING = 1;
const int REMEX = 2;
const int COVERT = 3;
const int TAIL = 4;
const int BILL = 5;
const int EYE = 6;
const int UNDER = 7;
const int CONTOUR = 8;

mat2 turn(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c, s), vec2(-s, c));
}

void wing_motion(inout vec3 p, inout vec3 n, inout vec3 axis, vec2 feather, int segment, float quill, vec4 cycle, vec4 joint) {
	float side = sign(p.y);
	p.y *= side;
	n.y *= side;
	axis.y *= side;
	float phase = cycle.x + 0.064 * side * cycle.z;
	float power = cycle.y;
	float arm = smoothstep(0.045, 0.154, p.y);
	float hand = smoothstep(0.32, 0.59, p.y);
	float lift = joint.x;
	float curl = joint.y;
	float fold = joint.z;
	float twist = joint.w;
	if (segment == REMEX || segment == COVERT || segment == UNDER) {
		// The vanes twist about their shafts and yield to the air on recovery.
		float flex = feather.x * feather.x * (segment == REMEX ? 1.0 : 0.24);
		p.z += flex * (0.010 * sin(1.31 * quill + 2.0 * phase) * power + 0.009 * feather.y * (1.0 - smoothstep(0.74, 1.0, feather.x)));
		p.z -= power * flex * 0.056 * cos(phase - 0.67);
	}
	vec3 wrist = vec3(0.11, 0.44, 0.031);
	mat2 sweep = turn(hand * fold);
	mat2 bend = turn(hand * curl);
	mat2 pitch = turn(twist * arm);
	p -= wrist;
	p.xy = sweep * p.xy;
	n.xy = sweep * n.xy;
	axis.xy = sweep * axis.xy;
	p.zx = pitch * p.zx;
	n.zx = pitch * n.zx;
	axis.zx = pitch * axis.zx;
	p.yz = bend * p.yz;
	n.yz = bend * n.yz;
	axis.yz = bend * axis.yz;
	p += wrist;
	vec2 shoulder = vec2(0.067, 0.014);
	mat2 hinge = turn(arm * lift);
	p.yz = shoulder + hinge * (p.yz - shoulder);
	n.yz = hinge * n.yz;
	axis.yz = hinge * axis.yz;
	p.y *= side;
	n.y *= side;
	axis.y *= side;
}

// In bird space, hinge the shoulder and wrist separately. The same skin
// animates a solid model up close and a living cloud over its surface.
void pose_with_axis(inout vec3 p, inout vec3 n, inout vec3 axis, vec2 uv, int segment, float quill, vec4 cycle, vec4 left, vec4 right) {
	if (segment == WING || segment == REMEX || segment == COVERT || segment == UNDER) {
		wing_motion(p, n, axis, uv, segment, quill, cycle, p.y < 0.0 ? left : right);
	} else if (segment == TAIL) {
		float fan = 0.78 + 0.39 * abs(cycle.z) + 0.12 * sin(cycle.x - 0.92) * cycle.y;
		p.y *= mix(1.0, fan, uv.x);
		float weight = smoothstep(0.0, 0.84, uv.x);
		mat2 rudder = turn(-0.19 * cycle.z * weight);
		mat2 trim = turn((0.061 + 0.12 * cycle.y * sin(cycle.x - 1.3)) * weight);
		p.x += 0.247;
		p.xy = rudder * p.xy;
		n.xy = rudder * n.xy;
		axis.xy = rudder * axis.xy;
		p.zx = trim * p.zx;
		n.zx = trim * n.zx;
		axis.zx = trim * axis.zx;
		p.x -= 0.247;
	} else {
		// Look into the turn while the body is still banking.
		float head = smoothstep(0.126, 0.204, p.x);
		mat2 glance = turn((0.24 * cycle.z + 0.06 * sin(cycle.w * 3.0)) * head);
		p.x -= 0.142;
		p.xy = glance * p.xy;
		n.xy = glance * n.xy;
		axis.xy = glance * axis.xy;
		p.x += 0.142;
	}
}

void pose_swift(inout vec3 p, inout vec3 n, vec2 uv, int segment, float quill, vec4 cycle, vec4 left, vec4 right) {
	vec3 axis = vec3(0.0);
	pose_with_axis(p, n, axis, uv, segment, quill, cycle, left, right);
}
