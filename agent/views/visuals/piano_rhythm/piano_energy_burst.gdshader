shader_type canvas_item;
render_mode unshaded;

uniform int ribbon_count;
uniform float age;
uniform float weight;
uniform vec3 tint;
uniform bool daylight;

varying flat int shape;
varying float opacity;
varying float shine;
varying vec2 local;

float bell(float x) {
	return exp2(-x * x);
}

void vertex() {
	vec4 data = INSTANCE_CUSTOM;
	opacity = 1.0;
	shine = 0.0;
	if (INSTANCE_ID == 0) {
		// A single, fast flash anchored to the very front of the key.
		shape = 0;
		local = UV * vec2(444.0, 248.0) - vec2(222.0, 82.0);
		VERTEX = local;
	} else if (INSTANCE_ID <= ribbon_count) {
		shape = 1;
		float life = clamp(age * 1.27, 0.0, 1.0);
		float grow = 1.0 - pow(1.0 - life, 3.4);
		float t = mix(life * life, 1.0, UV.x);
		vec2 axis = vec2(sin(data.x), cos(data.x));
		vec2 normal = vec2(axis.y, -axis.x);
		float phase = data.w + 6.8 * t - 5.3 * life;
		float bow = sin(PI * t) * (data.z + 0.054 * sin(phase));
		vec2 front = (axis * t - normal * bow) * data.y * grow;
		front.y += 21.0 * t * life * life;
		local = vec2(t, UV.y * 2.0 - 1.0);
		VERTEX = front + normal * local.y * (6.5 + 2.5 * weight);
		opacity = smoothstep(0.0, 0.065, life) * (1.0 - life) * (1.0 - life);
		shine = 0.39 + 0.33 * sin(phase) + 0.26 * weight;
	} else {
		shape = 2;
		float t = clamp(age / data.z, 0.0, 1.0);
		float speed = (309.0 + 373.0 * weight) * data.y;
		float drag = exp(-3.3 * age);
		vec2 v = vec2(sin(data.x), cos(data.x)) * speed;
		vec2 point = v * (1.0 - drag) / 3.3 + vec2(0.0, 101.0 * age * age);
		vec2 axis = normalize(v * drag + vec2(0.0, 202.0 * age));
		vec2 normal = vec2(axis.y, -axis.x);
		local = UV * 2.0 - 1.0;
		float width = 2.8 + 4.1 * data.w;
		float stretch = width + 0.027 * speed * drag;
		VERTEX = point + axis * local.x * stretch + normal * local.y * width;
		opacity = (1.0 - t * t) * (1.0 - t) * (0.66 + 0.34 * cos(24.0 * age + data.x * 13.0));
		shine = data.w;
	}
}

void fragment() {
	float flash = (1.0 - smoothstep(0.0, 0.34, age));
	float strength = 0.0;
	float white = 0.0;
	if (shape == 0) {
		vec2 p = local;
		float d = length(p);
		float lens = bell(p.x / (109.0 + 61.0 * weight)) * bell(p.y / (0.94 + 0.65 * flash));
		float bloom = bell(d / (28.0 + 25.0 * weight));
		float spike = bell(p.x / 2.2) * bell(p.y / 28.0);
		float halo = bell(d / 9.5);
		float ring = length(p * vec2(0.66, 1.0)) - mix(6.0, 106.0 + weight * 33.0, 1.0 - pow(1.0 - age, 2.4));
		float ripple = (bell(ring) + 0.21 * bell(ring * 0.22)) * smoothstep(-4.0, 29.0, p.y);
		strength = flash * (0.78 * lens + 0.60 * bloom + 0.55 * spike + halo);
		strength += 0.54 * ripple * (1.0 - smoothstep(0.0, 0.57, age));
		strength *= smoothstep(0.0, 0.15, min(UV.x, 1.0 - UV.x)) * smoothstep(0.0, 0.12, UV.y);
		white = 0.81 * lens + halo + spike + 0.2 * bloom;
	} else if (shape == 1) {
		float fibre = bell(local.y * 9.7);
		float width = bell(local.y * 2.6);
		float arc = (0.32 + 0.68 * sin(PI * local.x)) * smoothstep(0.0, 0.16, min(UV.x, 1.0 - UV.x));
		strength = arc * (0.88 * fibre + 0.28 * width);
		white = shine * fibre;
	} else {
		float spark = exp2(-dot(local, local) * 21.0);
		float halo = exp2(-dot(local, local) * 5.3);
		strength = 1.3 * spark + 0.28 * halo;
		white = 0.48 + 0.53 * shine;
	}
	vec3 ink = mix(tint, vec3(1.0, 0.99, 0.92), clamp(white, 0.0, 1.0));
	if (daylight) {
		ink = mix(tint, vec3(1.0), min(0.37, white * flash));
		strength *= 1.32;
	}
	COLOR = vec4(ink, COLOR.a * min(1.0, strength * opacity));
}
