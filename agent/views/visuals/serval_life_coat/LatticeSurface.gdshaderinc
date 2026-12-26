uniform vec2 resolution;
uniform sampler2D wind_profile : filter_linear, repeat_enable;
uniform float flow;
uniform float wind_shift;
uniform float cycle_seconds;
uniform float energy;
uniform float elapsed;
uniform float release;
uniform vec4 forms;
uniform float opening;
uniform vec4 pointer;
uniform float pointer_strength;
uniform vec4 pulses[6];

float panel_row(float y, int panel) {
	// Preserve the side of a split seam, but round to a shared position
	// when the sheet is closed, even on a high-density display.
	const float SEAM = 0.00000001;
	return (panel % 2) == 0 ? min(y - 1.0, -SEAM) : max(y, SEAM);
}

float bell(float a) {
	return exp(-a * a);
}

float finish_path(float u) {
	// Close the travelling front on itself when the strip is tied.
	return mix(u, 0.5 - 0.5 * cos(TAU * (u - 0.22)), forms.z + forms.w);
}

float unravel(float u) {
	return release > 0.0 ? smoothstep(0.0, 0.68, release - 0.27 * finish_path(u)) : 0.0;
}

float unfurl(float u) {
	return smoothstep(0.035, 1.05, elapsed - 0.39 * u);
}

float write_on(float u) {
	return smoothstep(-0.085, 0.095, elapsed - u * 0.44);
}

vec2 spin(vec2 p, float angle) {
	return p * cos(angle) + vec2(-p.y, p.x) * sin(angle);
}

const float SHEET_LENGTH = 1.34;
const float WIND_DELAY = 2.38;
const float CONTACT_START = 0.066;

// Travel is measured once for the frame. A crest moves downstream with
// the wind, passing the same point on the other hem a little later.
vec4 wind_sample(float delay, float row) {
	float centre = 0.5 / float(textureSize(wind_profile, 0).x);
	float u = (flow + wind_shift - delay) / cycle_seconds;
	return textureLod(wind_profile, vec2(u + centre, row), 0.0);
}

vec4 wind_at(float delay) {
	return wind_sample(delay, 0.25);
}

vec4 crease_train(float x, float s, float side) {
	float bow = 0.068 * sin(4.8 * x - 1.82 * s) + 0.07 * s * s;
	float delay = WIND_DELAY * x + 0.69 * s + 0.31 * side + bow;
	return wind_sample(delay, 0.75);
}

float wind_phase(float x) {
	float t = flow + wind_shift;
	return 5.47 * x - 1.51 * t + 2.61 + 0.32 * sin(3.13 * x + 0.88 * t);
}

// Interpolating an unbounded angle would add turns every time the
// sheet divides. Rebase it while the seam is completely closed.
float plait_phase(float x) {
	float t = mod(flow, cycle_seconds) + 0.50 * wind_shift;
	return 7.22 * x - 1.62 * (t - 5.73) + 0.46 * cos(4.43 * x + 0.94 * t);
}

float wake_phase(float x) {
	float t = flow + wind_shift;
	return 9.42 * x - 2.12 * t + 0.88 * cos(4.86 * x - 0.56 * t);
}

float parting(float x, float split) {
	return split + split * (1.0 - split) * (0.58 - 1.29 * (x / SHEET_LENGTH + 0.5));
}

float sheet_turn(float x, float wind) {
	return -1.43 + 1.61 * tanh(1.45 * sin(wind * 0.69 + 0.9)) - 0.34 * sin(6.81 * x - 0.93 * (flow + wind_shift));
}

vec2 wave_centre(float x, float phase, float wake) {
	float lift = -0.130 * cos(phase) - 0.066 * sin(wake) - 0.037 * cos(3.1 * x - flow);
	return vec2(lift, 0.146 * sin(phase - 0.93) + 0.041 * sin(3.23 * x + flow));
}

vec2 plait_centre(float phase) {
	return vec2(0.058 * sin(phase - 0.64), 0.072 * sin(phase));
}

// Soft contact on the rotating plane between the ribbons. Evaluate the
// plane at the displaced position so two different runs of cloth meeting
// at the same x still turn away from the same surface.
vec3 separate_folds(vec3 p, float hand, float split) {
	float x = p.x;
	float w = wind_phase(x);
	float k = parting(x, split);
	float path = mix(sheet_turn(x, w), plait_phase(x) - 0.5 * PI, k);
	vec2 direction = hand * vec2(cos(path), sin(path));
	vec2 centre = mix(wave_centre(x, w, wake_phase(x)), plait_centre(w), k);
	vec4 gust = wind_at(WIND_DELAY * x);
	centre -= vec2(0.146 * gust.y, 0.086 * gust.w);
	float along = dot(p.yz - centre, direction);
	float delta = 0.002 - along;
	float lift = 0.5 * (delta + sqrt(delta * delta + 0.0121));
	p.yz += smoothstep(CONTACT_START, 0.44, split) * lift * direction;
	return p;
}

