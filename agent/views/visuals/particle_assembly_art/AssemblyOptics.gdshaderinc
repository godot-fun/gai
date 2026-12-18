// X identifies the piece in AssemblyProjection.Piece. Y is the fractional
// camera station. The fourth texture component is a packed optical weight.
uniform vec3 source_view;
uniform vec3 target_view;
const int ANSWER = 0;
const int COSMOS = 1;
const int PAPER = 2;
const int SONG = 3;
const int VOYAGE = 4;
const int INK = 5;
const int WISH = 6;

vec2 read_ink(int value) {
	return vec2(float(value & 127) / 64.0, float((value >> 7) & 1));
}

// A single rigid rotation is shared by the driver and all the finer points.
// The optional upper layers are tiny fixed clusters in object space.
vec3 optical_sample(sampler2D points, int id, int layer, mat3 rotation, vec3 seed,
		vec3 view, inout vec4 driver, out float gilding) {
	vec4 p = texelFetch(points, ivec2(id, layer % 4), 0);
	int channels = int(p.w);
	vec2 ink = mix(read_ink(channels), read_ink(channels >> 8), smoothstep(0.0, 1.0, view.y));
	ink = mix(ink, read_ink(channels >> 16), smoothstep(1.0, 2.0, view.y));
	if (int(view.x) == ANSWER) {
		// The very same amber point becomes the collar of the key.
		float band = 1.0 - smoothstep(0.085, 0.18, abs(p.x + 0.018));
		ink.x *= 1.0 + view.y * band * mix(-0.63, 1.38, ink.y);
	}
	driver.w = ink.x;
	gilding = ink.y;
	if (layer >= 4) {
		p.xyz += (seed - 0.5) * (0.015 + 0.082 * seed.z * seed.z);
	} else {
		// A sparse fringe of flecks sits just off the polished edges.
		p.xyz += (seed.yzx - 0.5) * (0.007 + 0.23 * pow(seed.x, 17.0));
	}
	return rotation * (p.xyz - driver.xyz);
}

float glint(float d) {
	return exp(-d*d);
}

// A short, local light cue during each hold. Time is independent of the
// model stream rate. All highlights travel over the same rigid material.
float reading_light(vec3 view, vec2 p, float accent) {
	float t = view.z;
	if (t <= 0.0 || t >= 1.0) {
		return 0.0;
	}
	int piece = int(view.x);
	float envelope = smoothstep(0.0, 0.11, t) * (1.0 - smoothstep(0.86, 1.0, t));
	float sweep = 2.0*t - 1.0;
	float light = 0.0;
	bool front = view.y < 0.5;
	if (piece == ANSWER) {
		// The amber dot lights the shaft and each tooth in turn.
		float along = dot(p, vec2(0.81, -0.58));
		light = front ? accent * glint(5.0*(t-0.6)) : glint(12.0*(along + 0.21 - t));
	} else if (piece == COSMOS) {
		vec2 axis = vec2(cos(TAU*t), sin(TAU*t));
		float eye = pow(max(0.0, dot(axis, normalize(p + vec2(0.0001)))), 7.0);
		light = accent * (front ? eye : glint(4.8*(p.x - 1.26*sweep)));
	} else if (piece == PAPER) {
		light = front ? glint(5.0*(abs(p.x) - t)) : glint(6.5*(p.x + p.y*0.33 - 1.3*sweep));
	} else if (piece == SONG) {
		float beat = p.x < 0.0 ? 0.24 : 0.65;
		light = front ? glint(6.0*(p.y-sweep)) : accent * glint(8.0*(t-beat));
	} else if (piece == VOYAGE) {
		float reflection = sin(9.0*p.x - 12.0*t) * 0.085;
		light = front ? accent * glint(4.0*(t-0.43)) : glint(6.1*(p.y + sweep + reflection));
	} else if (piece == INK) {
		light = glint(7.3*(p.y - 0.41*p.x + 1.32*sweep));
	} else if (piece == WISH) {
		if (front) {
			float beat = t - 0.14 * length(p);
			light = glint(13.0*(beat-0.2)) + glint(10.0*(beat-0.48));
		} else if (view.y < 1.5) {
			light = glint(5.4*(length(p) - 1.24*t));
		} else {
			vec2 tracer = vec2(0.95*sin(TAU*t), 0.41*sin(2.0*TAU*t));
			light = 1.6 * glint(3.5*length(p-tracer));
		}
	}
	return envelope * light;
}

vec3 optical_color(vec3 view, vec3 pos, float accent, vec3 pigment_color, float spark) {
	int piece = int(view.x);
	float v = clamp(0.5 + 0.43 * pos.y - 0.19 * pos.x + 0.12 * pos.z, 0.0, 1.0);
	vec3 low = vec3(0.06, 0.88, 0.88);
	vec3 high = vec3(0.19, 0.29, 1.0);
	vec3 gold = vec3(1.0, 0.48, 0.068);
	if (piece == COSMOS) {
		low = vec3(0.31, 0.15, 1.0);
		high = vec3(0.10, 0.88, 1.0);
		gold = vec3(1.0, 0.57, 0.16);
	} else if (piece == PAPER) {
		low = vec3(0.87, 0.16, 0.41);
		high = vec3(1.0, 0.72, 0.46);
		gold = vec3(1.0, 0.85, 0.19);
	} else if (piece == SONG) {
		low = vec3(0.20, 0.39, 1.0);
		high = vec3(0.91, 0.19, 0.96);
		gold = vec3(1.0, 0.42, 0.17);
	} else if (piece == VOYAGE) {
		low = vec3(0.065, 0.30, 0.94);
		high = vec3(0.41, 0.94, 1.0);
	} else if (piece == INK) {
		low = vec3(0.02, 0.56, 0.54);
		high = vec3(0.53, 1.0, 0.64);
		gold = vec3(1.0, 0.13, 0.05);
	} else if (piece == WISH) {
		float sun = smoothstep(0.12, 0.9, view.y);
		float loop = smoothstep(1.1, 1.91, view.y);
		low = mix(mix(vec3(0.89, 0.02, 0.27), vec3(1.0, 0.27, 0.025), sun), vec3(0.30, 0.14, 1.0), loop);
		high = mix(mix(vec3(1.0, 0.34, 0.65), vec3(1.0, 0.82, 0.18), sun), vec3(0.12, 0.96, 0.96), loop);
		gold = mix(mix(vec3(1.0, 0.70, 0.58), vec3(1.0, 0.84, 0.28), sun), vec3(0.45, 0.78, 1.0), loop);
	}
	vec3 body = mix(mix(low, high, v), pigment_color, 0.12);
	vec3 rgb = mix(body, gold, accent);
	if (!dark) {
		return rgb * (0.42 + 0.10 * v);
	}
	return mix(rgb, vec3(1.0, 0.91, 0.77), 0.15 * spark);
}
