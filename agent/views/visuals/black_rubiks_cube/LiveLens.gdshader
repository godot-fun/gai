shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled, shadows_disabled;

// Single-exposure lens. Neither the UI nor the previous colour buffer is
// sampled. A depth discontinuity ends the exposure at a tooth or a plate.
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform float focus_distance;
uniform float aperture;
uniform float exposure;
uniform mat4 local_from_eye;
uniform mat4 previous_eye;
uniform vec3 gate_now;
uniform vec3 gate_then;

// xyz = layer normal, w = angle relative to the last frame. Slab weights
// run from the negative outer layer through the middle to the positive one.
uniform vec4 spindle;
uniform vec3 layers;
uniform float lift;
uniform float gap;
uniform vec4 carriage;
// Axial extension and displacement of the frame and central chuck.
// The scissor pitch and drop are sampled at both ends of the shutter.
uniform vec3 axial;
uniform vec4 brace;
uniform vec3 guard;
uniform vec4 shield;
uniform float revolution;
uniform vec2 wheel_centers;
uniform vec2 gear_ratios;
uniform float spring_seat;
// Pin XY and the two wrist heights, measured at the actual frame times.
uniform vec4 rod;
uniform vec4 rod_step;
uniform vec3 pump;
uniform vec3 pump_step;
uniform bool folding;
uniform vec4 knees;
uniform vec4 knee_step;
uniform vec4 axles;
uniform vec4 axle_step;
uniform vec4 guides;
uniform vec4 guide_step;
uniform vec4 way;
uniform vec2 reindex;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float device_depth(float z) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	return z * 2.0 - 1.0;
#else
	return z;
#endif
}

vec2 tangent(vec2 p) {
	return vec2(-p.y, p.x);
}

// In the frame of a rigid bar, keep both the distance along the bar
// and the perpendicular offset. This also works at the folded knee.
vec2 bar_motion(vec2 p, vec2 a, vec2 b, vec2 da, vec2 db) {
	vec2 span = b - a;
	vec2 local = vec2(dot(p - a, span), dot(p - a, tangent(span))) / max(0.0001, dot(span, span));
	float across = local.x > 0.0 && local.x < 1.0 ? local.y : 0.0;
	return da + clamp(local.x, 0.0, 1.0) * (db - da) + across * tangent(db - da);
}

vec2 link_motion(vec2 p, vec3 joints, vec3 travel) {
	return bar_motion(p, joints.xy, vec2(0.0, joints.z), travel.xy, vec2(0.0, travel.z));
}

// The two banks are related by a half-turn. Reproject the pin, hinge
// and wrist in the left carrier's frame and add the carriage stroke.
vec3 folding_motion(vec3 p) {
	vec2 hand = sign(p.xy);
	vec2 xy = abs(p.xy);
	vec2 q = -hand.x * p.xy + vec2(axles.x, 0.0);
	// The engraved ways have their own depth and feed. Exclude the
	// wrist, which crosses the gauge without taking it along.
	float rail = abs(xy.x - guides.x);
	if (abs(rail - 0.369) < 0.061 && abs(xy.y - way.x) < 0.60
			&& p.z > way.y + 0.057 && p.z < way.y + 0.572) {
		return vec3(hand * vec2(guide_step.x, way.z), way.w);
	}
	if (xy.x > 1.12 && p.z > axles.z + 0.381) {
		bool upper = q.y > rod.y;
		vec2 joint = upper ? knees.zw : knees.xy;
		vec2 shift = upper ? knee_step.zw : knee_step.xy;
		vec2 wrist = vec2(axles.x - guides.x, upper ? rod.w : rod.z);
		vec2 step_wrist = vec2(axle_step.x - guide_step.x, upper ? rod_step.w : rod_step.z);
		vec2 motion;
		if (abs(q.y) >= abs(wrist.y) - 0.152 && rail < 0.47) {
			float compression = max(0.03, guides.y - abs(wrist.y) - 0.21);
			float u = clamp((guides.y - abs(q.y)) / compression, 0.0, 1.0);
			motion = vec2(step_wrist.x, mix(sign(q.y) * guide_step.y, step_wrist.y, u));
		} else if (abs(q.y) < abs(joint.y)) {
			motion = bar_motion(q, rod.xy, joint, rod_step.xy, shift);
		} else {
			motion = bar_motion(q, joint, wrist, shift, step_wrist);
		}
		return vec3(-hand.x * (motion - vec2(axle_step.x, 0.0)), axle_step.z);
	}
	if (length(q) < 0.74) {
		vec2 delta = reindex.x * q + reindex.y * tangent(q) - vec2(axle_step.x, 0.0);
		return vec3(-hand.x * delta, axle_step.z);
	}
	if (xy.y > 1.06 && xy.x < 1.12) {
		return vec3(0.0, hand.y * (xy.x > 0.512 ? guide_step.z : axle_step.y), axle_step.w);
	}
	if (length(p.xy) < 1.08) {
		return vec3(0.0, 0.0, guides.w == 0.0 && max(xy.x, xy.y) < 0.5 ? axial.z : guide_step.w);
	}
	return vec3(0.0);
}

