shader_type canvas_item;
render_mode unshaded;

uniform vec4 accent : source_color;
uniform vec4 mineral : source_color;
uniform bool night;
uniform float edge_light_opacity = 1.0;
// Clock, current width, visibility, and the outward ripple on reading.
instance uniform vec4 motion;
instance uniform float emphasis = 0.0;
instance uniform float dew_glint = 0.0;

// The middle thread carries the drop. The two banks move at different
// speeds, sometimes crossing it and sometimes opening up around it.
vec3 stream(float x, float t) {
	float swell = sin(3.35 * x - t);
	float lace = cos(4.4 * x + t);
	return vec3(
		-0.059 + 0.083 * sin(2.62 * x - t + 2.14) - 0.018 * x,
		0.085 * swell + 0.033 * lace + 0.047 * x,
		0.043 + 0.093 * sin(2.88 * x - t + 0.99) + 0.026 * cos(3.82 * x - 2.0 * t));
}

// A narrow reflection slides over the curved face, narrowing at the rim.
// Only the glass catches it. The surrounding halo and the title stay still.
vec3 reflected_light(vec3 body, vec2 p, float z, float aa, float pool) {
	float angle = (dew_glint - 0.5) * 2.58;
	float along = dot(p, vec2(0.89, -0.456));
	float across = dot(p, vec2(0.456, 0.89)) - 0.12;
	float d = along * cos(angle) - z * sin(angle) + 0.18 * across * across;
	float width = 0.050 + 0.56 * aa;
	float ray = exp(-d * d / (width * width));
	float veil = exp(-12.0 * (d + 0.11) * (d + 0.11));
	float fade = smoothstep(0.02, 0.32, dew_glint) * (1.0 - smoothstep(0.68, 0.98, dew_glint));
	float light = exp(-2.8 * across * across) * smoothstep(0.05, 0.54, z);
	// The last light pools briefly in the warm reflection along the lower lip.
	float tail = dew_glint - 0.74;
	float foot = p.x - 0.29 - 1.34 * tail;
	float caustic = pool * exp(-8.0 * foot * foot - 46.0 * tail * tail);
	vec3 pearl = mix(vec3(1.0, 0.94, 0.76), vec3(1.0, 1.0, 0.98), ray);
	float glimmer = (0.51 * ray + 0.19 * veil) * light + 0.50 * caustic;
	return mix(body, pearl, glimmer * fade * edge_light_opacity);
}

// A single lens changes from reflected sunlight to jade as it fills.
// The glint slides over the curved face. Light collects on the opposite lip.
vec3 jade(vec2 p, vec3 ink, vec3 gold, float gather, float tension, float aa) {
	float r = length(p);
	float z = sqrt(max(0.0, 1.0 - r * r));
	float sun = 1.0 - smoothstep(0.01, 0.78, gather);
	vec3 tint = mix(ink, gold, sun);
	float curl = 0.10 * sin(3.1 * p.x + 2.3 * p.y) + 0.043 * sin(6.6 * p.x - 1.1 * p.y);
	float light = smoothstep(-0.42, 0.85, 0.29 * p.x - p.y + curl);
	vec3 milk = mix(tint, vec3(1.0), night ? 0.25 : 0.37);
	vec3 body = mix(tint * (night ? 0.27 : 0.51), milk, light);
	body += 0.13 * milk * exp(-8.0 * abs(p.y + 0.35 - curl + 0.28 * p.x));

	float lip = abs(length(p + vec2(-0.17, 0.085)) - 0.64);
	float pool = smoothstep(0.21, 0.93, -p.y + 0.58 * p.x);
	pool *= exp(-lip / (0.056 + 0.66 * aa));
	body = mix(body, mix(gold, vec3(1.0), 0.51), pool);
	float band = smoothstep(0.64, 0.98, r);
	vec3 rim = night ? mix(tint, vec3(1.0), 0.55) : tint * 0.63;
	body = mix(body, rim, band);
	float edge = 1.0 - smoothstep(0.0, 0.44, z);
	body = mix(body, mix(tint, vec3(1.0), 0.77), edge * (night ? 0.90 : 0.42));

	vec2 spot = p - vec2(-0.31 + 0.42 * tension, 0.43);
	spot = vec2(spot.x + 0.5 * spot.y, spot.y - 0.5 * spot.x);
	float gloss = exp(-dot(spot * vec2(6.8, 19.0), spot));
	float glint = exp(-dot(spot * vec2(18.0, 49.0), spot));
	float arc = exp(-abs(r - 0.84) / (0.025 + 0.44 * aa)) * smoothstep(0.35, 1.0, p.y - 0.46 * p.x);
	body = mix(body, vec3(1.0, 1.0, 0.98), min(1.0, 0.80 * gloss + glint + 0.80 * arc));
	if (dew_glint > 0.0 && z > 0.0) {
		body = reflected_light(body, p, z, aa, pool);
	}
	vec3 warm = mix(gold, vec3(1.0, 0.99, 0.89), night ? 0.76 : 0.07);
	return mix(body, warm, sun * (0.24 + 0.54 * smoothstep(0.13, 0.64, aa)));
}

