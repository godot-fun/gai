shader_type canvas_item;
render_mode unshaded;
#include "res://agent/views/visuals/matrix_rain/MatrixThunder.gdshaderinc"
#include "res://agent/views/visuals/matrix_rain/MatrixPaper.gdshaderinc"

uniform sampler2D glyph_atlas : filter_linear_mipmap, repeat_disable;
#include "res://agent/views/visuals/matrix_rain/MatrixMist.gdshaderinc"

uniform vec4 spine[91];
uniform vec4 stage;
uniform float presence;
uniform vec4 heading;
uniform vec2 pearl;
// Head distance from cloud surface, emerge/dive sign, feather, pearl lead.
// For a rolling back x and w instead locate the centre and half-span of the arch.
uniform vec4 immersion;
uniform float thunder_age = 10.0;
uniform bool light_mode;

varying flat vec2 tile;
varying flat float tone;
varying flat float power;
varying flat vec3 hue;
varying flat float glint;

float random_id(float id) {
	vec3 p = fract(vec3(id) * vec3(0.1013, 0.1137, 0.0973));
	p += dot(p, p.yzx + 31.32);
	return fract((p.x + p.y) * p.z);
}

vec2 turn(vec2 p, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec3 color_for(float k) {
	if (k == 0.0) {return vec3(0.06, 1.0, 0.70);}
	if (k == 1.0) {return vec3(0.02, 0.58, 0.84);}
	if (k == 2.0) {return vec3(1.0, 0.68, 0.21);}
	if (k == 3.0) {return vec3(1.0, 0.96, 0.74);}
	if (k == 4.0) {return vec3(1.0, 0.25, 0.06);}
	if (k == 8.0) {return vec3(0.29, 0.79, 0.91);}
	if (k == 5.0) {return vec3(0.012, 0.072, 0.089);}
	return vec3(1.0, 0.78, 0.24);
}

void vertex() {
	float id = float(INSTANCE_ID) + 1.0;
	float salt = random_id(id);
	vec2 q = INSTANCE_CUSTOM.xy;
	float joint = floor(INSTANCE_CUSTOM.w / 10.0);
	tone = floor(INSTANCE_CUSTOM.w) - joint * 10.0;
	float intensity = fract(INSTANCE_CUSTOM.w);
	float clock = weather.z;
	float facing = heading.x;
	float unit = 1.0 / weather.w;
	vec2 at = spine[0].xy;
	float scale = length(spine[0].zw);
	float angle = heading.y;
	float breath = smoothstep(0.0, 0.23, thunder_age) * (1.0 - smoothstep(0.23, 0.93, thunder_age));
	bool peeking = glimpse.x == GLANCE;
	bool rolling = glimpse.x == CREST;
	bool face = joint == 1.0 || joint == 2.0 || joint == 3.0 || joint == 9.0;
	bool shown = joint >= 11.0 || ((!peeking || face) && (!rolling || joint == 0.0));
	float u = 0.0;
	if (heading.z < 0.5 || !shown) {
		// During a gap the rain alone can supply characters for the answer.
		at = stage.xy * 0.5;
		intensity = 0.0;
	} else if (joint >= 11.0) {
		float layer = joint - 11.0;
		float drift = layer == 0.0 ? 65.0 : (layer == 1.0 ? 33.0 : 49.0);
		float span = stage.x / unit + 690.0;
		float x = mod((0.23 + 0.395 * layer) * span + drift * clock, span) - 345.0;
		float y = layer == 0.0 ? 0.83 : (layer == 1.0 ? 0.15 : 0.51);
		scale = unit * (1.23 - layer * 0.23);
		at = vec2(x * unit, stage.y * y + unit * 39.0 * sin(clock * 0.71 + layer)) + q * scale;
		angle = 0.06 * sin(clock + layer);
		intensity *= (0.53 + 0.15 * sin(q.x * 0.03 - clock)) * heading.w;
	} else if (joint == 0.0 || joint == 10.0) {
		// The last ten intervals carry the tail filaments around the same bends.
		u = joint == 10.0 ? 1.0 + q.x / 1440.0 : q.x;
		float t = clamp(u * 80.0, 0.0, 89.999);
		int i = int(t);
		vec4 bone = mix(spine[i], spine[i + 1], fract(t));
		scale = length(bone.zw);
		angle = atan(-bone.z, bone.w);
		float lean = 0.0;
		if (rolling) {
			// Carry the lateral stripe around the curved flank. The ridge
			// leans with the twist, and each new row catches the light.
			float radius = 40.0 * (1.0 - 0.92 * pow(u, 2.15)) * (1.0 + 0.095 * sin(u * 12.56637));
			float twist = sin(glimpse.y * 1.44 - u * 9.5);
			float side = max(0.0, radius - q.y * q.y / max(1.0, radius));
			float fin = max(0.0, -q.y - radius);
			lean = fin * 0.32 * twist;
			q.y += side * 0.43 * twist - fin * (0.74 + 0.19 * twist);
			intensity += smoothstep(0.0, 12.0, fin) * 0.39;
		}
		if (joint == 10.0) {
			q.y += q.x * 0.14 * sin(clock * 3.5 - q.x * 0.023);
		}
		at = bone.xy + q.y * bone.zw;
		if (rolling) { at += lean * facing * vec2(bone.w, -bone.z); }
	} else if (joint >= 4.0 && joint <= 7.0) {
		bool rear = joint == 5.0 || joint == 7.0;
		bool far_side = joint > 5.0;
		int index = rear ? 55 : 18;
		index += far_side ? (rear ? 6 : -3) : 0;
		vec4 bone = spine[index];
		scale = length(bone.zw);
		float step_time = clock * 1.58 + (rear ? 2.5 : 0.0) + (far_side ? 3.14 : 0.0);
		float stride = 0.17 * sin(step_time);
		stride += rear ? (far_side ? -0.80 : -0.14) : (far_side ? -0.22 : -0.58);
		angle = stride * facing + atan(-bone.z, bone.w) * 0.52;
		q.y *= (rear ? 0.89 : 1.17) + 0.10 * cos(step_time);
		q.x *= facing;
		at = bone.xy + turn(q, angle) * scale;
		u = float(index) / 80.0;
	} else if (joint == 8.0) {
		at = pearl + turn(q, clock * 0.49) * (1.0 + 0.31 * breath) * scale;
		angle = clock * 0.49;
	} else {
		if (joint == 2.0) {
			q.y *= 1.0 + 0.22 * breath;
			q.y += max(q.x, 0.0) * 0.11 * sin(q.x * 0.042 - clock * 4.0 + q.y * 0.013);
		}
		if (joint == 3.0) {
			q.x += 13.0 * sin(clock * 2.3 - q.y * 0.025) * smoothstep(25.0, 135.0, abs(q.y));
			q.y += 14.0 * cos(clock * 2.1 - q.x * 0.027) * smoothstep(10.0, 95.0, abs(q.y));
			if (peeking) {
				// The tips trail the turn instead of swinging rigidly with the jaw.
				float free_end = smoothstep(34.0, 210.0, q.y);
				q.x += free_end * (14.0 + 26.0 * sin(clock * 2.6));
				q.y -= free_end * (29.0 - 26.0 * min(0.0, heading.y * facing));
			}
		}
		if (joint == 9.0) {
			q = turn(q, 0.064 * sin(clock * 2.03) - 0.19 * breath);
			q.x += max(q.y - 92.0, 0.0) * 0.22 * sin(clock * 3.7 - q.y * 0.063);
			if (peeking) { q = turn(q - vec2(-14.0, 31.0), 0.18 + 0.055 * glimpse.z) + vec2(-14.0, 31.0); }
		}
		if (peeking) {
			// Project the cheek and snout at different depths as the eye
			// turns toward the viewer. Keep the beard and the brow attached.
			float relief = 31.0 * (1.0 - smoothstep(30.0, 140.0, length(q)));
			float z = q.x * sin(glimpse.y) + relief * (1.0 - cos(glimpse.y));
			q.x = q.x * cos(glimpse.y) + relief * sin(glimpse.y);
			q *= 700.0 / (700.0 + z);
		}
		q.x *= facing;
		at += turn(q, angle) * scale;
	}
	float size = shown ? max(1.9, INSTANCE_CUSTOM.z * scale) : 0.0;
	if (tone == 7.0) { size *= 1.0 + 0.42 * breath; }
	float tick = floor(clock * (0.32 + salt * 1.4) + 8.0 * salt);
	float symbol = floor(random_id(id + mod(tick, 256.0) * 0.137) * 256.0);
	tile = vec2(mod(symbol, 16.0), floor(symbol / 16.0));
	float crest = fract(1.6 * u - 0.54 * clock + 0.075 * salt);
	glint = max(lightning_light(at), smoothstep(0.72, 1.0, 1.0 - abs(2.0 * crest - 1.0)));
	hue = color_for(tone);
	// Follow the horn strike with a golden wave from the mane to the tail.
	if (joint == 0.0 || joint == 10.0 || joint == 2.0) {
		float front = (thunder_age - 0.19) * 0.84;
		float echo = 1.0 - smoothstep(0.015, 0.15, abs(u + 0.038 * salt - front));
		hue = mix(hue, vec3(1.0, 0.81, 0.31), echo * 0.9);
		glint = max(glint, echo);
	}
	// The same moving cloud can hide one stretch of scales while the next
	// breaks the surface. Scatter a few bright glyphs through its thin edges.
	float depth = smoothstep(0.72, 1.23, scale * weather.w);
	vec3 cloud = shown ? cloud_field(at) : vec3(0.0);
	float fog = cloud.x;
	float exposed = shown ? 1.0 : 0.0;
	float clear = 1.0 - smoothstep(0.12, 1.06, fog * 1.17 + salt * 0.16 - depth * 0.37);
	float haze = mix(0.09, 1.0, depth) * mix(0.013, 1.0, clear);
	if (joint >= 11.0) {
		haze = 0.40 + fog * 0.60;
	} else {
		if (face || joint == 8.0) {
			// The eye and the pearl shine through slightly thicker vapor.
			haze = max(haze, (0.1 + depth * 0.78) * (1.0 - 0.78 * fog));
			if (tone == 6.0 || tone == 7.0) { haze = sqrt(haze); }
		}
		float veil = 0.5 + 0.5 * cos(clock * 1.29 - u * 9.2);
		if (rolling) {
			float ridge = 1.0 - smoothstep(0.0, 0.24, abs(immersion.x / 1440.0 - u));
			haze = max(haze, (0.19 + ridge * 0.70) * (1.0 - 0.62 * fog));
			glint = max(glint, ridge * smoothstep(0.4, 1.0, sin(22.0 * u - glimpse.y * 2.5)));
		} else {
			haze *= 1.0 - smoothstep(0.17, 0.51, u) * smoothstep(0.40, 0.98, veil) * 0.84;
		}
		if (immersion.y != 0.0 && shown) {
			// Follow distance along the *curve*. A screen-space mask would
			// reveal the tail on the far side of the bank as it moves through.
			float offset = -1440.0 * u;
			if (joint == 8.0) {
				offset = immersion.w;
			} else if (joint != 0.0 && joint != 10.0) {
				offset -= q.x * facing;
			}
			float passage = (immersion.x + offset) * immersion.y;
			if (peeking) {
				// Keep the feelers with the muzzle, even if they reach far
				// beyond the snout. The mane melts into the bank behind it.
				passage = immersion.x + min(offset, 125.0);
			} else if (rolling) {
				float along = abs(immersion.x + offset);
				float edge_roll = smoothstep(0.32, 1.0, along / max(1.0, immersion.w)) * glimpse.z;
				passage = immersion.w - along - edge_roll * (q.y * 0.71 + (fog - 0.4) * 74.0);
			}
			float edge = 1.0 - smoothstep(0.0, immersion.z, abs(passage));
			float vapor_line = ((cloud.y - 0.5) * 114.0 + (salt - 0.5) * 57.0) * edge;
			exposed = smoothstep(-immersion.z, immersion.z, passage + vapor_line);
			haze *= exposed;
			hue = mix(hue, vec3(0.54, 0.94, 0.87), edge * cloud.z * 0.73);
		}
		// Behind the shoulder, a few scales fall away in the direction of the
		// rain. The last filaments never resolve into a separate bright tail.
		float shed = smoothstep(0.63 + 0.17 * salt, 1.09, u);
		at.y += shed * scale * (40.0 + 166.0 * salt);
		angle *= 1.0 - shed;
		haze *= 1.0 - smoothstep(0.63, 1.03, u);
		hue = mix(vec3(0.24, 0.64, 0.66), hue, smoothstep(0.0, 0.70, depth + 0.24 * clear));
	}
	power = intensity * haze * presence * COLOR.a;
	if (stage.w >= 0.0) {
		float join = smoothstep(0.25 * salt, 0.78 + 0.25 * salt, stage.w);
		float release = smoothstep(1.70 + 0.28 * salt, 2.29 + 0.15 * salt, stage.w);
		if (COLOR.b > 0.25) {
			vec2 goal = stage.xy * 0.5 + (COLOR.rg - 0.5) * 350.0 * stage.z;
			// Out-of-frame scales borrow their position from the rain. Blend
			// continuously at the edge even if a pass ends during the join.
			vec2 edge = min(at, stage.xy - at);
			float onstage = heading.w * exposed * smoothstep(-165.0 * unit, 0.0, min(edge.x, edge.y));
			vec2 rain = vec2(salt, random_id(id * 3.0)) * stage.xy;
			vec2 from = mix(rain, at, onstage);
			vec2 path = goal - from;
			at = from + path * join + vec2(-path.y, path.x) * sin(3.14159 * join) * (0.12 + 0.35 * salt);
			at.y += release * 350.0 * stage.z * (0.6 + salt);
			power = mix(power * onstage, 0.95 * COLOR.a * presence, join) * (1.0 - release);
			angle *= 1.0 - join;
			size = mix(size, stage.z * 8.4, join);
			hue = mix(hue, COLOR.b > 0.75 ? vec3(1.0, 0.75, 0.37) : vec3(0.15, 1.0, 0.8), join);
		} else {
			float focus = smoothstep(0.1, 0.77, stage.w) * (1.0 - smoothstep(1.75, 2.45, stage.w));
			power *= 1.0 - focus * (1.0 - smoothstep(135.0, 315.0, length(at - stage.xy * 0.5) / stage.z));
		}
	}
	if (light_mode) { hue *= 0.50; }
	VERTEX = at + turn(VERTEX, angle) * size * 1.55;
}

void fragment() {
	vec2 q = UV - 0.5;
	vec2 p = q * 1.55;
	vec2 uv = (tile + 0.5 + clamp(p, vec2(-0.40), vec2(0.40))) / 16.0;
	float stroke = textureLod(glyph_atlas, uv, 0.0).a;
	float blur = textureLod(glyph_atlas, uv, 1.7).a;
	float ink = smoothstep(0.035, 0.73, max(stroke, blur * 0.63)) * (1.0 - smoothstep(0.32, 0.42, max(abs(p.x), abs(p.y))));
	float r = length(q);
	float halo = exp2(-r * r * 19.0) * (1.0 - smoothstep(0.38, 0.50, r));
	float alpha = ink + halo * (light_mode ? 0.13 : 0.24);
	vec3 pigment = hue;
	if (tone == 6.0) {
		float lid = 1.0;
		vec2 gaze = vec2(-0.045, 0.0);
		if (glimpse.x == GLANCE) {
			q.x *= heading.x;
			gaze += vec2(0.16 * glimpse.y, -0.048 * glimpse.z);
			lid -= 0.965 * glimpse.w;
			q.y = (q.y + 0.34 * q.x) / lid - 0.34 * q.x;
		}
		float d = length(vec2(q.x, (q.y + 0.34 * q.x) * 1.95));
		alpha = 1.0 - smoothstep(0.19, 0.24, d) + 0.62 * halo * lid;
		pigment = mix(vec3(1.0, 0.35, 0.04), vec3(1.0, 1.0, 0.72), 1.0 - smoothstep(0.08, 0.20, d));
		pigment *= 0.09 + 0.91 * smoothstep(0.017, 0.036, abs(q.x - gaze.x) + 0.25 * abs(q.y - gaze.y));
	} else if (tone == 7.0) {
		alpha = 0.82 * halo + 0.76 * (1.0 - smoothstep(0.045, 0.157, r));
		pigment = mix(hue, vec3(1.0, 0.99, 0.85), 1.0 - smoothstep(0.06, 0.16, r));
		if (light_mode) {
			pigment = mix(vec3(0.77, 0.28, 0.02), vec3(1.0, 0.83, 0.31), 1.0 - smoothstep(0.0, 0.15, r));
		}
	} else if (tone == 5.0) {
		alpha = 1.0 - smoothstep(0.12, 0.32, r);
	} else if (!light_mode) {
		pigment = mix(pigment, vec3(1.0), glint * ink * 0.68);
	}
	COLOR = vec4(pigment, min(1.0, alpha * power * (1.0 + glint * 0.35)) * ink_space(SCREEN_UV, SCREEN_PIXEL_SIZE));
}
