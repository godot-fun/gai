shader_type canvas_item;
render_mode unshaded, blend_add;

// One pixel holds two deflections and two beam currents. Negative current
// on the second channel marks the brief interval of a failed trigger.
uniform highp sampler2D history : filter_nearest, repeat_disable;
uniform ivec2 head;
uniform vec4 frame;
uniform float aperture;

varying flat vec3 intensity;
varying flat float segment_length;
varying vec2 local;

vec2 reading(int x, int row, int channel) {
	vec4 pair = texelFetch(history, ivec2(x, row), 0);
	return channel == 0 ? pair.rb : pair.ga;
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
	float pitch = clamp(frame.w / 345.0, 0.76, 2.0);
	vec2 across = UV * 2.0 - 1.0;
	local = vec2(0.0);
	segment_length = 0.0;
	intensity = vec3(0.0);
	VERTEX = vec2(-1.0);
	// Unwritten columns on this sweep still hold the oldest recording.
	if (spot || pass_number > 0 || x < head.x) {
		float age = spot ? 0.0 : float(pass_number) + float(head.x - x) / float(count);
		vec2 axes = frame.zw * smoothstep(vec2(0.055, 0.24), vec2(0.44, 0.97), vec2(aperture));
		float baseline = channel == 0 ? -0.41667 : 0.41667;
		vec2 value = reading(x, row, channel);
		vec2 p = vec2(float(x)*2.0/float(count) - 1.0, baseline - 0.39*value.x)*axes;
		float charge = abs(value.y) * smoothstep(0.18, 0.39, aperture);
		if (spot) {
			charge *= smoothstep(0.22, 0.43, aperture);
			local = across;
			segment_length = -1.0;
			p += local * 46.0 * pitch;
		} else {
			float next = reading(x+1, row, channel).x;
			vec2 step_px = vec2(2.0/float(count), -0.39*(next-value.x))*axes;
			float len = length(step_px);
			vec2 tangent = step_px / max(0.00001, len);
			float width = pitch * (1.0 + 0.16*age);
			segment_length = len / width;
			local = vec2(segment_length*UV.x,0.0) + 4.6*across;
			p += (tangent*local.x + vec2(-tangent.y,tangent.x)*local.y) * width;
			// Fast fluorescence followed by a longer phosphorescent tail.
			// The spot deposits less charge on steep sections of a waveform.
			float decay = 0.66*exp(-1.15*age) + 0.43*exp(-5.0*age) + 1.15*exp(-46.0*age);
			charge *= decay * (0.63 + 0.37*tangent.x) * (1.0 - smoothstep(3.2, 4.0, age));
		}
		// The shorter-lived blue component leaves a greener afterimage.
		float cool = channel == 0 ? 0.43*exp(-2.6*age) : 0.58 + 0.42*exp(-1.54*age);
		vec3 dye = vec3(1.0-cool, cool, 0.0);
		intensity = charge * (value.y < 0.0 ? vec3(0.0, 0.0, 1.0) : dye);
		VERTEX = frame.xy + p;
	}
}

// Integrate a soft spot along a segment. The two end weights complement
// each other, so adjacent segments meet smoothly even at a very sharp peak.
float exposure(float radius) {
	return smoothstep(-radius, radius, local.x) - smoothstep(-radius, radius, local.x-segment_length);
}

void fragment() {
	float profile;
	if (segment_length < 0.0) {
		float d = dot(local,local);
		profile = 2.9*exp(-393.0*d) + 0.62*exp(-sqrt(d)*8.25);
	} else {
		float d = local.y * local.y;
		profile = exp(-0.94*d)*exposure(1.48) + 0.17*exp(-0.20*d)*exposure(3.4);
	}
	COLOR = vec4(intensity * profile, 1.0);
}