void fragment() {
	vec2 p = vec2(UV.x - 0.5, 0.5 - UV.y);
	float px = fwidth(UV.x);
	float t = motion.x + 0.13 * sin(2.0 * motion.x);
	float flow = motion.y;
	float presence = motion.z;
	float ripple = motion.w;
	float glow = 0.48 + 0.52 * edge_light_opacity;
	vec3 gold = night ? vec3(1.0, 0.86, 0.51) : vec3(0.85, 0.48, 0.075);
	vec3 jade_color = mix(accent.rgb, mineral.rgb, 0.29);
	vec3 silk = night ? mix(accent.rgb, vec3(1.0), 0.34) : accent.rgb * 0.81;

	float gather = 1.0 - flow;
	float tension = 4.0 * flow * gather;
	float lift = flow * presence;
	// The outer folds reel in before the bead settles. Keep a small gap
	// between the fading tips and the selection rim, even at low UI scales.
	float current = smoothstep(0.32, 0.96, lift);
	float crest = current * (0.74 + 0.26 * emphasis);
	gold = mix(gold, night ? vec3(1.0, 0.71, 0.19) : vec3(0.93, 0.43, 0.04), current);
	float span = (0.072 + 0.362 * flow + 0.058 * tension) * (0.26 + 0.74 * presence);
	float room = max(0.0, 0.5 - 1.5 * px - span);
	span += min(0.038 * current, room);
	float height = lift * (1.0 + 0.86 * crest);
	float travel = t - 0.63;
	float lead = 0.67 * sin(travel) * lift;
	float speed = cos(travel);
	vec2 center = vec2(lead * span, stream(lead, t).y * height);
	vec3 color = jade_color;
	float alpha = 0.0;
	if (flow > 0.0) {
		float u = p.x / span;
		float tip = 1.0 - smoothstep(0.52 + 0.10 * current, 1.0, abs(u));
		vec3 wave = stream(u, t) * height;
		wave.xz += vec2(-0.056, 0.048) * crest * tip;
		float pull = exp(-3.9 * (u - lead) * (u - lead));
		wave = mix(wave, vec3(wave.y), pull * (0.28 + 0.72 * smoothstep(0.0, 0.65, gather)));
		vec3 dist = abs(p.y - wave);
		float weight = 0.80 + 0.20 * sin(2.3 * u + t);
		vec3 widths = vec3(0.019, 0.041 * weight, max(0.011, 0.44 * px)) * (0.33 + 0.67 * tip);
		float roll = 0.5 + 0.5 * cos(3.3 * u - t);
		widths *= 1.0 + vec3(0.51 + 0.85 * roll, 0.86, 0.96) * crest;
		// A crest would thin to a hairline on the steeper parts of the wave.
		vec3 slope = dFdx(wave) / px;
		widths *= mix(vec3(1.0), sqrt(1.0 + slope * slope), current * 0.54);
		vec3 aa = 0.55 * fwidth(p.y - wave);
		vec3 line = 1.0 - smoothstep(widths - aa, widths + aa, dist);
		float fold = abs(p.y - 0.5 * (wave.x + wave.y)) - 0.5 * abs(wave.x - wave.y);
		// A traveling reflection keeps the current flowing through each turn.
		float surge = smoothstep(-0.3, 1.0, cos(3.35 * u - 2.0 * t)) * current;
		float wash = (0.23 + 0.24 * crest * roll + 0.16 * surge) * (1.0 - smoothstep(-px, 0.046, fold));
		// The gold trail shortens as the moving bead changes direction.
		float lag = u - lead + 0.27 * speed;
		float wake = crest * exp(-6.2 * lag * lag);
		wash += (glow * 0.30 + 0.24 * crest + 0.34 * wake + 0.22 * surge) * exp(-(16.0 - 1.8 * crest) * dist.y);
		float thread = (0.65 + 0.21 * pull + 0.10 * crest * (1.0 - pull)) * line.z + 0.14 * line.y * pull;
		float ridge = (p.y - wave.y) / widths.y;
		float gleam = 0.5 + 0.5 * cos(4.3 * u - 1.9 * sin(t));
		float sheen = exp(-abs(ridge - 0.34) * 1.6) * (0.29 + 0.71 * gleam);
		// A translucent fold catches more light on the lip facing the water.
		float rim = smoothstep(-0.04, 0.04, (p.y - wave.x) * clamp((wave.y - wave.x) * 12.0, -1.0, 1.0));
		float edge = line.x * (0.08 + 0.27 * roll + 0.42 * rim);
		vec3 bank = mix(mineral.rgb, night ? silk : silk * 0.54, (0.19 + edge) * crest);
		bank = mix(bank, night ? mix(silk, vec3(1.0), 0.55) : silk * 0.41, surge * (0.34 + 0.46 * line.x));
		color = mix(bank, silk, 0.20 + line.y * (0.59 + 0.20 * clamp(ridge, -1.0, 1.0)));
		color = mix(color, night ? vec3(0.90, 1.0, 1.0) : silk * 0.5, line.y * surge * 0.54);
		color = mix(color, gold, line.y * wake);
		color = mix(color, mix(silk, vec3(1.0), 0.63), sheen * line.y);
		color = mix(color, mix(gold, vec3(1.0), (night ? 0.45 : 0.22) * gleam), thread);
		alpha = min(1.0, wash + (0.58 + 0.31 * crest) * line.x + 0.83 * line.y + thread);
		alpha *= tip * smoothstep(0.13, 0.52, flow);
		color = mix(jade_color, color, min(1.0, 2.0 * alpha));
	}

	// One lens grows out of the traveling highlight, briefly stretching
	// along the current, then settling into a still, polished bead.
	float radius = mix(0.054 + 0.051 * crest, 0.174, gather) * (0.30 + 0.70 * presence);
	vec2 drop = (p - center) / radius;
	float settle = smoothstep(0.52, 0.88, gather) * (1.0 - smoothstep(0.88, 1.0, gather));
	// Surface tension rounds the glint at each turn.
	float glide = 0.16 * crest * speed * speed;
	float stretch = glide + 0.29 * tension - 0.16 * settle;
	drop *= vec2(1.0 - stretch, 1.0 + 0.72 * stretch);
	// A passing crest tips the forming bead. The last pull comes from the longer tail.
	drop.y -= (glide + 0.34 * tension * flow) * cos(3.35 * lead - t) * drop.x;
	drop.x *= 1.0 - 0.067 * tension * exp(-2.8 * drop.y * drop.y) * (1.0 - lead * clamp(drop.x, -1.0, 1.0));
	float r = length(drop);
	float bead = 1.0 - smoothstep(1.0 - 0.57 * px / radius, 1.0 + 0.57 * px / radius, r);
	float halo = glow * exp(-max(0.0, r - 0.87) * 2.35) * (0.31 + 0.11 * tension);
	vec3 glass = jade(drop, jade_color, gold, gather, tension, px / radius);
	glass = mix(glass, vec3(1.0, 0.99, 0.94), 0.24 * settle * exp(-abs(drop.x + 0.35 * drop.y - 0.17) * 4.1));
	color = mix(color, jade_color, halo);
	// A thin band of shade keeps the moving gold legible against the crest.
	float shade = current * (1.0 - smoothstep(0.90, 1.46, r));
	color = mix(color, night ? jade_color * 0.16 : vec3(1.0), shade * 0.74);
	color = mix(color, glass, bead);
	alpha = max(alpha, bead + (1.0 - bead) * halo);
	alpha *= smoothstep(0.0, 0.68, presence);
	float ring = abs(length(p) - 0.14 - 0.30 * ripple);
	float echo = (1.0 - smoothstep(0.0, max(0.012, 1.27 * px), ring)) * sin(PI * ripple) * (1.0 - flow);
	alpha = max(alpha, echo * 0.43 * (1.0 - ripple));
	COLOR = vec4(color, COLOR.a * alpha);
}
