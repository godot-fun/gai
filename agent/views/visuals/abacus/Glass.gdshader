shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_always, shadows_disabled, fog_disabled;

uniform sampler2D painting : filter_linear, repeat_disable;
uniform sampler2D silhouettes : filter_linear, repeat_disable;
uniform vec2 aspect = vec2(1.0);
uniform vec2 sheet = vec2(1.0);
uniform vec4 beat; // pose, time since the wave began, leading hand, dolly
uniform float travel;
uniform vec2 optics;
uniform vec2 exposure; // change in pose and wall time during a single shutter
uniform vec2 hub;
uniform mat3 sensor;
uniform vec3 gate;
uniform vec4 eyes;
uniform vec4 snouts;
uniform bool daylight;

varying vec3 place;
varying vec2 streak;
varying flat float fast_plane;
varying flat vec2 sparkle;
varying vec2 surface_point;
varying vec4 incision;
varying flat vec4 pane;
varying flat vec3 facet;
varying flat vec3 edge;
varying flat vec3 life;
varying flat vec3 randoms;
varying flat vec2 pressure;

#include "res://agent/views/visuals/abacus/GlassFlight.gdshaderinc"

// Camera masks mirror Breakaway.gd. All passes see exactly one mesh.
const uint MOTION_MASK = 1u;
const uint NEAR_MASK = 2u;
const uint FAR_MASK = 4u;

void vertex() {
	// All vertices on an island share one launch time and angular velocity.
	// The correction for live resize comes before the perspective divide.
	pane = CUSTOM0;
	incision = CUSTOM1;
	bool chip = pane.w < 0.0;
	vec3 salts = fract(pane.z * vec3(73.51, 312.71, 1752.1));
	randoms = salts;
	vec2 stretch = aspect / sheet;
	vec2 anchor = pane.xy * stretch;
	vec2 xy = VERTEX.xy * stretch;
	float focus_depth = optics.x - optics.y * beat.w;
	float radius = length(anchor - hub * (1.0 - smoothstep(0.385, 0.537, beat.y)));
	float crossing = radius * inversesqrt(radius * radius + focus_depth * focus_depth);
	float delay = travel * crossing + (salts.z - 0.5) * 0.012;
	float dt = pane.w < -1.0 ? beat.x - incision.w - 0.019 * salts.y : beat.y - delay;
	float launch = smoothstep(0.0, pane.w < -1.0 ? 0.009 : 0.068, dt);
	float extent = fract(abs(pane.w));
	float grouping = smoothstep(0.013, 0.164, extent);
	float height = 0.0;
	bool strip = !chip && UV.x > 0.5 && UV.x < 3.0;
	bool tracking = CAMERA_VISIBLE_LAYERS == MOTION_MASK;
	if (strip && (!tracking || UV.x < 1.5)) {
		if (UV.x < 1.5) {
			height = -(tracking ? 1.0 : UV.y) * min(0.13 * extent, 0.00184 + 0.0046 * grouping);
		} else {
			float rim = pane.w < 1.0 ? mix(0.013, 0.0042, launch) : min(0.0042, 0.14 * extent);
			xy += incision.xy * UV.y * rim;
			height = 0.000063;
		}
	}
	vec3 relative = vec3(xy - anchor, height);
	mat3 spin;
	vec3 pos = release_pose(anchor, salts, pane.z, pane.w, beat.x, dt, spin);
	pressure = part_glass(pos, spin, beat.x, salts.x);
	vec3 p = pos + spin * relative;
	facet = spin[2];
	edge = spin * vec3(incision.xy, 0.0);
	place = p;
	surface_point = xy;
	life = vec3(dt, launch, 1.0 - exp(-6.41 * max(0.0, dt)));
	streak = vec2(0.0);
	fast_plane = 0.0;
	if (dt > 0.0 && beat.y > 0.0 && pane.w > -1.0) {
		mat3 previous;
		vec3 prior = release_pose(anchor, salts, pane.z, pane.w, beat.x - exposure.x, dt - exposure.y, previous);
		part_glass(prior, previous, beat.x - exposure.x, salts.x);
		// Choose one layer per rigid body, not per vertex. The same
		// sliver cannot straddle two exposures as it turns edge-on.
		float speed = length(image_point(pos) - image_point(prior));
		float fast = smoothstep(0.0021, 0.0088, speed) * smoothstep(-0.24, 0.06, pos.z);
		fast_plane = max(fast, smoothstep(0.079, 0.237, pos.z)) * smoothstep(0.0, 0.024, dt);
		vec2 delta = image_point(p) - image_point(prior + previous * relative);
		streak = delta * min(1.0, 0.031 / max(0.00001, length(delta)));
		float scale = max(0.04, 1.0 - p.z / optics.x);
		float pad = defocus_radius(p.z) + 0.0011 + min(0.013, min(0.0042, 0.14 * extent) / scale);
		if (tracking && strip) {
			vec3 tangent = spin * vec3(vec2(incision.y, -incision.x) * stretch, 0.0);
			p.xy += swept_edge(p, tangent, UV, streak, pad) * scale;
		} else if (tracking && chip && UV.x < 4.5) {
			vec2 radius_px = image_point(p) - image_point(pos);
			vec2 normal = radius_px / max(0.00001, length(radius_px));
			p.xy += normal * (pad + 0.5 * abs(dot(normal, streak))) * scale;
		}
	}
	sparkle = vec2(0.0);
	if (UV.x >= 5.0) {
		float contact = beat.x - incision.w;
		float spike = abs(incision.z) > 0.56 && pane.w < 1.0 && !chip ? exp(-abs(contact - 0.007) * 137.0) : 0.0;
		spike *= smoothstep(0.0, 0.006, contact) * smoothstep(0.22, 0.91, salts.z);
		vec3 to_eye = normalize(vec3(-p.xy, optics.x - p.z));
		vec3 lit = reflect(-to_eye, facet);
		float catch = dot(lit, vec3(0.461, -0.258, 0.849));
		float beam = exp(-abs(catch - 0.41) * 23.0);
		float pulse = pow(max(0.0, cos(5.8 * beat.x + 91.7 * pane.z)), 32.0);
		float wave = exp(-abs(dt - 0.061) * 17.43);
		float bright = beam * 0.93 + pulse * 0.67 + wave * 0.42 * pow(salts.x, 5.0);
		bright *= launch * (chip ? 0.72 : 1.0);
		bright += (pressure.x + pressure.y) * (0.34 + 0.81 * beam) * pow(salts.z, 3.0);
		float flare = spike + bright;
		float width = 0.014 + 0.023 * salts.y * salts.y + 0.017 * grouping;
		width += 0.022 * smoothstep(0.0, 0.56, p.z);
		sparkle = vec2(flare, width);
		p.z += 0.0007;
		p.xy += (UV - vec2(5.5, 0.5)) * 2.0 * width * max(0.06, 1.0 - p.z / optics.x);
		if (flare < 0.021) { p = vec3(0.0); }
	}
	if ((chip || pane.w >= 1.0) && dt <= 0.0) { p = vec3(0.0); }
	if (pane.w < -1.0 && dt > 0.309) { p = vec3(0.0); }
	if (CAMERA_VISIBLE_LAYERS == FAR_MASK ? fast_plane >= 1.0 : fast_plane <= 0.0) { p = vec3(0.0); }
	VERTEX = vec3(p.x, -p.y, p.z);
}