// Use the unsplit material row for the pitch. Opening the seam stretches
// the distance between yarns without sweeping whole ridges across them.
// Gusts steer the creases and gather slack on the trailing side of a roll.
vec3 crease_field(float v, float s, float wind, float wake, vec4 gust, vec4 train) {
	float draw = sin(wind + 2.31 * s + 0.48 * sin(wake - s));
	float arc = sin(2.63 * s - 0.73 * wind + 0.58 * sin(wake + 2.1 * s));
	float pull = 1.33 * gust.y - 0.59 * gust.w + 0.64 * train.y;
	float bunch = 0.5 + 0.5 * cos(1.42 * wind - 2.32 * s + 0.83 * sin(wake + 4.2 * s));
	float slack = 0.18 + 0.67 * bunch + 0.43 * abs(gust.w) + 0.16 * s * s;
	slack *= 1.0 - 0.35 * max(0.0, gust.x - gust.y);
	slack *= 0.56 + 0.46 * train.x + 0.61 * abs(train.y) + 0.34 * abs(train.z);
	float lengthwise = 37.4 * v + 2.68 * arc + 2.02 * draw - pull * (0.74 + 1.85 * s);
	float oblique = 25.8 * v - 2.65 * draw + 2.18 * sin(wake + 4.1 * s) + 1.57 * pull - 0.81 * train.z;
	return vec3(lengthwise, oblique, slack);
}

vec4 fabric_crease(float u, float v) {
	float x = (u - 0.5) * SHEET_LENGTH;
	float k = parting(x, forms.y);
	float s = mix(v, 2.0 * v - sign(v), k);
	vec4 gust = wind_at(WIND_DELAY * x + 0.26 * s + 0.34 * sign(v) * k);
	vec4 train = crease_train(x, s, sign(v) * k);
	vec3 line = crease_field(v, s, wind_phase(x), wake_phase(x), gust, train);
	float a = TAU * u;
	float twist = 3.7 * sin(3.0 * a - 0.81 * flow + 1.65 * v) + 1.44 * cos(4.0 * a + 3.7 * v);
	vec3 tied = vec3(37.4 * v + twist, 25.8 * v + 1.91 * sin(5.0 * a + flow), 0.43);
	// Air catches the thin border first. Its lustre follows the same
	// moving creases as the surface, even when playback is paused.
	float lifting = 0.72 * train.x + 0.23 * abs(train.y) + 0.11 * abs(train.z) + 0.29 * train.w;
	return mix(vec4(line, lifting), vec4(tied, 0.0), smoothstep(0.0, 0.68, forms.z + forms.w));
}

// Bend the unsupported last span into a circular arc. This changes
// the direction of the hem but preserves its length. The series avoids
// dividing by the turn angle as the roll opens out flat.
vec2 roll_hem(float s, float width, float k, float turn) {
	float free_span = max(0.0, abs(s) - 0.61);
	float a = turn * free_span / 0.39;
	float aa = a * a;
	vec2 arc = vec2(aa * (aa / 120.0 - 1.0 / 6.0), a * (0.5 - aa / 24.0 + aa * aa / 720.0));
	return arc * (2.0 * width * sign(s) * free_span / (1.0 + k));
}