vec2 wheel_motion(vec3 p) {
	vec2 side = sign(p.xy);
	vec2 crank = vec2(side.x * wheel_centers.x, 0.0);
	vec2 idler = vec2(0.0, side.y * wheel_centers.y);
	vec2 delta = p.xy - crank;
	float radius = length(p.xy);
	if (p.z < 0.055 || abs(p.y) >= spring_seat || abs(p.x) > 2.43) {
		return vec2(0.0);
	}
	if (p.z > 0.414 && abs(delta.x) < 0.59) {
		vec2 q = -side.x * delta;
		bool upper = q.y > rod.y;
		float wrist = upper ? rod.w : rod.z;
		float dy = upper ? rod_step.w : rod_step.z;
		if (abs(q.x) > 0.311 && abs(q.y) > 0.88 && abs(q.y - wrist) > 0.057) {
			return vec2(0.0);
		}
		if (abs(q.y) > abs(wrist) + 0.21 && abs(q.x) > 0.081) {
			// The far end of the spring is bolted to the case.
			float stretch = (spring_seat - abs(q.y)) / (spring_seat - abs(wrist) - 0.21);
			return vec2(0.0, -side.x * dy * stretch);
		}
		return -side.x * link_motion(q, vec3(rod.xy, wrist), vec3(rod_step.xy, dy));
	}
	if (p.z > 0.414 && abs(p.x) < 0.36 && abs(p.y) > 1.14 && abs(p.y) < 2.2) {
		return -side.y * link_motion(-side.y * p.xy, pump, pump_step);
	}
	if (length(delta) < 0.737 && radius > 1.0) {
		return -revolution * gear_ratios.x * tangent(delta);
	}
	if (length(p.xy - idler) < 0.56 && radius > 1.0) {
		return -revolution * gear_ratios.y * tangent(p.xy - idler);
	}
	return radius < 1.076 ? revolution * tangent(p.xy) : vec2(0.0);
}

vec3 slide_motion(vec3 p) {
	vec2 uv = abs(p.xy);
	vec2 outer = uv - carriage.xy;
	vec2 travel = carriage.zw;
	vec2 v = clamp(uv / carriage.xy, vec2(0.0), vec2(1.0)) * travel;
	bool right = abs(outer.x) < 0.48;
	bool top = abs(outer.y) < 0.48;
	// Depth identifies the overlap of each guard leaf. The front
	// carries a graduated arc and the rear two slide at different rates.
	float layer = (guard.y - p.z) / guard.z;
	if (layer >= -2.5 && layer < 8.5 && max(outer.x, outer.y) < -0.48) {
		float level = clamp(floor(layer + 0.71), 0.0, 8.0);
		vec2 speed = mix(shield.zw, travel, mod(level, 3.0) / 3.0);
		if (uv.x < guard.x && uv.y >= guard.x + shield.y - 0.004) {
			return vec3(0.0, sign(p.y) * speed.y, 0.0);
		}
		if (uv.x >= guard.x + shield.x - 0.004) {
			return vec3(speed.x, floor(level / 3.0) * travel.y / 3.0, 0.0) * sign(p);
		}
	}
	float dz = 0.0;
	if (top || right) {
		if (top) {
			v.y = travel.y;
		}
		if (right) {
			v.x = travel.x;
		}
		dz = axial.y * smoothstep(0.47, 0.53 + axial.x, abs(p.z));
	} else if (max(uv.x, uv.y) < 0.5 && p.z > 0.50) {
		dz = axial.z;
		v = vec2(0.0);
	}
	// A point along a diagonal has independent horizontal and vertical
	// velocities. Use the actual hinge drop, including the folded stop.
	float x = uv.x - 0.5 * carriage.x;
	if (top && !right && p.z > 1.102 + axial.x && abs(x) < 1.5 * brace.x + 0.053 && brace.x > 0.0) {
		float row = clamp((0.353 - outer.y) / brace.y, 0.0, 1.0);
		v.x = 0.5 * travel.x + x / brace.x * (brace.x - brace.z);
		v.y -= row * (brace.y - brace.w);
	}
	return vec3(v, dz) * sign(p);
}

