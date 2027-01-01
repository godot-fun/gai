shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

#include "Light.gdshaderinc"

uniform vec2 pier; // distance from the axis and height of the springing
varying vec3 point;
varying vec3 facing;
varying float depth;
varying vec3 observer;
varying float moulding;
varying float unlock;

// Change the curvature of the vault without stretching its strips.
// At zero curvature the two half-arches stand upright like open wings.
mat2 rotate_joint(float angle) {
	float c = cos(angle);
	float s = sin(angle);
	return mat2(vec2(c, s), vec2(-s, c));
}

float open_vault(float distance, vec2 joint, inout vec3 pos, inout vec3 norm) {
	float side = sign(joint.x);
	float delay = clamp(distance / 67.0, 0.0, 0.38);
	float amount = smoothstep(delay, delay + 0.63, opening);
	if (amount <= 0.0) {
		return 0.0;
	}
	vec2 p = vec2(pos.x * side, pos.y) - pier;
	mat2 rotation;
	if (abs(joint.x) < 1.5) {
		float t = joint.y;
		float k = 1.0 - amount * 1.45;
		float a = k * t;
		float sweep = -amount * (0.84 + 0.18 * smoothstep(13.0, 26.0, distance));
		vec2 arc = vec2(-0.5 * k * t * t, t);
		if (abs(k) > 0.002) {
			arc = vec2(cos(a) - 1.0, sin(a)) / k;
		}
		rotation = rotate_joint(sweep + a - t);
		vec2 rest = pier.x * vec2(cos(t) - 1.0, sin(t));
		p = rotate_joint(sweep) * arc * pier.x + rotation * (p - rest);
	} else {
		rotation = rotate_joint(-amount * 1.05);
		p = rotation * p;
	}
	vec2 axis = vec2(side, 1.0);
	pos.xy = (pier + p) * axis;
	norm.xy = (rotation * (norm.xy * axis)) * axis;
	return amount;
}

void vertex() {
	point = VERTEX;
	facing = NORMAL;
	observer = vec3(CAMERA_POSITION_WORLD.x, CAMERA_POSITION_WORLD.y * MODEL_MATRIX[1].y, 0.0);
	// Subtract the camera's fraction of a bay before scaling to metres.
	// This gives adjoining instances identical depth at the loop seam.
	float bay = float(INSTANCE_ID / 2) - travel / span;
	depth = bay * span - VERTEX.z;
	unlock = 0.0;
	moulding = 0.0;
	if (abs(UV2.x) > 2.5) {
		// The brackets slide down into the columns. Only the last link
		// retracts, so the lights stay level as the ceiling clears.
		if (abs(UV2.x) < 3.5 || point.y > lamp.y + 1.0) {
			point.y -= 1.17 * opening;
		}
	} else if (abs(UV2.x) > 0.5) {
		bool crosswise = abs(UV2.x) < 1.5;
		moulding = crosswise ? length(point.xy - vec2(0.0, pier.y)) - pier.x
			: length(point.zy + vec2(span * 0.5, -pier.y)) - 0.5 * span;
		vec3 pos = VERTEX;
		vec3 norm = NORMAL;
		unlock = open_vault((bay + (crosswise ? 0.0 : 0.5)) * span, UV2, pos, norm);
		point = pos;
		facing = norm;
	}
	vec2 xy = vec2(point.x, point.y * MODEL_MATRIX[1].y) - CAMERA_POSITION_WORLD.xy;
	vec4 clip = PROJECTION_MATRIX * vec4(xy, -depth, 1.0);
	clip.xy += (horizon - 0.5) * 2.0 * clip.w;
	POSITION = clip;
}

// Filter the engravings down to their average coverage at a distance.
float stripe(float value, float width) {
	float pixel = max(fwidth(value), 0.0001);
	float distance = abs(fract(value + 0.5) - 0.5);
	float line = 1.0 - smoothstep(width - 0.55 * pixel, width + 0.55 * pixel, distance);
	line *= min(1.0, 2.0 * width / pixel);
	return mix(line, 2.0 * width, smoothstep(0.16, 0.65, pixel));
}

