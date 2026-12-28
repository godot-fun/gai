shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear_mipmap;
instance uniform vec4 pose; // roll, pitch, one logical pixel, colour variation
instance uniform vec4 flex; // local canopy bend, sin(swing), cos(swing) - 1
instance uniform vec4 support; // film origin, tangential slip, load
instance uniform vec4 ellipse; // canopy axes in film coordinates
instance uniform vec4 brush; // grazed point and displacement in canopy space

varying vec2 local;
varying vec3 lighting;

void vertex() {
	local = VERTEX;
	float t = 0.5 + 0.5 * local.y;
	float u = local.x;
	float px = pose.z;
	lighting = vec3(0.0);
	if (UV.x >= 0.0) {
		// A ring of curved filaments seen at an angle. Offset the two
		// sides across the projected tangent to keep fine hairs continuous.
		float a = UV.x + pose.x;
		float z = sin(a);
		float fluff = sin(23.0 * UV.y + 1.4 * UV.x);
		float reach = 0.77 + 0.23 * UV.y + 0.11 * fluff;
		float bend = 0.29 + 0.14 * cos(UV.x * 4.0) + 0.06 * fluff;
		vec2 ray = vec2(cos(a), -0.87 + z * pose.y + 0.34 * (UV.y - 0.5));
		vec2 curl = vec2(0.066 * sin(a * 2.0 + pose.w) + 0.05 * fluff, bend);
		// Load the windward fibres more strongly. Quadratic curvature
		// leaves the attachment point and tangent fixed at the hub.
		float pressure = max(0.0, -flex.x * ray.x);
		curl += vec2(0.205 * flex.x * (0.73 + pressure) - 0.12 * abs(flex.y) * ray.x,
				0.15 * flex.y + 0.13 * pressure) * (0.88 + 0.21 * UV.y);
		if (t > 0.0 && dot(brush.zw, brush.zw) > 0.0) {
			// Only nearby tips part along the moving edge. The quadratic
			// keeps the hub fixed. Film support below still takes priority.
			vec2 offset = vec2(0.0, -0.14) + reach * (ray + curl) - brush.xy;
			float weight = 1.0 - smoothstep(0.05, 0.55, length(offset));
			vec2 spread = offset * (0.32 * length(brush.zw));
			curl += (brush.zw + spread) * (weight * (1.0 - support.w) / reach);
		}
		vec2 tip_turn = vec2(0.0);
		if (support.w > 0.0 && t > 0.0) {
			// Sample the free tip on the deformed film. Its gradient maps
			// the gap back into canopy units, even on a tilted ellipse.
			vec2 tip = vec2(0.0, -0.14) + reach * (ray + curl);
			vec2 q = support.xy + ellipse.xy * tip.x + ellipse.zw * tip.y;
			float radius = length(q);
			vec2 normal = vec2(dot(ellipse.xy, q), dot(ellipse.zw, q));
			float inv = inversesqrt(max(0.00001, dot(normal, normal)));
			normal *= inv;
			float gap = (radius - 1.0) * radius * inv - 0.006 - 0.015 * UV.y;
			float give = min(0.53, 0.5 * (sqrt(gap * gap + 0.0036) - gap));
			give *= 1.0 - smoothstep(0.0, 0.20, gap);
			// Ease into support. Correct the lift from sliding along the
			// tangent so the tip tracks the arc even on a tight turn.
			float load = support.w * (1.82 - 0.82 * support.w);
			vec2 along = vec2(-normal.y, normal.x);
			float slip = give * (0.70 * support.z + 0.30 * dot(ray, along));
			vec2 arc = ellipse.xy * along.x + ellipse.zw * along.y;
			float lift = min(0.25 * give, 0.5 * slip * slip * dot(arc, arc) * inv);
			curl += (load * (give - lift) * normal + support.w * slip * along) / reach;
			// A cubic aligns the outer strand with the rim without moving
			// either endpoint. Differentiate it for the ribbon width below.
			float inward = clamp(-dot(ray + 2.0 * curl, normal), -0.35, 0.85);
			tip_turn = normal * (inward * load * smoothstep(0.0, 0.12, give));
			curl += (t - 1.0) * tip_turn;
		}
		vec2 tangent = ray + 2.0 * t * curl + t * t * tip_turn;
		tangent = normalize(vec2(tangent.x, min(-0.15, tangent.y)));
		vec2 point = vec2(0.0, -0.14) + reach * t * (ray + t * curl);
		VERTEX = point + vec2(-tangent.y, tangent.x) * u * (0.78 * px + 0.023 * t * t);
		lighting.x = 0.55 + 0.16 * z + 0.24 * UV.y + 0.11 * fluff;
	} else if (UV.x > -1.5) {
		// Stem and tapered, ribbed achene.
		VERTEX = vec2(u * (0.105 + px) + 0.15 * t * (1.0 - t) * cos(pose.x), -0.16 + 1.38 * t);
		vec2 stem = VERTEX - vec2(0.0, -0.14);
		VERTEX += flex.w * stem + flex.z * vec2(-stem.y, stem.x);
	} else {
		// A cupped, slightly twisted sheet, viewed from either face.
		// Projection gives a curled edge even during the narrowest part of a roll.
		float x = u * 0.94;
		float y = local.y * 1.12;
		float twist = 0.20 * (pose.w - 0.5) + 0.12;
		float z = 0.47 * x * x + 0.18 * y * y + twist * x * y + 0.11 * x * x * x;
		vec3 n = normalize(vec3(-0.94 * x - 0.33 * x * x - twist * y, -0.36 * y - twist * x, 1.0));
		mat2 pitch = mat2(vec2(cos(pose.y), sin(pose.y)), vec2(-sin(pose.y), cos(pose.y)));
		mat2 turn = mat2(vec2(cos(pose.x), sin(pose.x)), vec2(-sin(pose.x), cos(pose.x)));
		vec2 yz = pitch * vec2(y, z);
		VERTEX = vec2((turn * vec2(x, yz.y)).x, yz.x);
		n.yz = pitch * n.yz;
		n.xz = turn * n.xz;
		// The key light stays in the upper left while the whole petal banks.
		vec2 axis = normalize(MODEL_MATRIX[0].xy);
		n.xy = mat2(axis, vec2(-axis.y, axis.x)) * n.xy;
		lighting = n;
	}
}