// A pressure front moves from the leading hem to the belly, then to
// the other hem. The weaker return wave has a longer period. Both halves
// of a closed sheet must agree at v = 0, including their time delays.
vec3 ribbons(float u, float v, float split) {
	float x = (u - 0.5) * SHEET_LENGTH;
	float t = flow + wind_shift;
	float hand = sign(v);
	float k = parting(x, split);
	float s = mix(v, 2.0 * v - hand, k);
	float edge = s * s;
	float wind = wind_phase(x);
	float wake = wake_phase(x);
	float lag = 0.243 * s + 0.134 * edge + 0.21 * k * hand;
	float phase = wind + lag;
	float swell = 0.5 + 0.5 * cos(6.04 * x - 2.38 * t + lag + 1.62);
	// A concentrated updraft catches the near edge. The cloth rises
	// and drifts downstream, then sags as the air leaves it.
	vec4 gust = wind_at(WIND_DELAY * x + 0.26 * s + 0.34 * hand * k);
	// A single quadratic through both hems and the belly avoids a
	// visible change of slope at the middle of a continuous sheet.
	float bow = 0.5 * (gust.x + gust.z) - gust.y;
	float air = gust.y + s * (0.5 * (gust.z - gust.x) + s * bow);
	float catch_air = max(0.0, gust.x);
	float settle = gust.y - 0.37 * gust.w;
	vec2 sheet = wave_centre(x, phase, wake + lag);
	float turn = sheet_turn(x, wind);

	// The two ribbons pass alternately above and underneath each other.
	// Offset the turns so one is still filling when the other spills air.
	float plait = plait_phase(x);
	float path = mix(turn, plait - 0.5 * PI, k);
	float roll = -1.105 + 1.18 * cos(plait + 0.34 * hand) + 0.62 * sin(5.21 * x + hand - 1.145 * t);
	vec2 crossing = plait_centre(phase);
	crossing.x -= 0.047 * cos(wake + 0.86 * hand);
	vec2 span = vec2(0.156 + 0.022 * sin(4.73 * x + t), 0.281);
	crossing += hand * mix(vec2(0.222), span, k) * vec2(cos(path), sin(path));
	vec2 centre = mix(sheet, crossing, k);
	centre += vec2(-0.146 * air, -0.086 * gust.w) * (1.0 - 0.21 * edge);
	float width = mix(0.152, 0.193, k) * (1.0 - 0.43 * k * (1.0 - k));
	width *= 0.96 + 0.076 * sin(phase + 0.6) + 0.11 * cos(5.58 * x + 0.82 * t + hand * k);
	width *= 1.0 - 0.105 * k * hand * cos(plait);
	float angle = mix(turn, roll, k) + 0.56 * (gust.x - gust.z) + 0.08 * gust.w;
	float curl = mix(1.17 * cos(wind - 0.36), 1.04 * cos(plait + hand * 0.65), k) + 0.47 * sin(wake) + 1.14 * bow;

	// Windward pressure bows the fabric. Long loose folds trail the lift.
	vec4 train = crease_train(x, s, hand * k);
	vec3 line = crease_field(v, s, wind, wake, gust, train);
	float fold = 1.36 * sin(wind + 1.62 * s) + 0.52 * cos(4.55 * x + 1.13 * t);
	fold += (0.33 + 0.25 * swell) * sin(10.4 * x + 1.32 * s - 1.37 * t + 0.76 * sin(4.8 * s + phase));
	float rib = 12.18 * v + s * (1.49 * cos(wind) - 1.68 + 2.1 * k) + fold + 0.83 * s * sin(7.13 * x - 1.14 * t + 2.25 * s);
	float loft = (1.0 - edge) * (0.053 * sin(phase - 0.74) + 0.096 * air);
	loft += (0.45 + 0.37 * swell + 0.15 * edge) * (0.026 * sin(0.65 * rib + 0.96 * t + 0.53 * train.y) + 0.010 * cos(1.4 * rib + phase + 0.52 * train.x));
	float crest = line.x + 0.74 * sin(0.37 * line.y) + 0.61 * fold;
	float ridge = sin(crest - 0.32 * cos(crest));
	float valley = cos(line.y - 0.69 * fold);
	float gather = 0.51 + 0.49 * sin(0.37 * line.y - 0.52 * fold);
	float split_ridge = crest * 1.49 - 0.91 * sin(line.y + 1.17 * wind);
	float wrinkle = cos(split_ridge + 1.17 * cos(0.65 * crest + wake));
	loft += line.z * (0.0071 * ridge * gather + 0.0069 * valley * (1.12 - 0.68 * gather));
	loft += line.z * (0.0021 * wrinkle * gather + 0.0011 * sin(2.15 * line.y + 0.56 * fold));

	// One passing gust feeds each successive ridge. The trailing trough
	// gives up height but still turns the silk towards the light.
	float pressure = smoothstep(0.03, 0.79, train.x);
	float ridge_lift = train.y + 0.27 * train.z;
	float rake = sin(phase - 0.48 + 1.93 * s);
	float slack = 0.64 + 0.36 * cos(0.62 * rib - 1.08 * phase);
	loft += (0.016 + 0.018 * slack) * train.y + (0.009 + 0.004 * rake) * train.z;
	centre.x -= (0.011 + 0.012 * slack) * (1.0 - 0.63 * edge) * ridge_lift;

	// The unsupported hem lifts faster. Carry a diminishing flutter along
	// it during the lull, then let the following edge return more slowly.
	float ripple = 13.1 * x - 5.34 * t + 0.93 * sin(3.7 * x - 1.2 * t) + 2.41 * s;
	float flutter = edge * (0.18 + 0.22 * swell + 0.52 * pressure + 0.28 * catch_air);
	float spill_wave = sin(ripple - 0.27 + 0.27 * train.w);
	loft += flutter * (0.027 * sin(ripple - 0.97) + 0.012 * cos(1.81 * ripple - 1.2 * s));
	centre.x += flutter * ((0.060 - 0.017 * k) * spill_wave + 0.011 * sin(20.7 * x - 7.81 * t + 3.41 * s));
	float lip = edge * edge;
	float eddy = 36.1 * x - 9.12 * t + 3.21 * s + 1.36 * sin(wake - s);
	float loose = lip * (0.29 + 0.83 * pressure);
	// A passing pocket of air holds up only part of the hem. Let
	// neighbouring stretches sag as it travels on to the next fold.
	float drain = 0.5 + 0.5 * spill_wave;
	float windward = 0.5 - 0.5 * s * cos(angle);
	centre.x += (1.0 - k) * lip * windward * (0.041 + 0.042 * pressure) * drain;
	centre.x -= lip * (0.010 * ridge_lift + 0.011 * pressure);
	centre.x += loose * (0.007 * sin(eddy + 1.22) + 0.0020 * cos(1.49 * eddy - 3.4 * s));
	loft += loose * (0.007 * sin(eddy) + 0.0026 * sin(1.51 * eddy + 4.7 * s));

	float billow = forms.w > 0.0 ? smoothstep(0.52, 0.995, forms.x) : 1.0;
	angle = mix(-PI, angle, billow);
	// The outermost threads catch a little of the air spilling off
	// the crest. The belly has already begun to fall by this point.
	float spill = 0.29 + 0.72 * max(0.0, -gust.w) + 0.29 * swell + 0.51 * pressure;
	float flick = sin(1.43 * ripple - 1.08 * s + 0.55 * sin(wake));
	// The lip reacts to the fast ripple first, then rolls back more
	// slowly as the remaining air drains out of the fabric.
	float tail = train.x + 0.63 * train.w;
	float rebound = 0.65 * train.w + 0.17 * train.y + 0.034 * train.z;
	float furl = 0.46 * sin(wake + 1.73 * s) + 0.31 * cos(0.69 * ripple - s);
	furl += 0.84 * rebound + (0.245 + 0.29 * tail) * sin(1.09 * ripple - 2.35 * s);
	float bend = (0.50 * s * curl + 0.080 * lip * spill * flick) * billow;
	float chord = 1.0 - bend * bend / 6.0;
	vec2 span_yz = vec2(width * (2.0 * v - k * hand) * chord, loft * billow);
	span_yz += roll_hem(s, width, k, (1.84 - 0.19 * k) * tanh(furl) * billow);
	vec2 section = spin(span_yz, angle + bend);
	centre.x -= lip * (0.041 * tail + 0.010 * rebound);
	centre.y += lip * (0.014 * train.w - 0.004 * train.y);
	float lean = 0.018 * s * sin(angle + bend) - 0.096 * section.x * sin(wind);
	lean -= k * hand * (0.071 * cos(plait) * section.x + 0.062 * sin(plait) * section.y);
	float drift = 0.027 * sin(phase - 0.7) + 0.005 * flutter * cos(ripple) + 0.020 * settle;
	vec3 p = vec3(x + lean + billow * drift, centre * billow + section);
	if (split > CONTACT_START) {
		p = separate_folds(p, hand, split);
	}
	// Ease the sideways foreshortening at the two ends of a tight
	// turn, where even a small curl can double back on the screen.
	p.x *= 1.0 - 0.232 * p.z;
	return p;
}

