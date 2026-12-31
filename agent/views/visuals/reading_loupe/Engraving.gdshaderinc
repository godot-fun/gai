// A V cut and a recessed bed of enamel. The shoulders have opposite
// normals and the ends of each incision are slightly radiused.
vec3 engraving(vec3 face, float t, float angle, vec2 light, float aa, float feather) {
	float pitch = TAU / 120.0;
	float notch = floor(angle / pitch + 0.5);
	float major = 1.0 - step(0.5, mod(notch, 5.0));
	float index_line = 1.0 - step(0.5, mod(notch, 15.0));
	float x = angle - notch * pitch;
	float height = 0.518 + 0.133 * major + 0.061 * index_line;
	float span = band(t, 0.318, height, feather);
	float width = 0.00132 + 0.00111 * major + 0.00041 * index_line;
	float depth = 0.00064 + 0.00035 * major;
	vec2 box = vec2(abs(x) - width, max(0.318 - t, t - height) * (1.0 - GLASS)) + 0.00064;
	float gap = min(0.0, max(box.x, box.y)) + length(max(box, vec2(0.0))) - 0.00064;
	float bevel = strip(gap - depth * 0.49, max(aa, depth * 0.68)) * span;
	float facing = 0.5 + 0.5 * light.x * sign(x);
	float glint = facing * facing * (0.23 + 0.42 * (1.0 - smoothstep(0.001, 0.003, aa)));
	float enamel = 1.0 - smoothstep(-aa, aa, gap + depth * 0.19);
	float shade = strip(gap + depth * 0.57, depth * 0.68 + aa * 0.25);
	float occlusion = 1.0 - 0.89 * strip(gap - depth * 0.35, depth + aa * 0.84) * span;
	face = add_light(face * occlusion, SILVER * glint * bevel);
	vec3 ink = light_theme ? vec3(0.032, 0.041, 0.056) : vec3(0.897, 0.931, 0.951);
	ink *= 1.0 - 0.43 * shade * facing;
	ink += SILVER * (0.08 + 0.069 * light.y) * strip(t - height + 0.014, feather + 0.008);
	return mix(face, ink, span * enamel * (0.83 + 0.12 * major + 0.05 * index_line) * (1.0 - 0.13 * resting));
}

// A small stationary ceramic insert shields the moving scale. Each
// retaining screw has a turned head, an undercut and a countersunk slot.
vec3 cartouche(vec3 face, float theta, float t, float fascia, float aa, float feather, vec2 light) {
	float edge = abs(t - 0.49);
	vec2 q = vec2(PI - abs(theta), (t - 0.49) * (1.0 - GLASS));
	float end = (q.x - 0.131) / (1.0 - GLASS);
	float lip = max(edge - 0.279, end) + smoothstep(0.15, 0.3, edge) * smoothstep(-0.22, 0.0, end) * 0.05;
	vec3 base = light_theme ? vec3(0.884, 0.901, 0.918) : vec3(0.034, 0.041, 0.056);
	base *= 1.0 - 0.54 * smoothstep(0.14, 0.30, edge);
	base *= 1.0 - 0.59 * strip(lip + 0.023, 0.017 + feather);
	float rim = strip(lip, max(0.012, feather)) * (0.43 + 0.34 * light.y * sign(t - 0.49));
	base = add_light(base, SILVER * rim);
	face = mix(face, base, fascia);
	q.x -= 0.114;
	q.x *= sign(theta);
	float radius = length(q);
	float pin = max(radius, aa);
	float sun = dot(light, q) / pin;
	float facet = strip(radius - 0.0054, 0.0012 + aa);
	float drive = max(abs(dot(q, vec2(0.866, 0.5))) - 0.00081, radius - 0.0042);
	float slot = 1.0 - smoothstep(-aa, aa, drive);
	vec3 stud = mix(vec3(0.047, 0.052, 0.06), SILVER, 0.49 + sun * (0.29 + 0.199 * facet));
	stud *= 1.0 - 0.88 * slot;
	stud *= 1.0 - 0.84 * smoothstep(0.0057 - aa, 0.007 + aa, radius);
	return mix(face, stud, scale_opacity * (1.0 - smoothstep(0.008 - aa, 0.008 + aa, radius)));
}

// A translucent, domed indicator with a polished triangular setting.
// The fixed datum stays above the engraved wheel at every focus setting.
vec3 witness(vec3 face, float theta, float t, float feather, vec3 v, vec3 origin, float nz) {
	vec2 p = vec2(theta / (1.0 - GLASS), t - 0.53);
	float sides = (1.43 * abs(p.x) - p.y - 0.172) * 0.573;
	float top = p.y - 0.147;
	float corner = max(0.0, 0.048 - abs(top - sides));
	float d = max(top, sides) + 5.2 * corner * corner;
	vec2 outward = top > sides ? vec2(0.0, -1.0) : vec2(0.82 * sign(p.x), 0.573);
	vec3 side = to_room(normalize(vec3(0.69 * outward, 1.0)), nz);
	vec3 seat = polish(v, side, origin, SILVER * 0.75, 0.029 + feather * 0.38);
	vec3 metal = expose(0.041 * SILVER + seat);
	float rim = strip(d - 0.042, max(feather, 0.011));
	metal = add_light(metal, SILVER * (0.46 + 0.24 * outward.y) * rim);
	face *= 1.0 - 0.84 * (1.0 - smoothstep(0.051 - feather, 0.077 + feather, d));
	face = mix(face, metal, 1.0 - smoothstep(0.047 - feather, 0.047 + feather, d));
	vec2 cap = vec2(p.x, -p.y) * 1.69 + 0.27 * outward * strip(d, 0.049);
	vec3 normal = to_room(normalize(vec3(cap, 1.0)), nz);
	vec3 lamp = studio(reflect(-v, normal), origin, 0.056 + 0.15 * feather).rgb;
	float light = smoothstep(-0.132, 0.126, p.y - 0.35 * p.x);
	vec3 colour = mix(accent.rgb, SILVER, 0.074) * (light_theme ? 0.77 : 0.93);
	colour *= (1.09 - 0.35 * light) * (1.0 - 0.68 * strip(d, 0.047));
	colour += 0.053 * SILVER * strip(d + 0.048, 0.017);
	colour = add_light(colour, 0.17 * lamp);
	return mix(face, colour, 1.0 - smoothstep(-feather, feather, d));
}
