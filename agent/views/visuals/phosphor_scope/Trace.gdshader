shader_type canvas_item;
render_mode unshaded, blend_add;

// Add three independent phosphor exposures into the tube. Palette conversion
// happens after diffusion so the same curves can deposit ink on light paper.
uniform vec2 resolution;
uniform vec2 drive;
uniform vec2 bias;
uniform float sweep;
uniform float aperture;
uniform float form;
uniform float resonance;
uniform float lock_angle;
uniform vec2 pulses;
uniform vec4 frame;
uniform float overtone;
varying vec3 emission;
varying flat float kind;
varying vec2 pixel;

float hash(float n) {
	return fract(52.982 * fract(n * 0.06711056));
}

vec2 radial(float a) {
	return vec2(cos(a), sin(a));
}

vec2 turn(vec2 p, float a) {
	vec2 d = radial(a);
	return vec2(dot(p, vec2(d.x, -d.y)), dot(p, d.yx));
}

// The delay varies both the phase difference of the two deflectors and
// their settling amplitude. Folds in the sheet concentrate the light.
vec3 locus(float a, float age) {
	float t = sweep - age * 1.37;
	float phase = 0.48*sin(0.73*t) + 0.12*cos(0.91*t) - 1.32*age;
	float twist = 0.37*sin(0.62*t) + 0.82*age;
	vec2 fundamental = radial(a - 0.5*PI + 0.36*twist);
	vec2 second = -radial(-2.0*a - phase);
	vec2 third = radial(3.0*a + 0.74*t + twist);
	vec3 bow = vec3(0.91*fundamental.x - 0.086*sin(3.0*a + 1.22*twist),
		0.79*second.y + 0.11*third.y + 0.074*sin(4.0*a - 0.87*t),
		0.78*cos(a + twist));
	// Shared harmonics stay in phase through a change of frequency ratio.
	vec3 knot = vec3(0.39*radial(a - 0.5*PI + 0.76*t + twist) + 0.60*second,
		0.82*sin(a*3.0 - 0.36*t));
	float rotor = 1.13*t + 0.92*age + lock_angle;
	vec2 petals = mix(radial(3.0*a + rotor), radial(5.0*a + rotor), overtone);
	vec3 star = vec3(0.548*second + 0.448*petals, 0.84*dot(second, vec2(-petals.y, petals.x)));
	vec3 p = mix(mix(bow, knot, form), star, resonance);
	float tilt = 0.17*sin(0.82*t + 0.6) + bias.y;
	p.yz = turn(p.yz, tilt + 0.31*age);
	p.xz = turn(p.xz, 0.15*cos(0.56*t) + bias.x);
	p.xy = turn(p.xy, 0.097*sin(t*0.74) - 0.28*age);
	p.xy *= (1.0 - 0.24*age) * (1.0 + 0.114*p.z);
	p.xy *= mix(vec2(1.08 - form*0.04, 0.96), vec2(0.92, 1.05), resonance);
	return p;
}

// Time-domain traces return to zero at the left and right edges.
vec3 signal_at(float u, float age, float channel) {
	float side = mix(-1.0, 1.0, channel);
	float x = (u - 0.5) * side;
	float t = sweep - age*0.39;
	float phase = 79.0*x - 4.0*t;
	float rise = sin(31.0*x - 1.31*t + 1.3*side);
	float gain = mix(drive.x, drive.y, channel);
	float wave = sin(phase) + 0.43*sin(2.0*phase + 2.7*t) + 0.16*sin(4.0*phase + 0.4*t);
	float weight = (0.13 + 0.87*rise*rise) * smoothstep(0.08, 0.32, x) * (1.0 - smoothstep(0.39, 0.52, x));
	float y = (0.070 + 0.097*gain) * weight * wave + 0.007*sin(47.0*x - 3.0*t);
	return vec3(u - 0.5, y * side, weight);
}