// Transport a pleated cross section along a three-bight knot. A ribbon
// perpendicular to the actual 3D tangent has clearance at the crossings.
vec3 trefoil(float u, float v) {
	float t = flow * 0.84;
	float swing_phase = TAU * (flow - 9.5) / cycle_seconds;
	float a = TAU * (u - 0.5) + 0.31 * sin(2.0 * swing_phase);
	float loosen = smoothstep(0.0, 0.68, forms.w);
	float swing = 0.149 + 0.047 * loosen + 0.012 * sin(t * 1.7);
	float reach = 0.239 - 0.047 * loosen + 0.009 * cos(t * 1.6);
	vec2 loop = vec2(sin(a), cos(a));
	vec2 turn = vec2(sin(2.0 * a), -cos(2.0 * a));
	float depth = 0.203 - 0.146 * loosen;
	vec3 spine = vec3(swing * loop + reach * turn, depth * sin(3.0 * a));
	vec2 lateral = 2.0 * reach * turn - swing * loop;
	vec3 across = vec3(normalize(lateral), 0.0);
	vec3 tangent = vec3(-lateral.y, lateral.x, 3.0 * depth * cos(3.0 * a));
	vec3 along = normalize(tangent);
	vec3 outward = cross(across, along);
	float roll = 0.24 + 0.63 * sin(3.0 * a - 1.89 * t) + 0.32 * cos(a + t) + 0.19 * v;
	float fold = 0.014 * sin(5.2 * v + 3.0 * a + t) + 0.006 * sin(12.3 * v - 4.0 * a + 1.1 * t);
	fold += 0.0051 * sin(9.7 * v + 5.0 * a - 1.6 * t + 0.77 * sin(3.8 * v - 3.0 * a));
	// The waist stays under tension. The curved outer bights can
	// spread and lift, with a little more slack at the selvedges.
	float slack = 0.5 - 0.5 * cos(3.0 * a);
	float hem = sin(6.0 * a - 2.8 * t + 1.6 * v - 1.91 * wind_shift);
	float width = 0.066 + 0.045 * slack + 0.011 * cos(3.0 * a + t);
	roll += slack * (0.23 * sin(4.0 * a - 1.62 * t) + 0.17 * v * hem);
	float crease = 7.3 * v + 3.0 * a - 1.41 * t + 0.94 * sin(4.0 * a + 2.4 * v + t);
	fold += (0.41 + 0.59 * slack) * (0.011 * sin(crease) + 0.005 * sin(1.9 * v + 2.0 * crease));
	width += 0.009 * slack * hem * v;
	fold += slack * (0.010 * v * v * hem + 0.0036 * cos(13.0 * v + 6.0 * a - t));
	vec2 section = spin(vec2(width * v, fold), roll);
	// Where a bight bends back on itself, the inside yarns run a
	// shorter path. Ease the section in before that path collapses.
	vec3 curvature = vec3(-swing * loop - 4.0 * reach * turn, -9.0 * spine.z);
	vec3 offset = across * section.x + outward * section.y;
	float compression = max(0.0, dot(curvature, offset) / dot(tangent, tangent));
	vec3 p = spine + offset * inversesqrt(1.0 + 1.7 * compression * compression);
	p.yz = spin(p.yz, 0.23 * sin(1.3 * t));
	p.xz = spin(p.xz, 0.183 * cos(1.6 * t));
	p.xy = spin(p.xy, -0.58 * sin(2.6 * swing_phase - 0.71));
	return p;
}