float filigree(float angle, bool transverse) {
	float r = moulding;
	float arc = angle * (transverse ? 32.0 : 20.0) / PI;
	vec2 q = vec2((fract(arc) - 0.5) * 0.374, r - 0.03);
	float pixel = max(max(fwidth(r), fwidth(arc) * 0.374), 0.0001);
	float octagon = max(max(abs(q.x), abs(q.y)), dot(abs(q), vec2(0.7071)));
	float leaf = min(abs(octagon - 0.116), abs(abs(q.x) + abs(q.y) - 0.107));
	float cut = min(min(leaf, abs(abs(q.y) - 0.186)), length(q) * 0.23);
	float relief = 1.0 - smoothstep(0.006 - pixel * 0.5, 0.006 + pixel * 0.5, cut);
	return relief * min(1.0, 0.021 / pixel) + stripe(arc, 0.012);
}

// The floor receives the footprint of the column and a diagonal shadow
// across each bay. Its highlights stay fixed to individual stone slabs.
float pavement(vec2 p, float veins, out float gold) {
	float joint = max(stripe((p.y + 0.4) * 3.0 / span, 0.008), stripe((p.x + 0.14) * 1.48, 0.006));
	vec2 base = p - vec2(pier.x, 0.0);
	float foot = max(0.0, length(base) - 0.61);
	float shade = 1.0 - 0.86 * exp(-foot * 6.6);
	float projected = p.y + 0.61 * (abs(point.x) - pier.x) * sign(point.x);
	float light = smoothstep(0.21, 1.16, abs(projected));
	float bevel = abs(p.x - (pier.x - 0.60));
	float rim = 1.0 - smoothstep(0.035, 0.12, bevel);
	gold = stripe((p.x - pier.x) * 1.59, 0.011) * rim;
	// Two small bands of hammered diamonds just inside the columns.
	float border = abs(p.x - 2.917);
	float along = abs(fract(p.y * 20.0 / span) - 0.5);
	float scale = max(fwidth(p.x), fwidth(p.y));
	float diamond = abs(border + along * 0.164 - 0.06);
	float relief = min(diamond, abs(border - 0.082));
	gold += (1.0 - smoothstep(0.002, 0.008 + scale, relief)) * min(1.0, 0.013 / max(0.001, scale));
	float grain_shadow = 0.81 + 0.26 * veins;
	return (0.62 + 0.64 * light) * grain_shadow * shade * (1.0 - 0.47 * joint);
}