vec4 petal(vec2 p, vec3 n, float warmth) {
	float t = 0.5 - 0.56 * p.y;
	float x = p.x + 0.082 * sin(5.8 * t + warmth) + 0.07 * t * t;
	// Two uneven lobes at the tip, converging to a narrow attachment.
	float notch = (0.122 - 0.088 * warmth) * exp(-54.0 * x * x);
	float v = t + smoothstep(0.64, 1.0, t) * (notch - 0.078 * x + 0.012 * sin(x * 18.0));
	float w = 0.23 + 1.03 * v + 0.06 * sin(4.5 * v) + 0.048 * x;
	float edge = 4.0 * v * (1.0 - v) - x * x / (w * w);
	float aa = clamp(fwidth(edge), 0.001, 0.32);
	float alpha = smoothstep(-0.6 * aa, 0.6 * aa, edge);
	float rim = 1.0 - smoothstep(0.0, 0.09 + aa, edge);
	// Fine veins spread from the base. Their contrast falls at small sizes.
	float vein = x / (0.22 + t) + 0.055 * sin(x * 8.0 + 3.5 * t);
	float fine = vein * 23.0 + sin(vein * 12.0 + t * 6.0);
	float lines = pow(0.5 + 0.5 * cos(fine), 9.0) * (1.0 - smoothstep(1.0, 4.0, fwidth(fine)));
	float mid = exp(-18.0 * abs(x - 0.10 * sin(t * 3.6)));
	float turn = 0.5 + 0.5 * dot(normalize(n), vec3(-0.59, -0.53, 0.61));
	float fold = smoothstep(-0.4, 0.8, x + 0.3 * sin(5.0 * t));
	float glow = 0.12 + 0.59 * t + 0.31 * turn - 0.21 * fold;
	vec3 deep = mix(vec3(0.75, 0.095, 0.28), vec3(0.94, 0.27, 0.12), warmth);
	vec3 pale = mix(vec3(1.05, 0.89, 0.97), vec3(1.04, 0.94, 0.76), warmth);
	vec3 colour = mix(deep, pale, glow);
	colour += vec3(0.17, 0.32, 0.2) * (0.58 * rim + 0.35 * mid - 0.29 * lines);
	colour = mix(colour, vec3(1.0, 0.73, 0.4), 0.68 * (1.0 - smoothstep(0.0, 0.16, t)));
	return vec4(colour, alpha * (0.73 + 0.17 * rim + 0.095 * turn));
}