// Let the wave extend outside a narrow chat column. Stretching it
// vertically to fill a tall window would turn the soft tips into spikes.
vec2 strip_extent(vec2 aspect) {
	float portrait = smoothstep(1.0, 1.86, aspect.y);
	return vec2(aspect.x + 0.18 * portrait, pow(aspect.y, 0.14));
}

vec2 fan_extent(vec2 aspect) {
	return vec2(0.739 * aspect.x, min(1.0, 0.87 * pow(aspect.x, 0.39)));
}

vec2 tied_extent(vec2 aspect) {
	return 0.915 * pow(aspect, vec2(0.47, 0.34));
}

vec3 blossom_tilt(vec3 p) {
	float t = flow * 0.65;
	p.yz = spin(p.yz, 0.30 * sin(t * 0.74));
	p.xz = spin(p.xz, 0.22 * cos(t * 0.52));
	return p;
}

// An unwrapped angle gives every petal a corresponding fan pleat. The
// outer edge keeps its radius while the seven tips turn and spread apart.
float flower_turn() {
	return 1.14 + 0.68 * sin(TAU * (flow - 16.5) / cycle_seconds) + 0.31 * sin(1.33 * (flow - 16.5));
}

vec3 blossom(float u, float v, float spread) {
	float a = TAU * u;
	float t = flow * 0.65;
	float relax = smoothstep(0.50, 0.77, forms.x);
	float f = spread + spread * (1.0 - spread) * (0.28 * sin(a + 1.6 * v) - 0.47 * v);
	float tier = smoothstep(-0.25, 0.33, v + 0.07 * sin(a * 7.0 + t));
	float slant = 1.22 * v + 0.15 * cos(3.0 * a + t);
	float blade = 7.0 * a + mix(slant, 0.29 * sin(2.0 * v), f);
	float petal = pow(max(0.0, 0.5 - 0.5 * cos(blade)), 0.68);
	float stagger = 0.54 * sin(3.0 * a + 0.76) - 0.33 * cos(2.0 * a + 1.4 * v);
	float unfurling = opening + opening * (1.0 - opening) * stagger;
	float breeze = sin(3.0 * a + 1.44 * (flow + wind_shift) + 1.73 * v);
	float fan = unfurling * 0.43 + 0.57;
	float r = 0.012 + petal * (0.267 + 0.149 * tier + 0.038 * v);
	r += (0.12 + 0.88 * petal) * (0.022 * sin(5.4 * v + blade + t) + 0.012 * cos(2.0 * blade - t));
	r *= mix(fan, sqrt(fan), tier) * (1.0 + 0.051 * breeze);
	float angle = a + flower_turn() + 0.43 * petal + v * 0.23 - 0.15 * sin(blade);
	angle += (1.0 - tier) * (0.31 - 0.91 * unfurling) + 0.12 * sin(3.5 * v + t);
	float z = 0.113 * sin(blade + v * 2.5) + 0.04 * sin(3.0 * a - t);
	z += petal * (0.15 - 0.21 * tier + 0.103 * (1.0 - unfurling) + 0.048 * breeze);

	// Fold the inner selvedge behind the petals and gather it around
	// the stamens. There is still silk under the raised inner loops.
	float tucked = 1.0 - smoothstep(-1.0, -0.69, v);
	float lining = 0.197 + 0.022 * cos(blade);
	r = mix(r, lining, 3.64 * tucked * (1.0 - tucked)) * (1.0 - 0.97 * tucked);
	z = mix(z, -0.056 + 0.037 * sin(blade), tucked);
	angle -= 0.65 * tucked;

	float sector = (u - 0.5) * 3.12 + 0.13 * sin(flow);
	float radius = (0.314 + 0.276 * v) * (1.0 - 0.043 * (1.0 - relax) * cos(blade) + 0.035 * sin(3.0 * sector + flow));
	float depth = radius * (0.095 * (1.0 - relax) * sin(blade) + 0.31 * cos(1.6 * sector + flow));
	float theta = mix(angle, sector + 1.5 * PI, f);
	float gather = 1.0 - 3.88 * f * (1.0 - f) * (1.0 - smoothstep(-1.0, -0.44, v));
	vec2 xy = mix(r, radius, f) * gather * vec2(cos(theta), sin(theta));
	vec3 p = vec3(xy, mix(z, depth, f) * gather);
	p = mix(blossom_tilt(p), p, f);
	p.xy = spin(p.xy + vec2(0.0, f * 0.258), 0.23 * f * sin(1.53 * flow));
	return p;
}

