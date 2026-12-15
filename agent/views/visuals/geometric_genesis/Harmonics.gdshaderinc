// All geometry is expressed in units of compass radius.
uniform float radius;
uniform float stroke_scale = 1.0;
uniform float seconds;
uniform float motion;
uniform vec4 entrance; // geometry, handedness, depth, angular correction
uniform vec4 parting; // incoming gesture and time on the departing sculpture
uniform vec4 form; // positive winding, negative winding, weave, orientation
uniform vec4 sculpture; // model, component count, edition, phase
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
// surface and the sparks share the same compass.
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

// Mirrors GeometricGenesis.Sculpture.
const float QUARTZ = 0.0;
const float CUBES = 1.0;
const float ASTER = 2.0;
const float LOTUS = 3.0;
const float HELIX = 4.0;
const float ESCAPEMENT = 5.0;
const float MONARCH = 6.0;
const float TIDE = 7.0;
const float SATURN = 8.0;
const float FROST = 9.0;
const float SPOOL = 10.0;
const float NAUTILUS = 11.0;
const float ICOSAHEDRON = 12.0;
const float CRANE = 13.0;
const float CAUSEWAY = 14.0;
const float MEDUSA = 15.0;
const float CYPRESS = 16.0;
const float STAIRS = 17.0;
const float WINDOW = 18.0;
const float ORRERY = 19.0;
const float MANTA = 20.0;
const float PAGODA = 21.0;
const float FLOCK = 22.0;
const float SOLSTICE = 23.0;
const float DIAMOND = 24.0;
const float HYPERCUBE = 25.0;
const float FOLDING_FAN = 26.0;
const float GALAXY = 27.0;
const float LYRE = 28.0;
const float PINECONE = 29.0;
const float SAIL = 30.0;
const float CROWN = 31.0;
const float SIERPINSKI = 32.0;
const float PENDULUM = 33.0;
const float DRAGONFLY = 34.0;
const float FOUNTAIN = 35.0;
const float ARCADE = 36.0;
const float ENNEPER = 37.0;
const float LANTERN = 38.0;
const float BINARY = 39.0;
const float SUMMITS = 40.0;
const float DANDELION = 41.0;
const float KITE = 42.0;
const float BOOK = 43.0;
const float VESSEL = 44.0;
const float COMPASS_ROSE = 45.0;
const float KOI = 46.0;
const float IRIS = 47.0;
const float PLUME = 48.0;
const float BRIDGE = 49.0;
const float COMET = 50.0;
const float MAZE = 51.0;
const float BLOSSOM = 52.0;
const float AURORA = 53.0;
const float PHASES = 54.0;
const float DODECAHEDRON = 55.0;
const float CHIMES = 56.0;
const float SUNFLOWER = 57.0;
const float PEACOCK = 58.0;
const float MOBILE = 59.0;
const float FLAME = 60.0;
const float PINWHEEL = 61.0;
const float TUNNEL = 62.0;
const float SUPERNOVA = 63.0;

// Mirrors GeometricGenesis.Gesture.
const float SHATTER = 0.0;
const float SLIDE = 1.0;
const float CREASE = 2.0;
const float UNFURL = 3.0;
const float BRAID = 4.0;
const float TURBINE = 5.0;
const float WINGS = 6.0;
const float RIPPLE = 7.0;
const float EQUATOR = 8.0;
const float ASCEND = 9.0;
const float WHIRL = 10.0;
const float BEAM = 11.0;
uniform vec4 cue; // gesture, axis, fronts, bias

// Distance to a moving crest, and intensity along it. The surface and
// the empty parts of the compass reflect exactly the same front.
vec2 contact_at(vec2 p) {
	float travel = (activity.x-0.427)*3.55;
	vec2 q = rotate_by(p,-cue.y);
	float r = length(q);
	float a = atan(q.y,q.x+1e-6);
	float phase = cue.z*(a+entrance.y*0.35*(1.0-travel));
	float x = abs(q.x);
	float y = abs(q.y);
	float d = 0.162 + 1.09*travel;
	float light = 0.5 + 0.5*cos(phase);
	if (cue.x == SHATTER) {
		d -= r*(0.78+0.22*cos((fract(phase/TAU+0.5)-0.5)*4.79));
		light = pow(light,4.0);
	} else if (cue.x == SLIDE) {
		vec2 box = abs(rotate_by(q,0.49*(1.0-travel)));
		d -= max(box.x,box.y) + 0.031*sin(6.7*q.y);
		light = bell((box.x-box.y)*5.1);
	} else if (cue.x == CREASE) {
		float corner = abs(fract(phase/TAU)-0.5)*2.0;
		d += 0.29*corner*corner - 0.211 - r;
		light = corner;
	} else if (cue.x == UNFURL) {
		d += 0.122*cos(phase)-0.024*cos(phase*2.0)-r;
	} else if (cue.x == BRAID) {
		d += 0.13*cos(3.77*q.x+4.0*travel) - y - 0.419*x*x;
		light = 0.5 + 0.5*cos(cue.z*q.x*3.0 + 3.0*travel);
	} else if (cue.x == TURBINE) {
		float wave = phase - entrance.y*travel*TAU;
		d += 0.041*cos(wave) - r;
		light = 0.5 + 0.5*sin(wave);
	} else if (cue.x == WINGS) {
		d -= x + 0.598*q.y*q.y + 0.181*q.y;
		light = 0.5 + 0.5*cos(3.0*a + 0.46*travel);
	} else if (cue.x == RIPPLE || cue.x == ASCEND) {
		float ridge = cue.z*q.y + 4.3*travel;
		float crest = cue.x == RIPPLE ? 0.264*sin(ridge) : 0.498*q.y*q.y;
		d = (travel-0.49)*2.39-q.x-crest;
		light = 0.5 + 0.5*cos(ridge);
	} else if (cue.x == EQUATOR) {
		d -= length(vec2(0.883*q.x,1.73*q.y));
		light = 0.61+0.36*cos(2.0*a-3.18*travel);
	} else if (cue.x == WHIRL) {
		float arc = cue.z*a + 7.61*travel*entrance.y;
		d += 0.21*sin(arc)-r;
		light = 0.5+0.5*cos(arc);
	} else {
		d -= 0.745*(x+y);
		light = abs(cos(2.0*a));
	}
	return vec2(d,light);
}

// Leave a soft break in the spray above the live formula at y = 1.19.
float clear_caption(vec2 p) {
	float band = smoothstep(1.01,1.12,p.y) * (1.0-smoothstep(0.46,0.86,abs(p.x)));
	return 1.0 - 0.97*band;
}