vec2 motion(vec3 view_point) {
	vec3 p = (local_from_eye * vec4(view_point, 1.0)).xyz;
	if (abs(spindle.w) + abs(lift) > 0.0) {
		float z = dot(spindle.xyz, p);
		float h = (1.0 + gap) * 0.5;
		float slab = z > 0.0 ? layers.z : layers.x;
		float which = abs(z) < h ? layers.y : slab;
		float slide = step(h, abs(z));
		float radial = length(p - spindle.xyz * z);
		if (abs(abs(z) - h) < min(0.098, (gap + 0.04) * 0.5) && radial < 1.405) {
			// The bearing cage lies halfway between the two thrust faces.
			which = 0.5 * (layers.y + slab);
			slide = 0.5;
		}
		p -= which * spindle.w * cross(spindle.xyz, p);
		p -= slide * (abs(slab) + layers.y) * sign(z) * lift * spindle.xyz;
	} else if (abs(revolution) > 0.0) {
		p.xy -= wheel_motion(p);
	} else if (folding && min(carriage.x, carriage.y) > 2.82
			&& max(abs(p.x), abs(p.y)) < 2.57 && p.z < 0.823 && p.z > -0.38) {
		p -= folding_motion(p);
	} else if (dot(abs(carriage.zw) + abs(shield.zw), vec2(1.0)) + abs(axial.y) + abs(axial.z) > 0.0) {
		p -= slide_motion(p);
	}
	vec3 old = (previous_eye * vec4(p, 1.0)).xyz;
	vec2 a = (view_point.xy / -view_point.z - gate_now.xy) * gate_now.z;
	vec2 b = (old.xy / -old.z - gate_then.xy) * gate_then.z;
	return (b - a) * exposure;
}

void fragment() {
	float raw = textureLod(depth_map, SCREEN_UV, 0.0).r;
	if (raw < 0.00001) {
		discard;
	}
	vec4 eye = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, device_depth(raw), 1.0);
	vec3 point = eye.xyz / eye.w;
	float depth = -point.z;
	float blur = min(8.0, aperture * abs(1.0 - focus_distance / depth) * VIEWPORT_SIZE.y);
	vec2 travel = motion(point) * VIEWPORT_SIZE;
	float path = length(travel);
	travel *= min(1.0, 15.0 / max(path, 0.001));
	float radius = max(blur, 0.5 * path);
	if (radius < 0.47) {
		discard;
	}

	vec4 center = textureLod(scene, SCREEN_UV, 0.0);
	vec3 sum = center.rgb * center.rgb;
	float weight = 1.0;
	// Interleave the shutter samples and a sunflower aperture. A fixed
	// sequence is stable on a paused frame and needs no temporal history.
	vec2 ray = vec2(1.0, 0.0);
	mat2 spiral = mat2(vec2(-0.73737, 0.67549), vec2(-0.67549, -0.73737));
	int count = radius > 2.0 ? 24 : 12;
	for (int i = 0; i < count; i++) {
		float n = (float(i) + 0.5) / float(count);
		float shutter = fract(n * 7.0) - 0.5;
		vec2 offset = ray * (sqrt(n) * blur) + shutter * travel;
		vec2 uv = SCREEN_UV + offset / VIEWPORT_SIZE;
		float z = device_depth(textureLod(depth_map, uv, 0.0).r);
		float sample_depth = -(INV_PROJECTION_MATRIX[2].z * z + INV_PROJECTION_MATRIX[3].z)
			/ (INV_PROJECTION_MATRIX[2].w * z + INV_PROJECTION_MATRIX[3].w);
		float dz = sample_depth - depth;
		float keep = smoothstep(-0.19, -0.024, dz) * (1.0 - smoothstep(0.26, 0.82, dz));
		vec4 tap = textureLod(scene, uv, 0.0);
		keep *= tap.a * (1.0 - 0.47 * shutter * shutter);
		sum += keep * tap.rgb * tap.rgb;
		weight += keep;
		ray = spiral * ray;
	}
	ALBEDO = sqrt(sum / weight);
	ALPHA = smoothstep(0.47, 1.24, radius) * smoothstep(0.75, 1.0, center.a);
}
