shader_type canvas_item;
render_mode unshaded;

// The original glyph mesh draws into a transparent, bounded mask. Red holds
// ridges and glyphs, green the depth of a coil, blue the dragon's eye.
uniform sampler2D glyph_atlas : filter_linear_mipmap, repeat_disable;
uniform vec4 spine[81];
uniform float winding;
uniform vec4 pose; // facing, tilt, seconds since the strike, azimuth of the skull
varying flat vec2 tile;
varying flat vec3 marks;
varying flat float weight;

vec2 rotate_point(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

void vertex() {
	vec2 q = INSTANCE_CUSTOM.xy;
	float joint = floor(INSTANCE_CUSTOM.w / 10.0);
	float tone = floor(INSTANCE_CUSTOM.w) - joint * 10.0;
	float brightness = fract(INSTANCE_CUSTOM.w);
	float facing = pose.x;
	float age = pose.z;
	float angle = pose.y;
	vec2 at = spine[0].xy;
	float unit = length(spine[0].zw);
	vec2 size = vec2(INSTANCE_CUSTOM.z * unit);
	float depth = 1.0;
	float ridge = (tone == 2.0 || tone == 3.0) ? 0.86 : 0.19;
	weight = 1.0;
	if (joint == 0.0) {
		float t = clamp(q.x * 80.0, 0.0, 79.999);
		int i = int(t);
		vec4 bone = mix(spine[i], spine[i + 1], fract(t));
		unit = length(bone.zw);
		at = bone.xy + q.y * bone.zw;
		angle = atan(-bone.z, bone.w);
		float span = distance(spine[i].xy, spine[i + 1].xy);
		size = vec2(max(INSTANCE_CUSTOM.z * unit, span * 0.58), INSTANCE_CUSTOM.z * unit);
		depth = 0.60 + 0.32 * cos(pose.w + q.x * winding);
		ridge *= 1.0 - 0.54 * smoothstep(-25.0, 28.0, q.y);
		weight = 1.0 - smoothstep(0.78, 1.0, q.x);
	} else if (joint == 4.0 || joint == 6.0) {
		int index = joint == 4.0 ? 10 : 7;
		vec4 bone = spine[index];
		angle = facing * (-0.20 + 0.16 * sin(2.4 * age) + (joint == 6.0 ? 0.33 : -0.12));
		q.x *= facing;
		at = bone.xy + rotate_point(q, angle) * length(bone.zw) * 0.86;
		depth = joint == 4.0 ? 0.73 : 0.36;
	} else if (joint == 1.0 || joint == 2.0 || joint == 3.0 || joint == 9.0) {
		if (joint == 2.0) {
			q.y += max(q.x, 0.0) * 0.13 * sin(q.x * 0.05 - 5.2 * age + q.y * 0.02);
			depth = 0.77;
		}
		if (joint == 3.0) {
			q.y += 14.0 * cos(q.x * 0.02 + 4.5 * age);
			q.x += 13.0 * sin(q.y * 0.03 - 3.6 * age);
			ridge = 1.0;
		}
		if (joint == 9.0) { q = rotate_point(q, 0.09 - 0.21 * sin(age * 3.2)); }
		q.x *= facing;
		at += rotate_point(q, angle) * unit;
	} else {
		// The cloud has no pearl or extra tail, feet or drifting cloud stamps.
		size = vec2(0.0);
	}
	float glyph = mod(float(INSTANCE_ID) * 73.0, 256.0);
	tile = vec2(mod(glyph, 16.0), floor(glyph * 0.0625));
	marks = vec3(ridge * (0.51 + 0.49 * brightness), depth, float(tone == 6.0));
	VERTEX = at + rotate_point(VERTEX * size * 1.72, angle);
}

void fragment() {
	vec2 q = (UV - 0.5) * 1.72;
	vec2 uv = (tile + 0.5 + clamp(q, vec2(-0.4), vec2(0.4))) / 16.0;
	float glyph = textureLod(glyph_atlas, uv, 0.0).a;
	float ink = 1.0 - smoothstep(0.19, 0.74, length(q));
	float glint = marks.r * (0.33 + 0.67 * glyph);
	if (marks.b > 0.5) {
		vec2 eye = vec2(q.x * pose.x, (q.y + q.x * pose.x * 0.34) * 1.95);
		ink = 1.0 - smoothstep(0.16, 0.26, length(eye));
		glint = smoothstep(0.013, 0.034, abs(eye.x + 0.048));
	}
	COLOR = vec4(glint, marks.g, marks.b, ink * weight);
}