void fragment() {
	// Illuminate both images in the real gallery. The reflection uses the
	// virtual eye below the steps for its view-dependent highlights.
	vec3 n = normalize(facing);
	vec3 v = normalize(observer - vec3(point.xy, -depth));
	vec3 key = normalize(vec3(-0.82, 0.44, -0.34));
	vec3 lamp_vector = vec3(lamp - vec2(abs(point.x), point.y), -point.z);
	lamp_vector.x *= sign(point.x);
	float lamp_distance = max(0.08, length(lamp_vector));
	vec3 l = lamp_vector / lamp_distance;
	vec2 uv = point.xy * vec2(0.33, 0.14) + point.z * vec2(0.21, 0.35);
	float flecks = texture(grain, uv * 4.7).r;
	float veins = texture(grain, uv * vec2(2.0, 0.65) + flecks * 0.014).r;
	float brass = 0.0;
	float strength = 1.0;
	float enamel = 0.0;
	float radiance = pulse(depth);
	float lantern = 1.0 + 1.25 * activity.z + radiance * 1.25;
	vec3 emission = vec3(0.0);

	// UV.x is the finish on a strip of the profile in Arcade.gd.
	int finish = int(UV.x + 0.5);
	if (finish == 1) {
		brass = 1.0;
	} else if (finish == 2) {
		brass = 1.0;
		emission = mix(skylight(), beacon(), radiance) * (0.52 + radiance * 1.15 + activity.x * 0.25 + unlock * 0.51);
	} else if (finish == 3) {
		strength = 0.44;
	} else if (finish == 4) {
		float ribs = UV.y * 24.0 / TAU;
		float groove = sin(TAU * ribs);
		float fade = 1.0 - smoothstep(0.19, 0.55, fwidth(ribs));
		n = normalize(n + vec3(n.z, 0.0, -n.x) * groove * 0.37 * fade);
		float turn = abs(point.y - 2.02);
		float seal = 1.0 - smoothstep(0.035, 0.050, abs(turn - 0.90));
		float crown = smoothstep(0.80, 1.07, turn);
		strength *= (0.87 + 0.13 * groove * fade) * (1.0 - 0.49 * crown);
		float flute = stripe(ribs * 0.25, 0.013) * (0.26 + 0.67 * crown);
		brass = flute + seal * (0.55 + 0.45 * groove);
		float chase = abs(turn - 0.78 + 0.13 * cos(ribs * 0.5 * PI));
		brass += (1.0 - smoothstep(0.004, 0.012 + fwidth(turn), chase)) * fade * 0.68;
	} else if (finish == 5) {
		brass = filigree(UV.y, abs(UV2.x) < 1.5) * 0.92;
		enamel = 1.0;
		float moving = exp(-abs(UV.y - 1.58 + 1.73 * unlock) * 6.7);
		emission = brass * mix(brass_light(), skylight(), unlock) * (0.19 + unlock * 0.69 + 0.59 * moving);
		emission += mix(brass_light(), vec3(0.17, 0.97, 1.0), unlock) * moving * 0.19;
	} else if (finish == 6) {
		strength = pavement(vec2(abs(point.x), point.z), veins, brass);
	} else if (finish == 7) {
		float cell = UV.y * 8.0 / TAU;
		float bars = stripe(cell, 0.063);
		float height = abs(point.y - lamp.y);
		float links = stripe(cell + height * 8.0, 0.052) + stripe(cell - height * 8.0, 0.052);
		brass = clamp(bars + links * smoothstep(0.051, 0.115, height), 0.0, 1.0);
		vec3 lamp_color = mix(brass_light(), beacon(), 0.77 * radiance);
		emission = lamp_color * (1.0 - brass) * lantern * (1.32 - height * 4.0);
	} else if (finish == 8) {
		brass = 0.68;
		strength *= 0.41;
	}

	float sky = 0.5 + 0.5 * n.y;
	float direct = max(0.0, dot(n, key));
	float bounce = max(0.0, -dot(n, key));
	float fire = max(0.0, dot(n, l)) / (1.0 + 2.8 * lamp_distance * lamp_distance);
	vec3 reflection = reflect(-v, n);
	float sheen = pow(1.0 - clamp(dot(v,n), 0.0, 1.0), 3.0);
	float spec = pow(max(dot(reflection, key), 0.0), 21.0);
	float highlight = pow(max(dot(reflection, l), 0.0), 40.0);
	float band = pow(max(0.0, 1.0 - abs(reflection.y - 0.17)), 6.0);
	float cut = abs(veins - 0.44);
	float grain_value = 0.64 + veins * 0.38 + flecks * 0.29 + 0.13 * exp(-cut * 85.0);
	float shade = smoothstep(0.13, 1.3, point.y) * 0.31 + 0.69;
	vec3 diffuse = day ? vec3(0.37, 0.41, 0.49) : vec3(0.047, 0.076, 0.14);
	diffuse *= 0.55 + 0.58 * sky + 0.22 * bounce;
	diffuse += (day ? vec3(0.63, 0.53, 0.39) : skylight() * 0.36) * direct;
	diffuse += brass_light() * (fire * 1.36 + highlight * 0.58) * lantern * (day ? 0.56 : 1.0);
	diffuse += skylight() * (spec * 0.41 + band * 0.095 + sheen * 0.14 + 0.063 * activity.x);
	diffuse += beacon() * radiance * 0.19;
	diffuse *= mix(vec3(1.0), vec3(0.56, 0.80, 1.06), enamel);
	vec3 metal = vec3(0.86, 0.50, 0.21) * (0.15 + 0.56 * direct + 0.17 * bounce + 0.14 * sky);
	metal += vec3(1.0, 0.82, 0.54) * (0.53 * band + 0.43 * sheen + 1.15 * spec + (highlight + fire) * 1.73);
	metal += beacon() * radiance * 0.46;
	vec3 color = mix(diffuse * strength, metal, clamp(brass, 0.0, 1.0));
	color = color * grain_value * shade + emission;
	if (point.y < 1.91 && depth < 19.0) {
		vec2 plane = point.xz * vec2(0.21, 0.17) + point.y * vec2(0.18, 0.12);
		float broken_light = caustic(plane, clock);
		float attenuation = (1.0 - smoothstep(0.22, 1.91, point.y)) * (1.0 - smoothstep(8.0, 19.0, depth));
		float wet = exp(-max(0.0, abs(point.x) - 2.59) * 1.19);
		vec3 shine = mix(vec3(0.06, 0.86, 0.93), brass_light(), day ? 0.66 : 0.22);
		color += shine * broken_light * attenuation * (0.22 * wet + 0.17) * (0.67 + 0.61 * opening);
	}
	float mist = 1.0 - exp(-0.00192 * depth * depth);
	vec3 fog = mix(day ? vec3(0.62, 0.74, 0.81) : vec3(0.069, 0.25, 0.41), mist_color(), smoothstep(12.0, 40.0, depth));
	ALBEDO = mix(color, fog, mist);
}
