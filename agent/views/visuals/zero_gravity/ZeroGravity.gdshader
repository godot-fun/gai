shader_type canvas_item;
render_mode unshaded;

// Erase the original slots, then draw faces back-to-front from the same UI capture.
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D backdrop : repeat_disable, filter_linear;
uniform vec4 backdrop_rect;
uniform vec4 row_surface : source_color;
uniform int body_count = 0;
uniform vec4 body_rects[80];
uniform vec4 body_motions[80]; // projected origin displacement, roll, scale
uniform vec4 body_poses[80];   // pitch, yaw, depth towards camera, lift
uniform vec4 paper : source_color;
uniform vec4 accent : source_color;
uniform float daylight;
uniform float focal_length;
uniform float corner_radius;

varying flat vec4 rect;
varying flat vec4 motion;
varying flat vec4 pose;
varying flat float pickup;
varying flat float kind;
varying flat vec4 unrotate;
varying flat vec3 normal;
varying flat vec2 depth_axis;

void vertex() {
	int slot = min(int(round(COLOR.r * 255.0)), max(body_count - 1, 0));
	rect = body_rects[slot];
	motion = body_motions[slot];
	pose = body_poses[slot];
	pickup = COLOR.g;
	kind = COLOR.b;

	// Undo roll, then the projected X/Y basis. The perspective divide is
	// evaluated per fragment so text stays straight across the entire plane.
	float c = cos(motion.z);
	float s = sin(motion.z);
	vec2 v = sin(pose.xy);
	vec2 u = cos(pose.xy);
	float shear = v.x * v.y / u.x;
	depth_axis = vec2(-v.y, u.y * v.x);
	unrotate = vec4((c + s * shear) / u.y, -s / u.x, (s - c * shear) / u.y, c / u.x);
	normal = vec3(mat2(vec2(c,s), vec2(-s,c)) * vec2(v.y * u.x, -v.x), u.x * u.y);
}

// Integrate one screen pixel in the tilted face's source coordinates. Its
// far edge covers more texels than the near edge, even on the same plate.
vec3 face_sample(vec2 uv, vec2 pixel, vec2 dx, vec2 dy, float depth) {
	float footprint = max(length(dx), length(dy));
	float distant = 1.0 - smoothstep(0.08, 0.48, depth);
	vec2 a = (dx + dy) * pixel * (0.245 + distant * 0.065);
	vec2 b = (dx - dy) * pixel * (0.245 + distant * 0.065);
	vec3 center = textureLod(screen_texture, uv, 0.0).rgb;
	vec3 filtered = textureLod(screen_texture, uv + a, 0.0).rgb
			+ textureLod(screen_texture, uv - a, 0.0).rgb
			+ textureLod(screen_texture, uv + b, 0.0).rgb
			+ textureLod(screen_texture, uv - b, 0.0).rgb;
	filtered *= 0.25;
	float coverage = smoothstep(1.02, 1.95, footprint) * 0.85;
	float focus = smoothstep(0.0, 0.42, pose.w);
	float sharpen = (1.0 - coverage) * (1.0 - distant) * 0.48;
	return mix(center, filtered, focus * max(coverage, distant * 0.60)) +
			focus * clamp((center - filtered) * sharpen, vec3(-0.036), vec3(0.036));
}