float gaussian(float v) {
	return exp(-v * v);
}

// Return a premultiplied picture of the world, never of the host UI.
vec3 scene(vec2 uv) {
	return textureLod(painting, 1.0 - abs(mod(uv, 2.0) - 1.0), 0.0).rgb;
}

void fragment() {
	// The lit side of each crack is chosen by its orientation. Its other
	// side shows a dark hairline with a displaced echo of the picture.
	bool chip = pane.w < 0.0;
	bool bevel = !chip && UV.x > 1.5;
	bool wall = !chip && UV.x > 0.5 && UV.x < 1.5;
	float t = beat.x;
	float dt = life.x;
	float open = life.y;
	float airborne = life.z;
	float grade = abs(incision.z);
	float age = t - incision.w;
	float size = fract(abs(pane.w));
	float fire = gaussian((dt + 0.005) * 24.0);
	float flash = gaussian((dt - 0.02) * 7.9);
	float pried = smoothstep(-0.077, 0.006, dt) * smoothstep(0.002, 0.0074, t);
	float formed = smoothstep(0.0, 0.008, age);
	if (grade < 0.2) { formed = pried; }
	vec2 pixel = 1.0 / VIEWPORT_SIZE;
	float px = pixel.y * aspect.y;
	float fade = 1.0 - smoothstep(0.423, 0.655, place.z);
	if (pane.w < -1.0) { fade *= 1.0 - smoothstep(0.079 + 0.076 * randoms.x, 0.306, dt); }
	// Keep the far shards travelling behind the passing sculpture. Read
	// the exact same cropped and banked depth image as the lens.
	vec2 matte_uv = 0.5 + ((sensor * vec3(SCREEN_UV, 1.0)).xy - 0.5 - gate.xy) * gate.z;
	vec4 dragon = textureLod(silhouettes, matte_uv, 0.0);
	float plane = (dragon.r / max(0.01, dragon.a) - 0.5) * 0.754;
	float clear = max(dragon.g, dragon.b);
	float crossing = smoothstep(0.115, 0.49, t);
	float behind = smoothstep(-0.025, 0.008, plane - place.z);
	fade *= 1.0 - crossing * behind * smoothstep(0.044, 0.886, dragon.a);
	fade *= 1.0 - 0.32 * crossing * clear;
	if (pane.w >= 1.0) {
		float rise = t - (pane.w < 2.0 ? 0.798 : 2.291);
		fade *= smoothstep(0.0, 0.153, dt) * (0.39 + 0.61 * smoothstep(-0.62, -0.18, rise));
	}
	if (crossing > 0.01) {
		vec2 offset = (SCREEN_UV - 0.5) * aspect;
		float eye = min(length(offset - eyes.xy), length(offset - eyes.zw));
		fade *= 1.0 - 0.95 * crossing * (1.0 - smoothstep(0.069, 0.159, eye)) * clear;
	}
	if (fade < 0.004) { discard; }
	vec2 sensor_point = (SCREEN_UV - 0.5) * aspect;
	vec2 ray = sensor_point - hub;
	float rho = length(ray);
	vec2 radial = ray / max(0.0001, rho);
	vec3 view = normalize(vec3(-sensor_point, optics.x));
	vec3 n = facet * sign(dot(facet, view));
	float cos_n = abs(dot(n, view));
	float fresnel = pow(1.0 - min(1.0, cos_n), 3.0);
	float roll = dot(n.xy, radial);
	vec3 reflected = reflect(-view, n);
	float cold = 0.5 + 0.5 * beat.z * smoothstep(0.0, 0.41, abs(ray.x)) * sign(ray.x);
	float sun = exp(-3.17 * length(sensor_point - eyes.xy));
	float moon = exp(-3.17 * length(sensor_point - eyes.zw));
	cold = clamp(cold + (moon - sun) * beat.z + 0.36 * reflected.y, 0.0, 1.0);
	vec3 gold = vec3(1.0, 0.513, 0.123);
	vec3 jade = vec3(0.061, 0.734, 1.0);
	vec3 light = mix(gold, jade, cold);
	vec3 silver = mix(vec3(1.0, 0.876, 0.531), vec3(0.537, 0.977, 1.0), cold);
	vec3 white = vec3(1.0, 0.994, 0.953);
	float opacity = 0.0;
	vec3 color = vec3(0.0);
	if (UV.x > 4.5) {
		// A star catches for an instant on the leading corner. The inner
		// glint is white, the rays split into two colours at the glass.
		vec2 s = (UV - vec2(5.5, 0.5)) * 2.0;
		vec2 axis = direction(-0.29 + 0.69 * randoms.z);
		vec2 k = abs(vec2(dot(s, axis), dot(s, vec2(axis.y, -axis.x))));
		float a = length(k);
		float width = max(0.018, px / sparkle.y);
		float core = gaussian(a / (0.065 + width));
		float h = exp(-k.x * 4.24) * gaussian(k.y / width);
		float v = exp(-k.y * 7.91) * gaussian(k.x / width);
		float glow = exp(-6.67 * a) * 0.64;
		float pulse = (glow + 1.92 * core + 1.51 * (v + h)) * sparkle.x;
		opacity = min(1.0, pulse) * (1.0 - smoothstep(0.67, 0.99, a));
		color = mix(light * 1.2, white, smoothstep(0.04, 0.63, pulse));
	} else if (bevel) {
		float strip = pane.w < 1.0 ? mix(0.013, 0.0042, open) : min(0.0042, 0.14 * size);
		float h = UV.y * strip;
		float grain = dot(surface_point, vec2(147.1, 219.3));
		float nick = 0.31 * sin(2.41 * grain) * cos(4.11 * grain) + 0.42 * sin(grain) + 0.22 * sin(5.3 * grain + 1.68);
		float heat = gaussian((age - 0.013) * 21.4);
		float bite = exp(-max(0.0, age) * 5.12);
		float growth = (0.39 + 0.68 * grade) * formed;
		growth *= 1.0 - 0.34 * clear * smoothstep(0.097, 0.29, age) * (1.0 - pried);
		float aa = max(px * 0.86, min(0.0017, fwidth(h)));
		float direction_light = dot(edge.xy, vec2(0.51, -0.86));
		float along = 0.46 + 0.54 * sin(26.7 * dot(surface_point, vec2(0.73, 0.69)) + 2.61 * beat.z);
		float glint = smoothstep(-0.084, 0.417, direction_light + 0.317 * nick);
		float dye = 0.5 - 0.5 * sign(incision.z);
		vec3 lead = mix(gold, jade, dye);
		vec3 base = mix(vec3(1.0, 0.857, 0.521), vec3(0.446, 0.984, 1.0), dye);
		float width = (0.00028 + grade * grade * 0.00107 + 0.00061 * nick + 0.00056 * heat) * (1.0 + 0.85 * pried);
		width = mix(max(0.00014, width), 0.0009, open);
		width *= mix(0.14 + 0.86 * smoothstep(0.0, 0.019, age), 1.0, pried);
		float core = 1.0 - smoothstep(width - 0.4 * aa, width + 0.76 * aa, h);
		float line = gaussian((h - 0.81 * width) / (0.00027 + 0.56 * aa));
		float dark = (1.0 - smoothstep(0.0, 0.0022 + width, h)) * (1.0 - glint);
		float rim = line * (0.53 + 0.47 * glint) * (0.71 + 0.29 * along);
		float skirt = exp(-h * (348.0 + 143.0 * open)) * (1.0 - smoothstep(0.67, 1.0, UV.y));
		// One travelling reflection runs back down the older cuts
		// toward the clasp. Its last trace dies before the long hold.
		float gather = 0.57 * length(aspect) * (1.0 - smoothstep(-0.929, -0.489, beat.y));
		float pulse = gaussian((rho - gather) * 10.8) * smoothstep(-0.929, -0.847, beat.y);
		pulse *= 1.0 - smoothstep(-0.561, -0.487, beat.y);
		float bolt = heat + 0.29 * bite + 1.69 * fire + 0.87 * pulse;
		float tip_glow = gaussian((age - 0.005) * 123.0);
		float echo = gaussian((age - 0.071) * 47.0);
		bolt += tip_glow * 0.93 + 0.21 * echo;
		float strength = mix(growth, 0.71, open);
		strength *= mix(0.53 + 0.41 * bite + 0.24 * along, 0.76, open) + 0.59 * pried;
		float halo = (0.061 + 0.46 * bolt + 0.36 * flash + 0.54 * tip_glow) * skirt;
		// The two banks of a fresh fissure catch slightly different
		// streaks of the world. Tiny chips glint in the dark bank.
		float along_edge = dot(surface_point, vec2(incision.y, -incision.x));
		float ripple = sin(1267.0 * along_edge) * sin(241.0 * along_edge + 0.71);
		float caustic = gaussian((h - width * (1.63 + 0.56 * ripple)) / (0.00021 + 0.61 * aa));
		float dust = pow(max(0.0, 0.31 + 0.63 * ripple), 3.0);
		rim += caustic * (0.24 * glint + 0.87 * dust);
		float shine = (0.57 + 0.31 * nick + 0.28 * along) * glint + bolt + 0.74 * airborne;
		vec3 reflection = mix(base, silver, pried);
		vec3 slit = mix(vec3(0.002, 0.009, 0.016), reflection, clamp(shine, 0.0, 1.0));
		slit += white * (0.67 * rim + 0.61 * bolt);
		vec3 colour = mix(lead, light, pried) * (0.76 + 0.56 * bolt);
		vec3 flare = (0.71 + 0.29 * glint) * mix(colour, white, fire * 0.57);
		float ink = max(core + 0.59 * dark, rim);
		opacity = min(1.0, strength * max(ink, halo));
		color = mix(slit, flare, clamp(halo / max(0.01, halo + ink), 0.0, 1.0));
		if (open < 0.99 && formed > 0.0) {
			// The light bank and the dark bank see different portions
			// of the dial. This thin offset remains even where a gold
			// cut lies over the highlights of a brass rail.
			float lip = width + 0.0028 + 0.0037 * grade + 0.0017 * nick;
			float split = 1.0 - smoothstep(width * 0.73, lip, h);
			float flank = (1.0 - open) * split * formed * (0.68 + 0.32 * grade);
			flank *= (0.84 - 0.46 * glint) * (1.0 - 0.51 * clear);
			vec2 delta = incision.xy * (0.013 + 0.009 * bite + 0.021 * pried);
			vec3 other = scene(SCREEN_UV + delta / aspect);
			other.r = scene(SCREEN_UV + 1.18 * delta / aspect).r;
			other.b = scene(SCREEN_UV + 0.81 * delta / aspect).b;
			vec3 bank = other * (0.213 + 0.48 * glint) + 0.053 * base;
			bank += lead * (0.17 * caustic + 0.16 * bolt * dust);
			float backing = flank * (1.0 - opacity);
			color = (color * opacity + bank * backing) / max(0.0001, opacity + backing);
			opacity += backing;
		}
		if (grade == 0.0) { opacity *= open; }
		if (open > 0.012) {
			float iris = smoothstep(-0.59, 0.81, dot(edge.xy, radial) - 0.42 * edge.z + 0.21 * nick);
			float reflection_line = gaussian((UV.y - 0.151) * 6.9);
			vec3 cut = mix(0.21 * light, white, 0.33 + 0.67 * iris);
			cut += silver * (0.14 + 0.71 * reflection_line + 0.21 * glint);
			cut += vec3(0.29, 0.09, 0.48) * gaussian((UV.y - 0.44) * 11.0);
			color = mix(color, cut, open);
			opacity = max(opacity, open * (0.63 + 0.33 * iris) * (1.0 - smoothstep(0.088, 0.741, UV.y)));
		}
	} else if (wall) {
		float v = UV.y;
		float roll_light = abs(dot(normalize(edge), normalize(vec3(0.52, -0.47, 0.714))));
		float stria = sin(27.34 * v + dot(surface_point, vec2(313.0, 381.0)) + 2.1 * pane.z);
		float glint = pow(roll_light, 6.0);
		float lip = exp(-min(v, 1.0 - v) * 15.0);
		color = vec3(0.037, 0.089, 0.134) + silver * (0.136 + 0.36 * roll_light + 0.176 * stria);
		color += white * (lip * 0.77 + 0.79 * glint) + light * flash;
		opacity = (0.82 + 0.13 * glint) * smoothstep(0.002, 0.046, dt);
	} else {
		float local_age = smoothstep(0.005, 0.097, age);
		float early = exp(-max(age, 0.0) * 4.3);
		vec2 bend = (randoms.xy - 0.5) * (0.016 + 0.039 * early) * local_age;
		vec2 shift = bend + n.xy * (0.041 + 0.067 * (1.0 - cos_n)) + 0.019 * radial * pried;
		vec2 through = SCREEN_UV + shift / aspect;
		vec2 reverse = 0.5 + (0.61 * reflected.xy + 0.32 * surface_point) / aspect;
		vec3 bent = scene(through);
		float fringe = (0.0013 + 0.0043 * open) * (0.37 + fresnel);
		bent.r = scene(through + (radial + n.xy) * fringe / aspect).r;
		bent.b = scene(through - (radial + n.xy) * fringe / aspect).b;
		vec3 bounce = scene(reverse);
		float bank = dot(reflected, vec3(-0.57, -0.53, 0.624));
		float band = gaussian((bank - 0.23) * 16.0) + 0.78 * gaussian((bank + 0.37) * 28.0);
		float sky = smoothstep(0.42, 0.97, -reflected.y);
		float glint = pow(max(0.0, dot(reflected, normalize(vec3(-0.12, -0.344, 0.93)))), 48.0);
		float arc = pow(max(0.0, 0.942 * abs(roll) + 0.21 * n.z), 9.0);
		float rim = 0.0;
		if (chip) {
			vec3 tri = vec3(UV.x - 3.0, UV.y, 4.0 - UV.x - UV.y);
			float d = min(tri.x, min(tri.y, tri.z));
			rim = 1.0 - smoothstep(0.008, max(0.103, fwidth(d)), d);
		}
		// Reflection of the moving sky and the brass under a cold, thick
		// edge. Internal reflection darkens a turning facet before it flashes.
		vec3 absorption = exp(-vec3(0.139, 0.064, 0.028) / (0.136 + cos_n));
		float line = dot(reflected, normalize(vec3(0.43, -0.65, 0.57)));
		float seam = gaussian((line - 0.456) * 54.0) + 0.57 * gaussian((line - 0.379) * 132.0);
		float blue = smoothstep(-0.58, 0.24, reflected.y);
		float crest = smoothstep(0.481, 0.582, line) * (1.0 - smoothstep(0.59, 0.94, line));
		float caustic = 0.14 * band + 0.15 * sky + 0.16 * arc + 0.73 * seam + 0.38 * glint;
		float shine = 0.26 + 0.49 * fresnel + 0.31 * blue + 0.21 * airborne;
		vec3 dark = mix(vec3(0.014, 0.056, 0.092), vec3(0.023, 0.102, 0.147), sky);
		vec3 mirror = dark + bounce * (0.24 + 0.49 * (1.0 - blue));
		mirror += silver * (0.082 * sky + 0.125 * crest + caustic);
		mirror += light * (0.18 * flash + 0.31 * fresnel + 0.17 * rim);
		vec3 face = mix(bent * absorption, mirror, clamp(shine, 0.0, 1.0));
		face += white * (0.45 * caustic + 0.27 * rim + 0.097 * fire);
		face += silver * (0.047 * airborne + 0.076 * flash);
		float spectral = dot(reflected.xy, vec2(0.77, -0.64)) + 1.3 * place.z;
		float sunline = gaussian((spectral - 0.54) * 8.32);
		face += vec3(0.27,0.35,0.55) * sunline;
		face += silver * (0.17 * fresnel + 0.14 * flash + 0.28 * rim);
		face += light * 0.23 * pow(max(0.0, reflected.z), 3.0);
		float intact = local_age * (0.071 + 0.18 * early + 0.21 * pried);
		if (chip) { intact = 0.0; }
		float loose = 0.29 + 0.61 * min(1.0, 0.71 * shine + 0.37 * flash + 0.73 * caustic + 0.63 * rim);
		opacity = mix(intact, loose, chip ? smoothstep(0.0, 0.038, dt) : open);
		color = mix(bent * (0.85 + 0.16 * randoms.z), face, open);
		if (!chip && pane.w < 1.0) {
			// At grazing incidence the rotating slab reflects the night
			// around the wheel before catching the full brightness of
			// its face. Preserve the thin, incandescent unbroken rim.
			float interval = smoothstep(-0.047, 0.016, dt) * (1.0 - smoothstep(0.119, 0.39, dt));
			float tilt = dot(n, normalize(vec3(-0.31, 0.731, 0.663)));
			float eclipse = interval * (0.41 + 0.59 * (1.0 - smoothstep(0.02, 0.74, tilt)));
			eclipse *= smoothstep(0.009, 0.056, size) * mix(0.34, 1.0, randoms.y);
			vec3 deep = dark + 0.19 * bounce + silver * (0.12 * sky + 0.82 * seam);
			color = mix(color, deep, 0.83 * eclipse);
			opacity += (1.0 - opacity) * eclipse * 0.86;
		}
		if (pane.w < -1.0) { color += light * exp(-dt * 10.8) * 0.58; }
	}
	// A flash of the oncoming crest travels down the new cut.
	vec2 sources = beat.z > 0.0 ? pressure : pressure.yx;
	vec3 reflected_light = vec3(1.0, 0.539, 0.147) * sources.x + vec3(0.14, 0.844, 1.0) * sources.y;
	color += reflected_light * (0.227 + 0.38 * fresnel + (wall || bevel ? 0.52 : 0.0));
	if (daylight) { color *= vec3(0.92, 0.95, 0.99); }
	opacity *= fade;
	if (CAMERA_VISIBLE_LAYERS == MOTION_MASK) {
		if (dt <= 0.0 || (UV.x > 4.5 && opacity < 0.12)) { discard; }
		ALBEDO = vec3(0.5 + 15.8 * streak, min(1.0, defocus_radius(place.z) * 88.0));
		ALPHA = 1.0;
	} else {
		// Split the transmittance instead of multiplying alpha twice.
		float front = fast_plane * opacity;
		opacity = CAMERA_VISIBLE_LAYERS == NEAR_MASK ? front : (opacity - front) / max(0.0001, 1.0 - front);
		if (opacity < 0.002) { discard; }
		// A soft shoulder preserves the hue on a flash that would
		// otherwise bleach the entire surface of a reflective shard.
		float peak = max(color.r, max(color.g, color.b));
		float peak_out = 0.754 + 0.246 * (1.0 - exp(-4.06 * max(0.0, peak - 0.754)));
		ALBEDO = color * min(1.0, peak_out / max(0.001, peak));
		ALPHA = clamp(opacity, 0.0, 1.0);
	}
}
