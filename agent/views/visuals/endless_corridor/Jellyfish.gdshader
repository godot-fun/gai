shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

#include "Light.gdshaderinc"
#include "Ocean.gdshaderinc"

varying flat float part;
varying flat vec3 pigment;
varying flat float phase;
varying flat float brightness;
varying vec3 view_pos;
varying vec3 membrane;

// A quick downward push, then the dome fills again. The edges of the
// umbrella and the trailing arms follow the centre with a phase lag.
float pump(float t) {
	return 0.5 + 0.5 * sin(t + 0.35 * cos(t));
}

void vertex() {
	float id = float(INSTANCE_ID);
	float seed = fract(0.5723 * id + 0.099);
	float tint = fract(id * 0.415 + 0.014);
	vec3 peach = vec3(1.0, 0.36, 0.15);
	pigment = tint < 0.37 ? peach : (tint < 0.67 ? vec3(0.69, 0.25, 1.0) : vec3(0.05, 0.91, 0.96));
	float t = dive_time;
	phase = t * (2.17 + 0.73 * seed) + id * 4.85;
	float v = UV.y;
	float a = VERTEX.y;
	float jitter = VERTEX.z;
	part = VERTEX.x;
	vec3 pos = vec3(0.0);
	float pull = pump(phase - 1.47);
	float radius = 1.06 - 0.24 * pull;
	float skirt = -0.21 + 0.13 * pull;
	float stretch = 0.66 + 0.22 * pump(phase);
	float screen_width = 0.0;
	membrane = vec3(0.0, 1.0, 0.0);
	if (part < 0.5) {
		a = TAU * UV.x;
		float angle = v * (1.86 + 0.30 * pull);
		float scallop = (0.024 + 0.033 * pull) * cos(16.0 * a + 0.44 * sin(phase)) * pow(v, 4.0);
		float r = (radius + scallop) * sin(angle);
		float y = mix(stretch * cos(angle), skirt - scallop, smoothstep(0.74, 1.0, v));
		pos = vec3(r * cos(a), y, r * sin(a));
		membrane = vec3(sin(angle) * cos(a), 1.28 * cos(angle), sin(angle) * sin(a));
	} else if (part < 2.5) {
		bool oral = part < 1.5;
		float l = v * (oral ? 1.73 + 1.13 * jitter : 2.35 + 3.09 * jitter);
		float wave = phase - l * 2.3;
		float lag = pump(wave - 1.47);
		float root = oral ? 0.22 : (1.06 - 0.24 * lag) * sin(1.86 + 0.30 * lag) * 0.91;
		float column = root * (1.0 - 0.35 * sin(v * PI));
		float twist = a + 0.24 * l + 0.49 * v * sin(wave + a);
		float curl = sin(2.5 * l + 3.19 * a - t * 2.1);
		column += (0.074 * sin(3.4 * l - t * 2.6 + a) + 0.12 * curl) * smoothstep(0.0, 0.50, l);
		vec2 radial = vec2(cos(twist), sin(twist));
		pos.xz = column * radial;
		pos.y = (oral ? 0.32 : skirt) - l + (0.13 * sin(wave) - 0.12) * v;
		pos.xz += v * vec2(0.62 * sin(phase * 0.5 - 1.32 * l) - 0.47, 0.27 * cos(wave + t));
		pos.x += 0.162 * sin(1.1 * a + wave + 0.56 * l) * smoothstep(0.0, 0.79, l);
		if (oral) {
			float roll = 7.6 * l - t * 2.87 + a;
			float width = (0.161 + 0.048 * curl) * (1.0 - v * v);
			float pleat = width * (2.0 * UV.x - 1.0);
			pos.xz += vec2(cos(roll), sin(roll)) * pleat;
			pos.y += sin(19.0 * l + a - t * 4.0) * pleat * 0.56;
		} else {
			screen_width = (UV.x - 0.5) * (0.029 + 0.023 * jitter) * (1.0 - 0.55 * v);
		}
	}
	float bank = 0.23 * sin(t * 0.85 + 8.8 * id) + 0.23 * cos(id * 3.0);
	mat2 rot = mat2(vec2(cos(bank), sin(bank)), vec2(-sin(bank), cos(bank)));
	pos.xy = rot * pos.xy;
	membrane.xy = rot * membrane.xy;
	membrane = mat3(VIEW_MATRIX) * membrane;
	vec3 drift = vec3(0.49 * sin(t * 0.61 + id), (0.24 + 0.08 * seed) * (t - 5.2) - 0.117 * cos(phase), 0.31 * cos(t * 0.8 + id));
	view_pos = (MODELVIEW_MATRIX * vec4(pos + drift, 1.0)).xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	view_pos.x += screen_width * size;
	if (part > 2.5) {
		view_pos.xy += (UV - 0.5) * 5.4 * size;
	}
	POSITION = PROJECTION_MATRIX * vec4(view_pos, 1.0);
	brightness = exp(-max(0.0, length(MODELVIEW_MATRIX[3].xyz) - 7.0) * 0.067) * (0.79 + 0.40 * pump(phase));
}

void fragment() {
	float v = UV.y;
	float u = UV.x;
	vec3 pearl = mix(pigment, vec3(1.0, 0.91, 0.72), 0.72);
	vec3 glow;
	if (part < 0.5) {
		float ray = 1.0 - abs(dot(normalize(view_pos), normalize(membrane)));
		float edge = pow(clamp(ray, 0.0, 1.0), 2.7);
		float ribs = pow(abs(cos(PI * 16.0 * u + 0.08 * sin(6.0 * v))), 32.0);
		float flower = exp(-abs(0.29 + 0.13 * sin(TAU * 4.0 * u + phase * 0.22) - v) * 42.0);
		float frill = exp(-abs(v - 0.90 + 0.047 * cos(16.0 * TAU * u)) * 71.0);
		float beads = pow(abs(cos(PI * 32.0 * u)), 6.0) * exp(-abs(v - 0.78) * 66.0);
		float rim = smoothstep(0.92, 0.994, v);
		float shine = pow(0.5 + 0.5 * cos(phase - v * 5.3), 4.0);
		glow = pigment * (0.115 + 0.16 * shine + 0.42 * edge + 0.23 * ribs * v + 0.13 * flower);
		glow += pearl * (0.22 * edge + 0.36 * rim + 0.48 * beads + 0.14 * frill + 0.14 * flower);
	} else if (part < 1.5) {
		float fibre = 0.5 + 0.5 * cos(27.0 * u + 22.0 * v + phase);
		float thread = pow(0.5 + 0.5 * cos(TAU * u), 5.0);
		glow = (pigment * (0.147 + 0.15 * fibre) + pearl * thread * 0.16) * (1.0 - v * v);
	} else if (part < 2.5) {
		float flecks = pow(0.5 + 0.5 * sin(v * 34.0 - phase * 2.5), 14.0);
		glow = (0.37 * pigment + (0.077 + 0.53 * flecks) * pearl) * (1.0 - v * v);
		glow *= 1.0 - 0.86 * abs(2.0 * u - 1.0);
	} else {
		float r = length(UV - 0.5);
		glow = pigment * exp(-r * r * 24.0) * 0.22;
	}
	ALBEDO = glow;
	ALPHA = min(1.0, brightness * (day ? 0.91 : 1.0));
}