float rounded_box(vec2 p, vec2 half_size, float radius) {
	vec2 q = abs(p) - half_size + radius;
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

vec2 unproject(vec2 p, vec2 perspective) {
	vec2 flat_point = mat2(unrotate.xy, unrotate.zw) * p;
	return flat_point / max(0.25 * motion.w, motion.w + dot(flat_point, perspective));
}

void fragment() {
	vec2 pixel = SCREEN_PIXEL_SIZE;
	vec2 half_size = 0.5 * rect.zw / pixel;
	vec2 center = rect.xy + 0.5 * rect.zw;
	vec2 local = (SCREEN_UV - center) / pixel;
	bool sidebar = kind > 0.75;
	float scale = motion.w;
	float depth = pose.z;
	float lift = pose.w;
	float radius = min(corner_radius, half_size.y * 0.37);
	vec3 result = paper.rgb;
	float opacity = 1.0;
	if (pickup > 0.5) {
		if (sidebar && backdrop_rect.z > 0.0) {
			result = textureLod(backdrop, (SCREEN_UV - backdrop_rect.xy) / backdrop_rect.zw, 0.0).rgb;
		} else if (sidebar) {
			vec3 left = textureLod(screen_texture, vec2(rect.x - pixel.x, SCREEN_UV.y), 0.0).rgb;
			vec3 right = textureLod(screen_texture, vec2(rect.x + rect.z + pixel.x, SCREEN_UV.y), 0.0).rgb;
			result = mix(left, right, (SCREEN_UV.x - rect.x) / rect.z);
		}
		// Show a shallow recess only while separating or settling.
		float d = rounded_box(local, half_size, radius);
		float pocket = 4.0 * lift * (1.0 - lift);
		float well = 1.0 - smoothstep(-1.0, 0.0, d);
		float lip = 1.0 - smoothstep(0.0, 1.6, abs(d + 0.9));
		result *= 1.0 - pocket * well * mix(0.17, 0.037, daylight);
		result = mix(result, accent.rgb, lip * pocket * 0.095);
	} else {
		vec2 p = local - motion.xy / pixel;
		vec2 perspective = depth_axis * scale / (2.0 * focal_length * length(half_size));
		vec2 q = unproject(p, perspective);
		vec2 dx = dFdx(q);
		vec2 dy = dFdy(q);
		float d = rounded_box(q, half_size, radius);
		float distance_px = d / max(length(vec2(dFdx(d), dFdy(d))), 0.5);
		float altitude = lift * (0.24 + 0.76 * depth);
		// A broad penumbra floats away from the face as it approaches the camera.
		vec2 cast = vec2(5.0, 19.0) * altitude;
		vec2 shadow_q = unproject(p - cast, perspective);
		float shade = rounded_box(shadow_q, half_size, radius) * scale;
		float blur = 3.5 + 25.0 * altitude;
		float ambient = (1.0 - smoothstep(-blur, blur, shade)) * mix(0.62, 0.17, daylight);
		float contact = (1.0 - smoothstep(-2.0, 7.0, shade)) * (1.0 - altitude) * mix(0.32, 0.12, daylight);
		opacity = (ambient + contact) * lift;
		result = (paper.rgb * 0.10 + accent.rgb * 0.025) * opacity;
		if (distance_px < 6.0) {
			vec2 bevel = (vec2(0.28, 0.98) - normal.xy * 1.6) * (1.0 + depth * 1.55) * lift;
			float under = rounded_box(unproject(p - bevel, perspective), half_size, radius) * scale;
			float edge = 1.0 - smoothstep(-0.68, 0.68, under);
			vec3 side = mix(paper.rgb, accent.rgb, 0.16 + 0.10 * depth) * mix(0.88, 0.83, daylight);
			result = mix(result, side, edge);
			opacity = mix(opacity, 1.0, edge);
		}
		if (distance_px < 0.8) {
			vec2 source = center + clamp(q, -half_size + 0.5, half_size - 0.5) * pixel;
			vec3 card = face_sample(source, pixel, dx, dy, depth);
			// Carry only the lettering and status marks on transparent rows.
			// Selected rows already have their own painted surface.
			if (sidebar && kind < 0.9 && backdrop_rect.z > 0.0) {
				vec3 sky = textureLod(backdrop, (source - backdrop_rect.xy) / backdrop_rect.zw, 0.0).rgb;
				float foreground = smoothstep(0.03, 0.16, length(card - sky));
				// Bring back transparency only when the row and the scenery
				// line up. Long return paths can still have a low lift.
				float travel = length(motion.xy / pixel) + abs(1.0 - scale) * half_size.x;
				float separated = smoothstep(0.0, 4.0, travel + 16.0 * lift);
				card = mix(card, row_surface.rgb, (1.0 - foreground) * separated);
			}
			// The same soft light reflects differently as each plane tumbles.
			vec2 uv = q / half_size;
			vec3 key = normalize(vec3(-0.40, -0.64, 0.78));
			float diffuse = clamp(dot(normal, key), 0.0, 1.0);
			float highlight = dot(normal.xy, vec2(-0.78, -0.54)) - 0.15;
			float sheen = exp(-12.0 * pow(abs(highlight + dot(uv, vec2(0.36, 0.09))), 2.0));
			float ink = smoothstep(0.11, 0.36, length(card - paper.rgb));
			vec3 light = mix(accent.rgb, vec3(1.0), mix(0.69, 0.14, daylight));
			float fresnel = 1.0 - normal.z;
			float reflection = 0.008 + depth * 0.027 + diffuse * 0.032 + sheen * (0.032 + 0.05 * depth);
			reflection += fresnel * 0.08 - 0.012 * uv.y;
			card = mix(card, light, lift * (1.0 - ink) * reflection * mix(1.0, 0.50, daylight));
			card = mix(card, paper.rgb, lift * 0.24 * (1.0 - smoothstep(0.08, 0.67, depth)));
			float rim = 1.0 - smoothstep(0.0, 1.42, abs(distance_px + 0.68));
			float glint = 0.10 + 0.24 * depth + 0.28 * sheen + 0.32 * pickup + 0.38 * fresnel - 0.09 * uv.y;
			card = mix(card, light, lift * rim * clamp(glint, 0.0, 0.86));
			float face = 1.0 - smoothstep(-0.72, 0.72, distance_px);
			result = mix(result, card, face);
			opacity = mix(opacity, 1.0, face);
		}
		result /= max(opacity, 0.001);
	}
	COLOR = vec4(result, opacity * COLOR.a);
}