vec4 dandelion(vec2 p, float px, bool fibre) {
	float t = p.y * 0.5 + 0.5;
	float x = abs(p.x);
	vec3 silk = vec3(1.0, 0.975, 0.9);
	if (fibre) {
		float axis = 1.0 - smoothstep(0.0, 0.84, x);
		float hair = 0.38 * axis + 0.11 * (1.0 - x * x);
		float down = smoothstep(0.52, 0.93, t);
		hair *= (0.61 + 0.75 * down) * smoothstep(0.0, 0.22, t) * (1.0 - smoothstep(0.84, 1.0, t));
		return vec4(mix(vec3(0.69, 0.84, 0.89), silk, 0.38 + down * 0.62), hair * lighting.x);
	}
	float hull = smoothstep(0.63, 0.73, t);
	float taper = max(0.0, 1.0 - pow(abs(t - 0.81) / 0.18, 2.0));
	float r = 0.011 + 0.057 * taper + 0.024 * (1.0 - smoothstep(0.0, 0.066, t));
	float d = x * (0.105 + px);
	float profile = 1.0 - smoothstep(r - 0.72 * px, r + 0.72 * px, d);
	vec3 seed = mix(vec3(0.55, 0.28, 0.09), vec3(1.0, 0.77, 0.45), 0.64 + 0.25 * cos(13.0 * p.x) - 0.61 * p.x);
	return vec4(mix(silk, seed, 0.45 * t + hull * 0.54), profile * (1.0 - smoothstep(0.96, 1.0, t)));
}

void fragment() {
	vec4 dye = UV.x < -1.5 ? petal(local, lighting, pose.w) : dandelion(local, pose.z, UV.x >= 0.0);
	// Preserve strokes and separators in screen space, even when the
	// projected surface has folded over itself.
	vec2 step_px = vec2(1.5, 0.5) * SCREEN_PIXEL_SIZE;
	vec3 bg = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
	vec3 detail = fwidth(bg);
	if (dye.a < 0.002) {
		discard;
	}
	vec3 edges = max(abs(bg - textureLod(screen_texture, SCREEN_UV + step_px, 0.0).rgb),
			abs(bg - textureLod(screen_texture, SCREEN_UV - step_px, 0.0).rgb));
	step_px = vec2(-0.5, 1.5) * SCREEN_PIXEL_SIZE;
	edges = max(edges, max(abs(bg - textureLod(screen_texture, SCREEN_UV + step_px, 0.0).rgb),
			abs(bg - textureLod(screen_texture, SCREEN_UV - step_px, 0.0).rgb)));
	vec3 weights = vec3(0.28, 0.55, 0.17);
	float ink = smoothstep(0.007, 0.035, dot(max(edges, 0.74 * detail), weights));
	if (ink >= 1.0) {
		discard;
	}
	// Suppress disconnected slivers between nearby strokes using the film mipmap.
	vec3 field = textureLod(screen_texture, SCREEN_UV, 3.8).rgb;
	float density = smoothstep(0.012, 0.086, dot(abs(field - bg), weights));
	float light = smoothstep(0.35, 0.90, dot(bg, weights));
	vec3 shadow = UV.x < -1.5 ? dye.rgb * vec3(0.95, 0.88, 0.86) :
			mix(vec3(0.26, 0.40, 0.47), vec3(0.49, 0.26, 0.09), 1.0 - dye.b);
	COLOR = vec4(mix(dye.rgb, shadow, light), COLOR.a * dye.a * (1.0 - ink) * (1.0 - 0.98 * density));
}
