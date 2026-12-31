shader_type canvas_item;
render_mode unshaded, blend_add;

// One pixel holds two deflections and two beam currents. Negative current
// on the second channel marks the brief interval of a failed trigger.
uniform highp sampler2D history : filter_nearest, repeat_disable;
uniform ivec2 head; // Beginning of the last recorded segment.
uniform float sample_blend;
uniform vec4 frame;
uniform vec3 span; // Half sweep, baseline separation from center, deflection per volt.
uniform float aperture;
uniform float pitch;
uniform float shutter;

varying flat vec3 intensity;
varying flat float segment_length;
varying vec2 local;
varying flat float seed;

// Negative lengths identify the two profiles that are not line segments.
const float SPOT = -1.0;
const float AFTERGLOW = -2.0;

vec2 reading(int x, int row, int channel) {
	vec4 pair = texelFetch(history, ivec2(x, row), 0);
	return channel == 0 ? pair.rb : pair.ga;
}

// A faint density between the two last completed traces. Compare their
// motion over ~27 ms instead of using noisy one-sample slopes. Reject
// reversals, sharp edges and widely separated or dissimilar deflections.
float shared_charge(int x, int limit, ivec2 rows, int channel,
		vec2 center, vec2 delta, vec2 scale, out float width) {
	int radius = min(16, min(x, limit-x-1));
	int left = x-radius;
	int right = x+1+radius;
	vec2 a = vec2(reading(left,rows.x,channel).x, reading(left,rows.y,channel).x);
	vec2 b = vec2(reading(right,rows.x,channel).x, reading(right,rows.y,channel).x);
	vec2 motion = b-a;
	vec2 bend = a+b-2.0*center;
	// A ringing edge can look flat over the window. Check the actual
	// segment against that average before depositing light between traces.
	vec2 deviation = abs(delta*float(right-left) - motion);
	float gap = abs(center.x-center.y);
	float speed = max(abs(motion.x),abs(motion.y));
	// Measure spacing normal to the steeper trace, in beam widths.
	float slope = speed*scale.y / (float(right-left)*scale.x);
	width = gap*scale.y * inversesqrt(1.0 + slope*slope) / pitch;
	// Similar curvature keeps the glow continuous around a soft crest
	// where both slopes are almost zero.
	float flow = smoothstep(0.0,0.058,motion.x*motion.y + 4.0*bend.x*bend.y);
	flow *= 1.0 - smoothstep(0.075,0.66,abs(motion.x-motion.y));
	float turn = max(abs(bend.x),abs(bend.y));
	flow *= 1.0 - smoothstep(0.069,0.17,turn*(channel == 0 ? 1.0 : 0.52));
	flow *= 1.0 - smoothstep(0.050,0.17,max(deviation.x,deviation.y));
	flow *= 1.0 - smoothstep(0.41,1.03,gap);
	return flow * smoothstep(6.0,23.0,width);
}