// As the waist turns forward, the two outer runs of the weave slide
// behind it. Each tip still carries its own edge, folds and direction.
vec3 loose_end(float x, float w, float hand) {
	float a = PI * x;
	float t = (flow + wind_shift) * 0.92;
	float angle = 2.7 * a - hand * (t - 0.55);
	float flutter = sin(4.38 * a - 2.97 * hand * t + 1.64 * w);
	float turn = 1.12 * sin(angle) + 0.41 * w + 0.39 * flutter;
	float width = 0.120 + 0.027 * cos(angle - hand);
	float fold = 0.027 * sin(4.7 * w + angle) + 0.009 * sin(12.0 * w + a - t);
	vec2 section = spin(vec2(width * w, fold), turn) * (1.0 - 0.62 * x * x);
	float reach = 0.618 * x + 0.028 * sin(2.0 * a) * sin(angle);
	float height = 0.14 * sin(2.06 * a - hand - 0.31 * sin(t)) + 0.095 * hand * x;
	height += 0.067 * sin(angle + t * 0.24) + 0.032 * flutter * x;
	return vec3(hand * reach, height + section.x, -0.539 + 0.045 * cos(angle) + 0.72 * section.y);
}

vec3 tails(float u, float v, vec2 aspect) {
	float hand = sign(v);
	float x = hand < 0.0 ? 1.0 - u : u;
	vec3 tail = loose_end(x, v * 2.0 - hand, hand);
	tail.xy *= aspect;
	if (forms.y > 0.0) {
		// Reel both halves into the knot along their own material paths.
		// Only relax the twist once the two inner ends are behind it.
		float gather = smoothstep(0.0, 0.57, forms.z);
		float source = mix(u, 0.5 + 0.5 * hand * x, gather);
		vec3 strip = ribbons(source, v, 1.0);
		strip.yz *= 1.0 - 0.43 * gather;
		strip.y *= 1.0 - 0.74 * gather * (1.0 - smoothstep(0.0, 0.52, x));
		strip.z -= 0.41 * gather;
		strip.xy *= aspect;
		float draw = smoothstep(0.19, 1.0, forms.z);
		float pull = draw + draw * (1.0 - draw) * (0.47 - 0.93 * x + 0.18 * hand);
		tail = mix(strip, tail, pull);
		tail.y += 0.28 * pull * (1.0 - pull) * sin(1.32 * PI * x + 2.1 * hand);
	}
	return tail;
}

vec3 tie_strip(float u, float v, vec2 aspect) {
	vec3 knot = trefoil(u, v);
	// Pull the nearest bight out along the diagonal of the crossing.
	// Its neighbours follow, with both ends of the seam moving together.
	float delay = 0.152 + 0.074 * sin(TAU * u + 0.41) - 0.051 * cos(2.0 * TAU * u);
	float grow = smoothstep(delay, 0.81, forms.z);
	float tighten = smoothstep(0.10, 0.88, forms.z);
	knot.y *= 0.27 + 0.73 * smoothstep(0.10, 0.56, forms.z);
	knot.xy = spin(knot.xy, -0.88 * (1.0 - tighten)) * tied_extent(aspect);
	knot *= grow * (1.0 + 0.32 * forms.y);
	knot.xy += vec2(-0.052, -0.087) * (1.0 - tighten);
	knot.z += 0.358 * (1.0 - tighten) * (1.0 - tighten);
	return knot;
}