void vertex() {
	kind = INSTANCE_CUSTOM.x;
	float id = float(INSTANCE_ID);
	float age = INSTANCE_CUSTOM.y;
	float span = frame.z;
	float pitch = max(0.8, span / 460.0);
	vec2 origin = frame.xy;
	float open = smoothstep(0.16, 1.0, aperture);
	float reach = smoothstep(0.01, 0.34, aperture);
	vec2 axes = frame.zw * vec2(reach, open);
	vec2 pos;
	vec2 tangent;
	float width = 1.0;
	pixel = 2.0 * UV - 1.0;
	if (kind < 0.5 || kind > 1.5) {
		bool spark = kind > 1.5;
		float seed = hash(id + 71.3);
		float u = UV.x;
		float head = 1.19*sweep/TAU;
		if (spark) {
			age = hash(1.715*id + 0.043);
			u = hash(id * 2.631) + (sweep/TAU) * (seed < 0.5 ? 0.13 : 0.31);
			if (id < 2.0) {
				u = head + id*0.5;
				age = 0.0;
			}
		}
		float a = TAU*u;
		vec3 p = locus(a, age);
		pos = p.xy * axes;
		float front = smoothstep(-0.85, 0.91, p.z);
		float green = clamp(0.49 + 0.50*sin(a*2.0 + 0.63*sweep - 2.7*age) + 0.36*p.z - 0.21*age, 0.0, 1.0);
		vec3 dye = vec3(0.0, green, 1.0 - green);
		vec2 dist = abs(length(pos)/span - pulses*1.91);
		float contact = 1.0 - smoothstep(0.0, 0.26, min(dist.x, dist.y));
		float gold = resonance * smoothstep(-0.79, 0.65, cos(a*5.0 - 0.86*sweep)) + contact;
		dye = mix(dye, vec3(1.0, 0.0, 0.0), min(1.0, gold));
		float tail = fract((head - u)*2.0);
		float charge = exp(-6.0*tail);
		if (!spark) {
			tangent = (locus(a + 0.002, age).xy - p.xy) * axes;
			float persistence = exp(-age*2.29);
			float sheen = 0.5 + 0.5*cos(4.0*a + age*9.0 - 2.27*sweep);
			float light = (0.145 + 0.16*front) * persistence * (0.74 + pow(sheen, 5.0));
			light *= 0.79 + 0.73*pow(0.5 + 0.5*cos(id*1.47), 3.0);
			if (id == 0.0) {
				light = 0.36 + 0.17*front + 0.47*charge;
				width = 1.47;
			}
			light *= 0.87 + charge*1.23 + 0.71*contact;
			emission = dye * light * smoothstep(0.08, 0.42, open);
		} else {
			float r = hash(id * 4.05 + 16.2);
			float life = fract(1.57*sweep/TAU + seed);
			float radius = (0.017 + 0.34*r*r) * life * span;
			pos += radial(138.1*seed + 2.71*sweep) * radius;
			float weight = hash(1.37 * id);
			width = 1.0 + weight*weight*1.68;
			emission = dye * (0.165 + 0.77*weight*weight) * sin(PI*life) * (1.0 - age*0.78);
			// A small fraction of the electrons break free at the advancing
			// trigger front. Stretch their quads along the direction of travel.
			if (id >= 2.0 && seed > 0.74) {
				float flight = max(0.0, pulses.x - 0.32*r);
				float burst = smoothstep(0.0, 0.07, flight) * (1.0 - smoothstep(0.16, 0.52, flight));
				vec2 axis = radial(a + 1.21*sweep);
				vec2 flight_axis = vec2(-axis.y, axis.x);
				float speed = 0.59 + weight*1.18;
				vec2 streak = axis*pixel.x*flight*speed*span*0.15 + flight_axis*pixel.y*width*pitch;
				pos = axis * span * (0.23 + 0.49*r + speed*flight) + streak*burst;
				emission = vec3(1.0, 0.19*seed, 0.02) * burst*(0.17 + 0.51*weight);
				width = 0.0;
			}
			if (id < 2.0) {
				pos = p.xy * axes;
				emission = 1.32*dye + 0.115;
				width = 64.0;
				kind = 3.0;
			}
			emission *= open;
			pos += pixel * pitch * width;
		}
	} else {
		float channel = mod(id, 2.0);
		age = floor(id*0.5)/6.0;
		vec3 p = signal_at(UV.x, age, channel);
		vec2 size = vec2(resolution.x, span*open);
		pos = p.xy * size;
		tangent = (signal_at(UV.x + 0.0004, age, channel).xy - p.xy) * size;
		float side = p.x * mix(-1.0, 1.0, channel);
		float gain = smoothstep(-0.28, 0.21, side) * (0.16 + 0.72*smoothstep(0.17, 0.36, side));
		gain *= 1.0 - smoothstep(0.43, 0.50, side);
		vec2 dist = abs(side - 0.63*pulses);
		float trigger = 1.0 - smoothstep(0.0, 0.1, min(dist.x, dist.y));
		emission = mix(vec3(0.0, 1.0-channel, channel), vec3(1.0,0.0,0.0), trigger);
		emission *= (0.47 + p.z + trigger) * gain * exp(-age*2.6) * open;
	}
	if (kind < 1.5) {
		vec2 n = vec2(-tangent.y, tangent.x) / max(0.00001, length(tangent));
		pos += n * pixel.y * 1.8 * width * pitch;
	}
	VERTEX = origin + pos;
}

void fragment() {
	float falloff = pixel.y * pixel.y;
	if (kind > 1.5) {
		falloff += pixel.x * pixel.x;
	}
	float profile = exp2(-6.6 * falloff);
	if (kind > 2.5) {
		vec2 p = abs(pixel);
		float d = length(p);
		profile = 1.95*exp(-650.0*d*d) + 0.44*exp(-d*9.5);
		profile += 0.83*exp(-p.y*72.0 - p.x*4.8) + 0.33*exp(-p.x*86.0 - p.y*10.3);
	}
	COLOR = vec4(emission * profile, 1.0);
}