void vertex() {
	ivec2 size = textureSize(history, 0);
	int count = size.x - 1;
	int channel = INSTANCE_ID % 2;
	int index = INSTANCE_ID / 2;
	int pass_number = index / count;
	bool spot = pass_number == size.y;
	int row = (head.y - pass_number + size.y) % size.y;
	int x = spot ? head.x : index % count;
	float compact = 1.0 - smoothstep(0.52, 0.81, pitch);
	vec2 across = UV * 2.0 - 1.0;
	local = vec2(0.0);
	seed = fract(float(x)*0.61803399);
	segment_length = 0.0;
	intensity = vec3(0.0);
	VERTEX = vec2(-1.0);
	vec2 axes = frame.zw * span.xz;
	float dx = 2.0 * axes.x / float(count);
	float baseline = (channel == 0 ? -span.y : span.y) * frame.w;
	float elapsed = (float(head.x-x) + sample_blend - 0.5) / float(count);

	// Reuse the expired fourth echo behind the beam and the unwritten
	// columns ahead of it. Both are free, even at flyback.
	int free_pass = x <= head.x ? size.y-1 : 0;
	if (pass_number == free_pass) {
		bool written = x < head.x;
		int newest = written ? head.y : (head.y+size.y-1)%size.y;
		int older = (newest+size.y-1)%size.y;
		vec2 a = reading(x,newest,channel);
		vec2 b = reading(x,older,channel);
		vec2 c = reading(x+1,newest,channel);
		vec2 d = reading(x+1,older,channel);
		// Never bridge empty samples, failures or crossings.
		float current = min(min(a.y,b.y), min(c.y,d.y));
		if (aperture > 0.44 && current > 0.0 && (a.x-b.x)*(c.x-d.x) > 0.0) {
			float width;
			vec2 center = 0.5*vec2(a.x+c.x,b.x+d.x);
			vec2 delta = vec2(c.x-a.x,d.x-b.x);
			float flow = shared_charge(x, written ? head.x : count, ivec2(newest,older), channel,
					center, delta, vec2(dx,axes.y), width);
			float age = written ? elapsed : 1.0+elapsed;
			float tail = smoothstep(0.002,0.042,age) * (1.0-smoothstep(0.16,0.98,age));
			float charge = 0.15 * min(1.15,sqrt(a.y*b.y)) * flow * tail * smoothstep(0.44,0.68,aperture);
			if (charge > 0.0) {
				vec2 ends = mix(vec2(a.x,c.x),vec2(b.x,d.x),UV.y);
				vec2 pos = vec2((float(x)+UV.x)*2.0/float(count)-1.0, -mix(ends.x,ends.y,UV.x));
				VERTEX = frame.xy + pos*axes + vec2(0.0,baseline);
				segment_length = AFTERGLOW;
				local = vec2(UV.y,width);
				intensity = charge * (channel == 0 ? vec3(0.77,0.23,0.0) : vec3(0.19,0.81,0.0));
			}
		}
	} else {
		float age = spot ? 0.0 : max(0.0, float(pass_number)+elapsed);
		// Integrate the hottest part of the sweep over the display exposure.
		// It follows the actual stored voltages, even during vertical edges.
		float fresh = 1.0 - smoothstep(0.0, 1.28*shutter, age);
		float hot = exp(-21.0*age);
		vec2 value = reading(x, row, channel);
		float dy = reading(x+1,row,channel).x - value.x;
		vec2 step_px = vec2(dx, -dy*axes.y);
		vec2 p = vec2(float(x)*2.0/float(count) - 1.0, -value.x)*axes;
		p.y += baseline;
		// A minimum pixel width keeps the beam continuous on small screens.
		// Reduce deposited energy there so closely spaced turns stay distinct.
		float charge = abs(value.y) * smoothstep(0.235, 0.40, aperture) * (1.0-0.19*compact);
		if (spot) {
			// A rapid deflection spends less time in a single spot.
			p += step_px*sample_blend;
			float dwell = inversesqrt(1.0 + dy*dy*260.0);
			charge *= (0.45+0.55*dwell) * smoothstep(0.22, 0.43, aperture);
			local = across;
			segment_length = SPOT;
			p += local * (64.0 - 13.0*compact) * pitch;
		} else {
			float len = length(step_px);
			vec2 tangent = step_px / max(0.00001, len);
			// Keep the fresh filament sharp. As the charge spreads, lower
			// the peak so older sweeps soften without gaining energy.
			float diffuse = smoothstep(0.54, 2.55, age);
			float spread = 1.0 + 1.71*diffuse;
			float width = max(0.84, pitch*(1.13 + 0.075*age + 0.38*hot + 0.23*fresh))*spread;
			// End the newest stroke exactly at the writing spot.
			float portion = pass_number == 0 && x == head.x ? sample_blend : 1.0;
			segment_length = portion*len/width;
			local = vec2(segment_length*UV.x,0.0) + 4.6*across;
			p += (tangent*local.x + vec2(-tangent.y,tangent.x)*local.y) * width;
			// Fast fluorescence followed by a longer phosphorescent tail.
			// The spot deposits less charge on steep sections of a waveform.
			float decay = (0.56*exp(-1.06*age) + 0.50*exp(-4.6*age) + 0.65*hot) / (1.0 + 1.16*diffuse);
			float dwell = 0.56 + 0.44*sqrt(tangent.x);
			charge *= (decay*dwell + (0.79-0.32*compact)*fresh) * (1.0-smoothstep(2.50,3.94,age));

			// Repeated sweeps share the same phosphor. Suppress old charge
			// only where the next sweep has actually retraced this segment.
			if (pass_number > 1 || (pass_number == 1 && x < head.x)) {
				vec2 newer = reading(x,(row+1)%size.y,channel);
				float separation = abs(newer.x-value.x)*axes.y*tangent.x/width;
				float overlap = (1.0-smoothstep(0.55,4.25,separation))*smoothstep(0.0,0.52,abs(newer.y));
				charge *= 1.0 - 0.67*overlap*step(0.0,value.y*newer.y);
			}
		}
		// The shorter-lived blue component leaves a greener afterimage.
		float cool = channel == 0 ? 0.34*exp(-1.63*age) + 0.05*hot : 0.62 + 0.38*exp(-1.46*age);
		vec3 dye = vec3(1.0-cool, cool, 0.0);
		intensity = charge * (value.y < 0.0 ? vec3(0.0, 0.0, 1.0) : dye);
		if (charge > 0.0) {
			VERTEX = frame.xy + p;
		}
	}
}

// Integrate a soft spot along a segment. The two end weights complement
// each other, so adjacent segments meet smoothly even at a very sharp peak.
float exposure(float radius) {
	return smoothstep(-radius, radius, local.x) - smoothstep(-radius, radius, local.x-segment_length);
}

void fragment() {
	float profile;
	if (segment_length == AFTERGLOW) {
		// Narrow near the new trace, wider and dimmer towards the old one.
		float v = local.x;
		vec3 edge = (vec3(v) - vec3(0.128,0.296,0.534)) * local.y;
		vec3 ridges = exp(-edge*edge*vec3(0.65,0.34,0.15));
		profile = 0.47*exp(-3.28*v) + dot(ridges,vec3(0.92,0.58,0.31));
		profile *= smoothstep(0.0,0.04,v)*(1.0-smoothstep(0.73,1.0,v));
	} else if (segment_length == SPOT) {
		float d = dot(local,local);
		float radius = sqrt(d);
		profile = 3.25*exp(-855.0*d) + 0.94*exp(-radius*10.2);
		float flare = abs(local.x)*5.1 + abs(local.y)*48.0;
		profile += 0.25*exp(-flare) + 0.102*exp(-4.25*radius);
		profile *= 1.0 - smoothstep(0.55,1.0,d);
	} else {
		float d = local.y * local.y;
		profile = exp(-1.13*d)*exposure(1.40) + 0.23*exp(-0.215*d)*exposure(3.2);
	}
	// Decorrelate adjacent segments before 8-bit additive blending.
	// Otherwise the faint, wide tail disappears an entire step at a time.
	float grain = fract(52.982*fract(dot(FRAGCOORD.xy,vec2(0.06711056,0.00583715))) + seed)-0.5;
	COLOR = vec4(intensity*profile + grain/255.0, 1.0);
}