// While the knot tucks underneath, the new petals turn out of its
// centre. The two layers meet in depth without collapsing the loops.
vec3 fold_shape(float u, float v, int layer) {
	vec2 aspect = resolution / min(resolution.x, resolution.y);
	if (layer == 1) {
		return tails(u, v, strip_extent(aspect));
	}
	if (forms.w == 0.0) {
		if (forms.z > 0.0) {
			return tie_strip(u, v, aspect);
		}
		vec3 open_strip = ribbons(u, v, forms.y);
		open_strip.xy *= strip_extent(aspect);
		return open_strip;
	}
	if (forms.z > 0.0) {
		float growth = forms.w;
		float a = TAU * u;
		float delay = growth * (1.0 - growth);
		if (layer == 0) {
			vec3 knot = trefoil(u, v);
			float tuck = growth + delay * (0.31 * sin(a - 1.05) - 0.54);
			knot.xy = spin(knot.xy, 1.14 * tuck) * tied_extent(aspect);
			knot *= 1.0 - tuck;
			knot.z -= 0.21 * growth;
			return knot;
		}
		vec3 flower = blossom(u, v, 0.0);
		float lift = growth + delay * (0.63 + 0.26 * sin(3.0 * a + 0.7 * v));
		flower.xy = spin(flower.xy, -1.25 * (1.0 - lift)) * tied_extent(aspect);
		flower *= lift;
		flower.z += 0.61 * delay - 0.17 * (1.0 - growth);
		return flower;
	}
	float draw = max(0.0, 2.0 * forms.x - 1.0);
	float close = max(0.0, 1.0 - 2.0 * forms.x);
	vec3 p = blossom(u, v, 1.0 - close * close);
	if (draw > 0.0) {
		// Align the pleats with the long edge before the next billow.
		// This keeps the outer ribs from folding back through the fan.
		float unfan = draw + draw * (1.0 - draw) * (0.11 + 0.57 * (2.0 * u - 1.0));
		vec3 loose = vec3(1.17 * (u - 0.5), -0.276 * v + 0.064 * sin(6.0 * u + flow), 0.0);
		p = mix(p, loose, smoothstep(0.0, 0.69, unfan));
		p = mix(p, ribbons(u, v, 0.0), smoothstep(0.0, 0.94, unfan));
	}
	vec2 extent = mix(tied_extent(aspect), fan_extent(aspect), 1.0 - close * close);
	p.xy *= mix(extent, strip_extent(aspect), smoothstep(0.0, 1.0, draw));
	return p;
}

// Sample one spatial wind field for all closed shapes and their threads.
// Keeping the centre tied lets the free tips move without detaching the
// stamens, and makes the shadow move with the same fabric as the camera.
vec3 carry_fold(vec3 p) {
	float tied = smoothstep(0.0, 0.68, forms.z + forms.w);
	if (tied == 0.0) {
		return p;
	}
	vec2 xy = p.xy * min(resolution.x, resolution.y) / resolution;
	float delay = WIND_DELAY * xy.x + 0.45 * xy.y - 0.52 * p.z;
	vec4 gust = wind_at(delay);
	vec4 train = wind_sample(delay + 0.16 * xy.y, 0.75);
	float loose = smoothstep(0.035, 0.414, length(xy));
	float lift = mix(gust.y, gust.x, smoothstep(0.0, 0.4, -xy.y));
	float breeze = sin(14.0 * xy.x + 3.2 * xy.y - 4.16 * (flow + wind_shift) + 3.0 * p.z);
	float ripple = (0.38 + 0.89 * train.x) * breeze;
	vec3 offset = vec3(0.053 * gust.z, -0.092 * lift, -0.074 * gust.w);
	offset += loose * vec3(0.012 * ripple, 0.021 * ripple - 0.014 * train.y - 0.017 * train.w, 0.019 * train.y + 0.007 * train.z);
	return p + tied * (0.14 + 0.86 * loose) * offset;
}

vec3 fabric(float u, float v, int layer) {
	// Gather the weft into the seam, keeping each half of a split strip intact.
	float pull = unravel(u);
	if (pull > 0.0) {
		float seam = forms.y * 0.51 * sign(v);
		v = mix(v, seam, 0.95 * pull);
	}
	vec3 p = carry_fold(fold_shape(u, v, layer));
	if (elapsed < 1.44) {
		vec2 aspect = resolution / min(resolution.x, resolution.y);
		float h = 0.112 * sin(TAU * u - 0.72) + 0.014 * v + 0.044 * sin(12.5 * u + flow);
		vec3 stroke = vec3((u - 0.5) * 1.16 * aspect.x, h, 0.05 * v);
		p = mix(stroke, p, unfurl(u));
	}
	if (pull > 0.0) {
		p.xy += pull * pull * vec2(0.29 + 0.038 * v, -0.11 + 0.045 * sin(TAU * u + 2.0 * v));
	}
	return p;
}

// The wave bends the sheet and carries a light front followed by a dark trough.
// xy measures impulse strength and the share of that light coming from errors.
vec2 project(vec3 p, out vec2 impulse) {
	float unit = min(resolution.x, resolution.y);
	vec2 extent = resolution / unit;
	// As the raised hem approaches the edge of the frame it curls back
	// into the available height instead of being cut off at the peak.
	vec2 q = p.xy * (2.25 / (2.25 - p.z));
	float height = mix(extent.y, strip_extent(extent).y, smoothstep(0.22, 1.0, forms.x + forms.y));
	float strip = smoothstep(0.29, 1.0, forms.x + forms.y);
	float rise = max(0.0, abs(q.y) / height - mix(0.283, 0.231, strip));
	q.y -= sign(q.y) * height * rise * (1.0 - inversesqrt(1.0 + mix(26.0, 18.0, strip) * rise * rise));
	q += 0.5 * extent;
	vec2 d = q - pointer.xy * extent;
	vec2 tail = (pointer.zw - pointer.xy) * extent;
	float along = clamp(dot(d, tail) / max(dot(tail, tail), 0.0001), 0.0, 1.0);
	d -= tail * along;
	float wake = pointer_strength * exp(-dot(d, d) * 58.0) * (1.0 - along * 0.67);
	q += wake * (0.45 * d + 0.44 * vec2(-d.y, d.x));
	// Evaluate all sources against one position to keep overlapping ripples
	// independent of the order of asynchronous tool callbacks.
	vec2 offset = vec2(0.0);
	impulse = vec2(wake, 0.0);
	for (int i = 0; i < 6; i++) {
		vec4 pulse = pulses[i];
		if (pulse.w != 0.0) {
			vec2 radial = q - pulse.xy * extent;
			float distance_to_source = length(radial);
			float strength = abs(pulse.w) * (1.0 - smoothstep(0.08, 1.0, pulse.z));
			float radius = 0.46 * pulse.z;
			float wave = (distance_to_source - radius) / (0.037 + radius * 0.12);
			float front = strength * bell(wave);
			offset += radial / max(0.05, distance_to_source) * (front * wave * 0.047);
			impulse.x += front;
			impulse.y += pulse.w < 0.0 ? front : 0.0;
		}
	}
	offset /= max(1.0, impulse.x);
	impulse = min(impulse, vec2(1.12, 1.0));
	return (q + offset) * unit;
}

float hem(float u, float layer) {
	float taper = smoothstep(0.005, 0.155, min(u, 1.0 - u));
	if (layer == 1.0) {
		return taper * (0.31 + 0.69 * smoothstep(0.09, 0.82, forms.y)) * (1.0 - smoothstep(0.0, 0.35, forms.x));
	}
	if (forms.z > 0.0) {
		return 1.0;
	}
	return forms.w > 0.0 ? mix(1.0, taper, smoothstep(0.50, 0.718, forms.x)) : taper;
}

// Compare the current surface patch with the relaxed sheet in material
// coordinates. A gust opens the weave as it draws a fold taut. Remove
// this correction when the cloth is deliberately gathered into a knot.
float stretch_density(float area) {
	vec2 extent = strip_extent(resolution / min(resolution.x, resolution.y));
	float rest = SHEET_LENGTH * extent.x * extent.y * mix(0.304, 0.386, forms.y);
	float tension = smoothstep(0.89, 1.95, area / rest);
	float tied = smoothstep(0.0, 0.62, forms.z + forms.w);
	return mix(1.36 - 0.65 * tension, 1.0, tied);
}

// The hem thins on both sides of an open ribbon. Share the same
// optical path between the key light and the camera.
float sheer_edge(float v, float layer) {
	float seam = layer == 1.0 ? 1.0 : smoothstep(0.08, 0.63, forms.y);
	float border = mix(1.0 - abs(v), 2.0 * min(1.0 - abs(v), abs(v)), seam);
	return 1.0 - smoothstep(0.0, 0.45, border);
}

float silk_opacity(float edge, float cosine, float weave) {
	float weight = 0.39 + 0.23 * smoothstep(0.0, 0.76, forms.z + forms.w);
	float density = weight * (1.0 - 0.79 * edge) * weave;
	return 1.0 - exp(-density / (0.15 + 0.85 * cosine));
}

// Map the same material position into the camera view and the orthographic
// key-light view. Both passes use reverse Z, with larger z towards the camera.
const float DEPTH_SCALE = 0.62;
const vec2 LIGHT_SLOPE = vec2(-0.38, -0.54);

vec4 clip_point(vec2 uv, float z) {
	vec2 ndc = uv * 2.0 - 1.0;
	return vec4(ndc, mix(CLIP_SPACE_FAR, 1.0, 0.5 + z * DEPTH_SCALE), 1.0);
}

vec3 bent_position(vec2 pos, float z) {
	vec2 xy = (pos - resolution * 0.5) / min(resolution.x, resolution.y);
	return vec3(xy * (1.0 - z / 2.25), z);
}

vec2 shadow_uv(vec3 p) {
	vec2 extent = resolution / min(resolution.x, resolution.y) + vec2(0.58);
	return 0.5 + (p.xy - LIGHT_SLOPE * p.z) / extent;
}
